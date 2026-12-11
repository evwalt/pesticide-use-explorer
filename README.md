# Pesticide Use Explorer

Pesticide Use Explorer models California's public pesticide use records in a normalized SQL Server schema with Transact-SQL (T-SQL) stored procedures and views for county totals, ingredient rankings, monthly trends, and site-level rates. A GitHub Actions job checks the validated load and reporting on SQL Server 2022. The local PostgreSQL and PostGIS implementation validates the archived release and serves a filterable county map and tables.

## Overview

The SQL Server implementation validates staged rows, records rejection reasons for every component of an invalid application, and replaces the snapshot in one transaction. It separates use records from their chemical components and defines reporting views for applications, disclosed ingredients, coverage, and county geometry. [SQL Server implementation](db/sqlserver/).

PostgreSQL runs the same relational model locally, with PostGIS for county boundaries. The web app covers 2024 use records in Sacramento, San Francisco, and Sonoma counties. Filter by county, month, and site or commodity. The county map and its data table use the same filters.

Source data comes from the California Department of Pesticide Regulation (DPR) and the United States Census Bureau. [Pesticide Use Reporting (PUR) archive](https://files.cdpr.ca.gov/pub/outgoing/pur_archives/), [2024 cartographic county boundaries](https://www.census.gov/geographies/mapping-files/2024/geo/carto-boundary-file.html).

## Architecture

- **SQL Server.** The normalized schema stores use, product, chemical, site, and county data. T-SQL views expose the reporting data, and stored procedures use common table expressions (CTEs) and window functions for ingredient rankings and month-over-month changes. The schema uses SQL Server's `geometry` type and a spatial index for county polygons.
- **GitHub Actions.** The SQL Server 2022 job creates a fresh database, applies the schema, reporting, and load scripts, and runs fixture assertions for snapshot replacement, quarantine, rankings, monthly changes, weighted rates, and filtered county totals and their geometry joins. [SQL Server 2022 job](.github/workflows/sql-server.yml).
- **Local PostgreSQL and PostGIS.** Pinned archives feed comma-separated values (CSV) staging tables. A PostgreSQL procedure validates application and component rows, records rejections by source row, and publishes the snapshot in one transaction. PostgreSQL reporting functions use CTEs and window functions for rankings and monthly changes. PostGIS serves California county polygons.
- **Application and Reporting.** ASP.NET Core 10 Razor Pages runs parameterized queries against local PostgreSQL. The app serves Bootstrap 5 and Leaflet locally. The Power BI model specification reuses the PostgreSQL reporting views.

## Design Decisions

- In SQL Server, store a use record once and keep chemical weights at the component grain so that multi-ingredient products contribute product pounds and treated acres once per use. Keep source quality flags and confidential components in the normalized data, and report disclosed chemical weights through the T-SQL ingredient view.
- Join reported county codes to Census county polygons in the T-SQL reporting views. County totals describe reported use. The SQL Server 2022 job checks that a filtered county summary matches the fixture totals and that applications join to the matching geometry. The local PostgreSQL implementation follows the same model. The map shades disclosed active-ingredient pounds and shows gray when the filter has no matching ingredient weight.
- Use server-rendered tables and native controls so that the primary analysis works without JavaScript. Use the [Web Content Accessibility Guidelines (WCAG) 2.1 Level AA review](docs/wcag.md) to track automated and manual evidence.

The relational design covers normal forms and the entity-relationship diagram. The project plan ties delivery milestones to verification. [Relational design](docs/normalization.md), [project plan](docs/project-plan.md).

## Getting Started

### Prerequisites

- .NET 10 software development kit (SDK)
- Postgres.app with PostgreSQL 18, PostGIS, and its bundled Geographic Data Abstraction Library (GDAL) tools
- Node.js 22 or newer, npm, Python 3, and curl
- About 300 megabytes for the source archives, plus space for the database and build

### Run

```sh
scripts/dev_up.sh
```

Open `http://127.0.0.1:5080` after the script reports that the explorer is ready. The first run verifies the source archives and loads the release. Run `scripts/dev_down.sh` to stop the web and database services. See the [technical manual](docs/technical-manual.md) for refresh, measurement, backup, and restore.

### Test

With the application running, use the following commands.

```sh
scripts/test.sh
npm run audit:accessibility
```

## Results

The 2024 extract contains 168,680 accepted use records and 6,502,415.56 pounds of disclosed active ingredients. The table shows the full-year totals.

| County | Use Records | Product Pounds | Disclosed Active-Ingredient Pounds |
| --- | ---: | ---: | ---: |
| Sacramento | 64,355 | 6,489,848.22 | 4,228,963.00 |
| San Francisco | 11,086 | 192,965.88 | 32,041.45 |
| Sonoma | 93,239 | 3,208,419.82 | 2,241,411.11 |

PostgreSQL assertions verified source reconciliation, rejection handling, county geometry, rankings, monthly change, and weighted rates. The axe-core audit found no violations in the default, filtered, and empty results. See the [requirements and acceptance criteria](docs/requirements.md).

On a 2.3 GHz Intel Core i5 Mac with 8 GB of memory running macOS 13.7.8, the PostgreSQL WebAssembly verification loaded the cached release in 61.42 seconds. Warmed query medians ranged from 145 to 494 milliseconds.

## Roadmap

- Complete Safari and VoiceOver acceptance and record the results in the WCAG review.
- Build and reconcile the [specified report](docs/power-bi.md) in Power BI Desktop, and then publish it.
- Extend coverage with a new pinned release and reconcile the additional counties.

## Repository Structure

| Path | Contents |
| --- | --- |
| `db/sqlserver/` | T-SQL schema, views, stored procedures, and fixtures |
| `.github/workflows/` | SQL Server 2022 schema, load, and reporting job |
| `db/postgres/` | Schema, load procedure, reporting functions, and specification tests |
| `app/` | Razor Pages, styles, and map |
| `db/sources.*` | Official download URLs and source hashes |
| `docs/` | Project plan, requirements, diagrams, operating procedures, accessibility review, and Power BI model |
| `scripts/` | Local startup, shutdown, refresh, database tests, measurements, and accessibility audit |
