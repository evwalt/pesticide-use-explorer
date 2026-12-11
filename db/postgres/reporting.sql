-- Application grain. This view may be summed without repeating product mass or acres.
CREATE OR REPLACE VIEW reporting.application AS
SELECT a.application_id, a.report_year, a.use_number, a.application_date,
       c.county_code, b.geoid, c.name AS county, s.site_code, s.name AS site,
       p.product_number, p.name AS product, a.product_lb, a.treated_amount, a.treated_unit,
       a.record_type, a.source_flag
FROM pur.application a
JOIN pur.county c USING (county_id)
JOIN pur.county_boundary b USING (county_id)
JOIN pur.site s USING (site_id)
JOIN pur.product p USING (product_id);

-- Component grain. Product pounds and treated amount intentionally stay in application.
CREATE OR REPLACE VIEW reporting.ingredient AS
SELECT a.application_id, a.report_year, a.application_date, c.county_code, s.site_code,
       ch.chemical_code, ch.name AS ingredient, x.chemical_lb
FROM pur.use_component x
JOIN pur.application a USING (application_id)
JOIN pur.county c USING (county_id)
JOIN pur.site s USING (site_id)
JOIN pur.chemical ch USING (chemical_id)
WHERE ch.chemical_code > 0 AND x.chemical_lb IS NOT NULL;

CREATE OR REPLACE VIEW reporting.coverage AS
SELECT DISTINCT a.report_year, a.county_code, a.county FROM reporting.application a;

CREATE OR REPLACE FUNCTION reporting.top_ingredients(
    p_year integer, p_county integer DEFAULT NULL, p_limit integer DEFAULT 10,
    p_month integer DEFAULT NULL, p_site integer DEFAULT NULL
) RETURNS TABLE (county_code smallint, chemical_code integer, ingredient text, pounds numeric, place bigint)
LANGUAGE sql STABLE AS $$
    WITH totals AS (
        SELECT i.county_code, i.chemical_code, i.ingredient, sum(i.chemical_lb) AS pounds
        FROM reporting.ingredient i
        WHERE i.report_year = p_year
          AND (p_county IS NULL OR i.county_code = p_county)
          AND (p_site IS NULL OR i.site_code = p_site)
          AND (p_month IS NULL OR (i.application_date >= make_date(p_year, p_month, 1)
                AND i.application_date < make_date(p_year, p_month, 1) + interval '1 month'))
        GROUP BY i.county_code, i.chemical_code, i.ingredient
    ), ranked AS (
        SELECT totals.*, row_number() OVER
            (PARTITION BY totals.county_code ORDER BY totals.pounds DESC, totals.chemical_code) AS place
        FROM totals
    )
    SELECT * FROM ranked WHERE ranked.place <= p_limit ORDER BY ranked.county_code, ranked.place
$$;

CREATE OR REPLACE FUNCTION reporting.monthly_trend(p_year integer, p_county integer DEFAULT NULL)
RETURNS TABLE (month_start date, pounds numeric, change_from_prior_month numeric)
LANGUAGE sql STABLE AS $$
    WITH months AS (
        SELECT make_date(p_year, n, 1) AS month_start FROM generate_series(1, 12) AS n
    ), totals AS (
        SELECT date_trunc('month', i.application_date)::date AS month_start, sum(i.chemical_lb) AS pounds
        FROM reporting.ingredient i
        WHERE i.report_year = p_year AND (p_county IS NULL OR i.county_code = p_county)
        GROUP BY 1
    ), filled AS (
        SELECT months.month_start, coalesce(totals.pounds, 0) AS pounds
        FROM months LEFT JOIN totals USING (month_start)
    )
    SELECT filled.*, filled.pounds - lag(filled.pounds) OVER (ORDER BY filled.month_start)
    FROM filled ORDER BY filled.month_start
$$;

CREATE OR REPLACE FUNCTION reporting.pounds_per_acre(p_year integer, p_county integer DEFAULT NULL)
RETURNS TABLE (site_code integer, site text, product_pounds numeric, treated_acres numeric, pounds_per_acre numeric)
LANGUAGE sql STABLE AS $$
    WITH totals AS (
        SELECT a.site_code, a.site, sum(a.product_lb) AS pounds, sum(a.treated_amount) AS acres
        FROM reporting.application a
        WHERE a.report_year = p_year AND (p_county IS NULL OR a.county_code = p_county)
          AND a.treated_unit = 'A' AND a.treated_amount > 0 AND a.product_lb IS NOT NULL
          AND a.record_type IN ('1', '4', 'A', 'B')
        GROUP BY a.site_code, a.site
    )
    SELECT totals.site_code, totals.site, totals.pounds, totals.acres, totals.pounds / totals.acres
    FROM totals ORDER BY totals.pounds / totals.acres DESC, totals.site_code
$$;

CREATE OR REPLACE VIEW reporting.county_geometry AS
SELECT c.county_code, c.name AS county, b.geoid, b.geom
FROM pur.county c JOIN pur.county_boundary b USING (county_id);

CREATE OR REPLACE FUNCTION reporting.county_summary(
    p_year integer, p_county integer DEFAULT NULL, p_month integer DEFAULT NULL, p_site integer DEFAULT NULL
) RETURNS TABLE (county_code smallint, county text, geoid char(5), reports bigint,
                 product_lb numeric, ingredient_lb numeric)
LANGUAGE sql STABLE AS $$
    WITH scoped AS (
        SELECT a.application_id, a.county_id, a.product_lb
        FROM pur.application a JOIN pur.county c USING (county_id)
        WHERE a.report_year = p_year
          AND (p_county IS NULL OR c.county_code = p_county)
          AND (p_site IS NULL OR a.site_id = (SELECT s.site_id FROM pur.site s WHERE s.site_code = p_site))
          AND (p_month IS NULL OR (a.application_date >= make_date(p_year, p_month, 1)
                AND a.application_date < make_date(p_year, p_month, 1) + interval '1 month'))
    ), product AS (
        SELECT s.county_id, count(*) AS reports, sum(s.product_lb) AS product_lb
        FROM scoped s GROUP BY s.county_id
    ), ingredient AS (
        SELECT s.county_id, sum(x.chemical_lb) AS ingredient_lb
        FROM scoped s JOIN pur.use_component x USING (application_id)
        JOIN pur.chemical ch USING (chemical_id)
        WHERE ch.chemical_code > 0 GROUP BY s.county_id
    )
    SELECT c.county_code, c.name, b.geoid, p.reports, p.product_lb, i.ingredient_lb
    FROM product p JOIN pur.county c USING (county_id)
    JOIN pur.county_boundary b USING (county_id)
    LEFT JOIN ingredient i USING (county_id)
    ORDER BY i.ingredient_lb DESC NULLS LAST, c.name
$$;
