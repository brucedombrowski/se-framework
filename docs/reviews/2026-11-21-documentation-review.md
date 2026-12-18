# Documentation review, 2026-11-21

Review record for issue #84: every `.md` file on `main` checked in depth for
accuracy. This is the baseline for the next review cycle.

- **Baseline:** `main` at `74b0985`. All line numbers below are as of that commit.
- **Result:** 90 findings. 45 are on `main` (4 fixed in this PR, 29 waiting on an
  open PR, 12 for the owner). 45 are in the new text of open PRs (reported only).
- **Reviewer:** AI agent (Dev Lead worker). Not yet reviewed by the human.
- **Paths since renamed:** the `phases/NN-*.md` files cited below moved in the
  V-model restructure (#62). The record keeps the paths and line numbers of
  its baseline; the old-to-new table is in
  [`phases/README.md`](../../phases/README.md#old-paths).

## 1. Scope and method

**In scope:** the 16 `.md` files on `main` outside `.claude/`. `CHANGELOG.md`
history entries were read for accuracy only and not rewritten. Two scripts
(`scripts/bootstrap-labels.sh`, `scripts/extract-gguf-from-ollama.sh`) and
`docs/DI-SE-001-process-overview.tex` were read to check the claims the `.md`
files make about them.

**Also scanned, report only:** the added lines of all 32 open PRs.

**Five checks on every file:**

| Class | What was checked |
|---|---|
| Fact | Standard numbers, titles, sections, dates, tool names and versions, against primary sources online where they could be reached |
| Consistency | Phase count, section numbering, cross-references, every relative link, README tables against the files present, terminology (human / AI, vendor-neutral, generic organization terms) |
| Script claim | Flags, exit codes, filenames and output described in prose, against the code on `main` |
| Stale | "Not yet run", version pins, dated status lines |
| Sensitive | Employer-identifying, CUI-like or personal content that PR #86 does not cover. Listed by file, line and category only; the text is not quoted |

**Edit rule:** a file is edited here only if no open PR touches it. Three
`.md` files qualify: `templates/charter-enforcement.md`,
`templates/headless-html-smoke-test.md` and
`templates/synthetic-fixtures-for-cui-projects.md`. Every other finding names
the PR that has to land first.

**Status values:** *fixed here*; *pending #N* (apply after that PR merges, or
fold into it); *needs owner* (a decision, not a correction); *report only*
(inside an open PR).

## 2. Files reviewed

| File | Verdict |
|---|---|
| `README.md` | Findings pending #88, #89 and the 12 other PRs that edit it (F-02, F-03, F-05, C-11 to C-13, C-15, C-16) |
| `CHANGELOG.md` | History not rewritten. One mismatch with the file it describes (C-14). Entry for this review added |
| `phases/01-requirements.md` | Findings pending #89 and the #24 / #27 stacks (F-05, C-15) |
| `phases/02-implementation.md` | Accurate apart from terminology, pending #88 and #89 (C-15, C-16) |
| `phases/03-decision-documentation.md` | Accurate apart from terminology, pending #89 (C-15). See F-01 for a better MIL-STD-498 paragraph to cite |
| `phases/04-verification.md` | Findings pending the #27 stack (F-01, F-05, C-15) |
| `phases/05-version-control.md` | Findings pending #31 and #39 (F-15); one needs owner (F-04) |
| `case-studies/airgapped-dev-stack/README.md` | Findings pending #55, #75, #86 (C-03, T-01); needs owner (X-02) |
| `case-studies/airgapped-dev-stack/PLAN.md` | Most findings of any file. Pending #55, #75, #86; several need owner (C-03, C-04, X-01 to X-03) |
| `case-studies/airgapped-dev-stack/PHASE-0-WINDOWS-BOOTSTRAP.md` | Findings pending #55, #75, #86 (F-09, F-10, C-09, T-02); needs owner (X-03) |
| `templates/analyst-dashboard-ingestion.md` | Accurate as a pattern. Needs owner on project names #86 leaves (X-04) |
| `templates/bug-reporter.md` | Accurate as a pattern. Needs owner (X-01, X-04) |
| `templates/charter-enforcement.md` | Accurate. Broken link pending #31 (C-01). Needs owner (T-04, X-04, X-05) |
| `templates/headless-html-smoke-test.md` | **Fixed here** (F-16, C-17). Needs owner (X-01, X-04) |
| `templates/local-llm-endpoint.md` | Findings pending #55 (F-11, C-10, T-05); needs owner (X-04) |
| `templates/synthetic-fixtures-for-cui-projects.md` | **Fixed here** (F-17, C-18). Needs owner (X-01) |

Relative links: every one on `main` resolves except the three in C-01.
Script claims: none wrong on `main`. The label list in `README.md:29` and
`phases/05-version-control.md:43-50` matches `bootstrap-labels.sh`, and the
provenance fields in `templates/local-llm-endpoint.md:74` match
`extract-gguf-from-ollama.sh`.

## 3. Findings on `main`

### 3.1 Facts and citations

| ID | File:line | Finding | Fix | Status |
|---|---|---|---|---|
| F-01 | `phases/04-verification.md:53`; `docs/DI-SE-001-process-overview.tex:146` | "MIL-STD-498 A.5.19: Traceability" does not exist. Appendix A is the list of acronyms and 5.19 is "Other activities". | Cite 5.5 (requirements), 5.9.3 and 5.11.3 (qualification test traceability). The full set is 5.4.2, 5.5, 5.6.2, 5.9.3, 5.11.3, 5.13.4. For Phase 3, 4.2.6 "Recording rationale" is the paragraph that asks for decision records. | pending #27 stack; `.tex` in the #62 sweep |
| F-02 | `README.md:90` | AU-3 is titled "Audit Logging". AU-3 is "Content of Audit Records"; AU-2 is "Event Logging". The `.tex` has it right. | Use the real title. | pending README PRs |
| F-03 | `README.md:88` | SA-11 is "Developer Testing and Evaluation" (as `phases/02` has it), not "Developer Testing". | Use the full title. | pending README PRs |
| F-04 | `phases/05-version-control.md:92` | CM-8 is "System Component Inventory". A version-numbering scheme is not an inventory. | Map semantic versioning to CM-2 (Baseline Configuration), or drop the row. | needs owner |
| F-05 | `README.md:76`; `phases/01-requirements.md:60,72`; `phases/04-verification.md:55` | "IEEE 29148" is ISO/IEC/IEEE 29148:2018. | Use the full designation once per file. | pending #24 / #27 stacks |
| F-06 | `README.md:77`; `phases/03-decision-documentation.md:55`; `phases/04-verification.md:42` | MIL-STD-498 was cancelled on 27 May 1998. The docs cite it as a current standard. | Say it is cited as a cancelled but still-used reference, or cite ISO/IEC/IEEE 12207 beside it. | needs owner |
| F-07 | `PLAN.md:70,229` | "Qwen2.5 — Apache 2.0" is not true of every size: Qwen2.5-72B is under the Qwen license. Line 229 offers the 72B as a tier, against §2.6's own rule. | Scope line 70 to the sizes used; flag or remove the 72B. | pending #55 / #75 / #86 |
| F-08 | `PLAN.md:71` | "DeepSeek-Coder, DeepSeek-V3 — MIT" may hold for the code only. | Check each model card and state the weights' licence. | pending #55 / #75 / #86 |
| F-09 | `PLAN.md:138`; `PHASE-0-WINDOWS-BOOTSTRAP.md:184,267` | `sst/opencode` is now `anomalyco/opencode`. | Update the three references. | pending #55 / #75 |
| F-10 | `PHASE-0-WINDOWS-BOOTSTRAP.md:167-181,204-210` | The opencode config is not opencode's schema: the file is `opencode.json`, the provider block has a different shape, and `workspace` / `audit_log` are not documented keys. | #75 replaces the provider block with a tested one. Remove the second block. | pending #75 |
| F-11 | `templates/local-llm-endpoint.md:58-60` | "Will change its default port in a future release" is now past: the switch to 9931 merged on 2026-10-09 (llama.cpp#30159). | Say current builds default to 9931. The advice to pass `--port` stands. | pending #55 |
| F-12 | `PLAN.md:183,231,253` | Llama 4 and Qwen3 are written as future releases ("expected 2026"). Both predate the plan's date. | Reword as released, or drop the forecast. | pending #55 / #75 / #86 |
| F-13 | `PLAN.md:88-89` | The quotation from the agency's software release policy is real, but the paragraph it comes from governs contributions to third-party projects; the default release licence is the agency's own open source agreement. The agency's software engineering requirement on open source was folded into another requirement in later handbook versions. | Cite the paragraph; say where the OSI requirement applies; cite the current requirement. | pending #86 |
| F-14 | `phases/05-version-control.md:27` | The Keep a Changelog category list omits "Deprecated". | Add it. | pending #31 / #39 |
| F-15 | `PLAN.md:162`; `PHASE-0-WINDOWS-BOOTSTRAP.md:14` | The 14B Q4_K_M size is given as ~8.5 GB; the registry listing is about 9.0 GB. | Check and correct. | pending #55 / #75 |
| F-16 | `templates/headless-html-smoke-test.md:119` | `bypassCSP=True` is the JavaScript spelling. The Python API takes `bypass_csp`. | Corrected. | **fixed here** |
| F-17 | `templates/synthetic-fixtures-for-cui-projects.md:45` | RFC 7042 was obsoleted by RFC 9542. The MAC range is unchanged. | Cites RFC 9542. | **fixed here** |

### 3.2 Internal consistency

| ID | File:line | Finding | Fix | Status |
|---|---|---|---|---|
| C-01 | `templates/charter-enforcement.md:30,191,197` | Links to `reproducible-sbom-and-dependency-policy.md`, which is only on PR #31's branch. The only broken links on `main`. | Merge #31. | pending #31 |
| C-02 | `PLAN.md:188,259,591,605` | Two sections numbered 4.4, with different third bullets, and two numbered 8. | Delete the first 4.4; renumber the roadmap to 9 and shift the rest. | pending #55 / #75 / #86 |
| C-03 | `PLAN.md:28,30,75,88,96,156`; case-study `README.md:13` | Seven references to §5.6 (the anonymizer). §5 ends at 5.5. The section the whole CUI argument rests on is not in the document. | Write §5.6 or remove the references. | needs owner |
| C-04 | `PLAN.md:15,26,129` against `:310` | §1, §1.5 and §3 describe a network-airgapped live-Linux USB. §6 says the primary track is a Windows laptop that is permanently online and "not network-airgapped". | Rewrite §1 to §3 around the two tracks. | needs owner |
| C-05 | `PLAN.md:373` against `:596-601` | §6.1 says there is no `bootstrap-online.sh` at runtime. §8 lists it, with `go-offline.sh` and `reconnect-and-push.sh`. | Align §8 with §6.1. | pending #55 / #75 / #86 |
| C-06 | `PLAN.md:310` against `:313` | Track A's install steps "are in" the Phase 0 runbook, then "will be authored once Phase 0 lands". | Drop the second sentence. | pending #55 / #75 / #86 |
| C-07 | `PLAN.md:609-610,642` | Roadmap Phase 0 is a normal laptop, not USB, with the 32B model, and points at `PHASE-0-LOCAL-VALIDATION.md`. The file that exists is `PHASE-0-WINDOWS-BOOTSTRAP.md`: Tier 3, from USB, 14B. | Rewrite the Phase 0 bullet and fix the filename. | pending #55 / #75 / #86 |
| C-08 | `PLAN.md:455,502,525` against `:229,237,311` | "Mac mini" in §7, "Mac Studio" in §4.5. "Generic laptop" in §6.5, "not a managed laptop" in §6. | Pick one of each. | pending #55 / #75 / #86 |
| C-09 | `PHASE-0-WINDOWS-BOOTSTRAP.md:25,244-248` | Cites `PLAN.md` §1.5 for the data airgap; that is §6. Step 8 is headed a Phase 1 deliverable and then says Phase 0 delivers it. | Fix the reference; pick one phase. | pending #55 / #75 / #86 |
| C-10 | `templates/local-llm-endpoint.md:24,107` against `:39` | "Rollback is one environment variable", then "rolling back needs both variables". | Say two. | pending #55 |
| C-11 | `README.md:99,109,111,113` | `PROCESS.md`, `mapping.json`, "BibTeX" and "Attestation" appear in the artifact table and diagram. No phase defines them. Decision memoranda are "LaTeX" only, while `charter-enforcement.md:187` cites a Markdown one. | Remove the undefined rows or define them. #39 settles Markdown. | pending README PRs, #39 |
| C-12 | `README.md:18-23` | The repository map omits `docs/` and `scripts/extract-gguf-from-ollama.sh`. | Add both. | pending README PRs |
| C-13 | `README.md:12-14,141` | Three links go to private repositories, and this repository is private too. The README says the framework is "intended to be lifted into other projects". | Decide the audience; unlink or publish. | needs owner |
| C-14 | `CHANGELOG.md:17,55,78` | Says the charter ban fragment was "syntax-checked but not run"; the template (`:191`) records a run on 2026-11-21. Two `### Fixed` headings under Unreleased. | Correct the entry and merge the headings at the next release. | needs owner |
| C-15 | `README.md:117`; `phases/01:19`, `02:19`, `03:19`, `04:20` | "Engineer" for the human actor. | PR #89 fixes all five, and the `.tex`. | pending #89 |
| C-16 | `README.md:48`; `phases/02-implementation.md:10` | A vendor's instruction-file name in framework guidance. These are the only two. | PR #88 fixes both. | pending #88 |
| C-17 | `templates/headless-html-smoke-test.md:30,104,110-112,124` | The prose described a fuller script than the one embedded: "~110 lines" (about 50), output lines the script does not print, and "inspection" in the prose against "test" in the table. Exit code 2 (skipped) was not mentioned beside "fail CI on non-zero". | Aligned; exit codes stated. | **fixed here** |
| C-18 | `templates/synthetic-fixtures-for-cui-projects.md:105-108` | Rule 4 justified an unscoped diff by a commit message and an issue body, then said a diff cannot see a commit message. | Gives the reason that holds (docstrings across files). | **fixed here** |

### 3.3 Claims about scripts

None on `main`. See section 2.

### 3.4 Stale statements

| ID | File:line | Finding | Fix | Status |
|---|---|---|---|---|
| T-01 | `PLAN.md:3,591`; case-study `README.md:16,20` | "No code written yet", "this commit is the entry point". | Update when #75 lands the scripts. | pending #75 |
| T-02 | `PHASE-0-WINDOWS-BOOTSTRAP.md` (whole); `PLAN.md:145-148` | The runbook installs Ollama. `templates/local-llm-endpoint.md:4` says llama.cpp supersedes it. | PR #55 migrates the runbook. | pending #55 |
| T-03 | `PLAN.md:222,378` | "Current as of 2026-05" capability table; Ubuntu 24.04 as "current LTS". | Re-date or re-check at the next cycle. | pending #55 / #75 / #86 |
| T-04 | `templates/charter-enforcement.md:87,192` | `actions/checkout@v4` (v7 is current). "Not run in GitHub Actions" is still true. | Bump the pin when the job is first run (#47). | needs owner |
| T-05 | `templates/local-llm-endpoint.md:3` | Verified against one dated llama.cpp build; upstream has since changed the default port and its version scheme. | Re-verify with #55. | pending #55 |

### 3.5 Sensitive content not covered by PR #86

Category and location only. All are for the owner to rule on.

| ID | Category | Where |
|---|---|---|
| X-01 | Personal: the owner's name in prose | `PLAN.md:4,11,18,27,37,42,53,155,196,200,202,269,630,636`; `templates/bug-reporter.md:16`; `templates/headless-html-smoke-test.md:8`; `templates/synthetic-fixtures-for-cui-projects.md:15` |
| X-02 | Organization-unit acronym | The case-study directory name; throughout `PLAN.md`; `PHASE-0-WINDOWS-BOOTSTRAP.md:25,193-196`; case-study `README.md:3`; `README.md:22,35`; `scripts/extract-gguf-from-ollama.sh:11` |
| X-03 | Internal procedure identifier, internal repository names, home-directory paths, personal account handle | `PLAN.md:92,287,294,427,611,634,643-644`; `PHASE-0-WINDOWS-BOOTSTRAP.md:46` |
| X-04 | Internal project names; one set of real export filename patterns | `templates/analyst-dashboard-ingestion.md:3-4,16,25-27,53,62-65`; `templates/bug-reporter.md:14,88,108-109,128`; `templates/headless-html-smoke-test.md:5,7,91,101`; `templates/synthetic-fixtures-for-cui-projects.md:15`; `phases/05-version-control.md:100,117`; `templates/local-llm-endpoint.md:92-97`; `templates/charter-enforcement.md:187` |
| X-05 | Personal: account billing status and a private repository URL | `templates/charter-enforcement.md:192` |

## 4. Findings in open PRs (report only)

Line numbers are in the PR's new file. Stacked PRs repeat content; each
finding is listed against the lowest PR that introduces it.

| ID | PR | File:line | Class | Finding | Fix |
|---|---|---|---|---|---|
| P-01 | #15 | `templates/requirements-viewer.md:25` | Fact | GitHub does not "silently truncate" an oversized prefilled URL; it returns 414. | Reword. The 7500-character guard stands. |
| P-02 | #15 | `templates/requirements-viewer-smoke-test.py:61,88` | Sensitive | Personal account name hard-coded. | Use a placeholder. |
| P-03 | #24 | `templates/requirements-source-register.md:108,125` | Consistency | The "before" register already holds a row for the new revision, and it stays `pending` after the diff. | Fingerprint it, or make it a document the project does not hold. |
| P-04 | #24 | `templates/requirements-source-register.md:9` | Consistency | "Engineer" for the human actor. | "Human". |
| P-05 | #24 | `templates/requirements-source-register.md:16` | Sensitive | Provenance names the kind of source project and the month. Low confidence. | Generalise. |
| P-06 | #27 | `phases/01-requirements.md:118` against `:126` | Consistency | "These fields are additive, a REQ without them is still valid" against the new criterion that every requirement has evidence or is `open`. | Say it is readable but does not meet the criteria. |
| P-07 | #27 | `CHANGELOG.md:25-26`; `phases/04-verification.md:83` (also #31, #34, #38, #39) | Sensitive | A source-project name that contains an agency centre name. | Owner to rule; same question as X-04. |
| P-08 | #27 | `phases/04-verification.md:19` | Consistency | "Engineer" kept in the rewritten step. | "Human". |
| P-09 | #31 | `templates/reproducible-sbom-and-dependency-policy.md:32` | Fact | "`cargo-cyclonedx` omits the serial number by default": it drops it only when `SOURCE_DATE_EPOCH` is set. | Say so. |
| P-10 | #31 | `templates/reproducible-sbom-and-dependency-policy.md:252` | Fact | "ECMA-424 — CycloneDX 1.6": the current ECMA-424 is the 2nd edition, which is 1.7. | Cite "1st edition (June 2024)". |
| P-11 | #31 | `templates/reproducible-sbom-and-dependency-policy.md:198,212,268` | Stale | "Not run as written" and `checkout@v4`; #46 ran them, found a portability bug and moved to `@v7`. | Merge #31 and #46 together. |
| P-12 | #34 | `templates/software-version-description.md:57` | Script claim | "Same commit and arguments give the same bytes on any clone" fails without `--name`: the default is the clone's directory name. | Add "provided `--name` is given". |
| P-13 | #34 | `templates/software-version-description.md:71` | Script claim | "The generator never writes 'None' on its own"; `svd.sh:155,275` do. | Scope the claim to prose sections. |
| P-14 | #38 | `docs/DI-SE-001-process-overview.tex:65,71` | Consistency | Adds a sixth phase; the `.tex` and PDF still say "five phases". | Fix here or record it as deferred to #62. |
| P-15 | #38 | `phases/06-risk.md:61` | Script claim | The example `DM-YYYY-NNN` fails `risk.sh`'s own digit pattern if copied. | Use `DM-2026-001`. |
| P-16 | #39 | `CHANGELOG.md:44` against `phases/01-requirements.md:107-124` | Consistency | "Four sections"; the skeleton has three. | Recount. |
| P-17 | #45 | `templates/ver-check-ci-workflow.md:80` | Stale | "`--check` is getting stricter" is future tense; #44 implements it. | Present tense once #44 lands. |
| P-18 | #55 | `PHASE-0-WINDOWS-BOOTSTRAP.md:48`, context `:45,147`; `PLAN.md:18,617,629` | Sensitive | Re-adds a home path and personal handle, and leaves employer and agency text that #86 removes. #75 inherits it. | Drop from line 48 now; re-apply #86 on top. |
| P-19 | #55 | `PHASE-0-WINDOWS-BOOTSTRAP.md:72` against `:275` | Script claim | "The launch line, nothing else"; the script in #75 re-checks both hashes first. | "Hash re-check, then the launch line". |
| P-20 | #55 | `PHASE-0-WINDOWS-BOOTSTRAP.md:197-202` | Fact | The opencode provider block is not opencode's schema; #75's own test shows it fails. | Merge #55 and #75 together. |
| P-21 | #58 | `templates/svd-release-workflow.md:142-145` | Sensitive | Personal account name, billing status, private repository name. Same as X-05. | Say "no runner was allocated". |
| P-22 | #58 | `CHANGELOG.md:24-25` | Stale | "Has not been run" against the doc's "trigger fired three times". | Align. |
| P-23 | #63 | `templates/corpus/nist-sp-800-53/README.md:76` | Consistency | "A pointer in all but one case"; the catalog has two (SC-19, CP-10(3)) and the same README names both. | "All but two". |
| P-24 | #63 | `templates/requirements-source-register.md:151-156` | Consistency | Prose says Rev 5.2.0 "is now in force"; the block below is headed "in force: Rev 4". | Caption the block "before". |
| P-25 | #63 | `templates/corpus/nist-sp-800-53/README.md:3` | Fact | One title for both revisions; Rev 4's has "Federal" in it. | Give both. |
| P-26 | #63 | `templates/corpus/README.md:18-25` | Consistency | The entry table omits two file kinds the entry holds. | Add the rows. |
| P-27 | #63 | `templates/corpus/README.md:23` | Stale | "Rows in the template's columns" holds for #41's schema only; #64 and #87 add columns and make `label` required. | Regenerate after #64 / #87. |
| P-28 | #64 | `templates/requirements-source-register.md:235` | Consistency | "The four statuses"; this PR adds `no-key` with exit 2. | Add it to the table. |
| P-29 | #67 | `phases/01-requirements.md:190-192` | Script claim | `ver.sh --check --since origin/main` exits 2 on a default shallow checkout. | Say the ref must be fetched. |
| P-30 | #67 | `phases/01-requirements.md:114`; `phases/04-verification.md:65` | Consistency | "Neither evidence nor `open` is a defect" left unchanged; `deleted` is now a third valid state. | Add "or `deleted`". |
| P-31 | #73 | `site/index.html:45` | Sensitive | The public page hard-codes the owner's handle and the private repository's name. | Drop the query string. |
| P-32 | #73 | `site/include.txt:13,18` | Consistency | Lists two viewer files that are only in #15; the build exits 1 without them. | Merge after #15. |
| P-33 | #74 | `docs/v-model-restructure-proposal.md:22` | Fact | "§2.2 calls it the left side of the SE engine"; the phrase is in §2.3 of NASA/SP-2016-6105 Rev 2. | §2.3. |
| P-34 | #74 | `docs/v-model-restructure-proposal.md:6,102,149,166,210` | Stale | Lists #33 as still to merge; it is on `main`. Counts are off by one. | Recount. |
| P-35 | #74 | `docs/v-model-restructure-proposal.md:138` | Sensitive | Owner's handle in a quoted command. | Placeholder. |
| P-36 | #75 | `PLAN.md:165` | Stale | "Mature tool-use"; #75's own test records 0 of 12 parseable tool calls from the small models. | Qualify. |
| P-37 | #76 | `templates/requirements-source-register.md:79` | Script claim | Says macOS `tr` on bad input hashes nothing; it hashes the prefix before the bad byte. | Reword. |
| P-38 | #86 | `PLAN.md:27,37,42,155,630,636` | Sensitive | The owner's name stays, including on a line the PR rewrites. | Role name. See X-01. |
| P-39 | #86 | `PHASE-0-WINDOWS-BOOTSTRAP.md:46` | Sensitive | Home path and personal handle left three lines below an edit. | See X-03. |
| P-40 | #86 | `PLAN.md:294,611,634`; `templates/analyst-dashboard-ingestion.md:3-4`; `CHANGELOG.md:81-82` | Sensitive | Internal identifiers survive, while the changelog says the templates "lose internal system names". | Finish, or narrow the claim. |
| P-41 | #86 | `PLAN.md:84-90` | Sensitive | The heading is de-identified; the bullets under it still name the agency. | Owner: public citation, or generic. |
| P-42 | #86, #55, #75 | `PHASE-0-WINDOWS-BOOTSTRAP.md:3,281`; `PLAN.md:310` | Consistency | #86 and #55 / #75 rewrite the same lines from the same base. #86's side would restore Ollama wording. | Rebase one on the other. |
| P-43 | #87 | `templates/requirements-source-register.md:113` | Script claim | "A row with no `label` is refused"; the script accepts a legacy register with a title. | Add the exception. |
| P-44 | #87 | `templates/requirements-source-register.md:261` | Stale | Still says "not Word's automatic numbering"; #60 adds it. | Take #60's sentence. |
| P-45 | #38, #39 | `CHANGELOG.md:27` (#38), `:50` (#39) | Sensitive | Same project name as P-07, with a commit hash in #39. | Same ruling as P-07. |

**Clean:** #23, #41, #44, #46 (own text), #52, #59, #60, #66, #68, #69, #72, #88, #89.

**Confirmed complete:** #88 replaces the only two vendor file names in
framework guidance. #89 replaces every "engineer" in `README.md`, `phases/01`
to `04` and the `.tex`. #72's citation is right: SP 800-39 §3.3 "Responding
to Risk", Task 3-1, Appendix H.

## 5. Counts

| Class | `main` | Open PRs | Total |
|---|---|---|---|
| Fact | 17 | 6 | 23 |
| Consistency | 18 | 13 | 31 |
| Script claim | 0 | 7 | 7 |
| Stale | 5 | 7 | 12 |
| Sensitive | 5 | 12 | 17 |
| **Total** | **45** | **45** | **90** |

| Status (`main`) | Count |
|---|---|
| Fixed here | 4 (F-16, F-17, C-17, C-18) |
| Pending a PR | 29 |
| Needs owner | 12 (F-04, F-06, C-03, C-04, C-13, C-14, T-04, X-01 to X-05) |

## 6. Citations

**Verified against a primary or official source on 2026-11-21:**

- NIST SP 800-53 Rev 5.2.0 control titles (AC-5, AU-2, AU-3, CM-2, CM-3, CM-7, CM-8, SA-11): NIST's OSCAL catalog.
- MIL-STD-498 traceability paragraphs, Appendix A, 5.19, 4.2.6: the DoD *MIL-STD-498 Application and Reference Guidebook*, figure 158 and its paragraph index. The standard's own text was not opened.
- The agency's software release policy: title, effective dates, and the quoted paragraph (the agency's directives library).
- RFC 9542 obsoletes RFC 7042; documentation MAC range (rfc-editor.org).
- opencode repository, licence, config file name, commands directory (github.com, opencode.ai).
- llama.cpp#26508 and #30159 (github.com).
- `cargo-deny` 0.20.2 and 0.22.0 exist (crates.io).
- Qwen2.5-72B licence (Hugging Face model card).
- From the PR scan: NIST SP 800-39 §3.3 and Appendix H; NASA/SP-2016-6105 Rev 2 §4.1 to §6.8; Unicode `White_Space` count; `actions/checkout` v7; ECMA-424 2nd edition; the NIST OSCAL figures in #63.

**Not verified. Treat as unchecked:**

| Citation | Where | Why |
|---|---|---|
| ISO/IEC 25010 title and edition | `README.md:78` | iso.org refused the request |
| IEEE 1028 title; ISO/IEC/IEEE 29148:2018 designation | `README.md:75-76` | From memory only |
| MIL-STD-498 cancellation date | F-06 | Secondary source (Wikipedia) |
| NIST SP 800-132 "Section 5.1" | `phases/01-requirements.md:42-47` | Example value, from memory |
| NIST SP 800-171 title | `README.md:86` | From memory |
| RFC 5737, 3849, 2606 ranges | `synthetic-fixtures-for-cui-projects.md:42-44` | From memory |
| DeepSeek licences; Llama 4 and Qwen3 release dates; Ubuntu LTS; model file size | F-08, F-12, F-15, T-03 | From memory |
| Current status of the agency's software engineering requirement on open source | F-13 | Search result only |
| Capability percentages and hardware prices | `PLAN.md` §4.3, §4.5 | The author's estimates; no source to check |
| llama.cpp build `b10470`; cargo 1.99.1; "~120 MB" Chromium | `local-llm-endpoint.md:3`; `charter-enforcement.md:191`; `headless-html-smoke-test.md:28` | Local observations |
| In PRs: DI-IPSC-81442 paragraph titles; GitHub's ~8 KB URL limit; SP 800-30 Rev 1 appendix letters; SP 800-128, FIPS 140-3 titles; GNU `tr` behaviour; `openssl` HMAC key handling; Word numbering rules against ECMA-376; the agent-tool permission behaviour in #59 | #34, #15, #38, #39, #76, #64, #60, #59 | Not reached or not testable here |

## 7. Open issues this review covers

A recommendation only. Closing is the owner's call.

| Issue | Recommendation | Why |
|---|---|---|
| #61 SP 800-39 section | **Close when #72 merges.** | The question was "which section". #72 answers it and this review confirmed it independently. |
| #80 vendor-neutral terms | **Close when #88 merges.** | This review found no vendor file name in framework guidance beyond the two #88 replaces. |
| #81 human / AI terms | **Close when #89 merges.** | Same: #89 is complete for the files in its scope. Carry P-04 and P-08 into the PRs that add new "engineer" text. |
| #26 DI-SE-001 update | **Close as covered by #62.** | The owner already folded it into #62's single rebuild. F-01, P-14 and the "LaTeX memo" line join that list here, so nothing is lost. |
| #83 terms to generalize | **Close when #86 merges.** | Its one example is fixed in #86. |
| #82 de-identification | **Keep open.** | #86 does the named replacements, but X-01 to X-05 and P-38 to P-41 need the owner's ruling. |
| #43, #54, #65, #50 | Keep; each closes with its own PR (#76, #69, #87, #66). | Not superseded. This review adds P-37, P-43 and P-44 to them. |
| #62 V-model restructure | Keep. | A restructure, not a correction. It is the right place to apply F-01, C-11, C-12 and the `.tex` items in one sweep. |
| #85 manual-merge runbook | Keep. | A procedure, not an accuracy item. Its one doc defect is C-01, fixed by merging #31. |

## 8. Next cycle

1. **Merge order matters more than any single fix.** #31 first (repairs
   C-01). #55 with #75, and #31 with #46, as pairs. Rebase #86 onto #55 / #75
   before merging either (P-42).
2. **After each PR lands,** apply the *pending* findings for its files. They
   are small; one follow-up PR per file family is enough.
3. **One owner session** on the *needs owner* list: C-03 and C-04 (the plan
   has a missing section and two incompatible descriptions of itself), the
   five sensitive categories, F-04, F-06, C-13.
4. **`PLAN.md` needs a rewrite, not patches.** It carries 19 of the 45
   findings on `main`.
5. **Worth automating before the next review:** a relative-link check and a
   check that every `§N.N` reference resolves. Both would have caught C-01,
   C-02 and C-03 without a reader.
6. **Start the next review from** the commit that merges this record, and
   re-check the "not verified" table first.
