SET XACT_ABORT ON;
SET ARITHABORT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO
CREATE SCHEMA pur;
GO
CREATE SCHEMA staging;
GO
CREATE SCHEMA reporting;
GO

CREATE TABLE pur.county (
    county_id int IDENTITY PRIMARY KEY,
    county_code smallint NOT NULL UNIQUE CHECK (county_code BETWEEN 1 AND 58),
    name nvarchar(100) NOT NULL CHECK (name <> N'')
);
CREATE TABLE pur.county_boundary (
    county_id int PRIMARY KEY REFERENCES pur.county(county_id),
    geoid char(5) NOT NULL UNIQUE CHECK (geoid LIKE '06[0-9][0-9][0-9]'),
    geom geometry NOT NULL CHECK (
        geom.STSrid = 4326 AND geom.STGeometryType() = 'MultiPolygon'
        AND geom.STIsValid() = 1 AND geom.STIsEmpty() = 0
    )
);
CREATE SPATIAL INDEX county_boundary_geom_idx ON pur.county_boundary(geom)
USING GEOMETRY_GRID WITH (BOUNDING_BOX = (-125, 31, -113, 43));

CREATE TABLE pur.site (
    site_id int IDENTITY PRIMARY KEY,
    site_code int NOT NULL UNIQUE,
    name nvarchar(300) NOT NULL CHECK (name <> N'')
);
CREATE TABLE pur.product (
    product_id int IDENTITY PRIMARY KEY,
    product_number int NOT NULL UNIQUE,
    name nvarchar(400) NOT NULL CHECK (name <> N''),
    registration_number nvarchar(100)
);
CREATE TABLE pur.chemical (
    chemical_id int IDENTITY PRIMARY KEY,
    chemical_code int NOT NULL UNIQUE,
    name nvarchar(400),
    general_name nvarchar(400)
);
CREATE TABLE pur.product_chemical (
    product_id int NOT NULL REFERENCES pur.product(product_id),
    chemical_id int NOT NULL REFERENCES pur.chemical(chemical_id),
    percentage decimal(12, 9) CHECK (percentage BETWEEN 0 AND 100),
    PRIMARY KEY (product_id, chemical_id)
);
CREATE INDEX product_chemical_chemical_idx ON pur.product_chemical(chemical_id);
CREATE TABLE pur.application (
    application_id bigint IDENTITY PRIMARY KEY,
    report_year smallint NOT NULL CHECK (report_year BETWEEN 1990 AND 9999),
    use_number bigint NOT NULL CHECK (use_number > 0),
    county_id int NOT NULL REFERENCES pur.county(county_id),
    site_id int NOT NULL REFERENCES pur.site(site_id),
    product_id int NOT NULL REFERENCES pur.product(product_id),
    application_date date NOT NULL,
    CONSTRAINT application_date_in_report_year CHECK (YEAR(application_date) = report_year),
    product_lb decimal(28, 9) CHECK (product_lb >= 0),
    treated_amount decimal(28, 9) CHECK (treated_amount >= 0),
    treated_unit varchar(10),
    record_type varchar(10),
    source_flag varchar(10),
    UNIQUE (report_year, use_number)
);
CREATE INDEX application_county_date_idx ON pur.application(county_id, application_date);
CREATE INDEX application_site_date_idx ON pur.application(site_id, application_date);
CREATE INDEX application_product_idx ON pur.application(product_id);

CREATE TABLE pur.use_component (
    application_id bigint NOT NULL REFERENCES pur.application(application_id),
    chemical_id int NOT NULL REFERENCES pur.chemical(chemical_id),
    chemical_lb decimal(28, 9) CHECK (chemical_lb >= 0),
    source_file varchar(200) NOT NULL,
    source_row int NOT NULL CHECK (source_row > 1),
    PRIMARY KEY (application_id, chemical_id),
    UNIQUE (source_file, source_row)
);
CREATE INDEX use_component_chemical_idx ON pur.use_component(chemical_id);

CREATE TABLE staging.county (county_code varchar(30), name nvarchar(100));
-- SQL Server accepts Well-Known Text for geometry input.
CREATE TABLE staging.boundary (county_code varchar(30), geoid varchar(30), name nvarchar(100), wkt nvarchar(max));
CREATE TABLE staging.site (site_code varchar(30), name nvarchar(300));
CREATE TABLE staging.product (product_number varchar(30), name nvarchar(400), registration_number nvarchar(100));
CREATE TABLE staging.chemical (chemical_code varchar(30), name nvarchar(400), general_name nvarchar(400));
CREATE TABLE staging.product_chemical (product_number varchar(30), chemical_code varchar(30), percentage varchar(50));
CREATE TABLE staging.[use] (
    source_file varchar(200) NOT NULL,
    source_row int NOT NULL,
    report_year varchar(30),
    use_number varchar(30),
    product_number varchar(30),
    chemical_code varchar(30),
    chemical_lb varchar(50),
    product_lb varchar(50),
    treated_amount varchar(50),
    treated_unit varchar(10),
    application_date varchar(40),
    county_code varchar(30),
    site_code varchar(30),
    record_type varchar(10),
    source_flag varchar(10),
    malformed bit NOT NULL DEFAULT (0),
    PRIMARY KEY (source_file, source_row)
);
CREATE TABLE staging.rejection (
    source_file varchar(200),
    source_row int,
    reason nvarchar(300) NOT NULL CHECK (LEN(TRIM(reason)) > 0),
    PRIMARY KEY (source_file, source_row),
    FOREIGN KEY (source_file, source_row) REFERENCES staging.[use](source_file, source_row)
);
