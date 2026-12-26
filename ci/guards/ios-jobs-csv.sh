#!/usr/bin/env bash
# iOS release job register (docs/ios-release/JOBS.csv, Appendix A): every row has exactly the header's column count (an
# unquoted comma inside a field once split five investigator rows into 26 columns) and the register lists 168 unique
# job IDs. Parsed as RFC 4180 CSV (quoted fields may hold commas, quotes and line breaks).
set -uo pipefail
CSV="docs/ios-release/JOBS.csv"
EXPECTED_JOBS=168
python3 - "$CSV" "$EXPECTED_JOBS" <<'PY'
import csv, sys
path, expected = sys.argv[1], int(sys.argv[2])
try:
    with open(path, encoding="utf-8", newline="") as f:
        rows = list(csv.reader(f))
except OSError as e:
    print(f"::error::ios-jobs-csv guard: cannot read {path}: {e}")
    sys.exit(1)
if not rows:
    print(f"::error::ios-jobs-csv guard: {path} is empty")
    sys.exit(1)
header, body = rows[0], [r for r in rows[1:] if r]
fail = False
for n, r in enumerate(body, start=2):
    if len(r) != len(header):
        print(f"::error::ios-jobs-csv guard: row {n} ({r[0] if r else '?'}) has {len(r)} columns, the header has {len(header)}")
        fail = True
ids = [r[0].strip() for r in body]
dupes = sorted({i for i in ids if ids.count(i) > 1})
if dupes:
    print(f"::error::ios-jobs-csv guard: duplicate job IDs: {', '.join(dupes)}")
    fail = True
if any(not i for i in ids):
    print("::error::ios-jobs-csv guard: a row has no job ID")
    fail = True
if len(set(ids)) != expected:
    print(f"::error::ios-jobs-csv guard: {len(set(ids))} unique job IDs, expected {expected}")
    fail = True
if fail:
    sys.exit(1)
print(f"ios-jobs-csv guard: {len(body)} rows x {len(header)} columns, {len(set(ids))} unique job IDs.")
PY
