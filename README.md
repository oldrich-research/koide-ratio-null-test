# How often is a random number matched as closely as the Koide ratio?

The masses of the electron, muon and tau give a ratio within 3.3 millionths of 2/3. In a fixed list of 3,234,940 formulas, some formula comes as close to 24 of 1,024 random numbers (2.34 per cent). This describes the list and the measured value; it explains nothing about the masses and is no probability that the relation is an accident.

**The Koide ratio in a bounded search of simple formulas: a test with 1,024 random comparison values**
Oldřich Dvořák. Version 3, December 2026. Preprint, not peer-reviewed. [doi:10.5281/zenodo.25834710](https://doi.org/10.5281/zenodo.25834710) · all versions: [doi:10.5281/zenodo.20558710](https://doi.org/10.5281/zenodo.20558710)

## The numbers

| random numbers matched at least as closely | of 1,024 | with the older tau mass of 1776.86 MeV |
|---|---|---|
| numbers from [0.6, 0.73] | 24 | 45 |
| numbers from [0.3, 0.95] | 17 | 52 |
| [0.6, 0.73] with a second seed | 8 | 39 |
| a second, largely overlapping list | 9 | 41 |

Computed without random draws, 1.65 per cent of the narrow and 1.75 per cent of the wide interval are matched.

## What version 3 corrects

- The counts depend on the tau mass; both masses are now shown side by side. 52 of 1,024 misses our working limit of 5 per cent.
- We no longer call that limit predeclared: we cannot document it before our first panel. It was on record before the second seed and before the June change of the tau mass.
- The same list was also run on 40 other constants.
- A match by any formula of the list counts; it need not be as simple as 2/3. The old title said "attractor"; the test does not show that.
- The history of the second list and the first formula of the tables were wrong.

## Files

| path | content |
|---|---|
| `paper.pdf`, `latex-source.tar.gz` | the paper and its source |
| `supplement/` | lists, result tables, a table of decisions, programs that recompute every count: `python3 programs/recount.py`, then `python3 programs/recount_rebuilt.py` |
| [Zenodo record](https://doi.org/10.5281/zenodo.25834710) | the same, and the complete list of formulas as a separate file |

## How to cite

```bibtex
@misc{dvorak2026koide,
  author    = {Dvořák, Oldřich},
  title     = {The Koide ratio in a bounded search of simple formulas: a test with 1,024 random comparison values},
  note      = {Version 3, December 2026},
  year      = {2026},
  publisher = {Zenodo},
  doi       = {10.5281/zenodo.25834710},
  url       = {https://doi.org/10.5281/zenodo.25834710}
}
```

Large language models were used in the work and in drafting the text; the author directed it and is responsible for it (statement in the text). Text, tables and programs: [CC BY 4.0](LICENSE). Contact: research@oldrich.me · [all papers](https://research.oldrich.me/papers/)
