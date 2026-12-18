# Checklist: consistency review

What a review of the framework's consistency with itself checks, how, and
which parts a command does for you. Start the next consistency review here,
and update this file when it ends.

- **Last run:** 2026-11-22, [record](../2026-11-22-consistency.md) (#119).
- **Scope:** `README.md`, `CHANGELOG.md`, `phases/`, `templates/`, `docs/`
  (the overview `.tex` and PDF, the agent contract, the loop policy, the
  repository's own REQ, VER, RISK and DM files), `case-studies/`, `site/`,
  and the scripts as far as the prose describes what they read and write.

## 1. Run the automated checks first

```sh
scripts/consistency-check.py             # all four checks; exit 0 = pass
scripts/consistency-check.py terms       # one check
scripts/consistency-check-test.sh        # the tests, then the check on this repository
scripts/review-checks.sh                 # every review check, this one included
```

`scripts/consistency-check-test.sh` follows the `*-test.sh` naming, so
`scripts/review-checks.sh` runs it with the other suites. The link and anchor
check is `scripts/review-lint.py links`, from the script review (#117); this
review did not add a second one.

| Check | Finding class it holds | Needs |
|---|---|---|
| `terms` | A numbered phase or an old `phases/0N-` path outside history. `notes` for the `note` field. "Engineer" for the human in `README.md`, `phases/`, `templates/` and the overview. An AI vendor or product name in the same files. "Track A" / "Track B" in a case study | `python3` |
| `schema` | A REQ or RISK field that the phase file documents and the script does not read, or the reverse. A rating, response or status that `risk.sh` accepts and `risk.md` does not list, or the reverse. A VER table header in `verification.md` that is not the one `ver.sh` writes. A label that `bootstrap-labels.sh` creates and the label table or the README step does not list, or the reverse. A source-register column the template documents differently from the corpus build, or that a clause-hash script reads undocumented. A table in the example `deployments.toml` that `svd.sh` does not read. A loop-policy knob the contract does not name, or a knob the contract names that the policy file does not have | `python3` |
| `index` | A file under `phases/lifecycle/` or `phases/cross-cutting/` that `phases/README.md` or `README.md` does not link under its title, or that the overview (`.tex`, and the PDF when `pdftotext` is installed) does not name. A stale "N with a file" count. An overview version that is not the README's. A top-level directory with no repository-map row. A script or template `README.md` does not name. A review record or checklist `docs/reviews/README.md` does not list. A Terms-table term its case study never uses | `python3`; `pdftotext` for the PDF part |
| `changelog` | A path named in the `[Unreleased]` section that is not in the repository and is not listed as removed or renamed | `python3` |
| `links` (from #117) | A relative link to a missing file, or an anchor that matches no heading | `python3` |

**Exceptions** are in [`docs/consistency-allow.tsv`](../../consistency-allow.tsv):
check, path, pattern, reason. Read every row at the start of a review and
ask whether its reason still holds. A row that suppresses nothing fails the
check, so the file does not collect dead rows.

**When the check fails on a branch:** fix the text, or the script, so the two
agree. Add an exception only for a deliberate case, with its reason.

## 2. What still needs a reader

The check compares names and lists. It does not read meaning. Each of these
was done by reading in the last review:

1. **Read every file in scope**, the phase files first. For each claim one
   file makes about another (a script's behaviour, a section's content, a
   count, a status), open the other file.
2. **Phases against each other and the README.** The README summaries, the
   V diagram and the tables in `phases/README.md`, the counts ("12 of 96",
   "at least four sources"), the sections each phase file has.
3. **The overview, visually.** Rebuild the PDF (`pdflatex`, twice), check it
   is one page, and look at the page: the check finds a missing name, not a
   stage drawn in the placeholder style.
4. **Schemas, by behaviour.** Run the script on a small synthetic document
   for each rule the prose states ("fails when ..."). The check compares
   field names; it does not know what the script does with a field.
5. **Stage ownership after a split or a move.** Search the templates and the
   README for the old owner's name (for #95: "Configuration Management" near
   "label", "issue", "interaction log", "release", "SVD").
6. **Contradictions between files.** Two files that state a rule for the
   same thing: change classes and the charter, the changelog rule and the
   contract's exceptions, the label vocabulary of the framework and of a
   case study.
7. **The CHANGELOG.** Read `[Unreleased]` against the tree: does each entry
   describe what is there now, or say that it is history? Headings: one of
   each kind per version.
8. **Case studies.** The Terms table against every file. Roadmap phase
   numbers and names across `PLAN.md`, the runbook and the README. Facts that
   appear in two files (model, sizes, ports, paths, counts, status lines).
   What the scripts do against what the prose says they do.
9. **Human and AI terms (#81), vendor-neutral terms (#80).** The check covers
   "engineer" and a list of vendor names in framework guidance. "Developer",
   "user" and "operator" for the same actor, and a vendor name the list does
   not have, need a reader. `docs/agent-contract.md` names the tool this
   repository's own loop runs on; that is deliberate and out of the rule.
10. **Prior records.** Re-check the open consistency findings of the earlier
    records (section 7 of the last record) before reporting anything as new.

## 3. Limits of the check

- **Field names are found by pattern.** `schema` takes every `.name` in a
  line of a shell script as a field the script reads through `jq`, and every
  JSON key and first-cell backticked name in the phase file's Output Format
  section as documented. A field read another way, or documented in running
  prose only, is not seen.
- **It compares names, not rules.** That `risk.sh` reads `controls` says
  nothing about what it does with a control that is a deleted requirement
  (finding R3-20 of the last record).
- **`terms` knows the words it was given.** A new leftover needs a new rule.
- **`changelog` checks paths only**, in `[Unreleased]` only, and only those
  written in backticks from the repository root.
- **`index` checks that a name appears**, not where or how.

## 4. Open items carried to the next review

- The judgment calls in section 6 of the 2026-11-22 record that are still
  open.
- `docs/DI-SE-001-process-overview`: its Traceability box still shows
  `BibTeX` and `Attestation`, which no phase defines (R3-21).
- **Files the last review sampled and did not read in full** (its section
  1): four templates (the SBOM policy, the headless smoke test, the local LLM
  endpoint, the synthetic fixtures), the viewer's HTML and smoke test,
  `scripts/svd.sh`, `clause-hash.py` and `oscal-clause-hash.py`. Read these
  first.
- When a placeholder stage gets a file, `index` fails until `phases/README.md`,
  `README.md` and the overview name it. That is the intended ratchet.
