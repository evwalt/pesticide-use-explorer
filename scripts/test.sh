#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
psql -X -v ON_ERROR_STOP=1 -f "$ROOT/db/postgres/test.sql"
