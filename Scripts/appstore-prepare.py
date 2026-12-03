#!/usr/bin/env python3
"""Prepares the app that xtool built on Linux for App Store Connect, which
checks what Xcode would have written (docs/developer/release.md):

1. the SDK the binary was built with: xtool's linker records the deployment
   target (17.0) as the SDK in LC_BUILD_VERSION; set the real SDK version;
2. the build keys Xcode adds to Info.plist (DTPlatformName, DTSDKName,
   DTXcode, …), read from the Xcode SDK xtool was set up with;
3. the app icon catalog (Assets.car) with its Info.plist keys; only Xcode's
   actool can compile it, so the ci workflow makes it from AppIcon.png on
   GitHub's macOS runner and it is kept in Release/app-icon-catalog, with
   the hashes of the icon it was made from and of every file it holds, which
   are checked here before it goes into the build.

    python3 -I Scripts/appstore-prepare.py <Marathon.app> <xtool SDK bundle> <icon catalog folder>

Python standard library only.
"""
import hashlib
import json
import os
import plistlib
import re
import shutil
import struct
import sys

MIN_SDK = 26  # App Store Connect's minimum (error 90725)


def fail(msg):
    sys.exit(f"release: {msg}")


# --- 1. the Xcode SDK -------------------------------------------------------

def find_sdk(bundle):
    plat = None
    for root, dirs, _ in os.walk(bundle):
        if "iPhoneOS.platform" in dirs:
            plat = os.path.join(root, "iPhoneOS.platform")
            break
    if not plat:
        fail(f"no iPhoneOS.platform in {bundle}; is it the SDK `xtool sdk status` names?")
    sdks = os.path.join(plat, "Developer", "SDKs")
    names = sorted(n for n in os.listdir(sdks) if re.fullmatch(r"iPhoneOS\d+\.\d+\.sdk", n))
    if not names:
        fail(f"no iPhoneOS<version>.sdk in {sdks}")
    return plat, os.path.join(sdks, names[-1])


def read_plist(path):
    try:
        with open(path, "rb") as f:
            return plistlib.load(f)
    except (OSError, plistlib.InvalidFileException):
        return {}


def xcode_plists(bundle):
    """Xcode.app/Contents/Info.plist and version.plist, which xtool's SDK
    (flavor "normal") keeps beside the developer files."""
    for root, dirs, files in os.walk(bundle):
        if root.endswith(os.path.join("Xcode.app", "Contents")) and "version.plist" in files:
            return read_plist(os.path.join(root, "Info.plist")), read_plist(os.path.join(root, "version.plist"))
        if os.path.basename(root) in ("Developer", "Platforms", "Toolchains"):
            dirs[:] = []  # the SDK files themselves hold no Xcode.app
    return {}, {}


def dt_xcode(short):
    """Xcode's version as DTXcode writes it: 26.1 → 2610, 26.0.1 → 2601."""
    if not short:
        return None
    p = [int(x) for x in short.split(".")] + [0, 0]
    return f"{p[0]}{p[1]}{p[2]}"


def build_keys(bundle):
    plat, sdk = find_sdk(bundle)
    settings = {}
    if os.path.exists(os.path.join(sdk, "SDKSettings.json")):
        with open(os.path.join(sdk, "SDKSettings.json")) as f:
            settings = json.load(f)
    else:
        settings = read_plist(os.path.join(sdk, "SDKSettings.plist"))
    version = settings.get("Version") or re.search(r"(\d+\.\d+)\.sdk$", sdk).group(1)
    sdk_build = read_plist(os.path.join(sdk, "System/Library/CoreServices/SystemVersion.plist")).get("ProductBuildVersion")
    platform = read_plist(os.path.join(plat, "Info.plist"))
    xc_info, xc_version = xcode_plists(bundle)
    # version.plist names this Xcode; its Info.plist's DTXcode names the Xcode that built it.
    xcode = (os.environ.get("XCODE_VERSION")
             or dt_xcode(xc_version.get("CFBundleShortVersionString") or xc_info.get("CFBundleShortVersionString"))
             or platform.get("DTXcode"))
    xcode_build = (os.environ.get("XCODE_BUILD") or xc_version.get("ProductBuildVersion")
                   or xc_info.get("DTXcodeBuild") or platform.get("DTXcodeBuild"))
    if xcode_build and xcode_build[-1].islower():
        print(f"release: warning: Xcode build {xcode_build} is a beta; App Store Connect accepts only "
              "release (or release candidate) builds for review", file=sys.stderr)
    if int(version.split(".")[0]) < MIN_SDK:
        fail(f"xtool's SDK is iOS {version}; App Store Connect needs iOS {MIN_SDK} or later. "
             f"Download Xcode {MIN_SDK} (.xip) from https://developer.apple.com/download/all/ and run "
             f"`xtool sdk install <Xcode.xip>`")
    if not sdk_build:
        fail(f"cannot read the SDK build from {sdk}")
    if not (xcode and xcode_build):
        fail("cannot read the Xcode version from the SDK; set XCODE_VERSION (26.1 → 2610) and XCODE_BUILD "
             "(e.g. 17B55, from https://developer.apple.com/news/releases) to the Xcode the SDK came from")
    keys = {
        "DTCompiler": "com.apple.compilers.llvm.clang.1_0",
        "DTPlatformBuild": platform.get("DTPlatformBuild") or sdk_build,
        "DTPlatformName": "iphoneos",
        "DTPlatformVersion": version,
        "DTSDKBuild": sdk_build,
        "DTSDKName": settings.get("CanonicalName") or f"iphoneos{version}",
        "DTXcode": str(xcode),
        "DTXcodeBuild": xcode_build,
    }
    if platform.get("BuildMachineOSBuild"):
        keys["BuildMachineOSBuild"] = platform["BuildMachineOSBuild"]
    return version, keys


# --- 2. LC_BUILD_VERSION ----------------------------------------------------

LC_BUILD_VERSION = 0x32


def encode_version(v):
    parts = [int(x) for x in v.split(".")] + [0, 0]
    return (parts[0] << 16) | (parts[1] << 8) | parts[2]


def patch_thin(buf, base, sdk):
    magic = struct.unpack_from("<I", buf, base)[0]
    if magic != 0xFEEDFACF:
        return 0
    ncmds = struct.unpack_from("<I", buf, base + 16)[0]
    off, n = base + 32, 0
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", buf, off)
        if cmd == LC_BUILD_VERSION:
            struct.pack_into("<I", buf, off + 16, sdk)
            n += 1
        off += size
    return n


def patch_macho(path, sdk):
    with open(path, "rb") as f:
        buf = bytearray(f.read())
    if len(buf) < 32:
        return 0
    n = 0
    if struct.unpack_from(">I", buf, 0)[0] == 0xCAFEBABE:  # universal binary
        for i in range(struct.unpack_from(">I", buf, 4)[0]):
            offset = struct.unpack_from(">I", buf, 8 + i * 20 + 8)[0]
            n += patch_thin(buf, offset, sdk)
    else:
        n = patch_thin(buf, 0, sdk)
    if n:
        with open(path, "wb") as f:
            f.write(buf)
    return n


# --- 3. icons ---------------------------------------------------------------

def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 16), b""):
            h.update(chunk)
    return h.hexdigest()


def check_sums(listing, base):
    """Every line of a sha256sum listing matches its file (paths from base)."""
    with open(listing) as f:
        for line in f:
            if not line.strip():
                continue
            want, name = line.rstrip("\n").split(maxsplit=1)
            path = os.path.join(base, name.lstrip("*"))
            if not os.path.isfile(path) or sha256(path) != want:
                fail(f"{name} does not match {listing}: see docs/developer/release.md, "
                     "When the app icon changes")


def icons(app, info, catalog):
    """The icon catalog actool compiled on CI (artifact app-icon-catalog):
    Assets.car, the loose icon PNGs, and the Info.plist keys naming them.
    It must be the one made from the current Resources/AppIcon.png
    (source.sha256) and hold exactly the files it was made with
    (catalog.sha256)."""
    car = os.path.join(catalog, "Assets.car")
    partial = os.path.join(catalog, "partial.plist")
    if not (os.path.isfile(car) and os.path.isfile(partial)):
        fail(f"no icon catalog in {catalog}: see docs/developer/release.md, "
             "When the app icon changes")
    for listing, base in (("source.sha256", "."), ("catalog.sha256", catalog)):
        path = os.path.join(catalog, listing)
        if not os.path.isfile(path):
            fail(f"no {listing} in {catalog}: see docs/developer/release.md, "
                 "When the app icon changes")
        check_sums(path, base)
    for name in os.listdir(catalog):
        if name == "Assets.car" or name.endswith(".png"):
            shutil.copyfile(os.path.join(catalog, name), os.path.join(app, name))
    keys = read_plist(partial)
    if "CFBundleIcons" not in keys:
        fail(f"{partial} names no CFBundleIcons")
    info.update(keys)
    info.pop("CFBundleIconFile", None)
    stale = os.path.join(app, "AppIcon.png")
    if os.path.exists(stale):
        os.remove(stale)
    return sorted(n for n in os.listdir(catalog) if n.endswith(".png"))


def main():
    if len(sys.argv) != 4:
        fail("usage: appstore-prepare.py <Marathon.app> <xtool SDK bundle> <icon catalog folder>")
    app, bundle, catalog = sys.argv[1:4]
    version, keys = build_keys(bundle)

    sdk, patched = encode_version(version), 0
    for root, _, files in os.walk(app):
        for name in files:
            p = os.path.join(root, name)
            if not os.path.islink(p):
                patched += patch_macho(p, sdk)
    if not patched:
        fail(f"found no 64-bit Mach-O with LC_BUILD_VERSION in {app}")

    info_path = os.path.join(app, "Info.plist")
    info = read_plist(info_path)
    info.update(keys)
    pngs = icons(app, info, catalog)
    with open(info_path, "wb") as f:
        plistlib.dump(info, f)
    print(f"release: iOS {version} SDK ({keys['DTSDKBuild']}), Xcode {keys['DTXcode']} ({keys['DTXcodeBuild']}); "
          f"{patched} binary slice(s) marked; icon catalog with {', '.join(pngs) or 'no loose PNGs'}")


if __name__ == "__main__":
    main()
