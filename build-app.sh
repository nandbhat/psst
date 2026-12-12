#!/bin/sh
set -eu
cd "$(dirname "$0")"
swift build "$@" --product psst
bin=$(swift build "$@" --show-bin-path)
app=.build/psst.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swift Tools/Icon.swift "$app/Contents/Resources/psst.icns"
cp LICENSE "$app/Contents/Resources/LICENSE"
cp "$bin/psst" "$app/Contents/MacOS/psst"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>psst</string>
    <key>CFBundleIconFile</key><string>psst.icns</string>
    <key>CFBundleIdentifier</key><string>local.psst.clipboard</string>
    <key>CFBundleName</key><string>psst</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
