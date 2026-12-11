# Project Plan

Deliver a reproducible explorer for comparing reported pesticide product and active-ingredient use by county, month, and site. A reviewer should be able to trace a displayed number to the archived release and repeat the validation.

| Milestone | Work | Exit Criteria |
| --- | --- | --- |
| Define scope | Identify source fields, metric definitions, and user tasks. Select three 2024 counties with different reporting profiles. | Source archive, boundary vintage, and acceptance criteria are recorded. |
| Load and validate | Pin source hashes, map the relational model, load the archive extract, and quarantine invalid applications. | Every selected source row has one disposition and each accepted use links to a county polygon. |
| Deliver reporting | Build the county map and equivalent table, implement analytic SQL, and document the Power BI model. | Filters update the map and tables consistently. An analyst can reproduce ingredient ranks, trends, and rates from documented views and routines. |
| Verify and hand off | Exercise the database specifications and accessibility checks, measure the local refresh, and document operating procedures. | Results and manual acceptance steps are recorded. |

**Scope.** Sacramento, San Francisco, and Sonoma counties for the 2024 release. California county boundaries provide geographic context. The data model preserves source quality flags and distinguishes product mass, disclosed ingredient mass, and treated acres.

**Dependencies.** The public release archives, the PostgreSQL and PostGIS runtime, the .NET 10 software development kit, and Node.js. SQL Server verification runs in continuous integration. Report publication uses Power BI Desktop.

**Review gates.** Review metric semantics and record grain before implementing visual summaries. Verify source reconciliation before accepting any report. Complete browser and assistive-technology acceptance before making a conformance claim.

**Acceptance evidence.** Link each business requirement to its SQL assertion, rendered-page check, or acceptance task in the [requirements](requirements.md).
