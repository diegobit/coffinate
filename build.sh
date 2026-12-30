#!/bin/bash
# Builds build/Coffinate.app. The signature is ad hoc: it's for this Mac only.
set -euo pipefail
cd "$(dirname "$0")"
app=build/Coffinate.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
blood build coffinate.main --release -o "$app/Contents/MacOS/coffinate"
cp app/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
echo "$app"
