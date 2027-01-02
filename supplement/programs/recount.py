#!/usr/bin/env python3
"""Recompute the numbers of the paper from the lists, the random draws and the result tables.

Python 3.9 or later, standard library only.   python3 programs/recount.py     (about ten seconds)
Every line that starts with 'ok' is a comparison that would stop the program if it failed.
"""
import csv
import math
from bisect import bisect_left
from collections import Counter
from decimal import Decimal as D
from fractions import Fraction
from pathlib import Path

import formulas

HERE = Path(__file__).resolve().parent.parent
Q_RUN = 0.6666644634145            # value the June runs used
Q_ROUNDED = 0.6666612              # rounded value of the first runs of May
PANELS = {                         # name: (list, seed, low, high, budgets)
    "primary": ("A", 20260520, 0.6, 0.73, (10, 16, 22)),
    "wide": ("A", 20260520, 0.3, 0.95, (10, 16, 22)),
    "second-seed": ("A", 20260521, 0.6, 0.73, (10, 16, 22)),
    "list-B": ("B", 20260521, 0.6, 0.73, (22,)),
}


def same(what, found, expected):
    if found != expected:
        raise SystemExit(f"DIFFERENT {what}: found {found}, expected {expected}")
    print(f"ok  {what}: {found}")


def table(path, **kw):
    with open(HERE / path, encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f, **kw))


def tsv(path):
    return table(path, delimiter="\t", quoting=csv.QUOTE_NONE)


# ---------------------------------------------------------------- the ratio
def ratio(tau, electron="0.51099895000", d_electron="0.00000000015", d_tau="0.09"):
    masses = [D(electron), D("105.6583755"), D(tau)]
    errors = [D(d_electron), D("0.0000023"), D(d_tau)]
    roots = [m.sqrt() for m in masses]
    s = sum(roots)
    q = sum(masses) / s**2
    parts = [(1 / s**2 - q / (r * s)) * e for r, e in zip(roots, errors)]
    return q, sum(p * p for p in parts).sqrt(), parts


q, sigma, parts = ratio("1776.93")
x, y = D("0.51099895000").sqrt(), D("105.6583755").sqrt()
tau_exact = (2 * (x + y) + (6 * (x + y) ** 2 - 3 * (x * x + y * y)).sqrt()) ** 2
print("--- the ratio, masses in MeV (PDG 2025)")
print(f"Q = {q:.16f}   Q - 2/3 = {q - D(2) / 3:.4e}   |Q - 2/3|/Q = {abs(q - D(2) / 3) / q:.6e}")
print(f"error of Q = {sigma:.4e}, relative to 2/3 {sigma * 3 / 2:.3e}; from e, mu, tau: " + ", ".join(f"{abs(p):.2e}" for p in parts))
print(f"distance from 2/3 in errors: {(q - D(2) / 3) / sigma:.3f}")
print(f"Q = 2/3 at m_tau = {tau_exact:.4f} MeV, {tau_exact - D('1776.93'):+.4f} from 1776.93")
same("Q with ten decimals", f"{q:.10f}", "0.6666644634")
same("relative offset", f"{abs(q - D(2) / 3) / q:.2e}", "3.30e-6")
Q_OLD = float(ratio("1776.86", d_tau="0.12")[0])
print(f"Q with m_tau = 1776.86: {Q_OLD:.10f}, relative offset {abs(Q_OLD - 2 / 3) / Q_OLD:.3e}")
q26 = float(ratio("1776.93", "0.51099895069", "0.00000000016")[0])
print(f"Q with the electron mass of PDG 2026: {q26:.12f}")

# ---------------------------------------------------------------- lists
LIST = {}
for w in "AB":
    rows = [(float(r["value"]), int(r["cost"]), r["formula"], r["stored_label"]) for r in tsv(f"lists/list-{w}-0.1-to-1.1.tsv")]
    LIST[w] = sorted(rows, key=lambda r: r[0])
counts = {w: tsv(f"lists/list-{w}-counts.tsv") for w in "AB"}
print("--- the lists")
for w in "AB":
    tot = {k: sum(int(r[k]) for r in counts[w]) for k in ("kept", "positive", "negative", "zero", "with_mass_ratio")}
    print(f"list {w}: {tot}, highest cost {counts[w][-1]['cost']}, between 0.1 and 1.1: {len(LIST[w])}")
same("list A in all", sum(int(r["kept"]) for r in counts["A"]), 3234940)
same("list B in all", sum(int(r["kept"]) for r in counts["B"]), 2461035)
for w in "AB":
    worst, fixed = 0.0, {}
    for v, c, f, lab in LIST[w]:
        exact = float(formulas.value(f, w))          # raises if a formula is undefined
        if abs(exact - v) / v > 1e-12:
            fixed[(v, f)] = exact
        else:
            worst = max(worst, abs(exact - v) / v)
    kinds = Counter("log(7)" in f for _, f in fixed)
    print(f"list {w}: every formula evaluated with 60 digits; differing by more than 1e-12: {len(fixed)}"
          f" (with log(7): {kinds[True]}, others: {kinds[False]}); largest other difference {worst:.1e}")
    if w == "B":
        same("list B: the differing formulas all contain log(7)", kinds[False], 0)
        fixed_b = fixed
    else:
        same("list A: differing formulas", len(fixed), 0)


def cut(w, budget, mass=True):
    rows = [r for r in LIST[w] if r[1] <= budget and (mass or "_me" not in r[2])]
    return rows, [r[0] for r in rows]


def nearest(values, t):
    i = bisect_left(values, t)
    if i == 0:
        return 0
    if i == len(values) or t - values[i - 1] <= values[i] - t:
        return i - 1
    return i


def offset(values, t):
    return abs(values[nearest(values, t)] - t) / t


# ---------------------------------------------------------------- the four counts
u = {}
for r in tsv("lists/draws.tsv"):
    u.setdefault(int(r["seed"]), []).append(float(r["u"]))
draws = {n: [lo + v * (hi - lo) for v in u[seed]] for n, (w, seed, lo, hi, b) in PANELS.items()}
results = {n: table(f"results/{n}-draws.csv") for n in PANELS}
print("--- the counts, recomputed from lists and draws and compared with every row of the June tables")
hits = {}
for n, (w, seed, lo, hi, budgets) in PANELS.items():
    for b in budgets:
        rows, values = cut(w, b)
        june = [r for r in results[n] if int(r["budget"]) == b]
        best = offset(values, Q_RUN)
        differing = furthest = 0
        found = []
        for i, (t, r) in enumerate(zip(draws[n], june)):
            v, c, f, lab = rows[nearest(values, t)]
            furthest = max(furthest, abs(v - t))
            err = abs(v - t) / t
            hit = err <= best
            if hit:
                found.append((i + 1, c, f))
            if (t, v, c, lab, err, hit) != (float(r["sham_value"]), float(r["best_value"]), int(r["best_cost"]),
                                            r["best_expr"], float(r["rel_err"]), r["matches_or_beats_target"] == "true"):
                differing += 1
        hits[n, b] = found
        assert furthest < min(lo - 0.1, 1.1 - hi)     # no value outside 0.1..1.1 can be nearer
        same(f"{n}, budget {b}: draws matched as closely, rows that differ", (len(found), differing),
             ({("primary", 10): 5, ("primary", 16): 19, ("primary", 22): 24, ("wide", 10): 1, ("wide", 16): 15, ("wide", 22): 17,
               ("second-seed", 10): 5, ("second-seed", 16): 8, ("second-seed", 22): 8, ("list-B", 22): 9}[n, b], 0))
for n, (w, *_ ) in PANELS.items():
    ranks = table(f"results/{n}-ranks.csv")
    for b in sorted({int(r["budget"]) for r in ranks}):
        rows, values = cut(w, b)
        top = sorted(rows, key=lambda r: abs(r[0] - Q_RUN))[:25]     # the 25 nearest, then ordered as the runs did
        top.sort(key=lambda r: (abs(r[0] - Q_RUN) / Q_RUN, r[1], len(r[3]), r[3]))
        same(f"{n}, budget {b}: rows of the rank table that differ", sum(
            (r[0], r[1], r[3]) != (float(k["value"]), int(k["cost"]), k["expr"]) for r, k in zip(top, [k for k in ranks if int(k["budget"]) == b])), 0)
    first = rows[nearest(values, Q_RUN)]
    win = [r for r in rows if r[0] == first[0]]
    win = min(win, key=lambda r: (r[1], len(r[3]), r[3]))
    print(f"{n}: first in the table at budget {b}: stored label {win[3]!r}, formula {win[2]}, cost {win[1]}, value {win[0]}")
print("cheapest matched draw, primary:", min(hits["primary", 22], key=lambda h: h[1]))
same("draws matched when only formulas of cost 4 or less are allowed", sum(
    offset(cut("A", 4)[1], t) <= offset(cut("A", 4)[1], Q_RUN) for t in draws["primary"]), 0)
same("matched draws whose formula uses a mass ratio", sum("_me" in h[2] for n in PANELS for b in PANELS[n][4] for h in hits[n, b]), 0)
for n in ("primary", "wide", "second-seed"):
    for b in (10, 16, 22):
        rows, values = cut("A", b, mass=False)
        same(f"{n}, budget {b}, formulas with a mass ratio deleted", sum(offset(values, t) <= offset(values, Q_RUN) for t in draws[n]), len(hits[n, b]))
common = {h[0] for h in hits["second-seed", 22]} & {h[0] for h in hits["list-B", 22]}
same("draws matched in both lists with the second seed", len(common), 7)
same("wide draws below 1/3, which no three masses can reach", sum(t < 1 / 3 for t in draws["wide"]), 48)

def picked(w, budget):
    rows, values = cut(w, budget)
    return [values[nearest(values, t)] for t in draws["second-seed"]]


same("draws of the second seed with the same nearest value in both lists", sum(a == b for a, b in zip(picked("A", 22), picked("B", 22))), 719)
same("draws with the same nearest value in list B and in list B through cost 16", sum(a == b for a, b in zip(picked("B", 22), picked("B", 16))), 883)
print("--- list B with the correct logarithm of 7, and list B through cost 16")
rows = sorted((fixed_b.get((v, f), v), c) for v, c, f, lab in LIST["B"])
values = [r[0] for r in rows]
same("list B with log 7 = 1.945910149", sum(offset(values, t) <= offset(values, Q_RUN) for t in draws["list-B"]), 9)
b16 = cut("B", 16)[1]
same("list B up to cost 16, tau mass 1776.93", sum(offset(b16, t) <= offset(b16, Q_RUN) for t in draws["list-B"]), 9)
same("list B up to cost 16, tau mass 1776.86", sum(offset(b16, t) <= offset(b16, Q_OLD) for t in draws["list-B"]), 36)

# ---------------------------------------------------------------- old and new tau mass
print("--- the same draws and lists, other values of the ratio (budget 22)")
sens = {}
for name, value in [("m_tau 1776.93", Q_RUN), ("m_tau 1776.86", Q_OLD), ("rounded 0.6666612", Q_ROUNDED),
                    ("m_tau 1776.84", float(ratio("1776.84")[0])), ("m_tau 1777.02", float(ratio("1777.02")[0])), ("electron mass of 2026", q26)]:
    line = []
    for n, (w, *_ ) in PANELS.items():
        values = cut(w, 22)[1]
        line.append(sum(offset(values, t) <= offset(values, value) for t in draws[n]))
    sens[name] = line
    print(f"{name:24s} offset {offset(cut('A', 22)[1], value):.3e}   primary, wide, second seed, list B = {line}")
same("old tau mass", sens["m_tau 1776.86"], [45, 52, 39, 41])
same("rounded value", sens["rounded 0.6666612"], [40, 48, 35, 36])
same("electron mass of 2026", sens["electron mass of 2026"], [24, 17, 8, 9])

earlier = {"2026-05-20-own-list-to-cost-18-256-draws": "matches_or_beats_g", "2026-05-20-typed-value-256-draws": "matches_or_beats_target",
           "2026-05-21-typed-value-1024-draws": "matches_or_beats_target", "2026-05-21-list-B-to-cost-16-first-seed-draws": "matches_or_beats_target"}
flags = [[sum(r[k] == "true" for r in table(f"results-earlier/{n}.csv") if int(r["budget"]) == b) for b in (10, 16, 22)] for n, k in earlier.items()]
same("panels of May that are not used, matched draws at budgets 10, 16, 22", flags, [[2, 5, 6], [2, 5, 7], [8, 33, 40], [9, 36, 0]])

# ---------------------------------------------------------------- without random draws
print("--- share of the interval that is matched, without random draws")


def pieces(values, r, lo, hi):
    out, end = [], lo
    for v in values:
        a, b = max(v / (1 + r), end), min(v / (1 - r), hi)
        if b > a:
            out.append((a, b))
            end = b
    return out


def share(values, lo, hi, target=Q_RUN):
    return math.fsum(b - a for a, b in pieces(values, offset(values, target), lo, hi)) / (hi - lo)


va, vb = cut("A", 22)[1], cut("B", 22)[1]
cover = {}
for label, values in [("A", va), ("A without mass ratios", cut("A", 22, mass=False)[1]), ("B", vb), ("A or B", sorted(va + vb))]:
    for lo, hi in [(0.6, 0.73), (0.3, 0.95)]:
        cover[label, lo] = share(values, lo, hi)
        n1 = 1024 * cover[label, lo]
        print(f"list {label:22s} [{lo}, {hi}]: {100 * cover[label, lo]:.4f} %, expected in 1024 draws {n1:.1f} +- {math.sqrt(n1 * (1 - cover[label, lo])):.1f}")
both = cover["A", 0.6] + cover["B", 0.6] - cover["A or B", 0.6]
print(f"matched by both lists in [0.6, 0.73]: {100 * both:.4f} %, that is {100 * both / cover['A', 0.6]:.1f} % of what list A matches")
for b in (10, 16):
    print(f"list A, budget {b}: {100 * share(cut('A', b)[1], 0.6, 0.73):.3f} % narrow, {100 * share(cut('A', b)[1], 0.3, 0.95):.3f} % wide")
for tau in ("1776.84", "1776.86", "1776.93", "1777.02"):
    value = float(ratio(tau)[0])
    print(f"tau mass {tau}: list A {100 * share(va, .6, .73, value):.2f} % narrow, {100 * share(va, .3, .95, value):.2f} % wide; list B {100 * share(vb, .6, .73, value):.2f} % narrow")
same("shares of list A, per cent", (f"{100 * cover['A', 0.6]:.2f}", f"{100 * cover['A', 0.3]:.2f}"), ("1.65", "1.75"))

for w, values in (("A", va), ("B", vb)):
    away = [r for r in LIST[w] if abs(r[0] - 2 / 3) > 1e-12]
    r = min(away, key=lambda r: abs(r[0] - Q_RUN))
    print(f"list {w}: nearest value that is not 2/3: {r[0]} = {r[2]}, relative offset from Q {abs(r[0] - Q_RUN) / Q_RUN:.3e}; formulas for 2/3: {len(LIST[w]) - len(away)}")

# ---------------------------------------------------------------- stored labels
print("--- stored labels read by the usual rules of precedence")
import ast
NUM = {"pi": math.pi, "e": math.e, "gamma": 0.5772156649015329, "K_catalan": 0.915965594177219, "me": 1.0,
       "mp": 1836.15267343, "mmu": 206.7682827, "mtau": 3477.23, "alpha": 7.2973525693e-3}


def plain(node):
    if isinstance(node, ast.Constant):
        return float(node.value)
    if isinstance(node, ast.Name):
        return NUM[node.id]
    if isinstance(node, ast.UnaryOp):
        return -plain(node.operand)
    if isinstance(node, ast.Call):
        if node.func.id == "zeta":
            return math.pi**2 / 6
        return {"exp": math.exp, "log": math.log}[node.func.id](plain(node.args[0]))
    a, b = plain(node.left), plain(node.right)
    return {ast.Add: lambda: a + b, ast.Sub: lambda: a - b, ast.Mult: lambda: a * b, ast.Div: lambda: a / b, ast.Pow: lambda: a**b}[type(node.op)]()


def misleads(label, v, log7="1.9459101090932196"):          # log(7) as it was entered; "log(7)" reads it as the true logarithm
    try:
        return not abs(plain(ast.parse(label.replace("log(7)", log7).replace("^", "**"), mode="eval").body) - v) <= 1e-8
    except (ValueError, ZeroDivisionError, OverflowError):
        return True


ranked = [r for n in PANELS for r in table(f"results/{n}-ranks.csv")]
drawn = [r for n in PANELS for r in results[n]]
same("constants as entered: rows of the rank tables whose label does not give its value", (sum(misleads(r["expr"], float(r["value"])) for r in ranked), len(ranked)), (48, 250))
same("constants as entered: rows of the draw tables whose label does not give its value", (sum(misleads(r["best_expr"], float(r["best_value"])) for r in drawn), len(drawn)), (558, 10240))

# ---------------------------------------------------------------- fractions only
same("with the true log(7): rows of rank and draw tables", (sum(misleads(r["expr"], float(r["value"]), "log(7)") for r in ranked), sum(
    misleads(r["best_expr"], float(r["best_value"]), "log(7)") for r in drawn)), (48, 572))
same("constants as entered: rows of matched draws", sum(misleads(r["best_expr"], float(r["best_value"])) for r in drawn if r["matches_or_beats_target"] == "true"), 7)
print("--- a different and simpler test: fractions p/q below 1 with q up to 22, absolute distance")
frac = sorted({Fraction(p, k) for k in range(2, 23) for p in range(1, k)})
d = abs(float(q) - 2 / 3)
size = sum(min(float(f) + d, .73) - max(float(f) - d, .6) for f in frac if .6 - d < f < .73 + d) / .13
print(f"{len(frac)} fractions; share of [0.6, 0.73] within {d:.3e} of one of them: {100 * size:.4f} %, expected in 1024 draws {1024 * size:.2f}")
print("all comparisons passed")
