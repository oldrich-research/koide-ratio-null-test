#!/usr/bin/env python3
"""Check other-constants.tsv against the complete Grammar A list: the relative error of the best match for all 40
constants (for three of them to the two digits recorded) and the share of the interval for 36. The counts out of 256
are results of May 2026; this program does not draw those targets again and does not check the counts.

First:  julia read_full_list.jl grammar-a-cost-21.jls . A      (needs about 12 GB of memory, writes A_positive.bin)
Then:   python3 other_constants.py A_positive.bin              (Python 3.9 or later, standard library only)
"""
import array
import csv
import sys
from bisect import bisect_left
from pathlib import Path

if len(sys.argv) != 2:
    sys.exit(__doc__)
column = array.array("d")
column.frombytes(Path(sys.argv[1]).read_bytes())
values = sorted(set(column[1::2]))
with open(Path(__file__).resolve().parent.parent / "other-constants.tsv", encoding="utf-8", newline="") as f:
    rows = list(csv.DictReader(f, delimiter="\t"))
errors = shares = 0
for r in rows:
    t = float(r["value_used"])
    i = bisect_left(values, t)
    offset = min(abs(v - t) for v in values[max(0, i - 1):i + 1]) / t
    recorded = r["relative_error_of_best_match"]
    digits = 1 if len(recorded.split("e")[0]) == 3 else 3
    if float(f"{offset:.{digits}e}") != float(recorded):
        sys.exit(f"DIFFERENT {r['constant']}: {offset:.3e}")
    if r["share_of_interval_matched_per_cent"]:
        lo, hi = map(float, r["interval"].split("-"))
        end, size = lo, 0.0
        for v in values[max(0, bisect_left(values, lo) - 1):bisect_left(values, hi) + 1]:
            a, b = max(v / (1 + offset), end), min(v / (1 - offset), hi)
            if b > a:
                size, end = size + b - a, b
        if f"{100 * size / (hi - lo):.3f}" != r["share_of_interval_matched_per_cent"]:
            sys.exit(f"DIFFERENT share {r['constant']}: {100 * size / (hi - lo):.3f}")
        shares += 1
    errors += 1
print(f"{errors} best relative errors and {shares} shares are as in the table; the counts out of 256 are not checked")
