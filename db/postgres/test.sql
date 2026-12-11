BEGIN;
SELECT pg_advisory_xact_lock(2024, 55432);
-- Test the procedure as written in load.sql, not whichever version an earlier load left installed.
\ir load.sql

DO $$
DECLARE
    expected numeric;
    actual numeric;
BEGIN
    IF (SELECT count(*) FROM staging.use) <> 192344 THEN
        RAISE EXCEPTION 'BR-01: unexpected number of source rows in the pinned county files';
    END IF;
    IF EXISTS (
        SELECT FROM staging.use s
        LEFT JOIN pur.use_component x USING (source_file, source_row)
        LEFT JOIN staging.rejection r USING (source_file, source_row)
        WHERE (x.source_row IS NULL) = (r.source_row IS NULL)
           OR (r.source_row IS NOT NULL AND length(trim(r.reason)) = 0)
    ) THEN
        RAISE EXCEPTION 'BR-01: source row is not assigned exactly once with traceable disposition';
    END IF;
    SELECT sum(s.chemical_lb::numeric) INTO expected FROM staging.use s
        WHERE NOT EXISTS (SELECT FROM staging.rejection r WHERE (r.source_file, r.source_row) = (s.source_file, s.source_row));
    SELECT sum(chemical_lb) INTO actual FROM pur.use_component;
    IF actual IS DISTINCT FROM expected THEN RAISE EXCEPTION 'BR-01: component mass does not reconcile'; END IF;

    WITH accepted_use AS (
        SELECT DISTINCT s.report_year, s.use_number, s.product_lb
        FROM staging.use s WHERE NOT EXISTS (
            SELECT FROM staging.rejection r WHERE (r.source_file, r.source_row) = (s.source_file, s.source_row)
        )
    )
    SELECT sum(product_lb::numeric) INTO expected FROM accepted_use;
    SELECT sum(product_lb) INTO actual FROM pur.application;
    IF actual IS DISTINCT FROM expected THEN RAISE EXCEPTION 'BR-01: product mass does not reconcile'; END IF;

    IF (SELECT count(*) FROM reporting.county_geometry) <> 58 OR EXISTS (
        SELECT FROM reporting.application a
        LEFT JOIN reporting.county_geometry g USING (county_code)
        WHERE g.county_code IS NULL OR a.geoid <> g.geoid
           OR g.geoid <> ('06' || lpad((2 * a.county_code - 1)::text, 3, '0'))
           OR ST_SRID(g.geom) <> 4326
    ) OR EXISTS (
        SELECT FROM reporting.county_geometry g
        CROSS JOIN LATERAL (
            SELECT count(*) AS matches
            FROM reporting.county_geometry b WHERE ST_Contains(b.geom, ST_PointOnSurface(g.geom))
        ) matched WHERE matched.matches <> 1
    ) THEN RAISE EXCEPTION 'BR-02: expected one correctly coded county polygon per use'; END IF;

    IF (SELECT sum(t.reports) FROM reporting.county_summary(2024) t) <>
        (SELECT count(*) FROM pur.application)
       OR (SELECT sum(t.ingredient_lb) FROM reporting.county_summary(2024) t) IS DISTINCT FROM
        (SELECT sum(i.chemical_lb) FROM reporting.ingredient i)
    THEN RAISE EXCEPTION 'BR-02: county totals do not reconcile to the reporting facts'; END IF;

    IF (SELECT reports FROM reporting.county_summary(2024, 49, 1, 29143)) IS DISTINCT FROM (
        SELECT count(*) FROM reporting.application
        WHERE county_code = 49 AND site_code = 29143
          AND application_date >= DATE '2024-01-01' AND application_date < DATE '2024-02-01'
    ) OR EXISTS (SELECT FROM reporting.county_summary(2024, 1)) THEN
        RAISE EXCEPTION 'BR-02: county, month, site, or coverage filter is incorrect';
    END IF;

    IF EXISTS (
        WITH expected AS (
            SELECT chemical_code, sum(chemical_lb) AS pounds
            FROM reporting.ingredient WHERE county_code = 34
            GROUP BY chemical_code ORDER BY pounds DESC, chemical_code LIMIT 5
        ), actual AS (
            SELECT chemical_code, pounds FROM reporting.top_ingredients(2024, 34, 5)
        )
        (SELECT * FROM expected EXCEPT ALL SELECT * FROM actual)
        UNION ALL (SELECT * FROM actual EXCEPT ALL SELECT * FROM expected)
    ) OR EXISTS (
        SELECT FROM reporting.top_ingredients(2024, 34, 5) a
        JOIN reporting.top_ingredients(2024, 34, 5) b ON a.place + 1 = b.place
        WHERE a.pounds < b.pounds OR (a.pounds = b.pounds AND a.chemical_code > b.chemical_code)
    ) THEN RAISE EXCEPTION 'BR-03: incorrect rank, tie break, or ingredient mass'; END IF;

    IF (SELECT count(*) FROM reporting.monthly_trend(2024, 34)) <> 12 OR EXISTS (
        WITH trend AS MATERIALIZED (SELECT * FROM reporting.monthly_trend(2024, 34))
        SELECT FROM trend t
        WHERE t.pounds IS DISTINCT FROM (SELECT coalesce(sum(i.chemical_lb), 0)
            FROM reporting.ingredient i
            WHERE i.county_code = 34 AND date_trunc('month', i.application_date)::date = t.month_start)
        OR t.change_from_prior_month IS DISTINCT FROM (
            SELECT t.pounds - p.pounds FROM trend p
            WHERE p.month_start = (t.month_start - interval '1 month')::date
        )
    ) OR EXISTS (SELECT FROM reporting.monthly_trend(2024, 1) t WHERE t.pounds <> 0)
    THEN RAISE EXCEPTION 'BR-04: month filling, mass, or month-over-month change is incorrect'; END IF;

    IF NOT EXISTS (SELECT FROM reporting.pounds_per_acre(2024, 49) WHERE site_code = 29143) OR EXISTS (
        WITH expected AS (
            SELECT site_code, sum(product_lb) AS product_pounds, sum(treated_amount) AS treated_acres
            FROM reporting.application
            WHERE county_code = 49 AND treated_unit = 'A' AND treated_amount > 0
              AND product_lb IS NOT NULL AND record_type IN ('1', '4', 'A', 'B')
            GROUP BY site_code
        )
        SELECT FROM expected e FULL JOIN reporting.pounds_per_acre(2024, 49) a USING (site_code)
        WHERE e.product_pounds IS DISTINCT FROM a.product_pounds
           OR e.treated_acres IS DISTINCT FROM a.treated_acres
           OR e.product_pounds / e.treated_acres IS DISTINCT FROM a.pounds_per_acre
    ) THEN RAISE EXCEPTION 'BR-05: acreage eligibility or weighted rate is incorrect'; END IF;
END;
$$;

-- Exercise bad component weights, duplicate component keys, malformed years,
-- years outside the pinned release, and truncated source rows.
INSERT INTO staging.use
       (source_file, source_row, report_year, use_number, product_number, chemical_code,
        chemical_lb, product_lb, treated_amount, treated_unit, application_date, county_code,
        site_code, record_type)
VALUES ('pur_data/udc24_34.txt', 999991, '2024', '99999991', '80', '225',
        '-1', '10', '5', 'A', '01-JAN-2024', '34', '10', 'B'),
       ('pur_data/udc24_34.txt', 999992, '2024', '99999991', '80', '2170',
        '1', '10', '5', 'A', '01-JAN-2024', '34', '10', 'B'),
       ('pur_data/udc24_34.txt', 999993, '2024', '99999992', '80', '225',
        '1', '10', '5', 'A', '01-JAN-2024', '34', '10', 'B'),
       ('pur_data/udc24_34.txt', 999994, '2024', '99999992', '80', '225',
        '1', '10', '5', 'A', '01-JAN-2024', '34', '10', 'B'),
       ('pur_data/udc24_34.txt', 999995, 'bad-year', '99999993', '80', '225',
        '1', '10', '5', 'A', '01-JAN-2024', '34', '10', 'B'),
       ('pur_data/udc24_34.txt', 999996, '2024', '99999993', '80', '2170',
        '1', '10', '5', 'A', '01-JAN-2024', '34', '10', 'B'),
       ('pur_data/udc24_34.txt', 999997, '2023', '99999994', '80', '225',
        '1', '10', '5', 'A', '01-JAN-2024', '34', '10', 'B'),
       ('pur_data/udc24_34.txt', 999998, '2024', '99999994', '80', '2170',
        '1', '10', '5', 'A', '01-JAN-2024', '34', '10', 'B'),
       ('pur_data/udc24_34.txt', 1000000, '2024', '99999995', '80', '2170',
        '1', '10', '5', 'A', '01-JAN-2024', '34', '10', 'B');
INSERT INTO staging.use (source_file, source_row, report_year, use_number, malformed)
VALUES ('pur_data/udc24_34.txt', 999999, '2024', '99999995', true);

CALL pur.replace_snapshot();

DO $$
BEGIN
    IF (SELECT array_agg(reason ORDER BY source_row) FROM staging.rejection
        WHERE source_file = 'pur_data/udc24_34.txt' AND source_row BETWEEN 999991 AND 1000000)
        IS DISTINCT FROM ARRAY['Invalid chemical pounds', 'Another row for this application failed validation',
                               'Duplicate component code for application', 'Duplicate component code for application',
                               'Invalid year or use number', 'Another row for this application failed validation',
                               'Invalid year or use number', 'Another row for this application failed validation',
                               'malformed row', 'Another row for this application failed validation']
       OR EXISTS (SELECT FROM pur.application WHERE use_number BETWEEN 99999991 AND 99999995)
    THEN RAISE EXCEPTION 'BR-01: procedure did not quarantine entire invalid applications with reasons'; END IF;
END;
$$;

ROLLBACK;
SELECT 'PASS: source reconciliation, rejected applications, geography, ranking, monthly trend, and weighted rate' AS result;
