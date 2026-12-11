# Business Requirements

| ID | Requirement | Acceptance Criteria |
| --- | --- | --- |
| BR-01 | Preserve a traceable public release snapshot. | Verify both archive hashes. Each row in the three county files is loaded or recorded with its source record and rejection reason. Accepted component mass and once-per-use product mass reconcile. A malformed or duplicate component causes rejection of the full use. |
| BR-02 | Compare county use for the selected month and site. | County, month, and site filters apply to the same underlying records in the table and map. Each use maps to one California county polygon via its county code. Counties with unavailable ingredient mass use the no-data color. An empty selection produces a clear message. |
| BR-03 | Identify the top disclosed active ingredients by county. | Rank known positive chemical codes by summed reported ingredient pounds within each county. Break ties by ascending chemical code. Return up to the requested number per county. Retain numeric zero when explicitly disclosed. |
| BR-04 | Compare monthly changes in disclosed ingredient use. | Return January through December. Empty months have zero pounds. January change is null and each later value is the current month total minus the previous month total. |
| BR-05 | Compare product pounds per treated acre by site. | Use production-agriculture record types `1`, `4`, `A`, and `B`, treated unit `A`, positive treated area, and non-null product pounds. Divide the sum of pounds by the sum of treated acres at the use grain. Repeat treatments can contribute to treated acres. |
| BR-06 | Read and filter results with a keyboard and assistive technology. | The page has a skip link, native labeled controls, visible focus, and headings and captions for both data tables. A user can read all map values with JavaScript disabled. Record automated, visual, and VoiceOver results against Web Content Accessibility Guidelines (WCAG) 2.1 Level AA. |
| BR-07 | Reproduce and operate the pipeline. | Fetch, load, verify, measure, back up, and restore using documented commands. A failed snapshot replacement keeps the previous release available. The validated load runs in PostgreSQL locally, and the SQL Server 2022 job verifies the load and reporting procedures against fixtures. |
| BR-08 | Reuse the reporting model in Power BI. | Import the reporting views at their documented grains, connect shared dimensions, and reconcile report totals and weighted rates to PostgreSQL for matching filters. |

## Verification Matrix

| Requirements | Evidence |
| --- | --- |
| BR-01 | [PostgreSQL specification tests](../db/postgres/test.sql), [SQL Server load fixtures](../db/sqlserver/load_test.sql) |
| BR-02 to BR-05 | [PostgreSQL specification tests](../db/postgres/test.sql), [SQL Server reporting fixtures](../db/sqlserver/test.sql) |
| BR-02 and BR-06 | [Rendered-page and accessibility audit](../scripts/accessibility.mjs) and [criterion-by-criterion review](wcag.md) |
| BR-07 | [Operating procedures](technical-manual.md) and [SQL Server workflow](../.github/workflows/sql-server.yml) |
| BR-08 | [Power BI model and report specifications](power-bi.md) |

## Use Case Diagram

```mermaid
flowchart LR
    Reader["Reader"]
    Analyst["Analyst"]
    Operator["Operator"]
    subgraph Explorer["Pesticide Use Explorer"]
        Filter(["Filter county, month, and site"])
        Compare(["Compare county totals"])
        Rank(["Review ranked ingredients"])
        Report(["Analyze trends and rates in Power BI"])
        Refresh(["Refresh and verify the release"])
        Recovery(["Back up and restore the database"])
    end
    Reader --- Filter
    Reader --- Compare
    Reader --- Rank
    Analyst --- Compare
    Analyst --- Report
    Operator --- Refresh
    Operator --- Recovery
```

## Release Flow Chart

```mermaid
flowchart TD
    Download["Fetch the public archives"] --> Verify{"Hashes match?"}
    Verify -- No --> Stop["Stop and keep the current release"]
    Verify -- Yes --> Prepare["Project county records and code tables. Convert boundaries to GeoJSON."]
    Prepare --> Stage["Replace staging in a transaction"]
    Stage --> Validate{"Lookups and boundary crosswalk valid?"}
    Validate -- No --> Rollback["Roll back refresh"]
    Validate -- Yes --> Classify{"Application and all its components valid?"}
    Classify -- No --> Reject["Record rejection with source row and reason"]
    Classify -- Yes --> Normalize["Insert application and component rows"]
    Reject --> Commit["Commit snapshot after validation"]
    Normalize --> Commit
    Commit --> Test["Reconcile the published release"]
    Commit --> Report["Serve reporting views to Razor Pages and Power BI"]
```

## Manual Acceptance

1. Open the full-year page. Match the three county rows and pounds to `reporting.county_summary(2024)`.
2. Select Sonoma, January, and Grape, Wine. Submit and confirm the table, ranking, and map use the same filter. Change Sonoma to San Francisco to exercise the empty state.
3. Use the keyboard and VoiceOver to repeat the filter task, read a complete county row, and identify unavailable values. Repeat the comparison with JavaScript disabled.
4. Restore a backup to a separate database and run the database assertions there. Compare counts and county totals to the original.
