SET XACT_ABORT ON;
SET ARITHABORT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
SET NOCOUNT ON;
BEGIN TRANSACTION;

INSERT pur.county(county_code, name) VALUES (49, N'Sonoma'), (34, N'Sacramento');
INSERT pur.county_boundary(county_id, geoid, geom)
SELECT county_id, '06097', geometry::STGeomFromText(
    'MULTIPOLYGON (((-124 37, -122 37, -122 39, -124 39, -124 37)))', 4326)
FROM pur.county WHERE county_code = 49;
INSERT pur.county_boundary(county_id, geoid, geom)
SELECT county_id, '06067', geometry::STGeomFromText(
    'MULTIPOLYGON (((-122 37, -120 37, -120 39, -122 39, -122 37)))', 4326)
FROM pur.county WHERE county_code = 34;
INSERT pur.site(site_code, name) VALUES (29143, N'Wine grape');
INSERT pur.product(product_number, name, registration_number) VALUES (80, N'Fixture product', N'Fixture');
INSERT pur.chemical(chemical_code, name, general_name)
VALUES (225, N'Component A', N'A'), (2170, N'Component B', N'B'), (-2, N'Confidential', N'Confidential');
INSERT pur.product_chemical(product_id, chemical_id, percentage)
SELECT p.product_id, c.chemical_id, 20
FROM pur.product p CROSS JOIN pur.chemical c WHERE c.chemical_code > 0;

DECLARE @sonoma int = (SELECT county_id FROM pur.county WHERE county_code = 49);
DECLARE @sacramento int = (SELECT county_id FROM pur.county WHERE county_code = 34);
DECLARE @site int = (SELECT site_id FROM pur.site WHERE site_code = 29143);
DECLARE @product int = (SELECT product_id FROM pur.product WHERE product_number = 80);
INSERT pur.application(report_year, use_number, county_id, site_id, product_id, application_date,
                       product_lb, treated_amount, treated_unit, record_type)
VALUES (2024, 1, @sonoma, @site, @product, '20240105', 10, 5, 'A', 'B'),
       (2024, 2, @sonoma, @site, @product, '20240305', 30, 9, 'A', 'C'),
       (2024, 3, @sonoma, @site, @product, '20240315', 20, 10, 'S', 'B'),
       (2024, 4, @sonoma, @site, @product, '20240320', 50, 15, 'A', 'B'),
       (2024, 5, @sacramento, @site, @product, '20240105', 12, 2, 'A', 'B');

INSERT pur.use_component(application_id, chemical_id, chemical_lb, source_file, source_row)
SELECT a.application_id, c.chemical_id, v.pounds, 'fixture.txt', v.source_row
FROM (VALUES (1, 225, 2, 2), (1, 2170, 2, 3), (2, -2, 100, 4),
             (3, 225, 3, 5), (4, 2170, 3, 6), (5, 2170, 4, 7))
    v(use_number, chemical_code, pounds, source_row)
JOIN pur.application a ON a.use_number = v.use_number
JOIN pur.chemical c ON c.chemical_code = v.chemical_code;

CREATE TABLE #top (county_code smallint, chemical_code int, ingredient nvarchar(400), pounds decimal(38,9), place bigint);
INSERT #top EXEC reporting.top_ingredients 2024, NULL, 1;
IF (SELECT COUNT(*) FROM #top) <> 2
   OR NOT EXISTS (SELECT 1 FROM #top WHERE county_code = 49 AND chemical_code = 225 AND pounds = 5 AND place = 1)
   OR NOT EXISTS (SELECT 1 FROM #top WHERE county_code = 34 AND chemical_code = 2170 AND pounds = 4 AND place = 1)
    THROW 50001, 'BR-03: ranking must partition by county and break ties by chemical code.', 1;

CREATE TABLE #month (month_start date, pounds decimal(38,9), change_from_prior_month decimal(38,9));
INSERT #month EXEC reporting.monthly_trend 2024, 49;
IF (SELECT COUNT(*) FROM #month) <> 12
   OR NOT EXISTS (SELECT 1 FROM #month WHERE month_start = '20240101' AND pounds = 4 AND change_from_prior_month IS NULL)
   OR NOT EXISTS (SELECT 1 FROM #month WHERE month_start = '20240201' AND pounds = 0 AND change_from_prior_month = -4)
   OR NOT EXISTS (SELECT 1 FROM #month WHERE month_start = '20240301' AND pounds = 6 AND change_from_prior_month = 6)
    THROW 50002, 'BR-04: monthly mass, empty month, or change is incorrect.', 1;

CREATE TABLE #rate (site_code int, site nvarchar(300), product_pounds decimal(38,9),
                    treated_acres decimal(38,9), pounds_per_acre decimal(38,9));
INSERT #rate EXEC reporting.pounds_per_acre 2024, 49;
IF (SELECT COUNT(*) FROM #rate) <> 1 OR NOT EXISTS (
    SELECT 1 FROM #rate WHERE site_code = 29143 AND product_pounds = 60 AND treated_acres = 20 AND pounds_per_acre = 3
)
    THROW 50003, 'BR-05: weighted rate must count each acre application once and exclude non-acre and summary records.', 1;

CREATE TABLE #county (county_code smallint, county nvarchar(100), geoid char(5), reports bigint,
                      product_lb decimal(38,9), ingredient_lb decimal(38,9));
INSERT #county EXEC reporting.county_summary 2024, 49, 1, 29143;
IF (SELECT COUNT(*) FROM #county) <> 1 OR NOT EXISTS (
    SELECT 1 FROM #county WHERE county_code = 49 AND geoid = '06097' AND reports = 1 AND product_lb = 10 AND ingredient_lb = 4
) OR EXISTS (
    SELECT 1 FROM reporting.application a
    LEFT JOIN reporting.county_geometry g ON a.county_code = g.county_code
    WHERE g.geoid IS NULL OR g.geoid <> a.geoid OR g.geom.STSrid <> 4326
)
    THROW 50004, 'BR-02: county, site, and month filters must reconcile with the county geometry.', 1;

ROLLBACK;
PRINT 'PASS: SQL Server reporting specifications';
