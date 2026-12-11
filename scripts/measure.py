#!/usr/bin/env python3
"""Record prepared-source refresh wall time and warmed, same-session query timings."""

import datetime
import json
import platform
import re
import statistics
import subprocess
import time
from pathlib import Path

root = Path(__file__).resolve().parent.parent
queries = {
    "county_summary": "SELECT * FROM reporting.county_summary(2024)",
    "sonoma_top_ingredients": "SELECT * FROM reporting.top_ingredients(2024,49,5)",
    "sonoma_monthly_trend": "SELECT * FROM reporting.monthly_trend(2024,49)",
    "sonoma_pounds_per_acre": "SELECT * FROM reporting.pounds_per_acre(2024,49)",
}
started = time.perf_counter()
subprocess.run([root / "scripts/load.sh"], check=True)
elapsed = time.perf_counter() - started
statements = []
for query in queries.values():
    statements.extend([f"{query};", "\\timing on", *[f"{query};"] * 5, "\\timing off"])
result = subprocess.run(
    ["psql", "-X", "-q", "-v", "ON_ERROR_STOP=1"],
    input="\n".join(statements), text=True, capture_output=True, check=True,
)
times = [float(value) for value in re.findall(r"^Time: ([0-9.]+) ms", result.stdout, re.MULTILINE)]
if len(times) != len(queries) * 5:
    raise RuntimeError(f"Expected five samples per query. Received {len(times)} timings.")
report = {
    "timestamp": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "machine": platform.platform(),
    "postgresql": subprocess.check_output(["psql", "-XAtc", "SHOW server_version"], text=True).strip(),
    "refresh_wall_seconds": round(elapsed, 3),
    "query_median_ms": {
        label: statistics.median(times[offset:offset + 5])
        for offset, label in zip(range(0, len(times), 5), queries)
    },
}
output = json.dumps(report, indent=2)
(root / "data/measurements.json").write_text(output + "\n")
print(output)
