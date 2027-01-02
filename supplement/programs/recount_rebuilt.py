#!/usr/bin/env python3
"""Recount the lists rebuilt through cost 16 in October 2026, with and without the three mass ratios.

Python 3.9 or later, standard library only.   python3 programs/recount_rebuilt.py     (about half a minute)
"""
import csv
from bisect import bisect_left
from collections import Counter
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
Q = 0.6666644634145001             # the rebuilt runs; one unit in the last place above the June value
PANELS = {"primary": (20260520, 0.6, 0.73), "second-seed": (20260521, 0.6, 0.73), "wide": (20260520, 0.3, 0.95)}


def same(what, found, expected):
    if found != expected:
        raise SystemExit(f"DIFFERENT {what}: found {found}, expected {expected}")
    print(f"ok  {what}: {found}")


def table(path, sep=","):
    with open(HERE / path, encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f, delimiter=sep, quoting=csv.QUOTE_NONE if sep == "\t" else csv.QUOTE_MINIMAL))


u = {}
for r in table("lists/draws.tsv", "\t"):
    u.setdefault(int(r["seed"]), []).append(float(r["u"]))
arms = {}
for arm in ("baseline", "deleted", "re-enumerated"):
    with open(HERE / "rebuilt" / arm / "values.tsv", encoding="utf-8") as f:
        next(f)
        arms[arm] = [(int(c), float(v), t) for c, v, t in (line.rstrip("\n").split("\t") for line in f)]
base, deleted, again = arms["baseline"], arms["deleted"], arms["re-enumerated"]
june = {int(r["cost"]): int(r["kept"]) for r in table("lists/list-A-counts.tsv", "\t") if int(r["cost"]) <= 16}
found = Counter(c for c, v, t in base)
same("expressions per cost, 1 to 16, equal to the June list", all(found[c] == n for c, n in june.items()), True)
same("expressions: baseline, deleted, re-enumerated", (len(base), len(deleted), len(again)), (684384, 672653, 683420))
same("deleted = baseline without the expressions that hold a mass ratio", Counter(deleted) == Counter(r for r in base if "/me" not in r[2]), True)
same("re-enumerated: expressions with a mass ratio", sum("/me" in t for c, v, t in again), 0)
extra, lost = Counter(again) - Counter(deleted), Counter(deleted) - Counter(again)
same("re-enumerated against deleted: added, lost", (sum(extra.values()), sum(lost.values())), (16812, 6045))
for arm, rows in arms.items():
    ledgers = {p: table(f"rebuilt/{arm}/{p}-draws.csv") for p in PANELS}
    for budget in (10, 15, 16):
        values = sorted(v for c, v, t in rows if 0 < v and c <= budget)

        def offset(t):
            i = bisect_left(values, t)
            return min(abs(v - t) for v in values[max(0, i - 1):i + 1]) / t

        line = []
        for p, (seed, lo, hi) in PANELS.items():
            ledger = [r for r in ledgers[p] if int(r["budget"]) == budget]
            draws = [lo + x * (hi - lo) for x in u[seed]]
            errors = [offset(t) for t in draws]
            assert draws == [float(r["sham_value"]) for r in ledger] and errors == [float(r["rel_err"]) for r in ledger]
            assert [e <= offset(Q) for e in errors] == [r["matches_or_beats_target"] == "true" for r in ledger]
            line.append(sum(e <= offset(Q) for e in errors))
        same(f"{arm}, budget {budget}: primary, second seed, wide", tuple(line), {10: (5, 5, 1), 15: (18, 8, 13), 16: (19, 8, 15)}[budget])
keys = ("sham_value", "best_expr", "rel_err", "matches_or_beats_target")
for arm in arms:
    rows = other = flags = 0
    for p in PANELS:
        a = [r for r in table(f"results/{p}-draws.csv") if int(r["budget"]) in (10, 16)]
        b = [r for r in table(f"rebuilt/{arm}/{p}-draws.csv") if int(r["budget"]) in (10, 16)]
        rows += len(a)
        other += sum(any(x[k] != y[k] for k in keys) for x, y in zip(a, b))
        flags += sum(x[keys[3]] != y[keys[3]] for x, y in zip(a, b))
    same(f"{arm} against the June tables at budgets 10 and 16: rows, rows that differ, flags that differ", (rows, other, flags),
         (6144, 122 if arm == "re-enumerated" else 0, 0))
inside = sorted({v for c, v, t in base if "/me" in t and 0.3 <= v <= 0.95})
print("expressions with a mass ratio in [0.3, 0.95], cost 16 or less:", sum("/me" in t and 0.3 <= v <= 0.95 for c, v, t in base), "values", inside)
print("all comparisons passed")
