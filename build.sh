#!/bin/bash
# Defaults to local ad-hoc signing. Developer ID and notarization are opt-in.
set -euo pipefail
cd "$(dirname "$0")"
app=${1:-build/Coffinate.app}
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
# Beside, then moved over: a running copy keeps the file it started from.
MACOSX_DEPLOYMENT_TARGET=$(plutil -extract LSMinimumSystemVersion raw app/Info.plist)
export MACOSX_DEPLOYMENT_TARGET
blood build coffinate.main --release --target macos-arm64 -o "$app/Contents/coffinate.new"
mv "$app/Contents/coffinate.new" "$app/Contents/MacOS/coffinate"
cp app/Info.plist "$app/Contents/Info.plist"
cp LICENSE lid/*.sh app/Coffinate.sdef app/Coffinate.icns app/sounds/*.wav "$app/Contents/Resources/"
swiftc -target "arm64-apple-macosx$MACOSX_DEPLOYMENT_TARGET" -O app/hooks.swift -o "$app/Contents/MacOS/coffinate-hooks"
clang -Os -Wall -Werror lid/wake.c -framework IOKit -framework CoreFoundation -o "$app/Contents/MacOS/coffinate-wake"
sign=(--force --sign "${COFFINATE_SIGN_IDENTITY:--}")
if [[ -n ${COFFINATE_SIGN_IDENTITY:-} ]]; then sign+=(--options runtime --timestamp); fi
for helper in "$app"/Contents/MacOS/coffinate-*; do codesign "${sign[@]}" "$helper"; done
codesign "${sign[@]}" "$app"
if [[ -n ${COFFINATE_NOTARY_PROFILE:-} ]]; then
  : "${COFFINATE_SIGN_IDENTITY:?Developer ID required}"
  ditto -c -k --keepParent "$app" "$app.notary.zip"
  xcrun notarytool submit "$app.notary.zip" --keychain-profile "$COFFINATE_NOTARY_PROFILE" --wait
  xcrun stapler staple "$app"
  xcrun stapler validate "$app"
  rm "$app.notary.zip"
fi
# macOS reads a changed Info.plist again only when the app looks newer.
touch "$app"
echo "$app"
