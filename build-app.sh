#!/bin/sh
set -eu
cd "$(dirname "$0")"
swift build "$@" --product psst
bin=$(swift build "$@" --show-bin-path)
app=.build/psst.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swift Tools/LogoIcon.swift "$app/Contents/Resources/psst.icns" Assets/psst-transparent.png
cp Assets/psst-menu.png "$app/Contents/Resources/psst-menu.png"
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
    <key>CFBundleShortVersionString</key><string>0.2.0</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSDesktopFolderUsageDescription</key><string>psst reads image files to show thumbnails as you browse clipboard history.</string>
    <key>NSDocumentsFolderUsageDescription</key><string>psst reads image files to show thumbnails as you browse clipboard history.</string>
    <key>NSDownloadsFolderUsageDescription</key><string>psst reads image files to show thumbnails as you browse clipboard history.</string>
    <key>NSRemovableVolumesUsageDescription</key><string>psst reads image files to show thumbnails as you browse clipboard history.</string>
    <key>NSNetworkVolumesUsageDescription</key><string>psst reads image files to show thumbnails as you browse clipboard history.</string>
</dict>
</plist>
PLIST
if [ -n "${PSST_SIGN_IDENTITY:-}" ]; then
    codesign --force --options runtime --timestamp --sign "$PSST_SIGN_IDENTITY" "$app"
else
    codesign --force --sign - "$app"
fi
codesign --verify --strict "$app"
