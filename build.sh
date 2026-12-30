#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[ "$(uname -sm)" = "Darwin arm64" ] || { echo "Requires Apple silicon macOS"; exit 1; }
./build-core.sh
stage=$(mktemp -d "$PWD/build/stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Mothlight.app"
res="$app/Contents/Resources"
mkdir -p "$res" "$app/Contents/MacOS"
cp Mac/Info.plist "$app/Contents/"
cp LICENSE Mac/Agent.js "$res/"
swiftc -O -target arm64-apple-macosx15.0 -import-objc-header build/Core.h Mac/*.swift build/libCore.a -o "$app/Contents/MacOS/Mothlight"
if [ -f Tools/Icon.swift ]; then
    swiftc -parse-as-library Mac/Artwork.swift Tools/Icon.swift -o "$stage/icon"
    "$stage/icon" "$stage/Mothlight.iconset"
    iconutil -c icns "$stage/Mothlight.iconset" -o "$res/Mothlight.icns"
fi
codesign --force -s - "$app"
codesign --verify --deep --strict "$app"
mkdir -p build/direct
rm -rf build/direct/Mothlight.app
mv "$app" build/direct/
echo "Built build/direct/Mothlight.app"
