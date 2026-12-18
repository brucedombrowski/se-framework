# Checklist: systems engineering method review

What a review of the framework as a systems engineering method checks, how,
and which parts a command does for you. Start the next method review here,
and update this file when it ends.

- **Last run:** 2026-11-23, [record](../2026-11-23-method.md) (#122).
- **Scope:** the framework as a whole against the six handbooks of
  [`phases/README.md`](../../../phases/README.md) (NASA, DoD, FAA, FHWA,
  MITRE, SEBoK): the V stages, the technical management processes, the V
  pairing, departures from common practice, and whether a new adopter can
  run a project from `README.md`.

## 1. Run the automated checks first

```sh
scripts/consistency-check.py method      # the V model against the files; exit 0 = pass
scripts/getting-started-check.sh         # README's Getting Started commands, and a toy project
scripts/consistency-check-test.sh        # seeded defects, then the checks on this repository
scripts/getting-started-check-test.sh    # seeded defects, then the check on this repository
scripts/review-checks.sh                 # every review check, these included
```

Both test suites follow the `*-test.sh` naming, so `scripts/review-checks.sh`
runs them with the others. `scripts/review-checks.sh method getting-started`
runs the two checks alone.

| Check | Finding class it holds | Needs |
|---|---|---|
| `method` | A row of the stage or process table in `phases/README.md` that names a file that is missing or titled otherwise, or says "Placeholder" for a stage that has a file, or a stage file in no row. A NASA process number in no row or two, or "N with a file and M named placeholders" that is not the count. A Left or Right stage in no row of the V pairings, on the wrong side, "Both placeholders" said of a stage that has a file (or not said of two that have none), or two paired stages with files that do not link each other. A stage or process with no row in the handbook cross-reference, or "Empty cells, N of M" that is not the count. A "Placeholders ..." sentence in `README.md` that does not list the placeholders the index lists | `python3` 3.8+ |
| `getting-started` | A command in the README's Getting Started section (an inline code span that starts with `scripts/` or `./scripts/`) that does not exit 0 in a temporary copy of the repository, or `bootstrap-labels.sh` that does not ask for six labels; or, in a toy project (one source file, two requirements, one risk), a step of `ver.sh`, `ver.sh --check`, `risk.sh`, `risk.sh --check` or `svd.sh` that fails, or a `ver.sh` that does not fail when the anchored string is removed, or a `risk.sh` that does not fail on a control that is not a requirement | `bash`, `git`, `jq`, `python3`, `tar`; skipped without `jq` or `git` |

**Exceptions** for `method` are in [`docs/consistency-allow.tsv`](../../consistency-allow.tsv),
check name `method`. None at the last run. A row that suppresses nothing fails
the check.

**When a check fails on a branch:** fix the file or the table so they agree.
Add an exception only for a deliberate case, with its reason.

## 2. What still needs a reader

A command compares names and runs commands. It cannot say whether a stage is
missing for the right reasons. Each of these was done by reading in the last
review:

1. **Re-read the sources.** Fetch the handbooks at the URLs in
   [`docs/citation-sources.tsv`](../../citation-sources.tsv) into a temporary
   directory, confirm the SHA-256 (`scripts/citation-check.py --online`), and
   read the sections you cite. The last review re-read the NASA and DoD
   headings by hand; FHWA, MITRE and SEBoK were taken from the citations
   review. The FAA manual has no publisher copy.
2. **Coverage.** For each stage and process: has the framework a file, part
   of one, or a placeholder? For a placeholder, write what a minimal useful
   version would need, with the handbook section. Section 4 of the last record
   has the matrix to update.
3. **Departures.** Where the framework does something the handbooks do not
   (requirements from standards and not from needs, three verification
   methods, a traceability matrix called verification), is it justified and
   is the reason written down? "Not covered" is not a justification.
4. **What a status word says.** Read the words the generated documents use
   (PASS, OPEN, DELETED) against what the tool establishes. The last review
   found a PASS that means "a string was found".
5. **The pairing, in both directions.** For each pair on the V: is it stated
   in both stage files, and can a tool find a break? Is there a way from the
   far end (code, a release) back to the start (a need, a standard)? The last
   review found the backward direction unchecked.
6. **Walk a toy project, as a person.** Start from `README.md` in an empty
   directory with only this repository to hand. Log every point where you had
   to guess: where the scripts are, what the arguments are, what an agent is,
   where a template is, which stage may be skipped. `getting-started-check.sh`
   keeps the commands honest; it does not read the prose, and it does not walk
   the steps that are not commands (the standards register, the viewer, the
   agent).
7. **Read the templates and scripts nobody has opened.** The last review read
   in full the files the consistency review had sampled; the record's section 8
   lists them. Keep the list of files read in full, and read the ones not on
   it.
8. **Prior findings.** Re-check each earlier finding that touches the method
   (R3-21, R3-22, R3-26, R3-36, R2-15 at the last run) and say where it
   stands. Do not repeat it.
9. **A viewer or a page: run it.** A smoke test that loads the page does not
   click every control or run with storage blocked. Probe what a user does.

## 3. Method, step by step

1. Run section 1. A failure is a finding with a fix.
2. Read this checklist's section 2 against the tree, one item at a time,
   and write findings as `ID, severity, file:line, handbook cite, evidence,
   fix or flag, status`. Every opinion cites a handbook section or a
   `file:line`.
3. **Fix** a mechanical gap (a cross-link, a pairing statement, a command
   that does not run). **Flag** a method or design choice, as a numbered
   question with a recommendation.
4. For each finding class a command could find, extend `consistency-check.py`
   (structure of the index) or `getting-started-check.sh` (what a new project
   runs), seed a defect for it in the test, and add a row to the table in
   section 1.
5. If a sentence that cites a standard was edited, re-read the source and run
   `scripts/citation-check.py --update --verified DATE`.
6. Write the record in `docs/reviews/`, list it and this checklist in
   [`docs/reviews/README.md`](../README.md), add a CHANGELOG entry, and run
   `scripts/review-checks.sh`.

## 4. Data this review keeps

| Data | Where |
|---|---|
| Handbook sources, revisions and checksums | [`docs/citation-sources.tsv`](../../citation-sources.tsv) |
| The cross-reference of stages and processes to the handbooks | [`phases/README.md`](../../../phases/README.md) (held by `method`) |
| The coverage matrix, the findings and the new-adopter log | [`2026-11-23-method.md`](../2026-11-23-method.md) |
| Files read in full, by review | the records' "How the files were read" tables |
