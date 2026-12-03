#!/bin/bash
# Compiles the app icon catalog (Assets.car, the loose icon PNGs and the
# Info.plist keys naming them) from Resources/AppIcon.png with Xcode's actool,
# and records how it was made, so the binary in Release/app-icon-catalog can be
# checked and made again (OpenSSF OSPS-QA-05.02):
#   source.sha256   the AppIcon.png it was compiled from
#   catalog.sha256  every file it produced
#   build-info.txt  the Xcode that compiled it and this script's command
# Needs macOS with Xcode; the ci workflow runs it on GitHub's macOS runner and
# uploads the folder as the artifact app-icon-catalog.
# Usage: Scripts/build_icon_catalog.sh <output folder>
set -euo pipefail
out=${1:?output folder}
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
set_dir="$work/AppIcon.xcassets/AppIcon.appiconset"
mkdir -p "$set_dir" "$out"
cp Resources/AppIcon.png "$set_dir/"
printf '{"info":{"author":"xcode","version":1}}' > "$work/AppIcon.xcassets/Contents.json"
printf '{"images":[{"filename":"AppIcon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}' > "$set_dir/Contents.json"

xcrun actool "$work/AppIcon.xcassets" \
	--compile "$out" \
	--platform iphoneos --minimum-deployment-target 17.0 \
	--target-device iphone --target-device ipad \
	--app-icon AppIcon \
	--output-partial-info-plist "$out/partial.plist" \
	--output-format human-readable-text
test -s "$out/Assets.car"

shasum -a 256 Resources/AppIcon.png > "$out/source.sha256"
(cd "$out" && shasum -a 256 Assets.car partial.plist ./*.png | sed 's#  \./#  #' > catalog.sha256)
{
	xcodebuild -version
	echo "Command: Scripts/build_icon_catalog.sh (marathon-ios commit $(git rev-parse --short HEAD 2>/dev/null || echo unknown))"
} > "$out/build-info.txt"
ls -la "$out"
