#!/bin/bash
# Makes Coffinate.icns from icon.svg. Needs rsvg-convert or ImageMagick; run it only when the drawing changes.
set -euo pipefail
cd "$(dirname "$0")"; set_=$(mktemp -d)/Coffinate.iconset; mkdir "$set_"
draw() { if command -v rsvg-convert >/dev/null; then rsvg-convert -w "$1" -h "$1" icon.svg -o "$2"; else magick -background none -density 288 icon.svg -resize "$1x$1" "$2"; fi; }
for s in 16 32 128 256 512; do draw $s "$set_/icon_${s}x$s.png"; draw $((s * 2)) "$set_/icon_${s}x$s@2x.png"; done
iconutil -c icns "$set_" -o Coffinate.icns
