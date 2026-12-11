#!/usr/bin/env bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PG_BIN="${PG_BIN:-/Applications/Postgres.app/Contents/Versions/latest/bin}"
export PATH="$PG_BIN:$HOME/.dotnet:$PATH"
export PGHOST=127.0.0.1 PGPORT=55432 PGDATABASE=pur_explorer PGUSER="$(id -un)"
DB_DIR="$ROOT/data/postgres"
APP_URL=http://127.0.0.1:5080
export ConnectionStrings__Explorer="Host=$PGHOST;Port=$PGPORT;Database=$PGDATABASE;Username=$PGUSER"
# Keep downloads and development state out of the source tree's tracked files.
mkdir -p "$ROOT/data/downloads"
