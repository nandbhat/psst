#!/bin/sh
set -eu
cd "$(dirname "$0")"
swift build "$@" --product CocoPaste
bin=$(swift build "$@" --show-bin-path)
app=.build/CocoPaste.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swift Tools/LogoIcon.swift "$app/Contents/Resources/CocoPaste.icns" Assets/CocoPaste-transparent.png
cp Assets/CocoPaste-menu.png "$app/Contents/Resources/CocoPaste-menu.png"
cp LICENSE "$app/Contents/Resources/LICENSE"
cp "$bin/CocoPaste" "$app/Contents/MacOS/CocoPaste"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>CocoPaste</string>
    <key>CFBundleIconFile</key><string>CocoPaste.icns</string>
    <!-- Retain the original bundle ID so upgrades keep preferences. -->
    <key>CFBundleIdentifier</key><string>local.psst.clipboard</string>
    <key>CFBundleName</key><string>CocoPaste</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.2.1</string>
    <key>CFBundleVersion</key><string>3</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSDesktopFolderUsageDescription</key><string>CocoPaste reads image files to show thumbnails as you browse clipboard history.</string>
    <key>NSDocumentsFolderUsageDescription</key><string>CocoPaste reads image files to show thumbnails as you browse clipboard history.</string>
    <key>NSDownloadsFolderUsageDescription</key><string>CocoPaste reads image files to show thumbnails as you browse clipboard history.</string>
    <key>NSRemovableVolumesUsageDescription</key><string>CocoPaste reads image files to show thumbnails as you browse clipboard history.</string>
    <key>NSNetworkVolumesUsageDescription</key><string>CocoPaste reads image files to show thumbnails as you browse clipboard history.</string>
</dict>
</plist>
PLIST
COCOPASTE_SIGN_IDENTITY=${COCOPASTE_SIGN_IDENTITY:-${PSST_SIGN_IDENTITY:-}}
if [ -n "$COCOPASTE_SIGN_IDENTITY" ]; then
    codesign --force --options runtime --timestamp --sign "$COCOPASTE_SIGN_IDENTITY" "$app"
else
    codesign --force --sign - "$app"
fi
codesign --verify --strict "$app"
