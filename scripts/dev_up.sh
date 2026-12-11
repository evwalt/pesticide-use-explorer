#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT"
pid_file="$ROOT/data/app.pid"
app_log="$ROOT/data/app.log"

is_explorer() {
    [[ "$(ps -p "$1" -o command= 2>/dev/null)" == *"dotnet bin/Debug/net10.0/Explorer.dll --urls $APP_URL" ]]
}

check_ready() {
    local pid="$1" attempt status
    for attempt in {1..30}; do
        if ! kill -0 "$pid" 2>/dev/null; then
            break
        fi
        if status="$(curl --silent --max-time 2 -o /dev/null -w '%{http_code}' "$APP_URL/health/ready")" &&
            [[ "$status" == 204 ]] && kill -0 "$pid" 2>/dev/null; then
            printf 'Explorer ready at %s\n' "$APP_URL"
            return 0
        fi
        sleep 1
    done

    if is_explorer "$pid"; then
        kill "$pid" 2>/dev/null || true
        for attempt in {1..5}; do
            if ! is_explorer "$pid"; then
                break
            fi
            sleep 1
        done
        if is_explorer "$pid"; then
            kill -KILL "$pid" 2>/dev/null || true
        fi
    fi
    rm -f "$pid_file"
    printf 'Explorer failed readiness at %s\n' "$APP_URL" >&2
    if [[ -f "$app_log" ]]; then
        tail -40 "$app_log" >&2
    fi
    return 1
}

"$ROOT/scripts/db_up.sh"
if [[ -f "$pid_file" ]]; then
    pid="$(cat "$pid_file")"
    if is_explorer "$pid"; then
        check_ready "$pid"
        exit 0
    fi
    rm -f "$pid_file"
fi
export DOTNET_CLI_HOME="${DOTNET_CLI_HOME:-$ROOT/data/dotnet}"
export NUGET_PACKAGES="${NUGET_PACKAGES:-$ROOT/data/nuget}"
export DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1
export DOTNET_GENERATE_ASPNET_CERTIFICATE=false
export ASPNETCORE_HOSTBUILDER__RELOADCONFIGONCHANGE=false
export DOTNET_USE_POLLING_FILE_WATCHER=1
"$ROOT/scripts/assets.sh"
dotnet build "$ROOT/app/Explorer.csproj" --disable-build-servers -p:UseSharedCompilation=false
# Reinstall the load procedure so that an existing database runs the current definition.
psql -X -q -v ON_ERROR_STOP=1 -f "$ROOT/db/postgres/load.sql"
has_snapshot="$(psql -XAtc 'SELECT EXISTS (SELECT FROM pur.application)')"
if [[ "$has_snapshot" != t ]]; then
    "$ROOT/scripts/load.sh"
fi
cd "$ROOT/app"
nohup dotnet bin/Debug/net10.0/Explorer.dll --urls "$APP_URL" > "$app_log" 2>&1 </dev/null &
pid="$!"
printf '%s\n' "$pid" > "$pid_file"
check_ready "$pid"
