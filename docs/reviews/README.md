# Reviews

Dated records of the reviews of this repository, the checklists they work
from, and the checks they left behind.

## Run every review check

```sh
scripts/review-checks.sh
```

One command, exit 0 when everything passes. It runs every test suite, the
linters and parsers, the link check and the generated-file check. Run it
before merging: a check that passes on `main` and fails on a branch is a
regression. `scripts/review-checks.sh --list` says what each check does, and
[`checklists/scripts.md`](checklists/scripts.md) says what each one needs
installed. A check whose tool is missing is skipped and named in the output.

The convention: a check that a review adds is a script under `scripts/`
with a `scripts/<name>-test.sh` beside it, and that test ends by running the
check on this repository. `review-checks.sh` runs every `*-test.sh`, so a new
check joins the run by following the naming.

## Checks added by reviews

| Check | Run alone | What fails it | Added by |
|---|---|---|---|
| Script and repository lint | `scripts/review-lint.py` | Broken relative links or anchors; file-fed loops that drop a last line; usage text cut by line number; scripts with no usage or exit codes, or no test; an Action pinned to more than one ref | [2026-11-22 scripts](2026-11-22-scripts.md) (#117) |
| Consistency | `scripts/consistency-check.py` | A numbered phase, `notes` for `note`, "engineer" for the human or a vendor name in framework guidance; a field, value, column, label or knob that the prose documents and the script does not read, or the reverse; a stage file, script, template, record or checklist that its index does not list; an overview that does not name a stage with a file; a path in the CHANGELOG's Unreleased section that is not in the tree. Exceptions, each with a reason, are in [`docs/consistency-allow.tsv`](../consistency-allow.tsv) | [2026-11-22 consistency](2026-11-22-consistency.md) (#119) |
| Citations | `scripts/citation-check.py` | A standards citation that is new, edited, unverified or gone; a standard with no source row; a revision the sources file does not list; a wrong Access cell; a standard that is not open made normative | [2026-11-22 citations](2026-11-22-citations.md) (#118) |
| Dogfood: keywords, records, policy, fixtures | `scripts/review-lint.py keywords` (or `records`, `policy`, `fixtures`) | A "shall" or "must" in `phases/` that is not in ALL CAPS, or a requirement whose keyword is missing, lowercase or at odds with its priority; a decision memorandum without its four sections, a risk whose memorandum is missing, a requirement id or risk id lost since an earlier commit, a usage review out of form; a loop-policy value outside its `Allowed:` line, or a knob the contract names and the file lacks; an example IPv4, e-mail or MAC address that is not a reserved documentation value | [2026-11-22 dogfood](2026-11-22-dogfood.md) (#120) |
| Loop audit, online | `scripts/loop-audit.py --since DATE` | A breach of the agent contract in the GitHub record: a merge with no 🎙 approval by number, an issue the Dev Lead closed, a closing keyword in a pull request, a dispatch out of form or unclaimed, more agents than the cap. Not in the default run: it reads GitHub through `gh api` (read-only). `--data DIR` audits a saved copy offline. `REVIEW` lines need a reader | same |
| Sensitivity | `scripts/sensitivity-check.py` | A home path with a user name, an email address outside the example domains, the owning account's name, an agent session link, an internal host name, a private address, a PDF Author that is not a role; any of the private patterns, when the pattern file is there (it is never committed; [`scripts/sensitive-patterns.example`](../../scripts/sensitive-patterns.example) is the template); any of these in a file on the Pages include list. Exceptions, each with a count and a reason, are in [`docs/sensitivity-allow.tsv`](../sensitivity-allow.tsv) | [2026-11-22 sensitivity](2026-11-22-sensitivity.md) (#121) |
| Method | `scripts/consistency-check.py method` | A stage or process table row that names a missing or differently titled file, or a placeholder that has a file; a NASA process number not in exactly one row, or a wrong "N with a file" count; a stage missing from or misplaced in the V pairings, "Both placeholders" said wrongly, or two paired stages that do not link each other; a stage or process missing from the handbook cross-reference, or a wrong "Empty cells" count; a README placeholders sentence that disagrees with the index | [2026-11-23 method](2026-11-23-method.md) (#122) |
| Getting Started | `scripts/getting-started-check.sh` | A command in the README's Getting Started section that does not exit 0 in a temporary copy of the repository; a toy project that cannot go down the chain (`ver.sh`, `risk.sh`, `svd.sh`), or whose chain does not fail when its anchor or control is removed. Skipped without `jq` or `git` | same |
| Citation sources, online | `scripts/citation-check.py --online` | A source whose SHA-256 no longer matches. Not in the default run: it needs the network and fetches about 80 MB. A source that cannot be reached is skipped | same |

## Records

| Date | Topic | Issue |
|---|---|---|
| 2026-11-21 | [Documentation review](2026-11-21-documentation-review.md): every `.md` file, for accuracy | #84 |
| 2026-11-22 | [Script review](2026-11-22-scripts.md): every script and test, for technical correctness | #117 |
| 2026-11-22 | [Citation review](2026-11-22-citations.md): every standards citation, against its source | #118 |
| 2026-11-22 | [Consistency review](2026-11-22-consistency.md): the framework against itself, after the V-model restructure | #119 |
| 2026-11-22 | [Dogfood review](2026-11-22-dogfood.md): the repository against its own rules, and the loop against its contract | #120 |
| 2026-11-22 | [Sensitivity review](2026-11-22-sensitivity.md): the current tree for content that must not be published, and readiness to publish | #121 |
| 2026-11-23 | [Method review](2026-11-23-method.md): the framework as a systems engineering method, against six handbooks, and whether a new adopter can run a project with it | #122 |

## Checklists

One per review topic: what is checked, how, which parts are automated and
which still need a reader. A review starts from its checklist and updates it.

| Topic | Checklist |
|---|---|
| Scripts and tests | [`checklists/scripts.md`](checklists/scripts.md) |
| Citations | [`checklists/citations.md`](checklists/citations.md) |
| Consistency | [`checklists/consistency.md`](checklists/consistency.md) |
| Dogfood | [`checklists/dogfood.md`](checklists/dogfood.md) |
| Sensitivity and pre-publication | [`checklists/sensitivity.md`](checklists/sensitivity.md) |
| Systems engineering method | [`checklists/method.md`](checklists/method.md) |

## Adding a check

When a review finds a class of problem that a command can find, the check is
committed, not thrown away: extend [`scripts/review-lint.py`](../../scripts/review-lint.py),
[`scripts/consistency-check.py`](../../scripts/consistency-check.py),
[`scripts/sensitivity-check.py`](../../scripts/sensitivity-check.py)
or the script's own `*-test.sh`, wire it into
[`scripts/review-checks.sh`](../../scripts/review-checks.sh), seed a defect
for it in [`scripts/review-checks-test.sh`](../../scripts/review-checks-test.sh),
and add a row to the topic's checklist.
