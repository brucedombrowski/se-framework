# Consistency review, 2026-11-22

Review record for issue #119 (deep review 3 of 6): the framework checked
against itself after the V-model restructure (#62), the split of
configuration management (#95) and the merge waves.

- **Baseline:** `main` at `32c7f0d`. Line numbers below are as of that commit.
  The branch was then rebased onto `9c3e562` (the script review, #127).
- **Result:** 36 findings: 1 high, 14 medium, 21 low. 19 are fixed in this
  PR. 17 are judgment calls, listed for the owner in section 6 and not
  changed.
- **Reviewer:** AI agent (Dev Lead worker). Not yet reviewed by the human.
- **Prior records:** [2026-11-21 documentation review](2026-11-21-documentation-review.md)
  (#84), [2026-11-22 citations](2026-11-22-citations.md) (#118) and
  [2026-11-22 scripts](2026-11-22-scripts.md) (#117). Section 7 says where
  the earlier consistency findings stand. Findings those records already
  carry are not repeated here.
- **New in this review:** one check script with four checks, its test, an
  exceptions file and a checklist. Section 8 lists them.

## 1. Scope and method

**Question:** does each file say the same thing as the files it describes or
depends on?

| Area | Compared |
|---|---|
| Structure | `phases/lifecycle/*`, `phases/cross-cutting/*`, `phases/README.md`, the README summaries and tables, `docs/DI-SE-001-process-overview` (`.tex` and PDF) |
| Terminology | Numbered phases and old paths, `note` and `notes`, stage names, human and AI terms (#81), vendor-neutral terms (#80) |
| Schemas | REQ fields, RISK fields and values, the VER table, issue labels, source-register columns, `deployments.toml`, loop-policy knobs: the prose against what the scripts read and accept |
| References | Relative links and anchors, section references, file names in prose |
| CHANGELOG | `[Unreleased]` against the tree |
| Guidance | Rules stated in two files |
| Case studies | Both Terms tables against every file; the plan, runbook, runtime document and scripts against each other; the case studies against the framework |

**How the files were read.**

| Files | How |
|---|---|
| `README.md`, `phases/README.md`, the eight phase files, `docs/agent-contract.md`, `docs/loop-policy.toml`, `docs/DI-SE-001-process-overview.tex` and the PDF text, `docs/REQ-2026-001.json`, `RISK-2026-001.json` and `.md`, `VER-2026-001.md`, `DM-2026-001.md`, `DM-2026-002.md`, `docs/pre-publication-rule.md`, `docs/reviews/*`, `site/*`, `CHANGELOG.md`, `scripts/ver.sh`, `risk.sh`, `bootstrap-labels.sh` | In full |
| `case-studies/`: both READMEs, both `PLAN.md`, the runbook, `LLAMA-CPP-RUNTIME.md`, both PowerShell scripts | In full, by a second agent session working from a written brief |
| `templates/requirements-source-register.md`, `software-version-description.md`, `ver-check-ci-workflow.md`, `requirements-viewer.md`, `analyst-dashboard-ingestion.md`, `deployments.example.toml`, `gitignore-base`, the desk-instruction `.tex`, the corpus `build.sh` | In full, by a third session |
| `templates/svd-release-workflow.md`, `charter-enforcement.md`, `bug-reporter.md`, both corpus READMEs | Read with lines over 300 to 520 characters cut |
| `templates/reproducible-sbom-and-dependency-policy.md`, `headless-html-smoke-test.md`, `local-llm-endpoint.md`, `synthetic-fixtures-for-cui-projects.md`, `requirements-viewer.html`, `requirements-viewer-smoke-test.py`; `scripts/svd.sh`, `clause-hash.py`, `oscal-clause-hash.py`; the chat template | **Sampled, not read in full:** headings, cross-references, "Maps to" sections, argument parsing and field handling, and the terminology searches |
| Corpus `.tsv` and `.txt` data | Headers only |

The issue asks for every file to be read. The sampled rows above fall short
of that, and the next review should read them (the checklist says so).

**Checks run.** `scripts/review-lint.py links` (from #117) for links and
anchors: no finding. The four new checks of section 8, written during the
review and run until the tree passed. Two behaviours were confirmed by
running the script on a synthetic document (R3-20, R3-26).

**Fix rule.** A mechanical, unambiguous inconsistency is fixed. Where two
files disagree and either could be the one that is right, or the fix changes
a rule, a schema or a script, it is a judgment call (section 6).

**Not edited:** the logic of any existing script (the script review, #117,
ran in parallel), `docs/agent-contract.md`, `docs/loop-policy.toml`, and the
`REQ`, `RISK`, `VER` and `DM` files.

## 2. Environment

Everything ran on the owner's machine (rule 6). Nothing ran on GitHub Actions.

| | |
|---|---|
| System | macOS 26.6.2, arm64 |
| bash | 3.2.57 (`/bin/bash`) |
| Python | 3.14.0, and 3.9.6 (`/usr/bin/python3`) for the new check |
| jq, git | 1.7.1, 2.54.0 |
| pdfTeX | 1.40.29 (TeX Live 2026), to rebuild the overview PDF |
| pdftotext | 26.09.0 (poppler), for the PDF text |
| shellcheck | 0.11.0 |
| Network | Three public sources fetched to re-verify edited citations: RFC 2119 and RFC 8174 from rfc-editor.org (checksums match `docs/citation-sources.tsv`) and MIL-STD-498 from EverySpec (about 14 MB). They were written to a temporary directory outside the repository |

No container was used, and nothing was installed.

## 3. Findings fixed in this PR

| ID | Severity | File:line | Evidence | Fix | Status |
|---|---|---|---|---|---|
| R3-01 | medium | `docs/DI-SE-001-process-overview.tex:99,103,108-110` and the PDF | The overview was not updated for #95. Transition is written in the grey italic that the legend defines as "named in `phases/README.md`, no content yet"; it has had a file since #95. Technical Data Management is missing from the cross-cutting band, and the band gives "git + issues" to configuration management | Transition is set in the style of a stage that exists. The band has four processes; issues move to Technical data management. PDF rebuilt with the same pdfTeX, still one page; the page was looked at | fixed |
| R3-02 | medium | `README.md:23,29` | "creates the issue labels Configuration Management depends on" and "labels that Configuration Management queries against". The label scheme and the audit queries moved to `phases/cross-cutting/technical-data-management.md` in #95 | Both name Technical Data Management | fixed |
| R3-03 | medium | `templates/requirements-viewer.md:25,99,109,111` | Four statements that the review lands in, or is queried by, "the Configuration Management interaction log". Same cause as R3-02 | Technical Data Management, including the "Maps to" heading | fixed |
| R3-04 | medium | `phases/lifecycle/verification.md:28-31` | The Output Format table has five columns (no Standard) and "Inspection". `scripts/ver.sh:128` writes six columns and the method as the REQ document has it, as the sample 20 lines below shows | One table with the header `ver.sh` writes, saying what each column holds | fixed |
| R3-05 | low | `phases/lifecycle/requirements.md:26` | "rationale and notes prose". The field is `note` (`:121,131`), and `notes` is only a fallback in the viewer | "`note` prose". The sentence cites BCP 14, so its register rows were re-verified against RFC 2119 and RFC 8174 | fixed |
| R3-06 | medium | `README.md:18-23` | The repository map has no row for `docs/` or `site/`, and does not name `build-site.sh`, `corpus-fetch.sh`, `extract-gguf-from-ollama.sh`, `citation-check.py`, `deployments.example.toml`, the desk-instruction PDF, or the viewer's example and smoke test. Prior finding C-12, never applied | Rows for `docs/` and `site/`; every script and template named | fixed |
| R3-07 | low | `README.md:34` | A blank line between steps 5 and 6 of Getting Started splits one numbered list in two | Removed | fixed |
| R3-08 | low | `phases/cross-cutting/risk.md:98-103` | The list of what makes `risk.sh` refuse a register omits two checks it makes: a risk with no `id` (`risk.sh:68`) and `controls` that is not a list (`:81`) | Both added | fixed |
| R3-09 | low | `templates/ver-check-ci-workflow.md:17` | The Role cell lists four causes of failure. `ver.sh` has seven (`verification.md:62-69,81-86`) | The three missing ones added. The stale "`--check` is getting stricter" at `:81` was fixed by #127 | fixed |
| R3-10 | low | `templates/requirements-source-register.md:9` | "an engineer reading the in-force copy" (#81). Prior finding P-04 | "an author" | fixed |
| R3-11 | low | `case-studies/windows-laptop-dev-stack/LLAMA-CPP-RUNTIME.md:404` | "(Track B)". #91 gave each case study one track; this was the last reference | Names the airgapped USB case study | fixed |
| R3-12 | low | `case-studies/windows-laptop-dev-stack/PLAN.md:327` | "the corporate network". The Terms table and `PLAN.md:13,130,336` say "Company network" | "Company network" | fixed |
| R3-13 | medium | `case-studies/windows-laptop-dev-stack/PHASE-0-WINDOWS-BOOTSTRAP.md:326` | Open assumption 5: "If the 14B model behaves the same way ... the model choice has to be reopened." `:248` of the same file says it was tested, has the fault, and works with the replacement chat template, and that the owner confirmed the pick | States what is known (§9.5, §9.9) and what is still open: Windows and Tier 3 hardware | fixed |
| R3-14 | low | `case-studies/windows-laptop-dev-stack/PHASE-0-WINDOWS-BOOTSTRAP.md:73` | "`start-llama-server.ps1` (the launch line from §5.1, nothing else)". `:306` and the script say it checks three hashes first. Prior finding P-19 | "(checks three hashes, then the launch line from §5.1)" | fixed |
| R3-15 | low | `case-studies/airgapped-usb-dev-stack/PLAN.md:58` | "the `/task` and `/needs-update` commands described below". They are not in this file; `:36` defers to the laptop plan | "(laptop plan §5)" | fixed |
| R3-16 | low | `CHANGELOG.md:715` | No `[Unreleased]` comparison link, though the format the file follows has one and `phases/lifecycle/transition.md:16` makes "update comparison links" a release step | Link added (`v0.1.0...HEAD`) | fixed |
| R3-17 | low | `phases/README.md:195-196` | "Requirements, verification, configuration management and risk have all six." Eight of the sixteen rows have all six sources; the sentence names four | Counts the eight | fixed |
| R3-18 | low | `phases/lifecycle/requirements.md:144`; `phases/lifecycle/verification.md:65` | "A requirement with neither `evidence` nor `status: "open"` is a defect." `deleted` is a third valid state (`requirements.md:262-266`). Prior finding P-30 | "neither `open` nor `deleted`" in both | fixed |
| R3-19 | low | `templates/local-llm-endpoint.md:24,109` | "rollback is one environment variable" against `:39`, "Rolling back needs **both** variables". Prior finding C-10 | "two environment variables" in both places | fixed |

## 4. Findings flagged for the owner

Not changed. Section 6 turns them into questions.

| ID | Severity | File:line | Evidence | Flag | Status |
|---|---|---|---|---|---|
| R3-20 | high | `phases/cross-cutting/risk.md:105-107,109-112`; `scripts/risk.sh:60,107-108` | "renumber or remove a requirement and the register fails". Since requirement IDs became permanent (`requirements.md:216-230`), a removed requirement stays in the REQ document with `status: "deleted"`, so its id still exists. Run on a synthetic pair: a risk whose only control is a deleted requirement validates, the view shows the control with no mark, and "Open with no control in effect" is 0. The register's main guarantee does not hold for the documented way of removing a requirement | Q1 | applied (#119 answer 1) |
| R3-21 | medium | `README.md:128-134,147,149`; `docs/DI-SE-001-process-overview.tex:127-131` | The Traceability Model and Artifacts table name `BibTeX`, `Attestation`, `Test case`, `mapping.json` and `PROCESS.md`. No phase defines them, no template produces them, and the repository has none. Prior finding C-11, never applied | Q2 | applied (#119 answer 2) |
| R3-22 | medium | `README.md:20` | "purpose, inputs, process, output format, quality criteria, and governing standards for each". Configuration management and technical data management have no Inputs, Process, Output Format or Quality Criteria. Transition has no Output Format or Quality Criteria. Implementation has no Output Format. Configuration management heads its table "Standards Alignment"; the others say "Standards" | Q3 | applied (#119 answer 3) |
| R3-23 | medium | `phases/cross-cutting/configuration-management.md:26` | "Update CHANGELOG.md with every commit". `docs/agent-contract.md` exempts usage reviews and direct knob edits ("no CHANGELOG entry"), and the repository's practice is one entry per pull request | Q4 | applied (#119 answer 4) |
| R3-24 | low | `CHANGELOG.md:10,176,576,599,634,703` | `[Unreleased]` has three "### Changed" and two "### Fixed" headings; the format has one of each per version. One entry still says the charter ban fragment was "syntax-checked but not run", against the template's record of a run. Prior finding C-14, which had two "Fixed" headings | Q5 | applied (#119 answer 5) |
| R3-25 | medium | `templates/software-version-description.md:133`; `templates/svd-release-workflow.md:154` | Both are headed "Maps to Configuration Management". The SVD and the release workflow belong to Transition since #95 (`phases/lifecycle/transition.md:21-28`), and each body names Transition first | Q6 | applied (#119 answer 6) |
| R3-26 | medium | `phases/lifecycle/requirements.md:76-77,213-214,296`; `templates/requirements-viewer.md:18,22,76-83`; `scripts/ver.sh:137` | The REQ schema has loose ends. (a) `priority` and `verification` have no field-table row and no list of values; `ver.sh` accepts any text (run: `"verification": "by guessing"` passes). (b) "A REQ document without them is still a valid Requirements artifact" against the criterion that every requirement has evidence or is open or deleted; prior finding P-06. (c) The viewer reads a `rationale` field that the phase file mentions (`:25`) and does not define. (d) The viewer document omits `deleted_in` and `superseded_by`, and calls the verdicts "OK / Issue / Discuss" where the stored values are `accept` / `issue` / `question` | Q7 | applied (#119 answer 7) |
| R3-27 | medium | `templates/charter-enforcement.md:5,113`; `phases/cross-cutting/configuration-management.md:43` | The template says a charter item is "outside every change class ... not a change request". The change-class table puts "any change to this table or to the project charter" in class Major, decided by the control board | Q8 | applied (#119 answer 8) |
| R3-28 | medium | `case-studies/windows-laptop-dev-stack/PHASE-0-WINDOWS-BOOTSTRAP.md:301,343,345`; `PLAN.md:103,408-414`; `README.md:35`; `case-studies/airgapped-usb-dev-stack/PLAN.md:186,233,403-406` | Roadmap phases do not agree. The runbook calls its Step 8 scripts and `assemble-usb.ps1` "Phase 1" and LoRA "Phase 2+"; the plan has Phase 1 as the script library, Phase 2 as the reference corpus, and no phase for either. The plan calls audit tooling "Phase 0+" and then "not placed in a phase yet". The airgapped plan says "No phases are planned" and keeps "Phase 0 deliverable", "Phase 3" and "Phase 4", whose numbers mean something else in the laptop plan | Q9 | applied (#119 answer 9) |
| R3-29 | medium | `case-studies/windows-laptop-dev-stack/README.md:32-38`; `PLAN.md:20,275`; `PHASE-0-WINDOWS-BOOTSTRAP.md:277` | The case study does not use the framework's own artifacts or words. It calls `PLAN.md` "the structured-requirements capture" (the framework's is `REQ-YYYY-NNN` JSON), keeps decisions "embedded in `PLAN.md`" (not `DM-YYYY-NNN`), labels blocked work `agent-blocked` (the framework's label is `needs-input`), maps nothing to Transition, Risk Management or Technical Data Management, and ends "Configuration management. This commit is the entry point." | Q10 | applied (#119 answer 10) |
| R3-30 | low | `case-studies/airgapped-usb-dev-stack/PLAN.md:98,268,276`; `case-studies/windows-laptop-dev-stack/PLAN.md:234,420`; `LLAMA-CPP-RUNTIME.md:291-292,575`; `PHASE-0-WINDOWS-BOOTSTRAP.md:5,30` | Facts that differ between files: a "3B fallback" in the airgapped plan against the runtime document's exclusion of the 3B on licence; "NVIDIA preferred for CUDA" against "Vulkan is the default"; the risk statement names the 32B model where the baseline is 14B; "8 GB VRAM" against "6-8 GB"; "48 layers" against "49 offloadable layers"; a VPN in the connectivity list against "a VPN is not always required"; the bootstrap USB "can be removed after Step 1" though Step 4 installs from it | Q11 | marked unconfirmed in place (#119 answer 11; values wait on #129) |
| R3-31 | low | `case-studies/windows-laptop-dev-stack/PLAN.md:46,54,113,327,379`; `README.md:13` | One person is "engineer", "developer", "user" and "human" within the plan, and the Terms table defines Company as "the engineer's employer" (#81). The check added here covers framework guidance only, on purpose | Q11 | marked unconfirmed in place (#119 answer 11; values wait on #129) |
| R3-32 | low | `docs/loop-policy.toml:45,93` | "Changes: steps 3 (Capacity) and 4 (Pick)" for `pacing.mode`, and "Changes: steps 5 and 7" for `model_policy.inline_max_commands`. The contract's step 4 does not name `pacing.mode`, and its step 5 does not name `inline_max_commands`. Every other "Changes:" comment matches | Q12 | applied (#119 answer 12) |
| R3-33 | low | `templates/gitignore-base:111-112` | A section headed "Claude Code" that ignores `.claude/` (#80). This repository commits `.claude/settings.json`, which the agent contract relies on | Q13 | applied (#119 answer 13) |
| R3-34 | low | `templates/headless-html-smoke-test.md:123`; `templates/local-llm-endpoint.md:17,271`; `templates/analyst-dashboard-ingestion.md`; `phases/lifecycle/requirements.md:104`; `templates/requirements-source-register.md:291-296` | Small unevenness. "Why it fits the framework" and a bare "Maps to" where the other templates say "Maps to <stage>", and one template with neither. "Tier 3 node", a case-study term, undefined in a template. The evidence example anchors `.github/workflows/security.yml`; the SBOM template names the workflow `supply-chain.yml`. The real worked example shows `-` in `key_id` and `title_hmac` where the columns are defined as empty, and `clause-hash.py --register` would read `-` as a key id | Q14 | applied (#119 answer 14) |
| R3-35 | low | `docs/RISK-2026-001.json` (RISK-1); `phases/cross-cutting/risk.md:78,80`; `docs/DM-2026-002.md` | RISK-1 is `closed` with `response: accept`, and was closed by removing its cause, which the vocabulary calls avoid. DM-2026-002 gives the rule ("`response` stays `accept`: that is how the risk was handled while it was open"). The phase file does not, so the rule lives in one memorandum | Q15 | applied (#119 answer 15) |
| R3-36 | low | `templates/requirements-viewer-example.json:2`; `site/include.txt:18`; `docs/REQ-2026-001.json` | Two documents carry the id `REQ-2026-001`: the repository's own requirements (`docs/REQ-2026-001.json`, "Agent Loop Requirements Specification") and the viewer's synthetic example, which the public site publishes as `requirements/REQ-2026-001.json`. The example says it is synthetic, but a document id names one document | Q16 | applied (#119 answer 16) |

## 5. Counts

| | high | medium | low | Total |
|---|---|---|---|---|
| Fixed | 0 | 6 | 13 | 19 |
| Flagged | 1 | 8 | 8 | 17 |
| **Total** | **1** | **14** | **21** | **36** |

| Class | Fixed | Flagged |
|---|---|---|
| Stage ownership after #95 and #62 | R3-01, R3-02, R3-03 | R3-25 |
| Schema in prose against script | R3-04, R3-08, R3-09, R3-18 | R3-20, R3-26, R3-32 |
| Terminology | R3-05, R3-10, R3-11, R3-12 | R3-31, R3-33 |
| Index and tables against files | R3-06, R3-07, R3-17 | R3-21, R3-22, R3-36 |
| CHANGELOG | R3-16 | R3-24 |
| Contradictory guidance | R3-19 | R3-23, R3-27, R3-35 |
| Case studies | R3-13, R3-14, R3-15 | R3-28, R3-29, R3-30 |
| Template form | | R3-34 |

## 6. Judgment calls for the owner

One batched list. Each has a recommendation; none is applied.

1. **A deleted requirement still counts as a control (R3-20, high).**
   `risk.sh` treats a control whose requirement is `deleted` as present and
   in effect. Recommend: `risk.sh` fails on a control that is a deleted
   requirement, unless the risk is `closed`, and `risk.md` says so in place
   of "renumber or remove". This repository's own closed RISK-1 would still
   pass. It is a change to a script's behaviour, so it was left for a
   decision.
2. **Artifacts the README names and nothing defines (R3-21).** `BibTeX`,
   `Attestation`, `Test case`, `mapping.json` and `PROCESS.md` in the
   Traceability Model and the Artifacts table, and two of them in the
   overview. Recommend: remove the rows and boxes that nothing produces, so
   the model shows the chain the scripts keep (standard, REQ, source line,
   VER, with DM and RISK beside it). The alternative is to define them.
3. **Phase files do not share one set of sections (R3-22).** Recommend:
   soften the README sentence to what is true of every file (purpose,
   process or practice, standards, agent role), and bring the three short
   files up to the full set when they are next edited. The alternative is to
   add the missing sections now.
4. **"Update CHANGELOG.md with every commit" (R3-23).** Recommend: "with
   every change that reaches `main` through a pull request", which is the
   practice and matches the contract's two exemptions.
5. **CHANGELOG headings (R3-24).** Recommend: merge the three "Changed" and
   two "Fixed" blocks under `[Unreleased]` into one each when 0.2.0 is cut,
   not before, because every open pull request edits this section. Correct
   the "syntax-checked but not run" entry at the same time.
6. **Where the SVD templates map (R3-25).** Recommend: head both "Maps to
   Transition and Configuration Management".
7. **REQ schema loose ends (R3-26).** Recommend: (a) add `priority`
   (`mandatory`, `recommended`, `optional`) and `verification` (`inspection`,
   `test`, `analysis`) to the field table and have `ver.sh` reject anything
   else; (b) reword "still a valid Requirements artifact" to "still readable,
   but it does not meet the quality criteria"; (c) either add `rationale` to
   the schema as an optional field or drop it from the viewer; (d) add the
   two deletion fields and the verdict mapping to the viewer document.
8. **Charter and change classes (R3-27).** Recommend: keep the change-class
   table (a charter change is Major, decided by the board) and reword the
   template: a charter item cannot be changed by a change request of a lower
   class, only by a new decision memorandum approved as Major.
9. **Case-study roadmap phases (R3-28).** Recommend: make `PLAN.md` §9 the
   one list, and have the runbook and the README cite it by name. In the
   airgapped stub, replace the phase numbers with "not planned".
10. **The case study against the framework (R3-29).** The worked example does
    not produce a REQ, a DM, a VER or a RISK file, and uses `agent-blocked`
    where the framework says `needs-input`. Recommend: say so in the
    case-study README (it predates those artifacts), map `agent-blocked` to
    `needs-input` in the Terms table, and file the conversion (REQ JSON, one
    DM for the runtime choice, a risk register from §10) as its own issue.
11. **Case-study facts and actor words (R3-30, R3-31).** Recommend: one
    cleanup issue for the listed mismatches. Each needs the owner's
    knowledge of which value is right. For the actor words, "the human" for
    the role and "the owner" for the person, as the Terms table already has.
12. **Two "Changes:" comments in the loop policy (R3-32).** Recommend:
    correct the two comments to the steps that name the knob (`pacing.mode`:
    step 3; `inline_max_commands`: step 7). A comment edit, but the file is
    the loop's policy, so it was not touched.
13. **"Claude Code" in `gitignore-base` (R3-33).** Recommend: head the
    section "AI agent tool state" and ignore only local settings files, so a
    project can commit a shared permission file as this one does.
14. **Template form (R3-34).** Recommend: give every template a "Maps to
    <stage>" heading, define or drop "Tier 3 node", use `supply-chain.yml`
    in the evidence example, and blank the two `-` cells.
15. **`response` of a closed risk (R3-35).** Recommend: put DM-2026-002's
    rule in `risk.md` as one sentence: `response` is the response chosen
    while the risk was open, and the reference says what closed it.
16. **Two documents called `REQ-2026-001` (R3-36).** Recommend: give the
    viewer's synthetic example an id that cannot be a real one (for example
    `REQ-0000-001`), and rename its published path and the viewer's default
    to match. It touches the viewer, its smoke test, `site/include.txt` and
    the landing page, so it was left for a decision.

## 7. Earlier consistency findings, re-checked

From the [2026-11-21 record](2026-11-21-documentation-review.md), section 3.2
and the consistency rows of section 4.

| Earlier finding | Now | Where |
|---|---|---|
| C-01 broken links to the SBOM template | Fixed. `review-lint.py links` finds nothing | |
| C-02 duplicate section numbers, C-03 missing §5.6, C-04 two tracks, C-05 to C-08 in `PLAN.md` | Fixed by #91. Not seen again | |
| C-09 runbook cites §1.5; Step 8 phase | The reference is fixed. The phase is still wrong | R3-28 |
| C-10 "one environment variable" | Was still there | R3-19, fixed |
| C-11 undefined artifacts in the README | Still there | R3-21 |
| C-12 repository map omits `docs/` and a script | Was still there | R3-06, fixed |
| C-13 links to private repositories | Still there. Needs owner, unchanged | |
| C-14 changelog headings and one entry | Still there, and grown | R3-24 |
| C-15 "engineer", C-16 vendor file name | Fixed in the files then in scope | |
| P-04 "engineer" in the source-register template | Was still there | R3-10, fixed |
| P-06 "still a valid artifact" | Still there | R3-26 |
| P-14 "five phases" in the overview | Fixed by #62. The overview then fell behind #95 | R3-01, fixed |
| P-17 "`--check` is getting stricter" | Fixed by #127 | |
| P-19 "the launch line, nothing else" | Was still there | R3-14, fixed |
| P-23, P-24, P-26, P-28 corpus and register wording | Not seen again in the files read in full; the corpus READMEs were read with long lines cut | |
| P-30 `deleted` as a third state | Was still there | R3-18, fixed |

Passed to other reviews, not counted here: the CHANGELOG still names source
projects and a team acronym in entries from before the de-identification
passes (sensitive-content review); `templates/charter-enforcement.md:87`
pins `actions/checkout@v4` where the other templates use `@v7` (the `pins`
check of #117 reports it).

## 8. What this review leaves behind

| Artifact | What it is |
|---|---|
| [`scripts/consistency-check.py`](../../scripts/consistency-check.py) | Four checks. `terms`: retired words have not come back. `schema`: the fields, values, columns, labels and knobs the prose documents are the ones the scripts read. `index`: the indexes, the README map, the overview and the reviews README list what exists. `changelog`: every path `[Unreleased]` names is in the tree. Standard library only, no network |
| [`scripts/consistency-check-test.sh`](../../scripts/consistency-check-test.sh) | 81 assertions. Each test copies the repository to a temp directory, seeds one inconsistency and expects the check to name it. The last one runs the check on this repository, so `scripts/review-checks.sh` (and the plain `scripts/*-test.sh` loop) runs it before a merge |
| [`docs/consistency-allow.tsv`](../consistency-allow.tsv) | The exceptions, each with its reason: history that keeps old names, the case studies' own roadmap phases, the viewer's `notes` fallback, the wire API named in one template, and paths the CHANGELOG names that were removed or belong to an adopting project. A row that suppresses nothing fails the check |
| [`checklists/consistency.md`](checklists/consistency.md) | What a consistency review checks, which parts the command does, and the ten parts that still need a reader |

**Not added, on purpose:** a link and anchor checker. `scripts/review-lint.py
links`, from the script review, already does it.

**Finding classes now held by a command:** R3-01 (a stage or process with a
file that the overview does not name), R3-04, R3-05, R3-06, R3-10, R3-11, the
label half of R3-02, and any return of the numbered phases. The first run of
`schema` found no field, value, column, label or knob out of step; those
parts hold the line from here.

**Still manual:** everything in section 2 of the checklist. In particular the
check does not know which stage owns a topic (R3-02, R3-03, R3-25), what a
script does with a field it reads (R3-20, R3-26), or whether two prose
statements contradict each other (R3-23, R3-27).
