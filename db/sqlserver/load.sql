SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- Upgrade staging in databases initialized before malformed rows were flagged.
IF COL_LENGTH('staging.[use]', 'malformed') IS NULL
    ALTER TABLE staging.[use] ADD malformed bit NOT NULL DEFAULT (0);
GO

-- Run after staging the release, or in the same transaction as staging.
CREATE OR ALTER PROCEDURE pur.replace_snapshot
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET ANSI_WARNINGS ON;
    SET NUMERIC_ROUNDABORT OFF;
    SET LANGUAGE us_english;

    DECLARE @release_year smallint = 2024;
    DECLARE @whitespace varchar(6) = ' ' + CHAR(9) + CHAR(10) + CHAR(11) + CHAR(12) + CHAR(13);

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Hold the table lock through commit so concurrent replacements serialize.
        DELETE FROM pur.use_component WITH (TABLOCKX);
        DELETE FROM pur.application;
        DELETE FROM pur.product_chemical;
        DELETE FROM pur.county_boundary;
        DELETE FROM pur.product;
        DELETE FROM pur.chemical;
        DELETE FROM pur.site;
        DELETE FROM pur.county;
        TRUNCATE TABLE staging.rejection;

        INSERT INTO pur.county (county_code, name)
        SELECT CONVERT(smallint, NULLIF(TRIM(county_code), '')), name FROM staging.county;

        INSERT INTO pur.county_boundary (county_id, geoid, geom)
        SELECT c.county_id, b.geoid,
               CASE WHEN g.geom.STGeometryType() = 'Polygon' AND g.geom.STIsEmpty() = 0
                    THEN geometry::STGeomFromText(
                        CONCAT(STUFF(g.geom.STAsText(), 1, 7, 'MULTIPOLYGON ('), ')'), 4326)
                    ELSE g.geom END
        FROM staging.boundary b
        JOIN pur.county c ON c.county_code = CONVERT(smallint, b.county_code)
            AND LOWER(c.name COLLATE Latin1_General_100_BIN2) = LOWER(b.name COLLATE Latin1_General_100_BIN2)
        CROSS APPLY (VALUES (geometry::STGeomFromText(b.wkt, 4326))) g(geom);
        IF (SELECT COUNT(*) FROM pur.county_boundary) <> 58
            THROW 50010, 'Expected 58 one-to-one California county boundaries', 1;

        INSERT INTO pur.site (site_code, name)
        SELECT CONVERT(int, NULLIF(TRIM(site_code), '')), name FROM staging.site;
        INSERT INTO pur.product (product_number, name, registration_number)
        SELECT CONVERT(int, NULLIF(TRIM(product_number), '')), name, registration_number FROM staging.product;
        INSERT INTO pur.chemical (chemical_code, name, general_name)
        SELECT CONVERT(int, NULLIF(TRIM(chemical_code), '')), name, general_name FROM staging.chemical;
        INSERT INTO pur.product_chemical (product_id, chemical_id, percentage)
        SELECT p.product_id, ch.chemical_id, CONVERT(decimal(12, 9), x.percentage)
        FROM staging.product_chemical x
        LEFT JOIN pur.product p ON p.product_number = CONVERT(int, NULLIF(TRIM(x.product_number), ''))
        LEFT JOIN pur.chemical ch ON ch.chemical_code = CONVERT(int, NULLIF(TRIM(x.chemical_code), ''));

        ;WITH typed AS (
            SELECT s.*,
                TRY_CONVERT(smallint, NULLIF(TRIM(s.report_year), '')) AS y,
                TRY_CONVERT(bigint, NULLIF(TRIM(s.use_number), '')) AS u,
                TRY_CONVERT(int, NULLIF(TRIM(s.product_number), '')) AS p,
                TRY_CONVERT(int, NULLIF(TRIM(s.chemical_code), '')) AS ch,
                TRY_CONVERT(int, NULLIF(TRIM(s.site_code), '')) AS si,
                TRY_CONVERT(smallint, NULLIF(TRIM(s.county_code), '')) AS co,
                CASE WHEN DATALENGTH(s.application_date) = 11
                          AND s.application_date COLLATE Latin1_General_100_BIN2
                                  LIKE '[0-9][0-9]-[A-Z][A-Z][A-Z]-[0-9][0-9][0-9][0-9]'
                     THEN TRY_CONVERT(date, REPLACE(s.application_date, '-', ' '), 106) END AS d,
                TRY_CONVERT(decimal(28, 9), NULLIF(TRIM(@whitespace FROM s.chemical_lb), '')) AS clb,
                TRY_CONVERT(decimal(28, 9), NULLIF(TRIM(@whitespace FROM s.product_lb), '')) AS plb,
                TRY_CONVERT(decimal(28, 9), NULLIF(TRIM(@whitespace FROM s.treated_amount), '')) AS amt
            FROM staging.[use] s
        )
        SELECT t.source_file, t.source_row, t.u, c.county_id, si.site_id, p.product_id, ch.chemical_id,
               t.d, t.clb, t.plb, t.amt, t.treated_unit, t.record_type, t.source_flag,
               CONVERT(nvarchar(300), CASE
                   WHEN t.malformed = 1 OR t.source_row <= 1 THEN 'malformed row'
                   WHEN t.y IS NULL OR t.y <> @release_year OR t.u IS NULL OR t.u <= 0 THEN 'Invalid year or use number'
                   WHEN t.d IS NULL OR YEAR(t.d) <> @release_year THEN 'Invalid application date'
                   WHEN t.co IS NULL OR t.co NOT IN (34, 38, 49)
                        OR DATALENGTH(t.source_file) <> DATALENGTH('pur_data/udc24_34.txt')
                        OR t.source_file COLLATE Latin1_General_100_BIN2 <> CONCAT('pur_data/udc24_', t.co, '.txt')
                       THEN 'County outside release or inconsistent with source file'
                   WHEN c.county_id IS NULL OR si.site_id IS NULL OR p.product_id IS NULL OR ch.chemical_id IS NULL
                       THEN 'Unknown county, site, product, or chemical code'
                   -- Check the source sign so a small negative cannot round to zero and pass.
                   WHEN t.chemical_lb IS NOT NULL AND (t.clb IS NULL OR t.clb < 0
                        OR TRIM(@whitespace FROM t.chemical_lb) LIKE '-%[1-9]%')
                       THEN 'Invalid chemical pounds'
                   WHEN t.product_lb IS NOT NULL AND (t.plb IS NULL OR t.plb < 0
                        OR TRIM(@whitespace FROM t.product_lb) LIKE '-%[1-9]%')
                       THEN 'Invalid product pounds'
                   WHEN t.treated_amount IS NOT NULL AND (t.amt IS NULL OR t.amt < 0
                        OR TRIM(@whitespace FROM t.treated_amount) LIKE '-%[1-9]%')
                       THEN 'Invalid treated amount'
               END) AS reason
        INTO #load_candidate
        FROM typed t
        LEFT JOIN pur.county c ON c.county_code = t.co
        LEFT JOIN pur.site si ON si.site_code = t.si
        LEFT JOIN pur.product p ON p.product_number = t.p
        LEFT JOIN pur.chemical ch ON ch.chemical_code = t.ch;

        ;WITH application_values AS (
            SELECT DISTINCT u, county_id, site_id, product_id, d, plb, amt,
                CONVERT(varbinary(10), treated_unit) AS treated_unit,
                CONVERT(varbinary(10), record_type) AS record_type,
                CONVERT(varbinary(10), source_flag) AS source_flag
            FROM #load_candidate
            WHERE reason IS NULL
        ), conflicts AS (
            SELECT u FROM application_values GROUP BY u HAVING COUNT(*) > 1
        ), application_groups AS (
            -- A row with an invalid report year can still identify its use in this release.
            SELECT u, CASE
                WHEN MAX(CASE WHEN reason IS NOT NULL THEN 1 ELSE 0 END) = 1
                    THEN 'Another row for this application failed validation'
                WHEN COUNT(*) <> COUNT(DISTINCT chemical_id) THEN 'Duplicate component code for application'
            END AS group_reason
            FROM #load_candidate
            WHERE u > 0
            GROUP BY u
        )
        UPDATE candidate
        SET reason = COALESCE(g.group_reason, 'Conflicting application fields')
        FROM #load_candidate candidate
        JOIN application_groups g ON g.u = candidate.u
        LEFT JOIN conflicts c ON c.u = candidate.u
        WHERE candidate.reason IS NULL AND (g.group_reason IS NOT NULL OR c.u IS NOT NULL);

        INSERT INTO staging.rejection (source_file, source_row, reason)
        SELECT source_file, source_row, reason FROM #load_candidate WHERE reason IS NOT NULL;

        INSERT INTO pur.application (report_year, use_number, county_id, site_id, product_id,
                                     application_date, product_lb, treated_amount, treated_unit,
                                     record_type, source_flag)
        SELECT DISTINCT @release_year, u, county_id, site_id, product_id, d, plb, amt,
                        treated_unit, record_type, source_flag
        FROM #load_candidate WHERE reason IS NULL;

        INSERT INTO pur.use_component (application_id, chemical_id, chemical_lb, source_file, source_row)
        SELECT a.application_id, x.chemical_id, x.clb, x.source_file, x.source_row
        FROM #load_candidate x
        JOIN pur.application a ON a.report_year = @release_year AND a.use_number = x.u
        WHERE x.reason IS NULL;

        IF NOT EXISTS (SELECT 1 FROM pur.application)
            THROW 50011, 'No valid applications. Snapshot replacement was rolled back', 1;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
