#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
"$ROOT/scripts/fetch.sh"
python3 "$ROOT/scripts/measure.py"
