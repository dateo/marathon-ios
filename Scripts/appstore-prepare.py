#!/usr/bin/env python3
"""Prepares the app that xtool built on Linux for App Store Connect, which
checks what Xcode would have written (docs/developer/release.md):

1. the SDK the binary was built with: xtool's linker records the deployment
   target (17.0) as the SDK in LC_BUILD_VERSION; set the real SDK version;
2. the build keys Xcode adds to Info.plist (DTPlatformName, DTSDKName,
   DTXcode, …), read from the Xcode SDK xtool was set up with;
3. the app icon in the sizes iOS and App Store Connect look for
   (CFBundleIcons, CFBundleIconName), made from the 1024 × 1024 AppIcon.png.

    python3 -I Scripts/appstore-prepare.py <Marathon.app> <xtool SDK bundle>

Python standard library only.
"""
import json
import os
import plistlib
import re
import struct
import sys
import zlib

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

def read_png(path):
    with open(path, "rb") as f:
        data = f.read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        fail(f"{path} is not a PNG")
    pos, idat, hdr = 8, b"", None
    while pos < len(data):
        n, kind = struct.unpack_from(">I4s", data, pos)
        chunk = data[pos + 8:pos + 8 + n]
        if kind == b"IHDR":
            hdr = struct.unpack(">IIBBBBB", chunk)
        elif kind == b"IDAT":
            idat += chunk
        pos += 12 + n
    w, h, depth, ctype, _, _, interlace = hdr
    if depth != 8 or ctype not in (2, 6) or interlace:
        fail(f"{path}: expected an 8-bit RGB or RGBA PNG without interlacing")
    bpp = 3 if ctype == 2 else 4
    raw = zlib.decompress(idat)
    stride = w * bpp
    rows, prev = [], bytearray(stride)
    for y in range(h):
        ft = raw[y * (stride + 1)]
        line = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        if ft == 1:
            for i in range(bpp, stride):
                line[i] = (line[i] + line[i - bpp]) & 0xFF
        elif ft == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 0xFF
        elif ft == 3:
            for i in range(stride):
                left = line[i - bpp] if i >= bpp else 0
                line[i] = (line[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif ft == 4:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i - bpp] if i >= bpp else 0
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pr = a if pa <= pb and pa <= pc else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 0xFF
        rows.append(line)
        prev = line
    # Opaque RGB only: App Store icons must not have an alpha channel.
    if bpp == 4:
        rows = [bytearray(b for i in range(0, stride, 4) for b in r[i:i + 3]) for r in rows]
    return w, h, rows


def resize(w, h, rows, n):
    """Area average to n × n (each output pixel averages its source block)."""
    xs = [(i * w // n, max((i + 1) * w // n, i * w // n + 1)) for i in range(n)]
    ys = [(i * h // n, max((i + 1) * h // n, i * h // n + 1)) for i in range(n)]
    # horizontal pass: per source row, the sums of each output column
    hsum = []
    for r in rows:
        out = []
        for a, b in xs:
            s0 = s1 = s2 = 0
            for x in range(a, b):
                s0 += r[3 * x]; s1 += r[3 * x + 1]; s2 += r[3 * x + 2]
            out.append((s0, s1, s2, b - a))
        hsum.append(out)
    result = []
    for a, b in ys:
        line = bytearray()
        for j in range(n):
            s0 = s1 = s2 = cnt = 0
            for y in range(a, b):
                t = hsum[y][j]
                s0 += t[0]; s1 += t[1]; s2 += t[2]; cnt += t[3]
            line += bytes((s0 // cnt, s1 // cnt, s2 // cnt))
        result.append(line)
    return result


def write_png(path, n, rows):
    raw = b"".join(b"\0" + bytes(r) for r in rows)

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", n, n, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


# name, point size, scale; iPhone and iPad home screen icons
ICONS = [("AppIcon60x60@2x.png", 120), ("AppIcon60x60@3x.png", 180),
         ("AppIcon76x76@2x~ipad.png", 152), ("AppIcon83.5x83.5@2x~ipad.png", 167)]


def icons(app, info):
    src = os.path.join(app, "AppIcon.png")
    if not os.path.exists(src):
        fail(f"{src} is missing (xtool.yml iconPath)")
    w, h, rows = read_png(src)
    if (w, h) != (1024, 1024):
        fail(f"AppIcon.png is {w} × {h}, not 1024 × 1024")
    for name, n in ICONS:
        write_png(os.path.join(app, name), n, resize(w, h, rows, n))
    info["CFBundleIcons"] = {"CFBundlePrimaryIcon": {
        "CFBundleIconFiles": ["AppIcon60x60"], "CFBundleIconName": "AppIcon"}}
    info["CFBundleIcons~ipad"] = {"CFBundlePrimaryIcon": {
        "CFBundleIconFiles": ["AppIcon60x60", "AppIcon76x76", "AppIcon83.5x83.5"], "CFBundleIconName": "AppIcon"}}
    info.pop("CFBundleIconFile", None)


def main():
    if len(sys.argv) != 3:
        fail("usage: appstore-prepare.py <Marathon.app> <xtool SDK bundle>")
    app, bundle = sys.argv[1], sys.argv[2]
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
    icons(app, info)
    with open(info_path, "wb") as f:
        plistlib.dump(info, f)
    print(f"release: iOS {version} SDK ({keys['DTSDKBuild']}), Xcode {keys['DTXcode']} ({keys['DTXcodeBuild']}); "
          f"{patched} binary slice(s) marked; icons {', '.join(str(n) for _, n in ICONS)} px")


if __name__ == "__main__":
    main()
