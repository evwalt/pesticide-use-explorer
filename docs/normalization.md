# Relational Design and Normalization

## Source Grain and Keys

The California Department of Pesticide Regulation (DPR) Pesticide Use Reporting (PUR) archive supplies one county-file row per reported use and chemical component, including placeholder components. `(year, use_no)` identifies a product-use record, which can represent an individual application or a monthly summary. The occurrence of a component is keyed by `(year, use_no, chem_code)`. The source file path and comma-separated values (CSV) record ordinal identify the imported row for reconciliation.

| Source Fields | Functional Dependency | Destination |
| --- | --- | --- |
| `year, use_no, prodno, county_cd, site_code, applic_dt, lbs_prd_used, acre_treated, unit_treated, record_id, error_flag` | Use key determines application fields | `pur.application` |
| `chem_code, lbs_chm_used` | Use and chemical together determine reported chemical pounds | `pur.use_component` |
| `prodno, product_name, show_regno` | Product number determines product name and registration number for this lookup release | `pur.product` from `PRODUCT.txt` |
| `chem_code, chemname, general_ai_name` | Chemical code determines the lookup names | `pur.chemical` from `CHEMICAL.txt` |
| `prodno, chem_code, prodchem_pct` | Both product and chemical determine catalog percentage | `pur.product_chemical` from `PROD_CHEM.txt` |
| `site_code, site_name` | Site code determines the site or commodity name | `pur.site` from `PUR_SITE.txt` |
| `county_cd, county` | DPR county code determines county name | `pur.county` from `COUNTY.txt` |
| `GEOID`, county name, and geometry | Census county identifier determines the 2024 cartographic geometry | `pur.county_boundary` from the U.S. Census Bureau |

The staging projection keeps the source forms of the analytical fields. It leaves out operational identifiers such as grower and license numbers. Repeated product, chemical, county, and site labels in the county files map through the corresponding code tables. The unknown product sentinel `-1` uses the label supplied in the source's registration field.

## Normal Forms

- **First normal form (1NF).** Each source row has one component code, one measured value per column, and a unique source row address. Reported pounds and the treated quantity are scalar fields. The repeating component group is expressed as multiple rows.
- **Second normal form (2NF).** Split use-level fields from component-level fields so that product pounds, date, site, and treated area are stored once per use. Chemical pounds depend on the complete application and chemical key. The catalog percentage belongs to the product and chemical pair.
- **Third normal form (3NF).** Resolve product, chemical, site, and county codes to dimension tables so that names and registration metadata have one source. The county boundary has keys for both its local county and Census identifiers, with one version in this release. Preserve the chemical reported for a use independently from the product catalog snapshot so that a catalog change cannot alter historical ingredient pounds.

## Entity-Relationship Diagram

Each entity corresponds to a normalized PostgreSQL table. The composite keys for `product_chemical` and `use_component` use both attributes marked `PK`.

```mermaid
erDiagram
    COUNTY ||--o| COUNTY_BOUNDARY : has
    COUNTY ||--o{ APPLICATION : locates
    SITE ||--o{ APPLICATION : classifies
    PRODUCT ||--o{ APPLICATION : identifies
    PRODUCT ||--o{ PRODUCT_CHEMICAL : lists
    CHEMICAL ||--o{ PRODUCT_CHEMICAL : belongs_to
    APPLICATION ||--|{ USE_COMPONENT : contains
    CHEMICAL ||--o{ USE_COMPONENT : identifies
    COUNTY {
        int county_id PK
        smallint county_code UK
        text name
    }
    COUNTY_BOUNDARY {
        int county_id PK, FK
        char geoid UK
        geometry geom
    }
    SITE {
        int site_id PK
        int site_code UK
        text name
    }
    PRODUCT {
        int product_id PK
        int product_number UK
        text name
        text registration_number
    }
    CHEMICAL {
        int chemical_id PK
        int chemical_code UK
        text name
        text general_name
    }
    PRODUCT_CHEMICAL {
        int product_id PK, FK
        int chemical_id PK, FK
        numeric percentage
    }
    APPLICATION {
        bigint application_id PK
        smallint report_year "Composite natural key with use_number"
        bigint use_number "Composite natural key with report_year"
        int county_id FK
        int site_id FK
        int product_id FK
        date application_date
        numeric product_lb
        numeric treated_amount
        text treated_unit
        text record_type
        text source_flag
    }
    USE_COMPONENT {
        bigint application_id PK, FK
        int chemical_id PK, FK
        numeric chemical_lb
        text source_file "Unique together with source_row"
        int source_row "Unique together with source_file"
    }
```

A boundary is optional in the table relationship and required by release validation for all 58 counties. The loader establishes at least one component per accepted application. The component table enforces the child-to-parent foreign key.

## Reporting Projections and Indexes

The `reporting.application` view repeats display labels and geographic identifiers so that readers can summarize product pounds and treated quantities at the use grain. The `reporting.ingredient` view exposes the disclosed component grain. It carries county, site, and date for filtering and omits application mass and area to prevent repeat summation. Confidential, unknown, and inert chemical codes remain available in the normalized data. Reported weights stay at their archive precision.

The application indexes support county/date and site/date ranges. The component primary key supports looking up ingredients for a selected use. Child-side foreign-key indexes support referential checks during snapshot replacement. The county geometry index supports spatial predicates. The map uses a county-code join because the county extract also contains reports with county-level locations.

Source references are the [PUR archive and data structure guide](https://files.cdpr.ca.gov/pub/outgoing/pur_archives/) and [2024 Census cartographic county boundaries](https://www.census.gov/geographies/mapping-files/2024/geo/carto-boundary-file.html).
