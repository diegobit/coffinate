#!/bin/bash
# Makes Coffinate.icns from icon.svg (and optically simplified icon-small.svg for 16/32px).
# Needs rsvg-convert or ImageMagick; run it only when the drawing changes.
set -euo pipefail
cd "$(dirname "$0")"; set_=$(mktemp -d)/Coffinate.iconset; mkdir "$set_"
draw() {
  local src="icon.svg"
  if [ "$1" -le 32 ] && [ -f icon-small.svg ]; then src="icon-small.svg"; fi
  if command -v rsvg-convert >/dev/null; then rsvg-convert -w "$1" -h "$1" "$src" -o "$2"; else magick -background none -density 288 "$src" -resize "$1x$1" "$2"; fi
}
for s in 16 32 128 256 512; do draw $s "$set_/icon_${s}x$s.png"; draw $((s * 2)) "$set_/icon_${s}x$s@2x.png"; done
iconutil -c icns "$set_" -o Coffinate.icns
