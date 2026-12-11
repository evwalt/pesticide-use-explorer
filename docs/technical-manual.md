# Technical Manual

## Service Layout

The development scripts bind Razor Pages to loopback port 5080 and the Postgres.app database cluster to loopback port 55432. The application connects through the server-side `ConnectionStrings__Explorer` setting. Local PostgreSQL trusts connections from the same machine. Keep that instance on loopback. Downloads, the database cluster, prepared artifacts, and service logs live under `data/` and are ignored by Git.

## Load and Verify

Run these commands from the repository root.

```sh
scripts/dev_up.sh
scripts/test.sh
npm run audit:accessibility
```

The first startup initializes the isolated database, installs the reporting views and functions, and loads the selected release. Later startups reuse the loaded snapshot. The startup script checks `/health/ready` for both new and existing Explorer processes. This endpoint runs `SELECT 1` against PostgreSQL. If the readiness check fails, the script stops the Explorer process and removes `data/app.pid`. Review `data/app.log` and `data/postgres.log` for service diagnostics. Stop the development services with `scripts/dev_down.sh`.

The source manifest in `db/sources.tsv` identifies both upstream archives. `db/sources.sha256` pins the downloaded content. The source directories list the archives without publisher checksum sidecars. The recorded hashes identify the exact copies used for this release. If a hash changes, confirm the revision with the publisher before updating the manifest. Retain the previous archive and results with the old manifest when comparing revisions.

## Refresh and Measure

```sh
scripts/db_up.sh
scripts/load.sh
scripts/test.sh
scripts/measure.sh
```

The local PostgreSQL loader projects the selected comma-separated values (CSV) files into a temporary directory and converts the California county boundaries into World Geodetic System 1984 longitude and latitude GeoJSON. The county crosswalk derives the Federal Information Processing Standards (FIPS) county code from the source code and confirms the two county names agree. It verifies all 58 boundaries before publishing.

An advisory transaction lock serializes refreshes. Explorer reports can read the previous snapshot while staging and the normalized data are replaced. Apply changes to the reporting definitions as a separate schema migration. The loader groups components by use number within the pinned release and validates each row's reported year. A use with any invalid or contradictory component is rejected in full, with each source row and its reason recorded in `staging.rejection`. The latest completed snapshot and its rejections become visible together. A lookup or import failure rolls back the refresh. Check exclusions with the following query.

```sql
SELECT reason, count(*)
FROM staging.rejection
GROUP BY reason
ORDER BY count(*) DESC;
```

The benchmark records a refresh with the archives already downloaded, followed by the median of five warmed client timings per query. It writes `data/measurements.json`. Read timings alongside the PostgreSQL version and host environment recorded in that file.

## Back Up and Restore

Back up the database before replacing the source snapshot or editing the schema. Save the pinned manifest with the backup if it may be restored alongside a different release.

```sh
export PATH="/Applications/Postgres.app/Contents/Versions/latest/bin:$PATH"
export PGHOST=127.0.0.1 PGPORT=55432 PGUSER="$(id -un)"
pg_dump --format=custom --file=data/pur_explorer.dump pur_explorer

# Restore into a separate database so that the current snapshot stays available.
createdb pur_explorer_restore
pg_restore --exit-on-error --single-transaction \
  --dbname=pur_explorer_restore data/pur_explorer.dump
psql -X --set=ON_ERROR_STOP=1 --dbname=pur_explorer_restore \
  --file=db/postgres/test.sql
psql -X --dbname=pur_explorer_restore \
  --command='SELECT * FROM reporting.county_summary(2024)'
```

Compare the restored totals to the original before switching the application connection string. Restore tools require a target that supports the PostGIS extension.

## SQL Server Verification

The SQL Server 2022 GitHub Actions job applies the schema, reporting, and Transact-SQL (T-SQL) load scripts. Fixtures verify accepted counts, whole-application quarantine, source-row reasons, snapshot replacement, and rollback, along with rankings, monthly trends, weighted rates, and spatial joins. The local archive workflow runs the PostgreSQL implementation.

In SQL Server, populate the staging tables for the 2024 release and run `EXEC pur.replace_snapshot`. Use `NULL` for absent optional amounts and set `malformed` for source records with an invalid field count. Stage all 58 county boundaries as Well-Known Text (WKT) polygons or multipolygons in longitude and latitude. The procedure uses coordinate reference identifier 4326, preserves staged county and site name capitalization, and converts amounts to the target columns' fixed decimal precision. Replace staging and publish in one transaction so that a failed refresh preserves both the snapshot and its rejection records. Clear `staging.rejection` before deleting rows from `staging.[use]`.
