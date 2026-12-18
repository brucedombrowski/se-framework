# Verification

## Purpose

Produce verification documents that map each requirement to its implementation evidence, creating a complete traceability chain for auditors.

On the V ([`phases/README.md`](../README.md#v-pairings)) this stage is the right-side partner of [Requirements](requirements.md): it checks the requirements baseline, and a requirement that has no entry here is a defect.

## Inputs

- Requirements document (REQ-YYYY-NNN)
- Source code and configuration
- Test results

## Process

1. **Read requirements baseline** — load all REQ items
2. **Locate implementations** — for each requirement, find the source file, function, and line
3. **Record evidence in the REQ document** — an `evidence` anchor (file plus a fixed string) per implementation site, or `status: "open"` with a tracking issue ([Requirements, Evidence Anchors](requirements.md#evidence-anchors))
4. **Assign verification method** — confirm it matches the REQ-specified method
5. **Generate verification matrix** — `scripts/ver.sh docs/REQ-YYYY-NNN.json` writes the VER-YYYY-NNN document
6. **Human review** — the human verifies each anchor points at the code that enforces the requirement
7. **Commit** — REQ and generated VER together, as versioned artifacts
8. **Keep it current** — run `scripts/ver.sh --check docs/REQ-YYYY-NNN.json` in CI; [`templates/ver-check-ci-workflow.md`](../../templates/ver-check-ci-workflow.md) is a GitHub Actions workflow that does

## Output Format

Verification Document (VER-YYYY-NNN), one row per evidence anchor:

| Requirement | Standard | Evidence | File:Line | Method | Status |
|---|---|---|---|---|---|
| `id` | The requirement's `standard` and `section` | The anchor's `pattern` | The anchor's `file`, and the line the pattern was found on | `verification` | PASS, **OPEN**, DELETED or **FAIL** |

These are the columns [`scripts/ver.sh`](../../scripts/ver.sh) writes. The next section shows a generated matrix.

## Generating the Matrix

A hand-written matrix cannot meet the "current, not stale" criterion below. It
is correct on the commit that wrote it and wrong on the next one that moves a
line. So the matrix is generated, and the line numbers are looked up every time.

[`scripts/ver.sh`](../../scripts/ver.sh) (bash, `jq`, `grep`) reads the evidence
anchors from the REQ document, finds each one, and writes the matrix as
Markdown:

```sh
scripts/ver.sh docs/REQ-2026-001.json            # writes docs/VER-2026-001.md
scripts/ver.sh --check docs/REQ-2026-001.json    # exit 1 if the committed VER is out of date
```

Its output for a REQ document with two met requirements and one open one:

| Requirement | Standard | Evidence | File:Line | Method | Status |
|---|---|---|---|---|---|
| REQ-1.1 | NIST SP 800-53 Rev. 5 AU-3 | `"principal": principal` | `src/audit.py:3` | inspection | PASS |
|  | NIST SP 800-53 Rev. 5 AU-3 | `append_only(record)` | `src/audit.py:4` | inspection | PASS |
| REQ-1.2 | NIST SP 800-53 Rev. 5 SA-10; CM-3 | `scripts/inventory.sh --check` | `ci/checks.yml:2` | test | PASS |
| REQ-1.3 | NIST SP 800-53 Rev. 5 CM-3 | Practised, not yet enforced. | tracked in #9 | inspection | **OPEN** |

A requirement with several anchors gets one row per anchor. A summary table of
counts follows the matrix.

The generator exits 1, and leaves the committed matrix untouched, when:

| Condition | Meaning |
|-----------|---------|
| An anchor's `pattern` is not in its `file`, or the file is gone | The evidence was removed or renamed. Fix the code or the anchor |
| A requirement has no `evidence` and is neither `open` nor `deleted` | Orphaned requirement |
| A requirement is `open` with no `tracking` issue | A gap nobody owns |
| A requirement is `deleted` with no `deleted_in`, with `evidence` still listed, or with a `superseded_by` ID that is absent or itself deleted | An incomplete deletion record |
| Two requirements carry the same ID | A reused ID |
| A `priority` or `verification` that is not one of the listed values, or a requirement that is not `deleted` and lacks either | The matrix would print a method nobody defined ([Requirements, Output Format](requirements.md#output-format)) |
| With `--since REF`: an ID in the REQ document at commit `REF` is now absent, or was deleted and is live again | A reused or renumbered ID |

A requirement with `status: "deleted"` needs no evidence. It stays in the
matrix as a **DELETED** row that gives the baseline it was deleted in and the
IDs that supersede it, so a reader following an old trace finds the ID and
where its content went
([Requirements, Requirement IDs Are Permanent](requirements.md#requirement-ids-are-permanent)).

`--check` additionally exits 1 when a fresh run differs from the committed
file. Editing any anchored file can shift its lines and trip this. That is the
point: regenerate and commit the matrix in the same commit as the change.

An anchor whose `pattern` matches more than one line of its `file` is
ambiguous. The generator still writes the matrix, using the first match, and
prints a warning on stderr that names the requirement, the pattern, the match
count and the file. `--check` exits 1 on it, so CI rejects an anchor that
could drift onto the wrong line. Lengthen the pattern until it matches one
line.

What the generator does not establish:

- **That the anchor is the right evidence.** It proves the string is at that
  line, not that the line satisfies the requirement. That judgement is the
  human review in step 6.
- **That tagged code still meets its requirement.** An anchor is either a
  snippet of the code or a requirement tag in a comment beside it
  ([Requirements, Anchor Styles](requirements.md#anchor-styles)). A snippet
  anchor fails when the code is rewritten. A tag survives the rewrite and
  still reports PASS, so a project that uses tags adopts the review rule that
  whoever edits tagged code confirms the requirement still holds. Which style
  a project uses, and why, is recorded in a decision memorandum
  ([Decision Documentation](../cross-cutting/decisions.md)).
- **Orphaned evidence.** Every row is derived from a REQ entry, so evidence
  with no requirement cannot appear in a generated matrix at all.

`scripts/ver-test.sh` exercises each failure condition against a synthetic
project. Pattern extracted from a private source project, 2026.

## Traceability Chain

```
Standard → REQ-X.Y → Source:Line → Test/Inspection → VER entry
```

Every requirement SHALL have a verification entry: one row per evidence anchor, a single **OPEN** row naming its tracking issue, or a single **DELETED** row. Orphaned requirements (in REQ but not VER) or orphaned evidence (in VER but not REQ) are defects.

## Revision Changes

Evidence is evidence against a particular text. When a governing document is
revised, or its owner issues a working version (the last release plus approved
change notices), do not re-point the trace at the new revision and carry on.
Before any verification evidence is written against it:

1. **Diff the source register** against the new document, clause by clause.
   Each registered clause comes back `same`, `CHANGED`, `absent`, or `pending`.
2. **Read every clause that is not `same`.** A `CHANGED` clause has either new
   words or a reused number; the title tells you which (for a marked source,
   whose title is not stored, the diff says so from the title's fingerprint).
3. **Record a renumbering map** for anything that moved, and keep it for as
   long as anyone is still quoting the older revision:
   `Rev C 4.2.6 -> Rev D 4.3.1.1 (Relay Link Communication); Rev D 4.2.6 is a different clause`.
   Cite the in-force number; map the other first.
4. **Regenerate REQ**, then re-examine the VER entries of every requirement
   whose source row changed. Existing PASS entries for those requirements are
   stale until re-examined.

Evidence against a provisional requirement (one whose source row has no text
fingerprint) is itself provisional and is marked so in the Status column. See
[`templates/requirements-source-register.md`](../../templates/requirements-source-register.md).

## Quality Criteria

- Every requirement from REQ has a corresponding VER entry (MIL-STD-498)
- File paths and line numbers are current, not stale (the project's reading of NIST SP 800-53 SA-11, which asks for evidence that the tests were run) — enforced by `scripts/ver.sh --check`, not by review
- Open requirements name a tracking issue
- Every VER entry was written against the revision in force; the source-register diff was run, and every non-`same` clause read, before evidence was written against a newer revision
- Code excerpts match actual source
- Verification method matches REQ specification

## Agent Role

**Documentation Agent** (generates) + **Review Agent** (validates)

## Standards

- MIL-STD-498 5.5, 5.9.3: traceability (paragraphs read in the standard on 2026-11-22)
- NIST SP 800-53 SA-11: Developer Testing and Evaluation. That the evidence stays current is the project's reading, not the control's wording
- ISO/IEC/IEEE 29148: Requirements traceability verification (paywalled; informative only)
