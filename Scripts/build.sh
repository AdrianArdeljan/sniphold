#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
name="$(plutil -extract CFBundleExecutable raw Resources/Info.plist)"
product="$(swift build -c release --show-bin-path)/$name"
app="dist/$name.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$product" "$app/Contents/MacOS/$name"
cp Resources/Info.plist "$app/Contents/Info.plist"
swift Scripts/Icon.swift ".build/$name.iconset"
iconutil -c icns ".build/$name.iconset" -o "$app/Contents/Resources/$name.icns"
plutil -lint "$app/Contents/Info.plist"
# Ad hoc by default. A signing certificate keeps macOS permissions valid across rebuilds.
codesign --force --sign "${SNIPHOLD_SIGN_IDENTITY:--}" "$app"
codesign --verify --strict --verbose=2 "$app"
printf 'Built %s/%s\n' "$PWD" "$app"
