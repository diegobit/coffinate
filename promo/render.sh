#!/usr/bin/env bash
# Renders the full 1920x1080 @ 60fps MP4 with synthesized audio directly from Bloodshot.
# Usage: BLOODSHOT_DIR=/path/to/bloodshot ./promo/render.sh [output.mp4]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENGINE="${BLOODSHOT_DIR:?Set BLOODSHOT_DIR to a configured anomalyco/bloodshot checkout}"
OUT_RAW="${1:-$ROOT/promo/coffinate.mp4}"
case "$OUT_RAW" in
  /*) OUT="$OUT_RAW" ;;
  *) OUT="$(pwd)/$OUT_RAW" ;;
esac
mkdir -p "$(dirname "$OUT")"
"$ROOT/promo/build.sh"
cd "$ENGINE"
./scripts/bloodshot render coffinate_promo "$OUT" --preset print --no-verify
