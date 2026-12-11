-- Run inside the same transaction that replaces staging. A bad lookup fails the refresh.
-- Upgrade staging for databases initialized before malformed rows were flagged.
ALTER TABLE staging.use ADD COLUMN IF NOT EXISTS malformed boolean NOT NULL DEFAULT false;

CREATE OR REPLACE PROCEDURE pur.replace_snapshot()
LANGUAGE plpgsql AS $$
DECLARE
    release_year CONSTANT smallint := 2024;
BEGIN
    -- Keep the previous snapshot visible to readers until the refresh commits.
    DELETE FROM pur.use_component;
    DELETE FROM pur.application;
    DELETE FROM pur.product_chemical;
    DELETE FROM pur.county_boundary;
    DELETE FROM pur.product;
    DELETE FROM pur.chemical;
    DELETE FROM pur.site;
    DELETE FROM pur.county;
    TRUNCATE staging.rejection;

    INSERT INTO pur.county (county_code, name)
        SELECT county_code::smallint, initcap(name) FROM staging.county;
    INSERT INTO pur.county_boundary
        SELECT c.county_id, b.geoid, ST_Multi(ST_GeomFromGeoJSON(b.geojson))
        FROM staging.boundary b
        JOIN pur.county c ON c.county_code = b.county_code::smallint
            AND lower(c.name) = lower(b.name);
    IF (SELECT count(*) FROM pur.county_boundary) <> 58 THEN
        RAISE EXCEPTION 'Expected 58 one-to-one California county boundaries';
    END IF;
    INSERT INTO pur.site (site_code, name)
        SELECT site_code::integer, initcap(name) FROM staging.site;
    INSERT INTO pur.product (product_number, name, registration_number)
        SELECT product_number::integer, name, registration_number FROM staging.product;
    INSERT INTO pur.chemical (chemical_code, name, general_name)
        SELECT chemical_code::integer, name, general_name FROM staging.chemical;
    INSERT INTO pur.product_chemical
        SELECT p.product_id, ch.chemical_id, x.percentage::numeric
        FROM staging.product_chemical x
        LEFT JOIN pur.product p ON p.product_number = x.product_number::integer
        LEFT JOIN pur.chemical ch ON ch.chemical_code = x.chemical_code::integer;

    CREATE TEMP TABLE load_candidate ON COMMIT DROP AS
    WITH typed AS (
        SELECT s.*,
            CASE WHEN pg_input_is_valid(s.report_year, 'smallint') THEN s.report_year::smallint END AS y,
            CASE WHEN pg_input_is_valid(s.use_number, 'bigint') THEN s.use_number::bigint END AS u,
            CASE WHEN pg_input_is_valid(s.product_number, 'integer') THEN s.product_number::integer END AS p,
            CASE WHEN pg_input_is_valid(s.chemical_code, 'integer') THEN s.chemical_code::integer END AS ch,
            CASE WHEN pg_input_is_valid(s.site_code, 'integer') THEN s.site_code::integer END AS si,
            CASE WHEN pg_input_is_valid(s.county_code, 'smallint') THEN s.county_code::smallint END AS co,
            CASE WHEN s.application_date ~ '^[0-9]{2}-[A-Z]{3}-[0-9]{4}$'
                  AND pg_input_is_valid(s.application_date, 'date') THEN s.application_date::date END AS d,
            CASE WHEN pg_input_is_valid(s.chemical_lb, 'numeric') THEN s.chemical_lb::numeric END AS clb,
            CASE WHEN pg_input_is_valid(s.product_lb, 'numeric') THEN s.product_lb::numeric END AS plb,
            CASE WHEN pg_input_is_valid(s.treated_amount, 'numeric') THEN s.treated_amount::numeric END AS amt
        FROM staging.use s
    ), checked AS (
        SELECT t.*, c.county_id, si.site_id, p.product_id, ch.chemical_id,
            CASE
                WHEN malformed THEN 'malformed row'
                WHEN y IS DISTINCT FROM release_year OR u IS NULL OR u <= 0 THEN 'Invalid year or use number'
                WHEN d IS NULL OR EXTRACT(YEAR FROM d) <> release_year THEN 'Invalid application date'
                WHEN co IS NULL OR co NOT IN (34, 38, 49)
                     OR source_file <> 'pur_data/udc24_' || lpad(co::text, 2, '0') || '.txt'
                    THEN 'County outside release or inconsistent with source file'
                WHEN c.county_id IS NULL OR si.site_id IS NULL OR p.product_id IS NULL OR ch.chemical_id IS NULL
                    THEN 'Unknown county, site, product, or chemical code'
                WHEN chemical_lb IS NOT NULL AND (clb IS NULL OR clb < 0 OR clb >= 'Infinity'::numeric)
                    THEN 'Invalid chemical pounds'
                WHEN product_lb IS NOT NULL AND (plb IS NULL OR plb < 0 OR plb >= 'Infinity'::numeric)
                    THEN 'Invalid product pounds'
                WHEN treated_amount IS NOT NULL AND (amt IS NULL OR amt < 0 OR amt >= 'Infinity'::numeric)
                    THEN 'Invalid treated amount'
            END AS row_reason
        FROM typed t
        LEFT JOIN pur.county c ON c.county_code = t.co
        LEFT JOIN pur.site si ON si.site_code = t.si
        LEFT JOIN pur.product p ON p.product_number = t.p
        LEFT JOIN pur.chemical ch ON ch.chemical_code = t.ch
    ), groups AS (
        -- This staging batch belongs to one release, even when a reported year is invalid.
        SELECT u,
            CASE
                WHEN bool_or(row_reason IS NOT NULL) THEN 'Another row for this application failed validation'
                WHEN count(*) <> count(DISTINCT chemical_id) THEN 'Duplicate component code for application'
                WHEN count(DISTINCT (county_id, site_id, product_id, d, plb, amt, treated_unit,
                                     record_type, source_flag)) <> 1 THEN 'Conflicting application fields'
            END AS group_reason
        FROM checked
        WHERE u > 0
        GROUP BY u
    )
    SELECT checked.*, coalesce(row_reason, group_reason) AS reason
    FROM checked LEFT JOIN groups USING (u);

    INSERT INTO staging.rejection
        SELECT source_file, source_row, reason FROM load_candidate WHERE reason IS NOT NULL;
    INSERT INTO pur.application (report_year, use_number, county_id, site_id, product_id,
                                 application_date, product_lb, treated_amount, treated_unit,
                                 record_type, source_flag)
        SELECT DISTINCT release_year, u, county_id, site_id, product_id, d, plb, amt, treated_unit,
                        record_type, source_flag
        FROM load_candidate WHERE reason IS NULL;
    INSERT INTO pur.use_component (application_id, chemical_id, chemical_lb, source_file, source_row)
        SELECT a.application_id, x.chemical_id, x.clb, x.source_file, x.source_row
        FROM load_candidate x JOIN pur.application a
            ON a.report_year = release_year AND a.use_number = x.u
        WHERE x.reason IS NULL;
    IF NOT EXISTS (SELECT FROM pur.application) THEN
        RAISE EXCEPTION 'No valid applications. Snapshot replacement was rolled back';
    END IF;

    DROP TABLE load_candidate;
END;
$$;
