#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
if [[ -f "$ROOT/data/app.pid" ]]; then
    pid="$(cat "$ROOT/data/app.pid")"
    if [[ "$(ps -p "$pid" -o command=)" == *"dotnet bin/Debug/net10.0/Explorer.dll --urls $APP_URL"* ]]; then
        kill "$pid"
    fi
    rm "$ROOT/data/app.pid"
fi
if [[ -f "$DB_DIR/PG_VERSION" ]] && pg_ctl -D "$DB_DIR" status >/dev/null; then
    pg_ctl -D "$DB_DIR" -m fast -w stop
fi
