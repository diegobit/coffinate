#!/bin/bash
# Builds build/Coffinate.app, or the app named by the first argument. The signature is ad hoc:
# it's for this Mac only.
set -euo pipefail
cd "$(dirname "$0")"
app=${1:-build/Coffinate.app}
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
# Beside, then moved over: a running copy keeps the file it started from.
blood build coffinate.main --release -o "$app/Contents/coffinate.new"
mv "$app/Contents/coffinate.new" "$app/Contents/MacOS/coffinate"
cp app/Info.plist "$app/Contents/Info.plist"
cp lid/setup.sh app/Coffinate.sdef app/Coffinate.icns app/sounds/*.wav "$app/Contents/Resources/"
codesign --force --sign - "$app"
# macOS reads a changed Info.plist again only when the app looks newer.
touch "$app"
echo "$app"
