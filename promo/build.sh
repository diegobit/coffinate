#!/usr/bin/env bash
# Syncs promo/film/ into a Bloodshot checkout and builds the coffinate_promo binary.
# Usage: BLOODSHOT_DIR=/path/to/bloodshot ./promo/build.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENGINE="${BLOODSHOT_DIR:?Set BLOODSHOT_DIR to a configured anomalyco/bloodshot checkout}"
mkdir -p "$ENGINE/src/examples/studies/coffinate_promo"
rsync -a --delete "$ROOT/promo/film/" "$ENGINE/src/examples/studies/coffinate_promo/"
cd "$ENGINE"
./scripts/bloodshot build coffinate_promo
