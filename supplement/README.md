# Supplement to "The Koide ratio in a bounded search of simple formulas: a test with 1,024 random comparison values", version 3

Oldřich Dvořák, December 2026. Text, tables and programs: CC BY 4.0. Contact: research@oldrich.me

## Redo the numbers of the paper
Python 3.9 or later is enough, no further packages. In this folder:

    sha256sum -c SHA256SUMS
    python3 programs/recount.py             (a few seconds)
    python3 programs/recount_rebuilt.py     (a few seconds more)

`recount.py` computes the Koide ratio and its error, evaluates all formulas between 0.1 and 1.1 with 60 digits, finds the nearest value for each of the 1024 random targets of each panel, and compares every row with the tables of June. It prints the counts for the older tau mass, the exact shares, the first ranked label and formula at budget 22 for each panel, and counts of misleading labels. Run both programs with assertions enabled (not with `python -O`). Both end with "all comparisons passed" on success. A failed comparison can stop the run with DIFFERENT or AssertionError.

## Why a part of the lists is enough
Grammar A holds 3,234,940 expressions, Grammar B 2,461,035. For a target in 0.3 to 0.95 only the nearest value counts, and it never lies farther than 0.01 away. Expressions below 0.1 or above 1.1 can therefore not win. `lists/` holds all expressions in between: 25,047 of Grammar A and 23,809 of Grammar B. `list-A-counts.tsv` and `list-B-counts.tsv` give the numbers for the complete lists. The complete Grammar A list is a separate file of the record, `grammar-a-full-list.tar.gz`.

## Files
| file | content |
|---|---|
| `SETTINGS.tsv` | list, value of Q, budgets, interval, number of targets and seed of every panel |
| `lists/list-A-0.1-to-1.1.tsv`, `lists/list-B-0.1-to-1.1.tsv` | cost, value (double precision), formula written out with all brackets, text stored by the engine |
| `lists/draws.tsv` | the random numbers u of both seeds; a target is low + u x (high - low) |
| `results/` | tables of the four panels of June 2026, unchanged: `*-ranks.csv` the 25 nearest expressions to Q per budget, `*-draws.csv` the best expression for every target |
| `results-earlier/` | the draw tables of four panels of May 2026 that the paper does not use, unchanged |
| `other-constants.tsv` | the 40 other constants that were run on Grammar A |
| `rebuilt/` | Grammar A generated again through cost 16 (`baseline`), the same after deletion of every expression with a mass ratio (`deleted`), and generated without these three atoms (`re-enumerated`): all values, rank tables and draw tables at budgets 10, 15 and 16 |
| `DECISIONS.tsv` | the choices behind the numbers, when they were made and what had been seen by then |
| `programs/` | see below |

## Reading the tables
- "sham" is a random target. `rel_err` is |value - target| / target. `matches_or_beats_target` is true if it is at most the relative error of the best match to Q at the same budget. In one table of May the last column is called `matches_or_beats_g` and means the same.
- `expr`, `best_expr` and the column `stored_label` are texts written by the engine. They leave out the brackets around the factors of a product: `(1)-(5/3) * 5 + 4` stands for ((1 - 5/3) x 5) + 4 = 2/3. With the constants as entered, the missing brackets prevent the printed expressions from reproducing the stored values in 48 of 250 rank rows and 558 of 10,240 draw rows. We count an absolute difference greater than 10^-8 or an undefined real expression. Using the correct log(7) adds 14 further draw rows in Grammar B. Use the column `formula`.
- `family`, `sibling_or_trash` and `classification` are automatic labels of the engine without meaning for the result. The name of the target in the table of Grammar B says "c20_from_c16"; the table belongs to the list completed to cost 20.
- Names in the formulas: `alpha` = 1/137.035999084 (entered as 0.0072973525693 in Grammar B), `mp_me` = 1836.15267343, `mmu_me` = 206.7682827, `mtau_me` = 3477.23, `zeta2` = pi^2/6, `gamma` Euler's constant, `catalan` Catalan's constant; `x^(-2)` is a power.
- Grammar B was generated with log(7) = 1.9459101090932196; the right value is 1.9459101490553132. 52 values between 0.1 and 1.1 are touched. Evaluated again with the right value, the kept expressions still give 9. The list was not generated anew with the correction.
- The random numbers come from Julia's MersenneTwister; `programs/draws.jl` writes them again (Julia 1.12.6).

## Programs
| program | purpose |
|---|---|
| `recount.py`, `recount_rebuilt.py`, `formulas.py` | see above |
| `generate_list.jl` | the engine: generates Grammar A, A without mass ratios, or B up to a chosen cost |
| `draws.jl` | the random numbers |
| `read_full_list.jl` | reads the complete Grammar A list and writes the two tables of `lists/` for it, and all positive values for `other_constants.py`; about 12 GB of memory. The folder for the output must exist: `mkdir -p out && julia programs/read_full_list.jl grammar-a-cost-21.jls out A` |
| `other_constants.py` | checks the 40 best relative errors and the 36 shares in `other-constants.tsv` against the complete list, from the output of `read_full_list.jl`. The counts out of 256 are results of May 2026; the program does not calculate them again |

Generating a list: `julia -t 24 -O3 --check-bounds=no programs/generate_list.jl A 13 out.tsv` takes a few minutes and gives the rows of `rebuilt/baseline/values.tsv` up to cost 13, byte for byte; A0 gives those of `rebuilt/re-enumerated/values.tsv` in the same way. For B the rows between 0.1 and 1.1 agree with `lists/list-B-0.1-to-1.1.tsv` up to cost 13. Cost 16 took about one and a half hours for the last level alone, cost 21 several days. The pruning works per thread, so use 24 threads to get the same list.

## Against version 2
This archive replaces the two archives of version 2. The result tables are the same bytes. Left out are run logs, working notes, launch scripts, a script that tested something else (fractions with denominators up to 22), a summary that named a wrong log, and files that repeat others. The engine is reduced to the part that generates the lists. New are the written-out formulas, the part of Grammar B, the table of other constants, the table of decisions and the recount programs.
