#!/bin/sh
set -eu
cd "$(dirname "$0")"
version=${1:?Usage: ./build-dmg.sh 0.2.1-beta.3}
case "$version" in
    *[!a-zA-Z0-9.-]*) echo "Invalid version" >&2; exit 1 ;;
esac

./build-app.sh -c release
app=.build/CocoPaste.app
short=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
test "${version%%-*}" = "$short" || { echo "Expected app version $short" >&2; exit 1; }
arch=$(lipo -archs "$app/Contents/MacOS/CocoPaste" | tr ' ' '-')
image="CocoPaste-$version-$arch.dmg"
work=$(mktemp -d .build/dmg.XXXXXX)
trap 'rm -rf "$work"' EXIT
mkdir "$work/stage"
ditto --norsrc --noextattr "$app" "$work/stage/CocoPaste.app"
codesign --verify --strict "$work/stage/CocoPaste.app"
ln -s /Applications "$work/stage/Applications"
hdiutil create -quiet -fs HFS+ -format UDZO -volname "CocoPaste $version" \
    -srcfolder "$work/stage" "$work/$image"
hdiutil verify -quiet "$work/$image"
mv "$work/$image" ".build/$image"
(cd .build && shasum -a 256 "$image" | tee "$image.sha256")
