#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
if [[ ! -f "$DB_DIR/PG_VERSION" ]]; then
    initdb -D "$DB_DIR" --encoding=UTF8 --no-locale --auth-local=trust --auth-host=trust
fi
if ! pg_ctl -D "$DB_DIR" status >/dev/null; then
    pg_ctl -D "$DB_DIR" -l "$ROOT/data/postgres.log" -o "-h $PGHOST -p $PGPORT -k ''" -w start
fi
if ! psql -X -d postgres -Atc "SELECT 1 FROM pg_database WHERE datname = 'pur_explorer'" | grep -qx 1; then
    createdb "$PGDATABASE"
fi
reporting_view="$(psql -XAtc "SELECT to_regclass('reporting.coverage')")"
if [[ -z "$reporting_view" ]]; then
    psql -X -v ON_ERROR_STOP=1 --single-transaction \
        -c 'SELECT pg_advisory_xact_lock(2024, 55432)' \
        -f "$ROOT/db/postgres/schema.sql" \
        -f "$ROOT/db/postgres/reporting.sql"
fi
