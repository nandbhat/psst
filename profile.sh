#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p .build
dir=$(mktemp -d .build/profile.XXXXXX)
trap 'rm -rf "$dir"' EXIT
swiftc -O -emit-module -emit-library -module-name ClipboardCore Sources/ClipboardCore/*.swift \
    -emit-module-path "$dir/ClipboardCore.swiftmodule" -o "$dir/libClipboardCore.dylib"
# Keep private panel views private in the shipping app.
cat Sources/CocoPaste/HistoryPanel.swift Tools/Profile.swift > "$dir/Profile.swift"
swiftc -O -parse-as-library -I "$dir" -L "$dir" -lClipboardCore "$dir/Profile.swift" \
    Sources/CocoPaste/DirectPaste.swift Sources/CocoPaste/LibraryViews.swift Sources/CocoPaste/MediaViews.swift \
    -o "$dir/profile"
"$dir/profile" "$@"
