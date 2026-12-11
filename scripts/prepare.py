"""Project source fields into load files while retaining archive row provenance."""

import csv
import io
import json
import sys
from pathlib import Path
from zipfile import ZipFile

archive_path = Path(sys.argv[1])
root = Path(sys.argv[2])
with ZipFile(archive_path) as archive:
    def rows(member, *, county_data=False):
        with archive.open(member) as stream:
            reader = csv.DictReader(io.TextIOWrapper(stream, encoding="cp1252", newline=""))
            for number, row in enumerate(reader, start=2):
                trailing = row.pop(None, [])
                malformed = any(trailing) or None in row.values()
                if malformed and not county_data:
                    raise ValueError(f"Unexpected field count in {member}, row {number}")
                yield number, row, malformed

    lookups = {
        "county": ("COUNTY", "county_cd county"),
        "product": ("PRODUCT", "prodno product_name show_regno"),
        "chemical": ("CHEMICAL", "chem_code chemname general_ai_name"),
        "site": ("PUR_SITE", "site_code site_name"),
        "product_chemical": ("PROD_CHEM", "prodno chem_code prodchem_pct"),
    }
    for target, (source, fields) in lookups.items():
        with (root / f"{target}.csv").open("w", newline="", encoding="utf-8") as stream:
            writer = csv.writer(stream)
            for _, row, _ in rows(f"lookup_tables/{source}.txt"):
                if target == "product" and row["prodno"] == "-1":
                    # The archive puts the unknown sentinel's label in show_regno.
                    row["product_name"], row["show_regno"] = "UNKNOWN", ""
                writer.writerow([row[field].strip() for field in fields.split()])

    fields = (
        "year use_no prodno chem_code lbs_chm_used lbs_prd_used "
        "acre_treated unit_treated applic_dt county_cd site_code record_id error_flag"
    ).split()
    with (root / "use.csv").open("w", newline="", encoding="utf-8") as stream:
        writer = csv.writer(stream)
        for county in ("34", "38", "49"):
            member = f"pur_data/udc24_{county}.txt"
            for number, row, malformed in rows(member, county_data=True):
                writer.writerow([member, number, *((row[field] or "").strip() for field in fields), malformed])

features = json.loads((root / "counties.geojson").read_text())["features"]
with (root / "boundary.csv").open("w", newline="", encoding="utf-8") as stream:
    writer = csv.writer(stream)
    for feature in features:
        geoid = feature["properties"]["GEOID"]
        # California's state prefix is 06. Its county FIPS codes follow 2 * DPR code - 1.
        code = (int(geoid[2:]) + 1) // 2
        writer.writerow([code, geoid, feature["properties"]["NAME"], json.dumps(feature["geometry"])])
