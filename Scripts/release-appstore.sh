#!/usr/bin/env bash
# Builds marathon for the App Store on Linux and uploads it to App Store
# Connect, without Xcode or a Mac (docs/developer/release-to-the-app-store.md):
#
#   1. xtool builds the release IPA, unsigned;
#   2. the App Store provisioning profile is embedded and the store
#      entitlements (Release/AppStore.entitlements, APNs production) filled in;
#      Scripts/appstore-prepare.py adds what Xcode would (the iOS SDK version,
#      the DT* build keys) from xtool's Xcode SDK, and the icon catalog the
#      ci workflow compiles on GitHub's macOS runner;
#   3. rcodesign signs it with the Apple Distribution certificate;
#   4. Scripts/upload-appstore.py uploads it through the App Store Connect
#      API with an App Store Connect API key (no Transporter needed).
#
# Nothing secret is stored here: the certificate, its password, the profile
# and the API key come from your machine, by path. The certificate, its
# password and the profile are read from ~/.config/marathon/release/ unless
# DIST_P12, DIST_P12_PASSWORD_FILE or PROFILE name other files (or
# MARATHON_RELEASE_DIR another folder):
#
#   ASC_KEY_ID=ABC123DEFG ASC_ISSUER_ID=00000000-0000-0000-0000-000000000000 \
#   Scripts/release-appstore.sh [--no-upload]
#
# The API key file must be ~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8
# (or set ASC_KEY_FILE).
#
# Any of these variables can also go into .env in the repository root (see
# .env.example); the environment wins over .env.
set -euo pipefail

upload=1
[[ "${1:-}" == "--no-upload" ]] && upload=0

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

# Settings from .env in the repository root (git ignores it; .env.example
# lists them). A variable already set in the environment wins. Only
# KEY=value lines are read, nothing is executed; a leading ~/ is your home.
if [ -f "$root/.env" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
        line=$(printf '%s' "$line" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s/^export[[:space:]]\{1,\}//')
        case $line in '' | '#'*) continue ;; esac
        key=${line%%=*}
        val=${line#*=}
        case $key in '' | [0-9]* | *[!A-Za-z0-9_]*) continue ;; esac
        case $val in \"*\") val=${val#\"}; val=${val%\"} ;; \'*\') val=${val#\'}; val=${val%\'} ;; esac
        case $val in '~/'*) val="$HOME/${val#'~/'}" ;; esac
        eval "isset=\${$key+x}"
        [ -n "$isset" ] || export "$key=$val"
    done < "$root/.env"
fi
release_dir=${MARATHON_RELEASE_DIR:-$HOME/.config/marathon/release}
DIST_P12=${DIST_P12:-$release_dir/distribution.p12}
DIST_P12_PASSWORD_FILE=${DIST_P12_PASSWORD_FILE:-$release_dir/distribution.pass}
PROFILE=${PROFILE:-$release_dir/marathon_AppStore.mobileprovision}
for f in "$DIST_P12" "$DIST_P12_PASSWORD_FILE" "$PROFILE"; do
	[[ -f "$f" ]] || { echo "release: $f does not exist (see docs/developer/release.md, Before you start)" >&2; exit 1; }
done
for tool in xtool rcodesign openssl python3 unzip zip; do
	command -v "$tool" >/dev/null || { echo "release: $tool is not installed" >&2; exit 1; }
done
if [[ $upload == 1 ]]; then
	: "${ASC_KEY_ID:?App Store Connect API key ID}"
	: "${ASC_ISSUER_ID:?App Store Connect API issuer ID}"
	key=${ASC_KEY_FILE:-$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8}
	[[ -f "$key" ]] ||
		{ echo "release: put the App Store Connect API key at $key" >&2; exit 1; }
fi

plist() { python3 -I -c "import plistlib,sys; print(plistlib.load(open(sys.argv[1],'rb'))[sys.argv[2]])" "$@"; }
version=$(plist Info.plist CFBundleShortVersionString)
build=$(plist Info.plist CFBundleVersion)
echo "release: marathon ${version} (${build})"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# The profile: an App Store profile of this bundle ID, its team for the entitlements.
# A profile is a signed CMS message around a plist; `cms` reads it with
# OpenSSL 3, `smime` with older versions.
if ! openssl cms -verify -inform DER -noverify -in "$PROFILE" -out "$work/profile.plist" 2>"$work/openssl.err" &&
	! openssl smime -verify -inform DER -noverify -in "$PROFILE" -out "$work/profile.plist" 2>>"$work/openssl.err"; then
	echo "release: $PROFILE is not a provisioning profile openssl can read:" >&2
	cat "$work/openssl.err" >&2
	exit 1
fi
echo "release: profile read"
python3 -I - "$work/profile.plist" <<'PY'
import plistlib, sys
p = plistlib.load(open(sys.argv[1], "rb"))
ent = p["Entitlements"]
team = p["TeamIdentifier"][0]
app = ent["application-identifier"]
if app != f"{team}.com.dateo.marathon":
    sys.exit(f"release: the profile is for {app}, not {team}.com.dateo.marathon")
if ent.get("get-task-allow") or p.get("ProvisionedDevices"):
    sys.exit("release: this is a development or ad hoc profile; use an App Store profile")
if ent.get("aps-environment") != "production":
    sys.exit("release: the profile has no production push; turn on Push Notifications for the App ID and renew the profile")
open(sys.argv[1] + ".team", "w").write(team)
PY
team=$(cat "$work/profile.plist.team")
sed "s/TEAM_ID/${team}/g" Release/AppStore.entitlements > "$work/entitlements.plist"

echo "release: building (release configuration)"
xtool dev build --configuration release --ipa
ipa=xtool/Marathon.ipa
[[ -f "$ipa" ]] || { echo "release: xtool did not produce $ipa" >&2; exit 1; }

unzip -q "$ipa" -d "$work/ipa"
app="$work/ipa/Payload/Marathon.app"
cp "$PROFILE" "$app/embedded.mobileprovision"

# The store build is com.dateo.marathon. xtool's development installs use a
# prefixed ID of their own (XTL-….com.dateo.marathon); make sure that never
# reaches the App Store.
python3 -I - "$app/Info.plist" <<'PY'
import plistlib, sys
path = sys.argv[1]
info = plistlib.load(open(path, "rb"))
# xtool adds iPhone and iPad; the store build takes the devices from Info.plist.
family = plistlib.load(open("Info.plist", "rb")).get("UIDeviceFamily")
if family and info.get("UIDeviceFamily") != family:
    print(f"release: devices {info.get('UIDeviceFamily')} set to {family} (Info.plist)")
    info["UIDeviceFamily"] = family
    plistlib.dump(info, open(path, "wb"))
if info.get("CFBundleIdentifier") != "com.dateo.marathon":
    print(f"release: bundle ID {info.get('CFBundleIdentifier')} set to com.dateo.marathon")
    info["CFBundleIdentifier"] = "com.dateo.marathon"
    plistlib.dump(info, open(path, "wb"))
PY

# xtool on Linux writes neither the SDK version nor the build keys Xcode adds,
# and no icon catalog; App Store Connect refuses the build without them. The
# catalog is Release/app-icon-catalog, compiled by the ci workflow.
sdk_bundle=${XTOOL_SDK:-$(xtool sdk status 2>/dev/null | sed -n 's/^ *Path: //p')}
[[ -n "$sdk_bundle" && -d "$sdk_bundle" ]] ||
	{ echo "release: cannot find xtool's SDK (xtool sdk status); set XTOOL_SDK to its path" >&2; exit 1; }
python3 -I Scripts/appstore-prepare.py "$app" "$sdk_bundle" "${ICON_CATALOG:-Release/app-icon-catalog}"

echo "release: signing for the App Store (team ${team})"
# rcodesign cannot read the AES-encrypted .p12 that OpenSSL 3 writes by
# default, so openssl unpacks it (any format) into the private work folder,
# which is removed when the script ends.
umask 077
if ! openssl pkcs12 -in "$DIST_P12" -passin file:"$DIST_P12_PASSWORD_FILE" -nodes -out "$work/signing.pem" 2>"$work/openssl.err"; then
	echo "release: cannot open $DIST_P12 with the password in $DIST_P12_PASSWORD_FILE:" >&2
	cat "$work/openssl.err" >&2
	exit 1
fi
rcodesign sign \
	--pem-file "$work/signing.pem" \
	--entitlements-xml-file "$work/entitlements.plist" \
	"$app"

out="xtool/Marathon-${version}-${build}.ipa"
rm -f "$out"
(cd "$work/ipa" && zip -qry "$root/$out" Payload)
echo "release: ${out}"

if [[ $upload == 1 ]]; then
	echo "release: uploading to App Store Connect"
	python3 -I Scripts/upload-appstore.py "$out"
fi
