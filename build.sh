#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[ "$(uname -sm)" = "Darwin arm64" ] || { echo "Requires Apple silicon macOS"; exit 1; }
./build-core.sh
version=16.0.4
archive="tor-expert-bundle-macos-aarch64-$version.tar.gz"
digest=cad68d130daeaa24a10a6dd3c42174f5c20cbc0a91e84a9e0a88422fafebf0c8
if [ ! -f "build/$archive" ]; then
    curl -q --proto '=https' --fail --location --retry 3 \
      "https://dist.torproject.org/torbrowser/$version/$archive" -o "build/$archive.part"
    mv "build/$archive.part" "build/$archive"
fi
echo "$digest  build/$archive" | shasum -a 256 -c -
stage=$(mktemp -d "$PWD/build/stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Mothlight.app"
res="$app/Contents/Resources"
mkdir -p "$res" "$app/Contents/MacOS"
tar -xzf "build/$archive" -C "$res" tor/tor tor/libevent-2.1.7.dylib data/geoip data/geoip6 docs/tor.txt docs/libevent.txt docs/openssl.txt
echo '# Dedicated configuration. Options supplied by the Blood core.' > "$res/mothlight.conf"
cp Mac/Info.plist "$app/Contents/"
if [ -f LICENSE ]; then cp LICENSE "$res/docs/mothlight.txt"; fi
codesign --force -s - "$res/tor/libevent-2.1.7.dylib"
codesign --force -s - "$res/tor/tor"
"$res/tor/tor" --version | head -1
swiftc -O -target arm64-apple-macosx15.0 -import-objc-header build/Core.h Mac/*.swift build/libCore.a -o "$app/Contents/MacOS/Mothlight"
if [ -f Tools/Icon.swift ]; then
    swiftc -parse-as-library Mac/Artwork.swift Tools/Icon.swift -o "$stage/icon"
    "$stage/icon" "$stage/Mothlight.iconset"
    iconutil -c icns "$stage/Mothlight.iconset" -o "$res/Mothlight.icns"
fi
codesign --force -s - "$app"
codesign --verify --deep --strict "$app"
rm -rf build/Mothlight.app
mv "$app" build/
echo "Built build/Mothlight.app"
