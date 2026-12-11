SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- Run against the fresh CI database after the reporting fixture rolls back.
SET NOCOUNT ON;
SET XACT_ABORT ON;

;WITH county_codes AS (
    SELECT 1 AS code
    UNION ALL
    SELECT code + 1 FROM county_codes WHERE code < 58
)
INSERT INTO staging.county (county_code, name)
SELECT code, CASE code WHEN 34 THEN 'Sacramento' WHEN 38 THEN 'San Francisco' WHEN 49 THEN 'Sonoma'
                       ELSE CONCAT('Fixture county ', code) END
FROM county_codes;

INSERT INTO staging.boundary (county_code, geoid, name, wkt)
SELECT county_code, CONCAT('06', RIGHT(CONCAT('00', 2 * CONVERT(int, county_code) - 1), 3)), UPPER(name),
       CASE WHEN county_code = '34' THEN 'POLYGON ((-124 37, -122 37, -122 39, -124 39, -124 37))'
            ELSE 'MULTIPOLYGON (((-124 37, -122 37, -122 39, -124 39, -124 37)))' END
FROM staging.county;
INSERT INTO staging.site (site_code, name) VALUES ('10', N'Fixture site');
INSERT INTO staging.product (product_number, name) VALUES ('80', N'Fixture product');
INSERT INTO staging.chemical (chemical_code, name) VALUES ('225', N'Component A'), ('2170', N'Component B');
INSERT INTO staging.product_chemical (product_number, chemical_code, percentage)
VALUES ('80', '225', '20'), ('80', '2170', '10');

DECLARE @source_file varchar(200) = 'pur_data/udc24_34.txt';
INSERT INTO staging.[use] (source_file, source_row, report_year, use_number, product_number, chemical_code,
                          chemical_lb, product_lb, treated_amount, treated_unit, application_date, county_code,
                          site_code, record_type, source_flag, malformed)
SELECT @source_file, v.source_row, v.report_year, v.use_number, '80', v.chemical_code,
       v.chemical_lb, '10', v.treated_amount, 'A', v.application_date, v.county_code,
       v.site_code, 'B', v.source_flag, v.malformed
FROM (VALUES
    (2,  '2024', '10', '225',    '1',             '5', '01-JAN-2024', '34', '10',  NULL, 0),
    (3,  '2024', '10', '2170',   NULL,            '5', '01-JAN-2024', '34', '10',  NULL, 0),
    (4,  '2024', '20', '225',    '-0.0000000001', '5', '01-JAN-2024', '34', '10',  NULL, 0),
    (5,  '2024', '20', '2170',   '2',             '5', '01-JAN-2024', '34', '10',  NULL, 0),
    (6,  '2024', '30', '225',    '1',             '5', '01-JAN-2024', '34', '10',  NULL, 0),
    (7,  '2024', '30', '225',    '1',             '5', '01-JAN-2024', '34', '10',  NULL, 0),
    (8,  '2024', '40', '225',    '1',             '5', '01-JAN-2024', '34', '10',  NULL, 0),
    (9,  '2024', '40', '2170',   '1',             '5', '01-JAN-2024', '34', '10',  'X',  0),
    (10, 'bad',  '50', '225',    '1',             '5', '01-JAN-2024', '34', '10',  NULL, 0),
    (11, '2024', '50', '2170',   '1',             '5', '01-JAN-2024', '34', '10',  NULL, 0),
    (12, '2024', '60', NULL,     NULL,            NULL, NULL,         NULL, NULL, NULL, 1),
    (13, '2024', '60', '2170',   '1',             '5', '01-JAN-2024', '34', '10',  NULL, 0),
    (14, '2024', '70', '225',    '1',             '5', '01-JAN-2023', '34', '10',  NULL, 0),
    (15, '2024', '71', '225',    '1',             '5', '30-FEB-2024', '34', '10',  NULL, 0),
    (16, '2024', '72', '225',    '1',             '5', '01-JAN-2024', '34', '11',  NULL, 0),
    (17, '2024', '73', '225',    '1',             '5', '01-JAN-2024', '49', '10',  NULL, 0),
    (18, '2024', '74', '225',    '1',             '-1','01-JAN-2024', '34', '10',  NULL, 0),
    (19, '2024', '0',  '225',    '1',             '5', '01-JAN-2024', '34', '10',  NULL, 0),
    (20, '2024', '75', '225',    '1',             '5', '01-JAN-2024', '34', '10',  NULL, 0)
) v(source_row, report_year, use_number, chemical_code, chemical_lb, treated_amount, application_date,
    county_code, site_code, source_flag, malformed);
UPDATE staging.[use] SET product_lb = 'bad' WHERE source_row = 20;

DECLARE @expected TABLE (source_row int PRIMARY KEY, reason nvarchar(300));
INSERT INTO @expected VALUES
    (4, N'Invalid chemical pounds'),
    (5, N'Another row for this application failed validation'),
    (6, N'Duplicate component code for application'),
    (7, N'Duplicate component code for application'),
    (8, N'Conflicting application fields'),
    (9, N'Conflicting application fields'),
    (10, N'Invalid year or use number'),
    (11, N'Another row for this application failed validation'),
    (12, N'malformed row'),
    (13, N'Another row for this application failed validation'),
    (14, N'Invalid application date'),
    (15, N'Invalid application date'),
    (16, N'Unknown county, site, product, or chemical code'),
    (17, N'County outside release or inconsistent with source file'),
    (18, N'Invalid treated amount'),
    (19, N'Invalid year or use number'),
    (20, N'Invalid product pounds');

EXEC pur.replace_snapshot;

IF (SELECT COUNT(*) FROM pur.application) <> 1
   OR NOT EXISTS (SELECT 1 FROM pur.application WHERE use_number = 10 AND product_lb = 10)
   OR (SELECT COUNT(*) FROM pur.use_component) <> 2
   OR (SELECT SUM(chemical_lb) FROM pur.use_component) <> 1
   OR EXISTS (SELECT 1 FROM pur.use_component WHERE source_file <> @source_file OR source_row NOT IN (2, 3))
    THROW 50012, 'BR-01: only the valid use and both of its components should be published.', 1;

IF EXISTS (
    SELECT @source_file, source_row, reason FROM @expected
    EXCEPT SELECT source_file, source_row, reason FROM staging.rejection
) OR (SELECT COUNT(*) FROM staging.rejection) <> (SELECT COUNT(*) FROM @expected)
    THROW 50013, 'BR-01: every rejected source row must have its expected reason.', 1;

DELETE FROM staging.[use] WHERE source_row IN (2, 3);
UPDATE staging.[use] SET chemical_lb = '3' WHERE source_row = 4;
EXEC pur.replace_snapshot;

IF (SELECT COUNT(*) FROM pur.application) <> 1
   OR NOT EXISTS (SELECT 1 FROM pur.application WHERE use_number = 20)
   OR (SELECT COUNT(*) FROM pur.use_component) <> 2
   OR (SELECT SUM(chemical_lb) FROM pur.use_component) <> 5
   OR EXISTS (SELECT 1 FROM pur.use_component WHERE source_row NOT IN (4, 5))
   OR EXISTS (SELECT 1 FROM staging.rejection WHERE source_row IN (4, 5))
   OR (SELECT COUNT(*) FROM staging.rejection) <> (SELECT COUNT(*) FROM @expected) - 2
    THROW 50014, 'BR-01: a rerun must replace the applications, components, and rejections.', 1;

UPDATE staging.[use] SET report_year = '2023';
BEGIN TRY
    EXEC pur.replace_snapshot;
    THROW 50015, 'BR-07: an all-invalid refresh must fail.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 50011 THROW;
END CATCH;

IF @@TRANCOUNT <> 0
   OR (SELECT COUNT(*) FROM pur.application) <> 1
   OR NOT EXISTS (SELECT 1 FROM pur.application WHERE use_number = 20)
   OR (SELECT COUNT(*) FROM pur.use_component) <> 2
   OR (SELECT COUNT(*) FROM staging.rejection) <> (SELECT COUNT(*) FROM @expected) - 2
    THROW 50016, 'BR-07: a failed refresh must retain the published snapshot and rejections.', 1;

PRINT 'PASS: SQL Server validated load specifications';
