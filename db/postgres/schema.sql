CREATE EXTENSION IF NOT EXISTS postgis;
CREATE SCHEMA IF NOT EXISTS pur;
CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS reporting;

CREATE TABLE IF NOT EXISTS pur.county (
    county_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    county_code smallint NOT NULL UNIQUE CHECK (county_code BETWEEN 1 AND 58),
    name text NOT NULL CHECK (name <> '')
);
CREATE TABLE IF NOT EXISTS pur.county_boundary (
    county_id integer PRIMARY KEY REFERENCES pur.county,
    geoid char(5) NOT NULL UNIQUE CHECK (geoid ~ '^06[0-9]{3}$'),
    geom geometry(MultiPolygon, 4326) NOT NULL CHECK (ST_IsValid(geom) AND NOT ST_IsEmpty(geom))
);
CREATE INDEX IF NOT EXISTS county_boundary_geom_idx ON pur.county_boundary USING gist (geom);

CREATE TABLE IF NOT EXISTS pur.site (
    site_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    site_code integer NOT NULL UNIQUE,
    name text NOT NULL CHECK (name <> '')
);
CREATE TABLE IF NOT EXISTS pur.product (
    product_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_number integer NOT NULL UNIQUE,
    name text NOT NULL CHECK (name <> ''),
    registration_number text
);
CREATE TABLE IF NOT EXISTS pur.chemical (
    chemical_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    chemical_code integer NOT NULL UNIQUE,
    name text,
    general_name text
);
CREATE TABLE IF NOT EXISTS pur.product_chemical (
    product_id integer REFERENCES pur.product,
    chemical_id integer REFERENCES pur.chemical,
    percentage numeric CHECK (percentage BETWEEN 0 AND 100),
    PRIMARY KEY (product_id, chemical_id)
);
CREATE INDEX IF NOT EXISTS product_chemical_chemical_idx ON pur.product_chemical (chemical_id);
CREATE TABLE IF NOT EXISTS pur.application (
    application_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    report_year smallint NOT NULL CHECK (report_year BETWEEN 1990 AND 9999),
    use_number bigint NOT NULL CHECK (use_number > 0),
    county_id integer NOT NULL REFERENCES pur.county,
    site_id integer NOT NULL REFERENCES pur.site,
    product_id integer NOT NULL REFERENCES pur.product,
    application_date date NOT NULL CHECK (EXTRACT(YEAR FROM application_date) = report_year),
    product_lb numeric CHECK (product_lb >= 0 AND product_lb < 'Infinity'::numeric),
    treated_amount numeric CHECK (treated_amount >= 0 AND treated_amount < 'Infinity'::numeric),
    treated_unit text,
    record_type text,
    source_flag text,
    UNIQUE (report_year, use_number)
);
CREATE INDEX IF NOT EXISTS application_county_date_idx ON pur.application (county_id, application_date);
CREATE INDEX IF NOT EXISTS application_site_date_idx ON pur.application (site_id, application_date);
CREATE INDEX IF NOT EXISTS application_product_idx ON pur.application (product_id);

CREATE TABLE IF NOT EXISTS pur.use_component (
    application_id bigint REFERENCES pur.application,
    chemical_id integer REFERENCES pur.chemical,
    chemical_lb numeric CHECK (chemical_lb >= 0 AND chemical_lb < 'Infinity'::numeric),
    source_file text NOT NULL,
    source_row integer NOT NULL CHECK (source_row > 1),
    PRIMARY KEY (application_id, chemical_id),
    UNIQUE (source_file, source_row)
);
CREATE INDEX IF NOT EXISTS use_component_chemical_idx ON pur.use_component (chemical_id);

CREATE TABLE IF NOT EXISTS staging.county (county_code text, name text);
CREATE TABLE IF NOT EXISTS staging.boundary (county_code text, geoid text, name text, geojson text);
CREATE TABLE IF NOT EXISTS staging.site (site_code text, name text);
CREATE TABLE IF NOT EXISTS staging.product (product_number text, name text, registration_number text);
CREATE TABLE IF NOT EXISTS staging.chemical (chemical_code text, name text, general_name text);
CREATE TABLE IF NOT EXISTS staging.product_chemical (product_number text, chemical_code text, percentage text);
CREATE TABLE IF NOT EXISTS staging.use (
    source_file text NOT NULL,
    source_row integer NOT NULL,
    report_year text,
    use_number text,
    product_number text,
    chemical_code text,
    chemical_lb text,
    product_lb text,
    treated_amount text,
    treated_unit text,
    application_date text,
    county_code text,
    site_code text,
    record_type text,
    source_flag text,
    malformed boolean NOT NULL DEFAULT false,
    PRIMARY KEY (source_file, source_row)
);
CREATE TABLE IF NOT EXISTS staging.rejection (
    source_file text,
    source_row integer,
    reason text NOT NULL CHECK (length(trim(reason)) > 0),
    PRIMARY KEY (source_file, source_row),
    FOREIGN KEY (source_file, source_row) REFERENCES staging.use
);
