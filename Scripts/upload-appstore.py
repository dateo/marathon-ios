#!/usr/bin/env python3
"""Uploads an IPA to App Store Connect through the App Store Connect API's
build uploads, without Transporter or a Mac. Python standard library only;
openssl signs the API token with the App Store Connect API key (ES256).

    ASC_KEY_ID=… ASC_ISSUER_ID=… python3 -I Scripts/upload-appstore.py xtool/Marathon-1.0.0-1.ipa

The key is read from ~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8
(or ASC_KEY_FILE). The steps (App Store Connect API, "Build uploads"):

1. find the app by its bundle ID;
2. create a build upload for the version and build number in the IPA;
3. reserve the file and upload it in the parts the API names;
4. mark it uploaded with its MD5 checksum;
5. follow the upload's state until App Store Connect has taken the build.
"""
import base64
import hashlib
import json
import os
import plistlib
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile

API = "https://api.appstoreconnect.apple.com"
BUNDLE_ID = "com.dateo.marathon"


def fail(msg):
    sys.exit(f"upload: {msg}")


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(der):
    """An ECDSA signature from openssl (DER) as JWS wants it: r || s, 32 bytes each."""
    def read_int(buf, i):
        if buf[i] != 0x02:
            raise ValueError("not an INTEGER")
        n = buf[i + 1]
        return buf[i + 2:i + 2 + n], i + 2 + n
    if der[0] != 0x30:
        raise ValueError("not a SEQUENCE")
    i = 3 if der[1] & 0x80 else 2
    r, i = read_int(der, i)
    s, _ = read_int(der, i)
    return r.lstrip(b"\0").rjust(32, b"\0") + s.lstrip(b"\0").rjust(32, b"\0")


def token(key_id, issuer, key_file):
    now = int(time.time())
    head = b64url(json.dumps({"alg": "ES256", "kid": key_id, "typ": "JWT"}).encode())
    body = b64url(json.dumps({"iss": issuer, "iat": now, "exp": now + 1100,
                              "aud": "appstoreconnect-v1"}).encode())
    signing_input = f"{head}.{body}".encode()
    sig = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key_file],
                         input=signing_input, capture_output=True, check=True).stdout
    return f"{head}.{body}.{b64url(der_to_raw(sig))}"


class Client:
    def __init__(self, key_id, issuer, key_file):
        self.key = (key_id, issuer, key_file)

    def call(self, method, path, body=None):
        req = urllib.request.Request(API + path, method=method,
                                     data=json.dumps(body).encode() if body is not None else None)
        req.add_header("Authorization", "Bearer " + token(*self.key))
        if body is not None:
            req.add_header("Content-Type", "application/json")
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                raw = r.read()
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as e:
            detail = e.read().decode(errors="replace")
            try:
                errs = json.loads(detail).get("errors", [])
                detail = "; ".join(f"{x.get('title', '')}: {x.get('detail', '')}" for x in errs) or detail
            except ValueError:
                pass
            fail(f"{method} {path} answered {e.code}: {detail}")


def ipa_versions(path):
    with zipfile.ZipFile(path) as z:
        name = next((n for n in z.namelist()
                     if n.startswith("Payload/") and n.endswith(".app/Info.plist") and n.count("/") == 2), None)
        if not name:
            fail(f"{path} has no Payload/*.app/Info.plist")
        info = plistlib.loads(z.read(name))
    if info.get("CFBundleIdentifier") != BUNDLE_ID:
        fail(f"the IPA is {info.get('CFBundleIdentifier')}, not {BUNDLE_ID}")
    return info["CFBundleShortVersionString"], info["CFBundleVersion"]


def put_part(op, data):
    req = urllib.request.Request(op["url"], method=op.get("method", "PUT"), data=data)
    for h in op.get("requestHeaders") or []:
        req.add_header(h["name"], h["value"])
    for attempt in range(1, 4):
        try:
            with urllib.request.urlopen(req, timeout=300) as r:
                r.read()
            return
        except (urllib.error.URLError, TimeoutError) as e:
            if attempt == 3:
                fail(f"uploading part {op.get('partNumber', '?')} failed: {e}")
            time.sleep(5 * attempt)


def main():
    if len(sys.argv) != 2:
        fail("usage: upload-appstore.py <file.ipa>")
    ipa = sys.argv[1]
    key_id = os.environ.get("ASC_KEY_ID") or fail("set ASC_KEY_ID (the API key's Key ID)")
    issuer = os.environ.get("ASC_ISSUER_ID") or fail("set ASC_ISSUER_ID (the Issuer ID above the keys)")
    key_file = os.environ.get("ASC_KEY_FILE") or os.path.expanduser(
        f"~/.appstoreconnect/private_keys/AuthKey_{key_id}.p8")
    if not os.path.isfile(key_file):
        fail(f"{key_file} does not exist: download the App Store Connect API key (not the APNs key) there")
    if not os.path.isfile(ipa):
        fail(f"{ipa} does not exist")

    api = Client(key_id, issuer, key_file)
    version, build = ipa_versions(ipa)
    size = os.path.getsize(ipa)
    md5 = hashlib.md5()
    with open(ipa, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            md5.update(chunk)

    apps = api.call("GET", "/v1/apps?" + urllib.parse.urlencode({"filter[bundleId]": BUNDLE_ID, "fields[apps]": "name"}))
    if not apps.get("data"):
        fail(f"App Store Connect has no app {BUNDLE_ID}: create the app record first (Apps › + › New App)")
    app_id = apps["data"][0]["id"]
    print(f"upload: {apps['data'][0]['attributes'].get('name', BUNDLE_ID)} {version} ({build}), {size:,} bytes")

    upload = api.call("POST", "/v1/buildUploads", {"data": {
        "type": "buildUploads",
        "attributes": {"cfBundleShortVersionString": version, "cfBundleVersion": build, "platform": "IOS"},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
    upload_id = upload["id"]

    file_ = api.call("POST", "/v1/buildUploadFiles", {"data": {
        "type": "buildUploadFiles",
        "attributes": {"assetType": "ASSET", "fileName": os.path.basename(ipa), "fileSize": size, "uti": "com.apple.ipa"},
        "relationships": {"buildUpload": {"data": {"type": "buildUploads", "id": upload_id}}}}})["data"]
    ops = file_["attributes"].get("uploadOperations") or []
    if not ops:
        fail("App Store Connect named no upload parts for the file")

    with open(ipa, "rb") as f:
        for n, op in enumerate(ops, 1):
            f.seek(op["offset"])
            put_part(op, f.read(op["length"]))
            print(f"\rupload: part {n} of {len(ops)}", end="", flush=True)
    print()

    api.call("PATCH", f"/v1/buildUploadFiles/{file_['id']}", {"data": {
        "type": "buildUploadFiles", "id": file_["id"],
        "attributes": {"uploaded": True,
                       "sourceFileChecksums": {"file": {"algorithm": "MD5", "hash": md5.hexdigest()}}}}})
    print("upload: uploaded; App Store Connect is checking the build")

    deadline = time.time() + 20 * 60
    last = None
    while time.time() < deadline:
        attrs = api.call("GET", f"/v1/buildUploads/{upload_id}")["data"]["attributes"]
        st = attrs.get("state") or {}
        state = st.get("state")
        if state != last:
            print(f"upload: {state}")
            last = state
        for kind in ("errors", "warnings", "infos"):
            for d in st.get(kind) or []:
                print(f"upload: {kind[:-1]}: {d.get('code', '')} {d.get('description', '')}")
        if state == "COMPLETE":
            print("upload: done; the build appears in App Store Connect › TestFlight once Apple has processed it")
            return
        if state == "FAILED":
            fail("App Store Connect did not take the build (reasons above)")
        time.sleep(15)
    print("upload: still processing after 20 min; check App Store Connect › TestFlight")


if __name__ == "__main__":
    main()
