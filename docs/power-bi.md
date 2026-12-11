# Power BI Model and Report Specification

Use Power BI Desktop's PostgreSQL connector in Import mode. Define the `Server` parameter as the reachable PostgreSQL address and port, and set the `Database` parameter to `pur_explorer`. Use an account that can read the `reporting` schema. Refresh the tables together after a release. See the [Power Query PostgreSQL connector documentation](https://learn.microsoft.com/en-us/power-query/connectors/postgresql).

## Power Query Imports

Start from the following Power Query M template. Create the named queries in the table below and replace the `Sql` value with each query. Set the date columns to Date, category codes and record counts to Whole Number, and pounds and area to Decimal Number.

```powerquery
let
    Sql = "SELECT * FROM reporting.application",
    Data = PostgreSQL.Database(Server, Database, [Query = Sql])
in
    Data
```

| Model Table | SQL Query | Grain |
| --- | --- | --- |
| Application | `SELECT * FROM reporting.application` | One accepted use |
| Ingredient Use | `SELECT * FROM reporting.ingredient` | One disclosed ingredient weight per use and code |
| County | `SELECT DISTINCT county_code, county, geoid FROM reporting.application` | One covered county |
| Site | `SELECT DISTINCT site_code, site FROM reporting.application` | One site code |
| Ingredient | `SELECT DISTINCT chemical_code, ingredient FROM reporting.ingredient` | One disclosed chemical code |

Add this date table in Data Analysis Expressions (DAX). Mark it as the date table with `Date` as its date column. Sort `Month` by `Month Number`.

```dax
Date =
    ADDCOLUMNS (
        CALENDAR ( DATE ( 2024, 1, 1 ), DATE ( 2024, 12, 31 ) ),
        "Month Start", DATE ( YEAR ( [Date] ), MONTH ( [Date] ), 1 ),
        "Month", FORMAT ( [Date], "MMM" ),
        "Month Number", MONTH ( [Date] )
    )
```

Set one-to-many, single-direction relationships from County, Site, and Date to both fact tables using their codes or `application_date`. Set Ingredient's relationship to Ingredient Use on `chemical_code`. Keep the two facts independent so that component rows cannot multiply product pounds or treated acres. Ingredient selection affects ingredient mass only.

## Measures

```dax
Use Records = COUNTROWS ( Application )

Product Pounds = SUM ( Application[product_lb] )

Disclosed Ingredient Pounds = SUM ( 'Ingredient Use'[chemical_lb] )

County Ingredient Rank =
    VAR SelectedCode = SELECTEDVALUE ( Ingredient[chemical_code] )
    VAR SelectedPounds = [Disclosed Ingredient Pounds]
    RETURN
        IF (
            HASONEVALUE ( County[county_code] )
                && NOT ISBLANK ( SelectedCode )
                && NOT ISBLANK ( SelectedPounds ),
            1 + COUNTROWS (
                FILTER (
                    ALLSELECTED ( Ingredient ),
                    VAR CandidatePounds = CALCULATE ( [Disclosed Ingredient Pounds] )
                    RETURN
                        NOT ISBLANK ( CandidatePounds )
                            && ( CandidatePounds > SelectedPounds
                                || ( CandidatePounds = SelectedPounds
                                    && Ingredient[chemical_code] < SelectedCode ) )
                )
            )
        )

Treated Acres =
    CALCULATE (
        SUM ( Application[treated_amount] ),
        KEEPFILTERS ( Application[treated_unit] = "A" ),
        KEEPFILTERS ( Application[treated_amount] > 0 ),
        KEEPFILTERS ( NOT ISBLANK ( Application[product_lb] ) ),
        KEEPFILTERS ( Application[record_type] IN { "1", "4", "A", "B" } )
    )

Acre-Eligible Product Pounds =
    CALCULATE (
        [Product Pounds],
        KEEPFILTERS ( Application[treated_unit] = "A" ),
        KEEPFILTERS ( Application[treated_amount] > 0 ),
        KEEPFILTERS ( NOT ISBLANK ( Application[product_lb] ) ),
        KEEPFILTERS ( Application[record_type] IN { "1", "4", "A", "B" } )
    )

Product Pounds per Treated Acre =
    DIVIDE ( [Acre-Eligible Product Pounds], [Treated Acres] )

Monthly Ingredient Pounds = COALESCE ( [Disclosed Ingredient Pounds], 0 )

Monthly Ingredient Pounds Change =
    VAR CurrentMonth = SELECTEDVALUE ( 'Date'[Month Start] )
    RETURN
        IF (
            NOT ISBLANK ( CurrentMonth ) && CurrentMonth > DATE ( 2024, 1, 1 ),
            VAR PriorMonth = EDATE ( CurrentMonth, -1 )
            RETURN
                [Monthly Ingredient Pounds]
                    - CALCULATE (
                        [Monthly Ingredient Pounds],
                        REMOVEFILTERS ( 'Date' ),
                        'Date'[Month Start] = PriorMonth
                    )
        )
```

Format mass and rates to two decimals. Keep unavailable ingredient mass blank in county totals. Show a zero in the monthly trend when the selected county has no disclosed weight in that month. A missing January comparison stays blank.

## Report Pages and Acceptance

| Page | Visuals and Interactions |
| --- | --- |
| County Use | County, month, and site slicers. A matrix shows Use Records, Product Pounds, and Disclosed Ingredient Pounds. Use the five-character `geoid` as the join field if adding a Shape Map. Label blanks as unavailable in the visual description. |
| Active Ingredients | Matrix with county and ingredient rows, Disclosed Ingredient Pounds, and County Ingredient Rank. Show ranks one through five. Use the chemical code as part of the ingredient row so that display names can repeat. |
| Monthly Trends and Site Rates | A line chart from Date Month Start shows Monthly Ingredient Pounds, with change in the tooltip. A site matrix shows Acre-Eligible Product Pounds, Treated Acres, and Product Pounds per Treated Acre. Use intentional tab order and provide descriptive visual titles and alternative text. |

Validate full-year county totals against `reporting.county_summary(2024)`. For Sonoma, compare the monthly chart and site-rate matrix against `reporting.monthly_trend(2024, 49)` and `reporting.pounds_per_acre(2024, 49)` with month and site slicers cleared. Compare by displayed precision and keep the original SQL output with the acceptance record.
