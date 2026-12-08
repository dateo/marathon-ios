#!/bin/sh
# Vendors the DateoTokens Swift package from a release tag of github.com/dateo/ui
# into Vendor/DateoTokens (the repository is private, so SwiftPM cannot fetch it on
# the build hosts). To update: raise VERSION, run from the repository root with a
# clone of dateo/ui at ../ui (or UI=path), then build. Never edit the copy.
set -eu
VERSION=0.1.2
UI=${UI:-../ui}
out=Vendor/DateoTokens
git -C "$UI" fetch -q --tags origin
rm -rf "$out" && mkdir -p "$out"
git -C "$UI" archive "v$VERSION" Package.swift Sources LICENSE NOTICE | tar -x -C "$out"
echo "github.com/dateo/ui v$VERSION ($(git -C "$UI" rev-parse "v$VERSION^{commit}"))" > "$out/VERSION"
