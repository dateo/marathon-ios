#!/bin/sh
# Renders Resources/AppIcon.png (1024 × 1024) from the marathon brand master
# marathon-app-icon.svg: the small cut in white on a full-bleed `brand` tile.
# iOS applies its own corner mask, so the tile is square and opaque here.
# Usage: Scripts/render_app_icon.sh ../marathon/docs/images/brand/marathon-app-icon.svg
set -eu
src=${1:?path to marathon-app-icon.svg}
chrome=${CHROME:-google-chrome}
tmp=$(mktemp -d)
sed -e 's/rx="56" //' -e 's/width="256" height="256" role/width="1024" height="1024" role/' "$src" > "$tmp/icon.svg"
printf '<!doctype html><html><body style="margin:0;background:#1f5fd1">%s</body></html>' "$(cat "$tmp/icon.svg")" > "$tmp/icon.html"
"$chrome" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
  --window-size=1024,1024 --screenshot="$(dirname "$0")/../Resources/AppIcon.png" "file://$tmp/icon.html"
rm -rf "$tmp"
