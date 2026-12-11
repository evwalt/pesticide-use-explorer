CREATE OR ALTER VIEW reporting.application AS
SELECT a.application_id, a.report_year, a.use_number, a.application_date,
       c.county_code, b.geoid, c.name AS county, s.site_code, s.name AS site,
       p.product_number, p.name AS product, a.product_lb, a.treated_amount, a.treated_unit,
       a.record_type, a.source_flag
FROM pur.application a
JOIN pur.county c ON a.county_id = c.county_id
JOIN pur.county_boundary b ON a.county_id = b.county_id
JOIN pur.site s ON a.site_id = s.site_id
JOIN pur.product p ON a.product_id = p.product_id;
GO

CREATE OR ALTER VIEW reporting.ingredient AS
SELECT a.application_id, a.report_year, a.application_date, c.county_code, s.site_code,
       ch.chemical_code, ch.name AS ingredient, x.chemical_lb
FROM pur.use_component x
JOIN pur.application a ON x.application_id = a.application_id
JOIN pur.county c ON a.county_id = c.county_id
JOIN pur.site s ON a.site_id = s.site_id
JOIN pur.chemical ch ON x.chemical_id = ch.chemical_id
WHERE ch.chemical_code > 0 AND x.chemical_lb IS NOT NULL;
GO

CREATE OR ALTER VIEW reporting.coverage AS
SELECT DISTINCT report_year, county_code, county FROM reporting.application;
GO

CREATE OR ALTER VIEW reporting.county_geometry AS
SELECT c.county_code, c.name AS county, b.geoid, b.geom
FROM pur.county c JOIN pur.county_boundary b ON c.county_id = b.county_id;
GO

CREATE OR ALTER PROCEDURE reporting.top_ingredients
    @year int, @county int = NULL, @limit int = 10, @month int = NULL, @site int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @start date = DATEFROMPARTS(@year, @month, 1);
    WITH totals AS (
        SELECT county_code, chemical_code, ingredient, SUM(chemical_lb) AS pounds
        FROM reporting.ingredient
        WHERE report_year = @year AND (@county IS NULL OR county_code = @county)
          AND (@site IS NULL OR site_code = @site)
          AND (@start IS NULL OR (application_date >= @start AND application_date < DATEADD(month, 1, @start)))
        GROUP BY county_code, chemical_code, ingredient
    ), ranked AS (
        SELECT *, ROW_NUMBER() OVER (PARTITION BY county_code ORDER BY pounds DESC, chemical_code) AS place
        FROM totals
    )
    SELECT county_code, chemical_code, ingredient, pounds, place
    FROM ranked WHERE place <= @limit ORDER BY county_code, place;
END;
GO

CREATE OR ALTER PROCEDURE reporting.monthly_trend @year int, @county int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    WITH months AS (
        SELECT DATEFROMPARTS(@year, value, 1) AS month_start FROM GENERATE_SERIES(1, 12)
    ), totals AS (
        SELECT DATETRUNC(month, application_date) AS month_start, SUM(chemical_lb) AS pounds
        FROM reporting.ingredient
        WHERE report_year = @year AND (@county IS NULL OR county_code = @county)
        GROUP BY DATETRUNC(month, application_date)
    ), filled AS (
        SELECT m.month_start, COALESCE(t.pounds, 0) AS pounds
        FROM months m LEFT JOIN totals t ON m.month_start = t.month_start
    )
    SELECT month_start, pounds,
           CAST(pounds AS decimal(37, 9)) - CAST(LAG(pounds) OVER (ORDER BY month_start) AS decimal(37, 9))
              AS change_from_prior_month
    FROM filled ORDER BY month_start;
END;
GO

CREATE OR ALTER PROCEDURE reporting.pounds_per_acre @year int, @county int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    WITH totals AS (
        SELECT site_code, site, SUM(product_lb) AS product_pounds, SUM(treated_amount) AS treated_acres
        FROM reporting.application
        WHERE report_year = @year AND (@county IS NULL OR county_code = @county)
          AND treated_unit = 'A' AND treated_amount > 0 AND product_lb IS NOT NULL
          AND record_type IN ('1', '4', 'A', 'B')
        GROUP BY site_code, site
    ), rates AS (
        SELECT *, CAST(product_pounds AS decimal(28, 9)) / CAST(treated_acres AS decimal(28, 9)) AS pounds_per_acre
        FROM totals
    )
    SELECT site_code, site, product_pounds, treated_acres, pounds_per_acre
    FROM rates ORDER BY pounds_per_acre DESC, site_code;
END;
GO

CREATE OR ALTER PROCEDURE reporting.county_summary
    @year int, @county int = NULL, @month int = NULL, @site int = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @start date = DATEFROMPARTS(@year, @month, 1);
    WITH scoped AS (
        SELECT application_id, county_code, county, geoid, product_lb
        FROM reporting.application
        WHERE report_year = @year AND (@county IS NULL OR county_code = @county)
          AND (@site IS NULL OR site_code = @site)
          AND (@start IS NULL OR (application_date >= @start AND application_date < DATEADD(month, 1, @start)))
    ), products AS (
        SELECT county_code, county, geoid, COUNT_BIG(*) AS reports, SUM(product_lb) AS product_lb
        FROM scoped GROUP BY county_code, county, geoid
    ), ingredients AS (
        SELECT s.county_code, SUM(x.chemical_lb) AS ingredient_lb
        FROM scoped s JOIN pur.use_component x ON s.application_id = x.application_id
        JOIN pur.chemical ch ON x.chemical_id = ch.chemical_id
        WHERE ch.chemical_code > 0 GROUP BY s.county_code
    )
    SELECT p.county_code, p.county, p.geoid, p.reports, p.product_lb, i.ingredient_lb
    FROM products p LEFT JOIN ingredients i ON p.county_code = i.county_code
    ORDER BY i.ingredient_lb DESC, p.county;
END;
GO
