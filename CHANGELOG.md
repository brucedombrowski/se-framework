# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed
- Agent contract rule 3: the owner is no longer in the merge path (owner, 2026-12-16). The Dev Lead merges when checks pass, nothing says to hold, and the DRY check, assumptions and untested parts are written down. Closing issues and billed runs still belong to the owner.
- The Pages workflow no longer runs on push while the repository is private (manual run kept, all steps unchanged); `docs/DM-2026-005.md` records the decision and how to undo it (#145).
- `templates/bug-reporter.md` has a dedupe rule: one open `auto-report` issue per failure fingerprint, a repeat is a comment; worked example, tested by `scripts/snippets-test.sh` with a stub `gh` (#148).
- Method review fixes (#122, R6-01 and R6-02): `phases/lifecycle/requirements.md`
  and `verification.md` each say they are paired on the V and link each
  other; README's Getting Started says where the scripts are and what they
  need, and steps 5 and 6 carry the full `scripts/ver.sh` and
  `scripts/risk.sh` commands (before, they named the scripts without
  arguments, which only print usage).
- The owner's answers to the sensitivity review are applied: all 10 judgment
  calls, J-1 to J-10 (#121; record `docs/reviews/2026-11-22-sensitivity.md`).
  - **Private-pattern path (`scripts/sensitivity-check.py`).** The check reads
    `~/.config/systems-engineering/sensitive-patterns.tsv` by default, after
    `--patterns` and `SENSITIVITY_PATTERNS` (both stay as overrides) and
    before the repo-local `.sensitive-patterns`, so no shell-profile edit is
    needed. The template, the checklist, the pre-publication rule and
    `review-checks.sh` say so. The tests seed the default path in a temp
    `HOME` and never read the real file.
  - **Content.** History entries that named private source projects now say
    "a private source project"; the public-repository entries stay. The
    `?repo=` query is gone from the Pages landing page. Links to private
    repositories (README, CHANGELOG, the `.gitignore` template header) are
    descriptions without links until the repositories are public. Two
    private repository names in prose are generic. `site/README.md` says no
    runner was allocated. The hardware description stays, the model
    identifier is dropped, and one provenance line is shorter. One phrase
    that helped point at the employer is dropped from the case study. The
    copyright line and the repository's own URL are kept, and their
    allowlist rows say "accepted".
  - **Pages workflow.** A step runs `scripts/sensitivity-check.py --site`
    (generic rules only, no secret) before the build.
- The owner's answers to the consistency review are applied: all 16 judgment
  calls, R3-20 to R3-36 (#119; record `docs/reviews/2026-11-22-consistency.md`,
  section 4).
  - **`risk.sh`** fails on a deleted requirement used as a control of an open
    risk, unless the risk is closed (R3-20, high).
  - **`ver.sh`** rejects a `priority` other than `mandatory`, `recommended` or
    `optional`, a `verification` other than `inspection`, `test` or `analysis`,
    and a live requirement lacking either. Both are documented in
    `requirements.md`; `rationale` is defined as optional prose, and the viewer
    document names the deletion fields (R3-26).
  - **Documents.** The README names only artifacts the framework defines; the
    CHANGELOG rule is "every change that reaches `main` through a pull
    request"; SVD templates map to Transition and Configuration Management; the
    charter template follows the change-class table; `risk.md` states what
    `response` records; the viewer's synthetic example is `REQ-2099-001`;
    `gitignore-base` ignores local Claude settings only; template headings and
    two `loop-policy.toml` comments are aligned.
  - **Case studies.** `PLAN.md` section 9 is the one roadmap list; the worked
    example says it produces no REQ, DM, VER or RISK record and maps
    `agent-blocked` to `needs-input`. Conflicting facts are marked
    "(unconfirmed, see #129)" in place; no value was chosen.
- The owner's answers to the script review are applied: all 19 judgment calls,
  J-01 to J-19 (#117; record `docs/reviews/2026-11-22-scripts.md`, section 6).
  Each has a test.
  - **Fingerprints (`scripts/clause-hash.py`).** A non-breaking hyphen stored
    as `w:noBreakHyphen` is now hashed as U+2011, so "4-20 mA" written with
    one is no longer read as "420 mA". `w:softHyphen` is left out, and a
    `w:sym` in a clause or its heading stops the run (exit 2). **This changes
    the fingerprint of any `.docx` clause that holds a non-breaking hyphen,
    once**: a register row for such a clause reads CHANGED until it is
    re-fingerprinted. No committed fingerprint changed. A refusal names a
    marked heading by position, not by title. A register that starts with a
    byte order mark is read. The docstring says a hostile `.docx` is not
    bounded.
  - **`scripts/oscal-clause-hash.py`** uses the same pinned 29 whitespace code
    points as `clause-hash.py`, not `str.split()`, and reads a register with a
    byte order mark. The corpus is byte-identical.
  - **`--help` exits 0 and prints on stdout** in `scripts/ver.sh`, `risk.sh`,
    `svd.sh`, `review-checks.sh` and `sensitivity-check.py`. A usage error is
    unchanged: stderr, exit 2.
  - **`scripts/risk.sh`** rejects a risk id that is not `RISK-N`, and a cited
    decision memorandum (`DM-YYYY-NNN`) that is not a file. The example in
    `phases/cross-cutting/risk.md` cites `docs/DM-2026-001.md` and passes the
    script as copied.
  - **`scripts/build-site.sh`** refuses any output directory inside the
    repository other than `_site`.
  - **`scripts/corpus-fetch.sh`** removes a stale file when its re-download
    fails, and holds redirects to https.
  - **`scripts/svd.sh`** gives a path that holds a backtick a double-backtick
    span. **`scripts/extract-gguf-from-ollama.sh`** states in its header that
    only default-registry models are found.
  - **Windows case study.** The hash checks of `bootstrap.ps1` and
    `start-llama-server.ps1` are in
    `case-studies/windows-laptop-dev-stack/bootstrap-usb/runtime/verify-functions.ps1`,
    which both dot-source and which goes on the USB with them.
    `bootstrap.ps1` runs an installer only if it is in the script's installer
    register with a matching SHA-256; the register ships empty and the kit's
    assembler fills it. A wrong file at a destination is deleted before the
    copy. `scripts/bootstrap-usb-test.sh` tests all of this under `pwsh` on a
    synthetic kit; nothing that exists only on Windows is tested.
  - **Templates.** `templates/charter-enforcement.md`: `actions/checkout@v7`,
    and the source check fails when `grep` itself fails.
    `templates/reproducible-sbom-and-dependency-policy.md`: `scripts/sbom.sh`
    stops on an unknown argument; that change is text only and was not run
    with `cargo`. `scripts/snippets-test.sh` extracts both snippets from the
    templates and runs them.
  - **`pins` now fails `scripts/review-checks.sh`**: one GitHub Action with two
    refs is no longer advisory.
- The owner's answers to the citation review are applied (#118; record
  `docs/reviews/2026-11-22-citations.md`, section 10):
  - MIL-STD-498 is still cited, and `README.md` and the line `scripts/svd.sh`
    prints now say it was cancelled in 1998 and superseded by IEEE/EIA 12207.
    The Software Version Description cites paragraphs 5.12.2 and 5.13.3, "for
    each site the software is delivered to", and decision records cite 4.2.6.
  - IEEE 1028 is cited as "IEEE 1028-2008 (inactive)", context only.
  - Control mappings: CM-2 in place of CM-8 for version numbering; "AU-2,
    AU-3, AU-12" in place of AU-3 for issues as audit log; SA-11 stays, and
    the text says evidence currency is the project's reading.
  - "Rev. 5" in prose and "Rev. 5, release 5.2.0" in a register row. The
    viewer example's `standard` values say "Rev. 5", and its ISO/IEC/IEEE
    29148 entry is marked context only.
  - The two test fixtures that used ISO/IEC/IEEE 29148 as a `standard`
    (`templates/requirements-viewer-smoke-test.py`, `scripts/ver-test.sh`)
    use NIST SP 800-132, which is open. The register's waiver is gone.
  - The windows-laptop case study says "Public documents are cited by their
    real titles."
  - `scripts/citation-check.py` scans `scripts/`, shell files included. The
    register (`docs/citations.tsv`) now holds 307 claims in 40 files, and
    `docs/citation-sources.tsv` gains RFC 1918 and IEEE/EIA 12207. 12 rows
    stay unverifiable: the owner has no access to the paywalled texts.
- Sensitivity review fixes (#121): the viewer smoke test uses
  `example-owner/example-repo` in its URLs; `site/README.md` and the script
  review record use a placeholder for the account; one repository name in
  `templates/local-llm-endpoint.md` is described generically; and
  `docs/pre-publication-rule.md` names the check to run before publishing.
- The standing-issues risk is retired: recurring activities are now records
  (#111, Stage 2 of 3, with the Stage 3 pointer).
  - **Usage reviews are dated files** under `docs/usage-reviews/`, seeded
    with the reviews of 2026-11-21 and 2026-11-22 from #71. The contract's
    step 9 writes the review there and reads the previous review's time from
    the folder.
  - **Knob changes are change records**: an issue titled
    `Knob: <section.key> = <value>` with the `knob-change` label, which the
    Dev Lead applies, comments with the diff and closes. The git history of
    `docs/loop-policy.toml` stays the change log.
  - **Two written exceptions in `docs/agent-contract.md`**, and no others:
    the Dev Lead may commit files in `docs/usage-reviews/` directly to
    `main`, and the Dev Lead closes a `knob-change` issue once it has applied
    the change (the one exception to rule 4, "never close"). Rules 1–7 are
    otherwise unchanged.
  - The contract gains "Recurring activities are records" (every issue has
    closure criteria; each occurrence is a dated record). Its Standing issues
    section is marked retired with its history kept, and the loop no longer
    tests for the `standing` label.
  - `docs/RISK-2026-001.json` (version 1.1): RISK-1 is **closed**, not
    deleted, citing the new `docs/DM-2026-002.md`, which records the
    retirement as a second decision after DM-2026-001's acceptance.
  - `docs/REQ-2026-001.json` (version 1.1): REQ-1.1 and REQ-1.2 are met, with
    evidence anchors. REQ-1.3 and REQ-1.4 (the `standing` label and its
    exclusion) are deleted, with their ids kept.
  - `phases/cross-cutting/risk.md` and `decisions.md` point to these records
    as a worked example.
- Document metadata de-identified (#113): the overview PDF's author property is
  now the role "Repository owner" (set in `DI-SE-001-process-overview.tex`, PDF
  rebuilt, still one page) instead of a personal name. The only other binary
  artefact in the repo, the git-workflow desk instruction PDF, was checked and
  is clean. Repo has no images, office files or SVGs.
- Windows-laptop-dev-stack case study (was airgapped-dev-stack): **one track
  per case study** (#91). `PLAN.md`
  described a network-airgapped live-Linux USB in §1–§3 and made a permanently
  online Tier 3 Windows laptop the primary track in §6. It now covers the
  laptop only, which is what is built. The live-USB material (the two-USB
  pattern, the offline network lifecycle, the declarative boot config, host
  and USB integrity checks, the USB scripts, the Path A / Path B comparison)
  moved, with as little rewording as possible, to a new stub case study,
  `case-studies/airgapped-usb-dev-stack/` (`README.md`, `PLAN.md`), together
  with the declarative `services` block that was `LLAMA-CPP-RUNTIME.md` §5.2.
  In `PLAN.md`:
  - **§5.6 (anonymizer) now exists.** Seven references pointed to a section
    that was missing. It states the anonymizer's role as the rest of the plan
    gives it, and its status: described in outline, not built.
  - **Duplicate numbers are gone.** There is one §4.4 (Git host), and the
    second §8 and everything after it moved down one:

    | Old | New |
    |-----|-----|
    | §4.4 Git host (twice) | §4.4 (once; offline variants moved to the USB study) |
    | §6 Deployment — two tracks | §6 Deployment — the Tier 3 Windows laptop |
    | §7 Secure factory reset & data integrity | §7 Integrity and audit (what the laptop track has) |
    | §8 Scripts to build | §8 Scripts (written and not written) |
    | §8 Phased roadmap | §9 |
    | §9 Honest tradeoffs and risks | §10 |
    | §10 Open questions | §11 |
    | §11 Where to look next | §12 |

  - §1, §2 and §3 are rewritten for the laptop: the airgap is a *data* airgap.
    §7 and §8 say what is in place and what is not. §11 gains three questions
    that the restructure raised.

  The case-study README, the Phase 0 runbook and `LLAMA-CPP-RUNTIME.md` no
  longer speak of "Track A" and "Track B"; the runbook's reference for the
  data airgap is corrected from §1.5 to §6. The root README lists the stub.
- `case-studies/airgapped-dev-stack/` is renamed
  `case-studies/windows-laptop-dev-stack/` (#91). Its one track is a Windows
  laptop that is permanently online, so "airgapped" described the directory
  wrongly; the airgapped name now belongs to
  `case-studies/airgapped-usb-dev-stack/`. The old path is not reused, so a
  stale link breaks instead of landing on a different case study. Inbound
  links are fixed in the root README, `templates/local-llm-endpoint.md`,
  `scripts/extract-gguf-from-ollama.sh` and the overview `.tex` (PDF rebuilt).
  Earlier entries in this file and the dated review record keep the old path.
- `phases/cross-cutting/configuration-management.md` is split (#95). The
  Release Process section moves to the new `phases/lifecycle/transition.md`,
  which also indexes the SVD template, `scripts/svd.sh` and the release
  workflow; the GitHub Issues as Interaction Log section (labels, when to
  create issues, audit queries) and its AU-3 row move to the new
  `phases/cross-cutting/technical-data-management.md`. Configuration
  management keeps the commit discipline, versioning, changelog, change
  classes and the shared-infrastructure backport rule. Transition and
  Technical data management stop being placeholders in `phases/README.md`
  (8 files, 9 placeholders); the SVD template, the SVD release workflow, the
  root `README.md` and `scripts/bootstrap-labels.sh` link to the new files.
- `phases/` is restructured on the systems engineering V model (#62).
  Lifecycle stages are in `phases/lifecycle/`, cross-cutting processes are in
  `phases/cross-cutting/`, and file names carry no numbers:

  | Old path | New path |
  |----------|----------|
  | `phases/01-requirements.md` | `phases/lifecycle/requirements.md` |
  | `phases/02-implementation.md` | `phases/lifecycle/implementation.md` |
  | `phases/04-verification.md` | `phases/lifecycle/verification.md` |
  | `phases/03-decision-documentation.md` | `phases/cross-cutting/decisions.md` |
  | `phases/05-version-control.md` | `phases/cross-cutting/configuration-management.md` |
  | `phases/06-risk.md` | `phases/cross-cutting/risk.md` |

  No stub is left at an old path. The new `phases/README.md` is the index: the
  V, the pairings (Requirements with Verification), the 11 stages and
  processes that are named but have no content yet, and a mapping of every
  one to six open handbooks (NASA, DoD, FAA, FHWA, MITRE, SEBoK). Prose now
  names a stage or process ("Verification") where it said "Phase N", in
  `README.md`, the templates, the script headers and the case-study README;
  the README section is regrouped to match. Earlier entries in this file keep
  the old names. `05` moved whole; splitting its release and issue-log parts
  is #95. The proposal this followed, `docs/v-model-restructure-proposal.md`,
  is removed, and its tables are in the index. A reorganization is a MAJOR
  change by this project's versioning rule; the version is not bumped here.
- `docs/DI-SE-001-process-overview` (`.tex` and rebuilt PDF, still one page)
  shows the V and a cross-cutting band where it had a five-box pipeline (#26).
  It now covers the source register, the `VER` matrix generated by
  `scripts/ver.sh`, the risk register and Markdown decision memoranda. The
  "MIL-STD-498 A.5.19" citation, a paragraph that does not exist, becomes 5.5
  and 5.9.3, and the baseline commit hash is dropped.
- Airgapped-dev-stack case study: the replacement chat template is wired in
  (#56). The owner confirmed Qwen2.5-Coder-14B (Q4_K_M) with the template as
  the pick. `bootstrap-usb/runtime/start-llama-server.ps1` passes
  `--chat-template-file` with `qwen2.5-coder-tool-calls.jinja` and refuses to
  start unless the file's SHA-256 matches its register row
  (`LLAMA-CPP-RUNTIME.md` §3.4), the same way the model hash is checked.
  `bootstrap-usb/bootstrap.ps1` requires the template in the kit, checks the
  same hash before changing anything, and stages it beside the executable.
  `.gitattributes` keeps the template's LF line endings, since the hash is of
  the exact bytes. `LLAMA-CPP-RUNTIME.md` (§3.4, §5.1, §5.2, §8, §9.9),
  `PLAN.md` §4.3 and the Phase 0 runbook are updated to match. The evidence
  for the pick stays narrow and stays stated: one Apple Silicon Mac, two
  one-step tasks, three runs each. The wiring was checked on macOS with a
  stand-in executable; nothing has run on Windows or Tier 3.
- NIST SP 800-53 corpus register files and the real worked example in
  `templates/requirements-source-register.md` now carry the full register
  columns: `label` (the control ID), `scheme` (`sha256`), empty `key_id` and
  `title_hmac`. `build.sh` emits them and `corpus-test.sh` checks them (#104).
- Open standards are now the default, not an option (#101, applying the owner's
  conditions on #21 and #40). `phases/01-requirements.md`: "Option: only openly
  published standards are normative" becomes "Default: ...". A project makes a
  paywalled standard normative only by a decision memorandum that justifies it;
  context-only citations need none. `README.md` and `phases/03` point to each
  other. The framework applies the rule to itself: ISO/IEC/IEEE 29148, IEEE 1028
  and ISO/IEC 25010 are informative only, with no open equivalent named.
- `.claude/settings.json` no longer allows `Bash(jq *)` (least privilege: jq
  reads any file the account can read), and the Product Owner allowlist in
  `docs/agent-contract.md` drops it. `gh ... --jq` still works, being a flag of
  `gh`.
- Clause fingerprints: whitespace is now pinned as Unicode whitespace, by code
  point, so a fingerprint does not depend on locale, platform or language.
  `templates/requirements-source-register.md` lists the 29 code points (the
  Unicode `White_Space` property plus U+001C to U+001F, which is Python's
  `str.split()`), states that no Unicode normalisation is applied, names
  `scripts/clause-hash.py` as the reference implementation, and publishes four
  test vectors (no-break space, mixed whitespace, U+0085, and a zero-width
  space that is not whitespace). The `clause_sha256` shell function is now
  documented as a convenience: exact for ASCII whitespace, locale- and
  `tr`-dependent beyond it. `clause-hash.py` spells the set out instead of
  calling `str.split()`; fingerprints are unchanged. `clause-hash-test.sh`
  checks the vectors under `LC_ALL=C` (#43).
- `templates/requirements-viewer.html` now renders the requirement-level
  `status` (`open` and `deleted` styled, deleted text struck through),
  `tracking`, `note` and `evidence` (file and pattern per anchor, all text via
  `textContent`). `note` is the standard field name; `notes` is read as a
  fallback so older documents keep displaying. The example JSON and smoke test
  exercise the new fields (#29).
- Airgapped-dev-stack case study `PLAN.md` and `PHASE-0-WINDOWS-BOOTSTRAP.md` now specify
  `llama-server` on `127.0.0.1:8080` instead of Ollama on port 11434 (#2). The
  bootstrap USB carries a source-built `llama-server.exe` with its build record
  and a GGUF fetched from a pinned Hugging Face revision, instead of the Ollama
  installer and a copy of Ollama's blob store. Corrects the plan's claim that
  the 14B Q4_K_M file "fits 8 GB VRAM": it is 8.37 GiB of weights, so it runs
  with partial GPU offload.
- `LLAMA-CPP-RUNTIME.md` §6.1 records an opencode 1.19.6 session against
  `llama-server` `v1.0.0` (#57). The path carries tool calls end to end with a
  general Qwen2.5 control model, but Qwen2.5-Coder at 0.5B and 1.5B writes its
  tool calls as plain text that nothing parses, so opencode could not read or
  edit a file with them. Whether the 14B primary does the same is now the
  first open item. Also recorded: opencode's own prompt is about 7,300 tokens,
  so `-c 8192` is too small for agent sessions.
- Airgapped-dev-stack case study `PLAN.md` §4.3 no longer rests the move to direct llama.cpp
  on speed (#56). The rationale is control and compliance: a build from source
  at a pinned commit, GGUF weights with recorded provenance and SHA-256, and no
  daemon. The expected throughput gain over Ollama was not supported when
  measured on an Apple M2 Max, because Ollama 0.34.4 bundles `llama-server`.
  The same section now reports the tool-call results with and without the
  replacement chat template.
- `case-studies/airgapped-dev-stack/` — renamed from its earlier,
  team-specific directory name, and de-identified further (#82, second pass).
  Every inbound link is updated (`README.md`, `templates/local-llm-endpoint.md`,
  `scripts/extract-gguf-from-ollama.sh`, `docs/DI-SE-001-process-overview.tex`
  and its PDF). The team acronym, the internal desk-instruction number, and
  internal host, path and repo names become generic descriptions; "Tier 3" and
  "desk instruction" are defined in the Terms table. The owner is named by role
  ("the owner"; "the human" where the text means the human in the human/AI
  pair). The agency's three policy documents in `PLAN.md` §2.6 are described by
  role rather than by identifier, which supersedes "citations keep their real
  titles" in the entry below. ISS is named where it is the actual example
  (`PLAN.md` §1.5, Terms table), with a public citation: SSP 57000 Rev. R on
  NTRS. "Payload" stays the general term everywhere else.
- Templates and `phases/05-version-control.md` — source-project names, their
  environment-variable prefix (now `ANALYZER_*`) and their export filename
  patterns are replaced by generic descriptions. One template also drops a
  personal account detail from its verification note. Earlier entries in this
  changelog are left as written.
- Actor terms — the framework names two actors, the **human** and the **AI**,
  and now uses those names every time. "Engineer" and "person" had been used
  for the human in Key Principle 1, in the human-review step of Phases 1 to 4,
  and in `docs/DI-SE-001-process-overview.tex`, which read as a third actor.
  The README's Key Principles open with a terminology note: "agent" always
  means an AI agent, and "reviewer" and "author" are roles, not actors. The
  built PDF of DI-SE-001 is not rebuilt here; that waits for the #62 sweep
  (#81).
- `case-studies/airgapped-dev-stack/` — de-identified. Employer and agency
  names are replaced by roles (Company, Government Agency), and program-specific
  wording by the generic "payload"; Flight Unit / Payload Equivalent stay as
  generic engineering terms without a program attribution. The case-study
  README gains a Terms table for the convention. Public policy and standards
  citations keep their real titles. `PHASE-0-WINDOWS-BOOTSTRAP.md` gains
  network-access design considerations (a VPN is not always required, so
  tooling tests the resource, not the route) and the open questions raised in
  review. Two templates lose program-specific and internal system names
  (`bug-reporter.md`, `analyst-dashboard-ingestion.md`). Earlier revisions in
  git history are unchanged (#82, #83).
- `templates/gitignore-base` — Local LLM section, so consumer projects inherit
  the "never commit weights" rule rather than rediscovering it.
- `README.md` — phase headings now link to the normative `phases/*.md`; inline
  bullets marked abridged. Traceability diagram columns realigned.
- Documentation review of 2026-11-21 (#84): every `.md` on `main` checked for
  accuracy, and the new text of the open PRs scanned. The record is
  `docs/reviews/2026-11-21-documentation-review.md`. Fixed here, in the two
  files no open PR touches: `templates/headless-html-smoke-test.md` now
  describes the script it embeds (line count, output lines, the four exit
  codes, `bypass_csp`), and `templates/synthetic-fixtures-for-cui-projects.md`
  cites RFC 9542 for the documentation MAC range and gives rule 4 a reason
  that holds. Every other finding is listed in the record against the PR that
  has to land first.
- `README.md`, `phases/02-implementation.md` — the project instruction file is
  no longer named after one vendor's tool (`CLAUDE.md`). Both now say "project
  instruction file (e.g. `AGENTS.md`)". `AGENTS.md` is an open format for
  guiding coding agents that many tools read (https://agents.md); it is a
  convention, not a formal standard, and the framework requires no particular
  filename. This matches Key Principle 6 (model-agnostic). The `.tex` and
  built PDF of `docs/DI-SE-001-process-overview` had no vendor reference, so
  neither changes (#80).
- Markdown is an accepted format for decision memoranda and verification
  documents, with LaTeX or PDF produced at release if a recipient requires it.
  `phases/03-decision-documentation.md` gains a File Format section and the
  README Artifacts table lists Markdown first; it previously listed LaTeX only
  for DMs. A generated VER that CI keeps current has to be a text format,
  because a PDF cannot be diffed (#21).
- `README.md` — the Standards Framework tables have an Access column marking
  each standard open (with a link) or paywalled, and add SP 800-128 and CM-9
  (#21).

### Added
- An adoption kit for the Dev Lead backlog loop (#146), so that a repo other
  than this one can run it. `templates/agent-contract.md` is
  `docs/agent-contract.md` with the rules, roles and loop steps unchanged and
  the repo-specific parts as placeholders; this repository's issue numbers and
  the retired Standing issues section are left out.
  `templates/loop-policy.example.toml` is `docs/loop-policy.toml` with its
  comments. `templates/backlog-loop-adoption.md` has the steps, and states
  what `/backlog` is required to do under `/loop` in a repo with no contract:
  say so once, ask nothing, and stop. The skill itself is outside the
  repository and is not changed. `README.md`, Getting Started, has the new
  step 2.
- Systems engineering method review (#122, deep review 6 of 6): the framework
  read as a method against NASA SP-2016-6105 Rev 2, the DoD SE Guidebook
  (2026), the FAA SEM (flagged copy), FHWA ITS, MITRE and SEBoK v2.14.
  26 findings (1 high, 10 medium, 15 low); 2 fixed, 24 flagged for the
  owner as questions. Record `docs/reviews/2026-11-23-method.md`: coverage
  matrix of every stage and process against the handbooks, the V pairing,
  the new-adopter walkthrough log, and the coverage debt left by #119 closed
  (the four templates, the viewer and its smoke test, `svd.sh`,
  `clause-hash.py` and `oscal-clause-hash.py`, read in full).
  - **`method` check in `scripts/consistency-check.py`** holds the V model of
    `phases/README.md` to the files: table rows against files and titles,
    placeholders against files, the 17 process numbers and their counts, the
    V pairings (sides, "Both placeholders", paired stages linking each
    other), the handbook cross-reference and its empty-cell count, and the
    README's placeholder sentences. 15 seeded defects in
    `scripts/consistency-check-test.sh`.
  - **`scripts/getting-started-check.sh`** runs the commands of README's
    Getting Started in a temporary copy (with a stub `gh`) and takes a toy
    project down the chain: `ver.sh`, `risk.sh`, `svd.sh`, and that
    `ver.sh` and `risk.sh` fail when an anchor or a control is removed.
    Tested by `scripts/getting-started-check-test.sh`.
  - `scripts/review-checks.sh` runs both (`method`, `getting-started`), with
    seeded defects in `scripts/review-checks-test.sh`. Checklist
    `docs/reviews/checklists/method.md`.
- Sensitivity and pre-publication review (#121, deep review 5 of 6): the
  current tree swept for content that must not be published, with the
  reusable artifacts the review leaves behind. The record names categories,
  files and lines only; the matched text is kept privately.
  - `scripts/sensitivity-check.py` has seven generic rules that are safe to
    commit (a home path with a user name, an email address outside the
    example domains, the owning account's name read from the remote at run
    time, an agent session link, an internal host name, a private address, a
    PDF Author that is not a role) and reads the private patterns from a file
    that is never committed: `.sensitive-patterns` (git-ignored) or the file
    `SENSITIVITY_PATTERNS` names. `scripts/sensitive-patterns.example` is the
    template. With no pattern file it runs the generic rules and says so. It
    reads binaries, and it checks every file on the Pages include list in
    the same run (`--site` reports only those).
  - `scripts/sensitivity-check-test.sh` seeds each class of defect in a
    synthetic tree, then runs the check on this repository.
    `scripts/review-checks.sh` gains a `sensitivity` check.
  - `docs/sensitivity-allow.tsv` holds the exceptions, each with an exact
    count and a reason. A file the site publishes needs an exception of
    scope `site`.
  - `docs/reviews/2026-11-22-sensitivity.md` is the record: 18 findings, the
    Pages verdict (no-go on one open ruling), the list of what stands before
    a public repository, and ten judgment calls.
    `docs/reviews/checklists/sensitivity.md` is the checklist.
- Dogfood review (#120, deep review 4 of 6): the repository audited against
  its own framework, and the Dev Lead loop audited against its own contract
  in the GitHub record of 2026-11-21 and 2026-11-22.
  - `docs/reviews/2026-11-22-dogfood.md` is the record: 22 findings (4 high,
    10 medium, 8 low). 3 are fixed, 5 are candidate risk-register entries
    written out in the record and not added to the register, 10 are judgment
    calls for the owner, and 4 are reported with nothing to change.
  - `scripts/review-lint.py` has four more checks, all run by
    `scripts/review-checks.sh` and none advisory. `keywords`: a "shall" or
    "must" under `phases/` is in ALL CAPS, and every requirement's text has
    an ALL CAPS BCP 14 keyword that agrees with its `priority`. `records`: a
    decision memorandum has its four sections and two options, a risk's
    memorandum exists and names the risk back, no requirement id or risk id
    is lost across git history, and a usage review has the form the contract
    gives. `policy`: every value in `docs/loop-policy.toml` is within its
    `Allowed:` line, and the contract names only knobs the file has.
    `fixtures`: example IPv4, e-mail and MAC addresses are reserved
    documentation values. `scripts/review-checks-test.sh` seeds defects for
    each.
  - `scripts/loop-audit.py` audits the GitHub record against
    `docs/agent-contract.md`: signatures, the dispatched line, claim before
    spawn, capacity, merges without a 🎙 approval by number, the merge
    method, closures, closing keywords, `needs-input`, direct commits and
    closure criteria. It only reads, through `gh api`, and is **online
    only**, so it is not in the default run. `--data DIR` audits a saved
    copy, which is how `scripts/loop-audit-test.sh` tests it on a synthetic
    record.
  - `docs/DM-2026-003.md`, status Proposed: evidence anchors in this
    repository are snippets of the text itself. The framework asks each
    project to record that choice, and this repository had not.
  - `docs/reviews/checklists/dogfood.md` is the checklist the next dogfood
    review starts from.
- Consistency review (#119, deep review 3 of 6): the framework checked against
  itself after the V-model restructure and the split of configuration
  management, with the reusable artifacts the review leaves behind.
  - `scripts/consistency-check.py` has four checks. `terms`: no numbered
    phase or old numbered path outside history, no `notes` for the `note`
    field, no "engineer" for the human and no AI vendor name in framework
    guidance. `schema`: the REQ and RISK fields, the risk ratings, responses
    and statuses, the VER table header, the issue labels, the source-register
    columns, the `deployments.toml` tables and the loop-policy knobs that the
    prose documents are the ones the scripts read. `index`: every stage file
    is linked from `phases/README.md` and `README.md` and named in the
    one-page overview, the repository map names every directory, script and
    template, and `docs/reviews/README.md` lists every record and checklist.
    `changelog`: every path this section names is in the tree.
    `scripts/consistency-check-test.sh` seeds one inconsistency of each kind
    in a copy of the repository and ends by running the check here, so
    `scripts/review-checks.sh` runs it before a merge.
  - `docs/consistency-allow.tsv` holds the exceptions, each with its reason.
    A row that suppresses nothing fails the check.
  - `docs/reviews/2026-11-22-consistency.md` is the record: 36 findings, one
    high, 19 fixed, 17 flagged for the owner as 16 questions.
    `docs/reviews/checklists/consistency.md` is the checklist the next
    consistency review starts from.
- Script review record, `docs/reviews/2026-11-22-scripts.md` (#117, deep review
  1 of 6): every script, test script, embedded snippet and PowerShell file read
  in full and run on macOS (bash 3.2, BSD tools) and in a local Ubuntu 24.04
  container. 50 findings: 31 fixed here, each with a test (see Fixed), and 19
  judgment calls listed for the owner. It also lists the claims that still have
  no test.
- `scripts/review-checks.sh`: one command that runs every review check (all
  test suites, shellcheck on scripts and on the shell embedded in templates and
  workflows, Python, PowerShell, YAML and JSON parses, a relative-link and
  anchor check, the generated VER and risk views, the viewer smoke test). A
  check whose tool is missing is skipped and named. `scripts/review-lint.py`
  holds the checks that need only Python, and `scripts/review-checks-test.sh`
  seeds one defect per class to prove each check reports it. Run it before
  merging. `docs/reviews/README.md` and `docs/reviews/checklists/scripts.md`
  say how, and what still needs a reader (#117).
- Test suites for three scripts that had none: `scripts/build-site-test.sh`,
  `scripts/extract-gguf-test.sh` (synthetic model store) and
  `scripts/bootstrap-labels-test.sh` (`gh` replaced by a stub).
  `scripts/corpus-test.sh` now covers every exit code of `corpus-fetch.sh`,
  with `curl` replaced by a stub (#117).
- Citations review (#118, deep review 2 of 6): every standards citation
  checked against the text of its source, with the reusable artifacts the
  review leaves behind.
  - `scripts/citation-check.py` finds every standards citation in
    `README.md`, `phases/`, `templates/`, `docs/` and `case-studies/` and
    fails when one is new, edited, unverified or gone, when a standard has no
    source row, when the text names a revision the sources do not list, when
    an Access cell is wrong, or when a standard that is not open is made
    normative. `--online` also fetches each source and compares its SHA-256,
    and skips cleanly with no network. `scripts/citation-check-test.sh` tests
    it and ends by running it on this repository, so it runs with the other
    `scripts/*-test.sh` before a merge.
  - `docs/citations.tsv` is the citation register (270 claims in 29 files)
    and `docs/citation-sources.tsv` lists the 35 documents cited, with
    revision, access, address, SHA-256 and fetch date.
  - `docs/reviews/2026-11-22-citations.md` is the record: 24 findings, none
    high, 10 fixed, 14 flagged for the owner as 10 questions.
  - `docs/reviews/README.md` says how to run all review checks, and
    `docs/reviews/checklists/citations.md` is the checklist the next
    citations review starts from.
- The repository's own risk register, first decision memorandum and
  requirements document, for its standing issues (#111, Stage 1 of 3).
  `docs/RISK-2026-001.json` records RISK-1: #71 and #105 stay open for a
  recurring activity with no closure criteria, so open-issue counts overstate
  the work and the threads grow. Response: accept, owned by the repository
  owner, reviewed when Stage 2 merges or a thread passes 100 comments.
  `docs/DM-2026-001.md` accepts the risk temporarily (change class Major,
  decided by the owner in #111) and gives the plan to retire it with dated
  records. `docs/REQ-2026-001.json` holds four requirements for the agent
  loop: the two controls (the `standing` label, and the loop and open-work
  lists leaving it out) are met, and the two that Stage 2 has to meet are
  open. `docs/RISK-2026-001.md` and `docs/VER-2026-001.md` are the generated
  views. `docs/agent-contract.md` gains a Standing issues section, `standing`
  in the labels step 4 skips, and `-label:standing` in the new-work query.
- `docs/loop-policy.toml`: the Dev Lead loop's tunable choices as named knobs,
  read at the start of every tick (#105). Pacing, capacity, model by task,
  owner availability, open-question cap, blocked-risk aversion, work mix, idle
  back-off and review cadence, each with its allowed values and current value.
  `docs/agent-contract.md` now refers to the knobs instead of fixed numbers,
  says how the owner changes one through the Product Owner (a direct edit with
  the diff posted on #105, or a PR for anything structural), and states that
  rules 1-7 are not knobs. The usage review (step 9, #71) gains measures of
  gains, counted from GitHub: PRs merged, issues closed, owner interactions,
  agents and models, rework, gains per usage proxy and gains per owner
  interaction. Dispatch comments now name the model and `new` or `rework` so
  the review can count them.
- `docs/agent-contract.md`: rules 6 and 7 and loop steps 5, 9 and 10. Local
  resources only (verify locally, record the environment honestly, no billed
  runs without per-case owner approval, "untested" rather than parked); a
  pre-dispatch gate; model by task type; a usage review on proxy triggers
  (limit warning, every ~10 dispatches) with throttling at the warning; and
  idle back-off from 5 to 30 minutes (#71, #94).
- `templates/corpus/` — public standards run through the requirements source
  register, as a worked example anyone can check and a regression fixture for
  the fingerprint tooling. First entry: NIST SP 800-53 Rev 4 to Rev 5.2.0 from
  NIST's OSCAL catalogs (public domain in the US, CC0 worldwide), pinned to a
  commit with SHA-256 checksums; the Configuration Management family in full
  (register rows, withdrawn lists, revision diff) and counts for the whole
  catalog. The sources are fetched, not committed. `scripts/oscal-clause-hash.py`
  is the OSCAL front end (list, `--withdrawn`, `--diff`, `--register`,
  `--text`), with the same fingerprint as the template and a stated rule for
  turning a structured control into text. `scripts/corpus-fetch.sh` downloads
  and verifies the pinned sources; `scripts/corpus-test.sh` rebuilds the corpus
  from them and fails on any difference, skipping when offline. The register
  template gains a real worked example beside the synthetic one, and a section
  on the withdrawn convention (retire a number and say where the content went)
  against documents that reuse numbers (#48).
- `docs/pre-publication-rule.md` — before this repo or any part of it becomes
  public, scrub the git history or publish a fresh copy. The material is
  sensitive, not CUI; history is left as is while the repo is private; the
  Pages site's explicit file list is the only public surface. Linked from
  `README.md` and the case-study README (#82).
- `templates/requirements-viewer.html` and its pattern doc — a single-file viewer
  that fetches a `REQ-YYYY-NNN` JSON artifact at runtime and adds per-item review
  markup (OK / Issue / Discuss plus a comment), persisted in `localStorage` and
  filed back as a `human-prompt` issue carrying a machine-readable `annotations`
  map. Reviewing requirements as raw JSON means the reviewer either skims or asks
  for a Markdown duplicate that drifts from the artifact VER traces against;
  because the viewer fetches rather than embeds, there is no second copy to
  drift. Generalised from a private source project: `doc` and `repo` are now
  configurable by query string, and every optional schema block degrades
  gracefully so a minimal conforming document renders with no empty headings.
  Ships with a synthetic example document and a headless-Chromium smoke test.
  Phase 1 documents the review-response format (#6).
- GitHub Pages site that hosts the requirements viewer live with the synthetic
  example loaded by default, plus a minimal landing page (`site/index.html`).
  The repo is private and the site is public, so the site is assembled from an
  explicit include list (`site/include.txt`) by `scripts/build-site.sh`, which
  publishes those files and nothing else and prints the list. The viewer is
  published unmodified: the example lands at the path its built-in default
  already points to. The landing page documents that `?doc=` loads only
  same-site relative paths. `.github/workflows/pages.yml` deploys from `main`
  only and does not enable Pages itself; the owner turns it on once in
  Settings (#70).
- `scripts/svd.sh --site <name>` — takes the baseline for SVD section 3.3 from
  a committed `deployments.toml` (site to installed version) instead of a
  `--from` typed from memory. The file is read from the build commit and parsed
  as a documented TOML subset in portable shell and awk: one `[sites]` table of
  `name = "ref"` lines, comments, other tables skipped. `--deployments <file>`
  names a different file. Exits 2 with a specific message on an unknown site
  (listing the known ones), a missing or uncommitted file, `--site` with
  `--from`, an installed version git does not know or that is not an ancestor
  of HEAD, and any line in `[sites]` outside the subset.
  `templates/deployments.example.toml` is a synthetic example;
  `scripts/svd-test.sh` covers the lookup with invented sites (#36).
- Source register rows carry a project-assigned `label`, and a marked source's
  title is no longer stored outside the controlled boundary. A heading is
  source text, and the `title` column copied it verbatim. Every row now has a
  required `label` in the project's own words, which is what people read;
  `title` is filled only for a public or unmarked source, or in the copy of the
  register kept inside the boundary; and a marked row carries `title_hmac`, the
  HMAC-SHA-256 of the normalised heading under the row's key (the scheme and
  key handling of #49), so a clause that moved and was reworded is still found
  without the heading being stored. `scripts/clause-hash.py` gains
  `--boundary inside|outside` (default `outside`): a keyed listing adds
  `title_hmac` and leaves the title empty, `--diff` accepts a `--key-file` and
  matches titles by keyed fingerprint, and `--register` shows rows by label,
  verifies `title_hmac` (`title same` / `title differs`), reports moves by
  number alone, and exits 2 on a marked row with a verbatim title outside the
  boundary or on a row with no label. Registers without a `label` column still
  read, for rows that may show a title (#65).
- Keyed fingerprints for marked sources in the requirements source register.
  A plain SHA-256 of a short clause lets anyone holding the register confirm a
  guess at the text, and a stored salt does not help. Rows from a marked or
  controlled source now use HMAC-SHA-256 under a key held with the controlled
  copy and never in the repository; public sources keep plain SHA-256 so anyone
  can verify them. The register gains `scheme` and `key_id` columns, and the
  template gains the key-handling rules (generation, storage, rotation, what an
  exposed key means), the tradeoff that outsiders cannot verify keyed rows, the
  short-clause rule, and what the key does not cover (titles are source text;
  publishing derived data is a determination by the document's authority).
  `scripts/clause-hash.py` takes `--key-file` (never a key on the command
  line) and `--key-id`, derives the `key_id` from the key, and with
  `--register` checks each row under its own scheme: a keyed row without its
  key is `no-key` and exits 2, and a plain fingerprint on a marked row is
  warned about. Registers without a `scheme` column read as plain (#49).
- `scripts/clause-hash.py` computes the clause numbers of documents that use
  Word's automatic heading numbering, which it used to refuse. The numbers are
  replayed from `word/numbering.xml` and `word/styles.xml`: numbering on the
  heading style (inherited through `basedOn`) or on the paragraph, levels
  linked to styles, `lvlText` patterns such as `%1.%2`, `start`,
  `startOverride`, and counters that reset when a higher level advances. Only
  decimal multi-level numbering is computed; letters, roman numerals, prefixed
  labels, `lvlRestart` and lists defined through a numbering style are refused
  with a message naming the heading. Fingerprints and typed-number documents
  are unchanged. The tests build each revision of the worked example both
  ways and require identical listings and diffs (#42).
- `scripts/clause-hash.py` — reference tool for the requirements source
  register. Lists each clause of a `.docx` with its title, keyword level, and
  the SHA-256 fingerprint the template defines; `--diff OLD NEW` reports
  `same` / `CHANGED` / `absent` per clause and prints the renumbering map
  (moves found by fingerprint or by title, reused numbers, deletions, new
  clauses, level changes); `--register TSV DOC` re-hashes a register and exits
  1 on drift so it can sit in a test suite. Standard library only, and it never
  prints clause text. `scripts/clause-hash-test.sh` builds synthetic `.docx`
  fixtures from the template's worked example and checks the published
  fingerprints (#25).
- `templates/requirements-source-register.md` — tracing to governing documents
  whose clauses are renumbered or reworded between revisions. The unit of
  traceability is the clause *at a revision*: one register row per (document,
  revision, clause) with title, keyword level, and a SHA-256 fingerprint of the
  clause text, so the text read can be shown without being stored — the sources
  are often export-controlled or CUI. A row without a fingerprint is
  provisional. On a new revision the register is diffed clause by clause
  (`same` / `CHANGED` / `absent` / `pending`) and a renumbering map is kept
  while two revisions are in play. Adds a Source Register section to Phase 1
  and a Revision Changes section to Phase 4: run the diff before any
  verification evidence is written against a newer revision. Worked example is
  synthetic, with reproducible fingerprints (#16).
- `templates/reproducible-sbom-and-dependency-policy.md` — treat the SBOM like
  a lockfile: a pinned `cargo-cyclonedx` with `SOURCE_DATE_EPOCH` fixed produces
  the same CycloneDX 1.6 bytes from the same `Cargo.lock`, the file is
  committed, and CI regenerates and fails on any difference. Paired with a
  `cargo-deny` policy (advisories, licence allowlist, bans, sources) and a
  workflow that also runs weekly, so a newly published advisory surfaces
  without a code change. Embeds `scripts/sbom.sh`, `deny.toml` and the
  workflow, generalized from Ames-Window `e6c2add`. Maps to NIST SP 800-53
  CM-8, SP 800-218 PS.3.2, the NTIA minimum elements and ECMA-424 (#18).
  The snippets were run on a synthetic Rust workspace on 2026-11-21
  (cargo-cyclonedx 0.5.10, cargo-deny 0.20.2 and 0.22.0); the workflow itself
  has not run in GitHub Actions. That run found that the generator writes the
  absolute checkout path into the SBOM, so the drift check could not pass on a
  second machine; `sbom.sh` now rewrites it. `deny.toml` sets
  `unmaintained = "all"`, the default before cargo-deny 0.22.0, and the
  workflow uses `actions/checkout@v7` (#32).
- `.claude/settings.json` — a committed Claude Code permission allowlist for
  the Product Owner session's issues-only job (`gh repo view`,
  `gh issue list/view/create/comment/edit`, `gh label list`,
  `gh pr list/view/diff`), so it runs without permission prompts.
  Closing issues, merging or editing PRs, git, builds and file writes still
  prompt. The rules are project-wide, and `docs/agent-contract.md` says what
  that means for the other sessions (#40).
- `templates/charter-enforcement.md` — enforce a "SHALL NOT have capability X"
  requirement by the absence of the components that would provide it, in three
  layers: `cargo-deny` crate and feature bans for third-party code, a CI grep
  for the project's own source, and a decision memorandum that names the
  mechanisms and their known limits. Maps to NIST SP 800-53 CM-7 (Least
  Functionality): the strongest form is to have nothing to restrict. Extracted
  from Ames-Window `e6c2add`. The ban fragment was syntax-checked only when
  this entry was written; it has since been run locally (#47, recorded in the
  template);
  the source check was run against synthetic sources, and the misses it showed
  (grouped imports, subprocesses, foreign-function calls) are tabulated. Adds
  a guard the source lacked: a check with no directory to search now fails
  instead of passing. Adds the matching constraint and CM-7 to Phase 2 (#20).
- `needs-input` label in `scripts/bootstrap-labels.sh` and the Phase 5 label
  scheme — the first five labels record what happened, this one records what is
  waiting on a human. It goes on when an agent asks a question and comes off
  when the question is answered, not when the issue is closed, so delivered work
  can still carry a visible open question (#11).
- Phase 6, Risk: `phases/06-risk.md` and `scripts/risk.sh`. Residual risk had no
  home; it ended up as the last paragraph of a decision memorandum, where no one
  owned or reviewed it. The register (`RISK-YYYY-NNN.json`, NIST SP 800-30
  Rev. 1 vocabulary) records each risk, the REQ ids that control it, the
  residual, a response, an owner and a review trigger. `scripts/risk.sh` renders
  a Markdown view and exits 1 when a control names a REQ id that does not exist,
  so the register cannot drift from the requirements; it also fails on an
  accepted risk that cites no decision memorandum, a closed risk with no
  reference, and ratings off the scale, and `--check` fails when the committed
  view is stale. The phase also says why an outcome requirement such as "free
  from known vulnerabilities" needs an exception clause for accepted risks.
  Backported from Ames-Window; `scripts/risk-test.sh` covers the script on a
  synthetic register. Derived outcome requirements (`satisfied_by`) are not in
  this change (#22). The `response` values are the risk responses of NIST
  SP 800-39 §3.3 (Task 3-1), checked against the publication; `transfer` stands
  for its "risk sharing or transfer" (#61).
- `templates/svd-release-workflow.md` — a GitHub Actions workflow that runs
  when a release is published, checks out the release tag with the full history
  (`fetch-depth: 0`; `svd.sh` exits 2 on a shallow checkout), runs
  `scripts/svd.sh` and attaches the SVD to the release with
  `gh release upload`. A manual run does the same for an existing release and
  takes the recipient's installed version as the baseline. `contents: write` on
  the one job, read-only otherwise. `templates/gitignore-base` now ignores
  `build/svd/`. The `run:` steps were exercised locally on a synthetic
  repository with the upload stubbed; the workflow has not been run on GitHub
  Actions (#37).
- `templates/software-version-description.md` and `scripts/svd.sh` — a
  MIL-STD-498 Software Version Description (DI-IPSC-81442) generated from the
  repository at one commit. Section 3.3, "changes installed", is written for a
  recipient, and releases outnumber installations: `--from <ref>` sets the
  baseline to the version the recipient has installed, lists the releases in
  between as skipped, and includes their changes. The file inventory with
  SHA-256, the change list and an optional CycloneDX SBOM summary are read from
  the commit, never the working tree, so the same commit gives the same bytes.
  Prose sections come from committed fragments under `docs/svd/`; a missing
  fragment is reported as missing, never as "None". Exits 2 on a baseline that
  is not an ancestor of HEAD and on a shallow checkout, both of which would
  otherwise give a plausible, wrong document. Backported from Ames-Window;
  `scripts/svd-test.sh` covers it on a synthetic repository (#19).
- `scripts/svd.sh` refuses a baseline ref that starts with `-` (exit 2, named
  as the cause) before any git command sees it, so a value such as
  `--from --output=foo` can never be read as a git option. One `check_ref`
  helper does this and the tag-or-commit check, for every ref that does not
  come from git itself (#53).
- `templates/ver-check-ci-workflow.md` — a GitHub Actions workflow that runs
  `scripts/ver.sh --check` on every REQ document, on pull requests and on pushes
  to main, so a stale verification matrix, a missing anchor or an orphaned
  requirement fails the build instead of waiting for someone to remember the
  check. Read-only permissions, no path filter, nothing to install. Phase 4
  step 8 points at it. The `run:` step was exercised locally on a synthetic
  project; the workflow has not been run on GitHub Actions (#30).
- Evidence anchors in the Phase 1 REQ schema, and `scripts/ver.sh` to generate
  the Phase 4 verification matrix from them. Each requirement now carries
  `evidence` (a file and a fixed string found in it) or `status: "open"` with a
  `tracking` issue. Phase 4's own criterion, "file paths and line numbers are
  current, not stale", could not be met by a hand-written VER document, which is
  stale on the next commit that moves a line. The generator looks the line up
  every run, exits 1 on a missing anchor, on a requirement with neither evidence
  nor an open status, and on an open requirement with no tracking issue, and
  `--check` fails when the committed matrix differs from a fresh run. The fields
  are additive, so existing REQ documents and readers are unaffected. Backported
  from Ames-Window; `scripts/ver-test.sh` covers it on a synthetic project (#17).
- Phase 1 rule that a project's requirement IDs are never reused or renumbered.
  A removed requirement keeps its ID with `status: "deleted"`, `deleted_in`
  (the baseline or date) and `superseded_by` (the IDs that now carry its
  content), and a new requirement always gets a fresh ID. A reused ID makes
  every old trace, test and evidence anchor resolve to a different requirement
  without anything failing. `scripts/ver.sh` passes a deleted requirement
  without evidence and keeps it in the VER matrix as **DELETED**. It exits 1 on
  an incomplete deletion record, on a `superseded_by` ID that is absent or
  itself deleted, and on an ID that appears twice. The optional `--since REF`
  compares against the REQ document at a git commit and fails when an ID has
  disappeared or a deleted ID is live again. Modelled on the NIST SP 800-53
  "withdrawn" convention (#51).
- `scripts/ver.sh` warns when an evidence anchor's `pattern` matches more than
  one line of its file, naming the requirement, the file, the pattern and the
  match count, and `--check` exits 1 on it. The first match used to win
  silently, so an unrelated edit could move an anchor onto the wrong line with
  the matrix still reporting PASS (#28).
- Phase 1 "Anchor Styles" documents the two kinds of evidence anchor that
  `scripts/ver.sh` already supports, a code snippet or a requirement tag in a
  comment, with the tradeoff between them, a suggested default by verification
  method, and the review rule that whoever edits tagged code confirms the
  requirement still holds. The framework mandates neither. Each project records
  its choice in a decision memorandum. Phase 4 lists a stale tag among the
  things the generator does not establish (#54).
- `templates/synthetic-fixtures-for-cui-projects.md` — how to test and document
  code whose every input is controlled. Fixtures encode the *shapes* that break
  code, never samples of the data, using reserved documentation values
  (RFC 5737 / 3849 / 2606 / 7042) so a collision with a real assignment is
  impossible by construction. Extracted from a private source project, 2026-08-27, after
  an agent pasted a real address and two payload names into a GitHub issue as
  evidence a feature worked; the same values had reached four unpushed commit
  messages and several docstrings. Documents the scrub-before-push ordering and
  a diff-grep check. Ports Phase 4 verification onto projects that previously
  had none, because their only evidence could not be committed.
- `LICENSE` — MIT, matching the license posture the case study assumes.
- `README.md` — repository map and a five-step Getting Started, so `phases/`,
  `templates/`, `case-studies/`, and `scripts/` are reachable from the front door.
- `docs/DI-SE-001-process-overview.tex` / `.pdf` — one-page desk instruction
  summarizing the five-phase framework, traceability model, governing standards,
  and adoption path. Built from the house desk-instruction style in
  `templates/git-workflow-desk-instruction.tex`; LaTeX source committed alongside
  the PDF. Agent-drafted, pending human review of record.
- `templates/local-llm-endpoint.md` — local LLM endpoint pattern on llama.cpp,
  replacing the Ollama-based local-agent pattern (#2). Embeds the reference
  client; verified against llama.cpp `b10470`.
- `case-studies/airgapped-dev-stack/LLAMA-CPP-RUNTIME.md` — the server side
  of the Ollama → llama.cpp migration for the airgapped-dev-stack case study (#2):
  build-from-source procedure pinned to llama.cpp `v1.0.0` with a flag set that
  leaves no HTTPS client and no web UI in the binary; a model register for
  Qwen2.5-Coder GGUF files (repository, revision, size, SHA-256, licence); the
  mapping from Ollama options and environment variables to `llama-server`
  flags; launch configuration; endpoint checks; Ollama decommission steps.
  Primary model is 14B Q4_K_M (Apache 2.0). The 3B size is excluded: it is
  under the non-commercial Qwen Research License, unlike the other five sizes.
  Build flags, endpoints and the checksum method were verified on macOS arm64
  with the 0.5B model; nothing has run on Tier 3 Windows, and the document
  lists what is unverified.
- `scripts/extract-gguf-from-ollama.sh` — extracts a GGUF plus a provenance
  record from an Ollama blob store, so migrating costs no re-download and
  Phase 4 gets evidence of which weights are on the node.
- `case-studies/airgapped-dev-stack/bootstrap-usb/bootstrap.ps1` and
  `runtime/start-llama-server.ps1` — the two PowerShell scripts the Phase 0
  runbook specified but did not have (#57). `bootstrap.ps1` installs Python
  and Git from the USB, then stages `llama-server.exe` and the model, checking
  the binary against the build record and every GGUF against the model
  register; a file is renamed into place only after its hash matches.
  `start-llama-server.ps1` re-checks both hashes and runs the §5.1 launch line
  on `127.0.0.1:8080`, with the host and port fixed. Neither makes a network
  request. Written for Windows PowerShell 5.1; parse-checked, linted and run
  against a synthetic kit under PowerShell 7 on macOS, and not yet run on
  Windows.
- `LLAMA-CPP-RUNTIME.md` §9 — the first hands-on run of the case study's
  runtime (#56), on an Apple Silicon Mac: hardware probe, a filled-in build
  record for llama.cpp `v1.0.0` with Metal, the 14B Q4_K_M file checked against
  the register, `-ngl` and `-c` tuning with tokens per second and memory, and
  where the model is kept and how to remove it. Apple Silicon / Metal joins
  CUDA, Vulkan and CPU-only as a supported backend and is the only tested one.
  Two results change the picture. Qwen2.5-Coder-14B does not emit tool calls
  that `llama-server` can parse (0 of 27 direct requests, 0 of 6 opencode
  runs), so opencode cannot drive it and the model choice is an open decision.
  And direct `llama-server` was no faster than Ollama 0.34.4 on the same
  weights, because that Ollama version runs a bundled `llama-server`. The
  Windows Tier 3 configuration remains untested.
- `LLAMA-CPP-RUNTIME.md` §9.9 and
  `bootstrap-usb/runtime/qwen2.5-coder-tool-calls.jinja` — the tool-call fault
  from §9.5 has a fix that keeps the registered model (#56). The embedded chat
  template asks for `<tool_call>` tags, which are special tokens the Coder
  models never produce. A replacement template that differs on three lines
  (`<function_call>` in their place), passed with `--chat-template-file`, gave
  27 of 27 parseable calls from the 14B model and 6 of 6 opencode runs (read
  and edit), against 0 of 27 with the embedded template. The 7B file was
  downloaded, matched its register hash, and behaves the same on format (0 of
  27, then 27 of 27) but worse as an agent (opencode edit 2 of 3, unrequested
  calls). No other model family was evaluated. The template has a register
  row with its SHA-256 (§3.4); it is not yet passed by the launch script, and
  adopting it is an open decision. Tested on Apple Silicon only.
- `LLAMA-CPP-RUNTIME.md` §5.3 — starting `-ngl` and `-c` values for each
  GPU-memory size (CPU only, 4, 6, 8, 12 and 16 GB or more, and Apple unified
  memory), so the stack is not tuned for one laptop (#56). The values are
  arithmetic from the Metal allocations in §9.4; every row but Metal is marked
  untested.
- `scripts/bootstrap-labels.sh` — creates the `human-prompt`, `agent-output`,
  `decision`, `critical`, and `minor` labels that Phase 5 queries against. The
  scheme was specified in `phases/05` but had never been created on any repo.
- Governing standards register in `phases/01-requirements.md` — Phase 1 step 1
  now produces `docs/standards.md` with four sections: Normative, Not applicable
  with reason, Context only, and the BCP 14 statement. Adds an explicit option
  that only openly published standards are normative, so every requirement can
  be checked against its source by anyone who can read the repository;
  paywalled standards the framework itself cites (ISO/IEC/IEEE 29148, IEEE 1028,
  ISO/IEC 25010) then sit under Context only and bind nothing. Includes a
  skeleton. Backported from Ames-Window `e6c2add` (#21).
- Change classes in `phases/05-version-control.md` — for a project under a
  control board, the board approves a Standard / Normal / Major classification
  table once instead of individual changes. Changing the table is itself Major,
  and misclassification is a finding. Maps to NIST SP 800-53 CM-3, CM-9 and
  AC-5, and SP 800-128 (#21).
- `scripts/clause-hash.py --text` — fingerprints one clause read from standard
  input, for text copied from a PDF or a plain-text source, with the same
  `normalise()` as a `.docx` clause: the reference-exact alternative to the
  locale-dependent `clause_sha256` shell function. Prints the SHA-256, or with
  `--key-file` the HMAC-SHA-256, the scheme and the `key_id`. `--title
  --key-file` prints a heading's `title_hmac` the same way and refuses to run
  without a key. Standard input is decoded as UTF-8 whatever the locale;
  invalid UTF-8 and empty input are refused, a leading byte order mark is
  hashed with a warning, and the text is never echoed. Neither mode combines
  with a `.docx` argument or another mode. `clause-hash-test.sh` runs the four
  published test vectors through it (#77).

### Fixed
- Dogfood review (#120):
  - Four rules under `phases/` were written with a lowercase "must", which by
    the framework's own BCP 14 rule binds nothing: two constraints in
    `phases/lifecycle/implementation.md`, the `superseded_by` rule in
    `phases/lifecycle/requirements.md` and the verification-entry rule in
    `phases/lifecycle/verification.md`. They now say SHALL and SHALL NOT.
  - `docs/pre-publication-rule.md` called the GitHub Pages site "the only
    public surface". Pages is not enabled; the sentence now says the site is
    planned and not live.
  - `README.md` names `scripts/loop-audit.py` in the scripts row.
- Inconsistencies found by the consistency review (#119):
  - `docs/DI-SE-001-process-overview` (`.tex` and rebuilt PDF, still one
    page) had not followed the split of configuration management: Transition
    was drawn as a stage with no content, and Technical Data Management was
    missing from the cross-cutting band.
  - `README.md` and `templates/requirements-viewer.md` gave the issue labels
    and the interaction log to Configuration Management; they belong to
    Technical Data Management.
  - `README.md`: the repository map gains rows for `docs/` and `site/` and
    names every script and template.
  - `phases/lifecycle/verification.md`: the Output Format table has the six
    columns `scripts/ver.sh` writes. It and `requirements.md` say a
    requirement without evidence is a defect unless it is open or deleted.
    `requirements.md` says `note` where it said "notes".
  - `phases/cross-cutting/risk.md` lists the two checks of `scripts/risk.sh`
    it left out (a risk with no `id`; `controls` that is not a list).
  - `phases/README.md`: eight rows of the handbook cross-reference have all
    six sources, where it named four.
  - `templates/ver-check-ci-workflow.md` lists every cause of failure;
    `templates/requirements-source-register.md` says "author" where it said
    "engineer"; `templates/local-llm-endpoint.md` says rollback takes two
    environment variables, as its own text explains.
  - Case studies: the last "Track B", "corporate network" for "Company
    network", an open assumption about the 14B model that the same runbook
    had already answered, a script described as "the launch line, nothing
    else", and a reference to commands "described below" that are in the
    other plan.
  - This file gains the `[Unreleased]` comparison link.
- Script review fixes (#117; IDs are those of `docs/reviews/2026-11-22-scripts.md`):
  - `scripts/build-site.sh` deleted whatever directory it was given as output,
    including the repository or a directory that holds it. It now refuses
    those (S-01). It also dropped a last line of the include list that had no
    newline, kept a carriage return in a published file name, and published a
    file reached through a symlinked directory (S-07, S-08, S-16).
  - `scripts/ver.sh REQ.json --check` and `scripts/risk.sh RISK.json REQ.json
    --check` took `--check` as the output path, wrote a file of that name and
    exited 0, checking nothing. A flag after the paths is now exit 2 (S-02,
    S-03).
  - `scripts/ver.sh`: malformed input is exit 2 with a message, not a `jq`
    error and exit 5; a pattern that holds a newline no longer passes on one
    of its lines; a requirement with no `id` is a defect; an ID with a `|` is
    escaped; a `document_id` with a `/` is refused (S-06, S-11, S-13 to S-15).
  - `scripts/risk.sh`: `references` that is not a list is a defect, not a `jq`
    error; `--help` works; the usage text is no longer cut out by line number
    (S-12, S-20).
  - `scripts/extract-gguf-from-ollama.sh` failed on Python 3.9, which is the
    `python3` a Mac ships: it called `hashlib.file_digest` (3.11). It now
    hashes in blocks (S-04).
  - `scripts/clause-hash.py` hashed the text of a tracked move twice, at its
    old place and its new one. The old place is now left out, as a deletion
    is. Fingerprints of documents without tracked moves are unchanged (S-05).
  - `scripts/clause-hash.py` and `scripts/oscal-clause-hash.py`: a register
    that is not UTF-8, or a catalog of the wrong shape, exited 1 with a
    traceback. Exit 1 means drift; these are now exit 2 (S-09, S-10).
  - `scripts/corpus-fetch.sh` skipped a last row with no newline, validation
    included; accepted any 64 characters as a checksum; and downloaded again
    on every run when the checksum was in upper case (S-07, S-16, S-17).
  - `scripts/svd.sh`: a tag with a `/` put the default output in a
    subdirectory, where the release workflow does not look; `--name` with a
    `|` and a file name with a newline broke their table rows (S-18, S-19).
  - `templates/requirements-viewer-smoke-test.py` left `templates/_minimal.json`
    in the working tree when the browser could not start (S-21).
  - Headers of six scripts now state their exit codes (S-23).
  - Three sentences that no longer matched the scripts, in
    `templates/ver-check-ci-workflow.md`,
    `templates/software-version-description.md` and
    `phases/lifecycle/requirements.md` (D-01 to D-03).
- Citation errors found by the citations review (#118):
  - `phases/README.md`: the NASA handbook calls it "the left side of the SE
    engine" in §2.3, not §2.2.
  - `README.md`: SP 800-53 AU-3 is "Content of Audit Records" and SA-11 is
    "Developer Testing and Evaluation".
  - "IEEE 29148" is ISO/IEC/IEEE 29148, in `README.md`, the Requirements and
    Verification stages, the process overview and the viewer example.
  - `templates/reproducible-sbom-and-dependency-policy.md`: CycloneDX 1.6 is
    ECMA-424 1st edition (the 2nd is 1.7), and SSDF PS.3.2 is quoted in full.
  - `templates/corpus/nist-sp-800-53/README.md` gives the Rev 4 title as well.
  - `phases/cross-cutting/configuration-management.md`: the Keep a Changelog
    categories include Deprecated.
  - `docs/DI-SE-001-process-overview.tex` and its PDF: "NIST SP 800-53",
    "NIST SP 800-171" and "NIST SP 800-30 Rev. 1".
- The opencode provider block in the case study's `PHASE-0-WINDOWS-BOOTSTRAP.md` Step 4
  did not work: `"type"` / `"url"` fail with `Invalid URL`. Replaced with the
  tested `npm` / `options.baseURL` form, and removed two config keys from
  Step 5 that opencode's schema does not have (#57).
- Requirement-keyword citations now name BCP 14 (RFC 2119 + RFC 8174) rather than
  bare RFC 2119, in `README.md`, `phases/01-requirements.md`, and
  `docs/DI-SE-001-process-overview.tex`/`.pdf`. RFC 2119 alone said only that the
  keywords are "often capitalized", leaving an auditor room to argue a lowercase
  "should" in a rationale field is normative; RFC 8174 settles it — keywords bind
  only in ALL CAPS. That matters here because agent-drafted rationale prose is
  full of lowercase "should" and "may" as ordinary English. Adds a
  `keyword_convention` field to the REQ output schema so generated artifacts
  carry the rule rather than depending on the reader knowing it (#7).
- `scripts/bootstrap-labels.sh` aborted with `ARGS[@]: unbound variable` when
  run without an `owner/repo` argument. Expanding an empty array as
  `"${ARGS[@]}"` under `set -u` is an error in bash 3.2, which macOS ships as
  `/bin/bash` — so the script worked on any modern bash and failed on the
  default path for anyone bootstrapping on a stock Mac. Uses the
  `"${ARGS[@]+"${ARGS[@]}"}"` expansion instead (#11).
- `README.md` — the *Relationship to Other Repos* table pointed at `ai-agents`,
  which 301-redirects; repointed to the canonical repository, which is private and so not linked here (#4).

## [0.1.0] - 2026-02-09

### Added
- README with process overview, standards framework, traceability model, and key principles
- Phase documentation: requirements, implementation, decision documentation, verification, version control
- Relationship mapping to ai-agents, Scrum, and WhitePaper repos
- Applicability statement: government, safety-critical, information-critical, CAD/construction, hardware

[Unreleased]: https://github.com/brucedombrowski/se-framework/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/brucedombrowski/se-framework/releases/tag/v0.1.0
