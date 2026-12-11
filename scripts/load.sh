#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
"$ROOT/scripts/fetch.sh"
prepared="$(mktemp -d "$ROOT/data/prepare.XXXXXX")"
trap 'rm -rf "$prepared"' EXIT
ogr2ogr -f GeoJSON "$prepared/counties.geojson" \
    "/vsizip/$ROOT/data/downloads/cb_2024_us_county_5m.zip" \
    -where "STATEFP = '06'" -select GEOID,NAME -t_srs EPSG:4326 -lco RFC7946=YES
python3 "$ROOT/scripts/prepare.py" "$ROOT/data/downloads/pur2024.zip" "$prepared"
cd "$prepared"
psql -X -v ON_ERROR_STOP=1 --single-transaction \
    -c 'SELECT pg_advisory_xact_lock(2024, 55432)' \
    -f "$ROOT/db/postgres/load.sql" \
    -f "$ROOT/db/postgres/import.psql"
psql -X -v ON_ERROR_STOP=1 -c 'ANALYZE'
