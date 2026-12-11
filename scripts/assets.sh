#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT"
npm ci --cache "$ROOT/data/npm-cache" --no-audit --no-fund
vendor="$ROOT/app/wwwroot/vendor"
mkdir -p "$vendor/bootstrap" "$vendor/leaflet"
cp node_modules/bootstrap/dist/css/bootstrap.min.css "$vendor/bootstrap/"
cp node_modules/leaflet/dist/{leaflet.css,leaflet.js} "$vendor/leaflet/"
