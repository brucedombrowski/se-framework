# Systems Engineering Process

A reusable systems engineering process framework for AI-assisted development projects. Defines *how* work is done — lifecycle stages, cross-cutting processes, standards, traceability, and process artifacts.

Version 0.1.0 · [CHANGELOG](CHANGELOG.md) · [MIT License](LICENSE)

## Relationship to Other Repos

| Repo | Defines | Scope |
|------|---------|-------|
| **systems-engineering** (this) | *How* — process, stages, standards, ceremonies | Process framework |
| An agent-definitions repository (private; link when public) | *Who* — agent roles and templates | Agent definitions |
| A sprint-cadence repository (private; link when public) | *When* — sprint cadence and orchestration | Project management |
| A research-paper repository (private; link when public) | *What* — academic documentation | Research paper |

## Repository Map

| Path | Contents |
|------|----------|
| [`phases/`](phases/) | The lifecycle stages ([`lifecycle/`](phases/lifecycle/)) and cross-cutting processes ([`cross-cutting/`](phases/cross-cutting/)) in full — purpose, the process or practice, governing standards and the agent role for each, and for most of them inputs, an output format and quality criteria as well — with an [index](phases/README.md) that lays them out on the V model. The normative source; the summaries below are abridged. |
| [`templates/`](templates/) | Reusable patterns extracted from real projects: [desk instruction](templates/git-workflow-desk-instruction.tex) ([PDF](templates/git-workflow-desk-instruction.pdf)) for browser-based reviewers, [analyst-dashboard ingestion](templates/analyst-dashboard-ingestion.md), [BugReporter](templates/bug-reporter.md) for CUI-safe failure diagnostics, [headless-HTML smoke test](templates/headless-html-smoke-test.md), [synthetic fixtures](templates/synthetic-fixtures-for-cui-projects.md) for testing code whose real data is CUI, a [local LLM endpoint](templates/local-llm-endpoint.md) on llama.cpp, a [reproducible SBOM and dependency policy](templates/reproducible-sbom-and-dependency-policy.md) for Rust with a CI drift check, [charter enforcement](templates/charter-enforcement.md) for a "SHALL NOT" held by a dependency ban, a [CI workflow](templates/ver-check-ci-workflow.md) that fails when the verification matrix is stale, a [requirements source register](templates/requirements-source-register.md) for tracing to governing documents that renumber or reword clauses between revisions, a [Software Version Description](templates/software-version-description.md) generated from the repo, with an [example `deployments.toml`](templates/deployments.example.toml) for its per-site baseline, a [release workflow](templates/svd-release-workflow.md) that attaches it to the release, a [requirements viewer](templates/requirements-viewer.md) for human markup of REQ JSON (with a synthetic [example](templates/requirements-viewer-example.json) and a [smoke test](templates/requirements-viewer-smoke-test.py)), a [baseline `.gitignore`](templates/gitignore-base), and the kit for [adopting the backlog loop](templates/backlog-loop-adoption.md) in another repo: an [agent contract](templates/agent-contract.md) with placeholders and an [example loop policy](templates/loop-policy.example.toml). |
| [`case-studies/`](case-studies/) | Worked examples. [Windows Laptop Dev Stack](case-studies/windows-laptop-dev-stack/) applies the framework to a CUI-bearing workflow on a locked-down Company-issued laptop, with a bounded escalation path to a frontier model. [Airgapped USB Dev Stack](case-studies/airgapped-usb-dev-stack/) is a stub for the network-airgapped variant, a live-Linux USB. |
| [`scripts/`](scripts/) | Project bootstrap helpers. [`bootstrap-labels.sh`](scripts/bootstrap-labels.sh) creates the issue labels Technical Data Management depends on. [`ver.sh`](scripts/ver.sh) generates the verification matrix from the evidence anchors in a REQ document, and `--check` fails when it has gone stale. [`clause-hash.py`](scripts/clause-hash.py) fingerprints the clauses of a `.docx` and diffs two revisions into a renumbering map, for the requirements source register. [`oscal-clause-hash.py`](scripts/oscal-clause-hash.py) does the same for an OSCAL catalog, and [`corpus-test.sh`](scripts/corpus-test.sh) rebuilds the [public-standards corpus](templates/corpus/) from pinned sources and fails on drift. [`svd.sh`](scripts/svd.sh) generates a MIL-STD-498 Software Version Description for a commit, with the recipient's installed version as the baseline for its change list, given by hand or looked up by site in a `deployments.toml`. [`risk.sh`](scripts/risk.sh) validates a risk register against the REQ document its controls come from and renders the Markdown view; `--check` fails when the view has gone stale. [`corpus-fetch.sh`](scripts/corpus-fetch.sh) downloads the corpus's pinned sources, [`extract-gguf-from-ollama.sh`](scripts/extract-gguf-from-ollama.sh) copies a model file out of an Ollama store for the [local LLM endpoint](templates/local-llm-endpoint.md), [`build-site.sh`](scripts/build-site.sh) assembles the public site from [`site/include.txt`](site/include.txt), and [`review-checks.sh`](scripts/review-checks.sh) runs every test suite and every [review check](docs/reviews/README.md) in one command, among them [`citation-check.py`](scripts/citation-check.py), [`consistency-check.py`](scripts/consistency-check.py), [`sensitivity-check.py`](scripts/sensitivity-check.py) (with its pattern template [`sensitive-patterns.example`](scripts/sensitive-patterns.example)) and [`review-lint.py`](scripts/review-lint.py). [`loop-audit.py`](scripts/loop-audit.py) audits the GitHub record against the [agent contract](docs/agent-contract.md); it reads through `gh`, so it is run by hand and is not part of that command. [`getting-started-check.sh`](scripts/getting-started-check.sh) runs the commands of Getting Started below in a temporary copy of this repository and takes a toy project down the chain, so a step that stops working is found (it is part of that command). Each script has a `scripts/*-test.sh` beside it where one exists. |
| [`docs/`](docs/) | The framework applied to this repository: the one-page overview [`DI-SE-001`](docs/DI-SE-001-process-overview.pdf) (source: [`.tex`](docs/DI-SE-001-process-overview.tex)), its own requirements ([`REQ-2026-001`](docs/REQ-2026-001.json)), generated verification matrix ([`VER-2026-001`](docs/VER-2026-001.md)), risk register ([`RISK-2026-001`](docs/RISK-2026-001.md)) and decision memoranda ([`DM-2026-001`](docs/DM-2026-001.md), [`DM-2026-002`](docs/DM-2026-002.md), [`DM-2026-005`](docs/DM-2026-005.md)); the [agent contract](docs/agent-contract.md) and [loop policy](docs/loop-policy.toml) the backlog loop runs under; dated [review records](docs/reviews/README.md) with their checks and checklists, and [usage reviews](docs/usage-reviews/); and the [pre-publication rule](docs/pre-publication-rule.md). |
| [`site/`](site/) | Source of the public GitHub Pages site: a landing page and an explicit [list of published files](site/include.txt). See [`site/README.md`](site/README.md). |

## Getting Started

Adopting the framework on a new project. The scripts named below are in this repository's [`scripts/`](scripts/); nothing installs them. Clone this repository and either copy `scripts/` into your project or call each script by its path from your project's root. The commands are written as run from the root of this repository. They need bash 3.2 or later, `git`, `jq` and `python3`, and step 1 also needs `gh`, logged in.

1. **Set up the interaction log.** `./scripts/bootstrap-labels.sh owner/repo` creates the `human-prompt`, `agent-output`, `decision`, `critical`, `minor`, and `needs-input` labels that [Technical Data Management](phases/cross-cutting/technical-data-management.md) queries against.
2. **Give the backlog loop its rules, if an unattended agent will work the issues.** Copy [`templates/agent-contract.md`](templates/agent-contract.md) to `docs/agent-contract.md` and [`templates/loop-policy.example.toml`](templates/loop-policy.example.toml) to `docs/loop-policy.toml`, and commit both to the default branch. In the contract, fill in each `{{PLACEHOLDER}}`: what the repo is, and the folders work goes in. In the policy, check the models and the owner's availability. Without the contract, `/backlog` under `/loop` has no rules to follow and asks which issue to claim in a chat nobody is watching. [Adopting the backlog loop](templates/backlog-loop-adoption.md) has the steps, the `knob-change` label the loop also needs, and what `/backlog` is required to do when the contract is missing.
3. **Name the governing standards.** Decide what actually binds the project — NIST, FIPS, IEEE, domain-specific — before any code exists, and write it down in a [standards register](phases/lifecycle/requirements.md#governing-standards-register): normative, not applicable, context only. Everything downstream cites these.
4. **Capture requirements.** Have the agent draft `REQ-YYYY-NNN` JSON from those standards; review it yourself in [`templates/requirements-viewer.html`](templates/requirements-viewer.html), which renders the JSON and files your markup back as a `human-prompt` issue. See [Requirements](phases/lifecycle/requirements.md) for the schema and quality criteria.
5. **Build to the baseline**, writing a `DM-YYYY-NNN` memorandum the moment a choice has two defensible options ([Decision Documentation](phases/cross-cutting/decisions.md)).
6. **Verify from the code, not from memory.** Generate `VER-YYYY-NNN` with [`scripts/ver.sh`](scripts/ver.sh) (`scripts/ver.sh docs/REQ-2026-001.json`, and `scripts/ver.sh --check docs/REQ-2026-001.json` in CI), which traces each requirement's evidence anchor to a file and line; fix every orphan before baselining ([Verification](phases/lifecycle/verification.md)).
7. **Give residual risk an owner.** Record what each decision leaves behind in `RISK-YYYY-NNN` JSON, with controls that are REQ ids, and run [`scripts/risk.sh`](scripts/risk.sh) (`scripts/risk.sh docs/RISK-2026-001.json docs/REQ-2026-001.json`) so the register cannot drift from the requirements ([Risk Management](phases/cross-cutting/risk.md)).

Read [the Windows laptop dev stack case study](case-studies/windows-laptop-dev-stack/) for how this looks against real constraints.

## Lifecycle Stages and Cross-Cutting Processes

The framework follows the systems engineering V model. **Lifecycle stages** run down the left side (definition) and up the right (realization), and each right-side stage checks the left-side stage it pairs with: Verification checks Requirements. **Cross-cutting processes** run at every stage. The [index in `phases/`](phases/README.md) has the V, the pairings, the stages that are named but have no content yet, and the open handbooks each one maps to.

### Lifecycle stages

#### [Requirements](phases/lifecycle/requirements.md)
- Identify governing standards (NIST, FIPS, IEEE, domain-specific) and record them in a standards register; only openly published standards are normative by default, and a paywalled standard binds only through a decision memorandum
- Generate structured requirements in machine-readable format (JSON)
- Use BCP 14 (RFC 2119 + RFC 8174) keywords (SHALL, SHOULD, MAY) — normative only in ALL CAPS
- Human reviews AI-generated requirements for accuracy and completeness

#### [Implementation](phases/lifecycle/implementation.md)
- Code within constraints defined by requirements
- Use platform-provided libraries for security-critical operations
- Agent operates within the project instruction file context (e.g. `AGENTS.md`)
- Compliance-relevant values documented with standard citations

#### [Verification](phases/lifecycle/verification.md)
- Map each requirement to implementation evidence
- Verification matrix: requirement → file → line → method
- Methods: inspection, test, analysis
- Cross-reference integrity between REQ, VER, DM, and source

#### [Transition](phases/lifecycle/transition.md)
- Release process: version heading, comparison links, tagged release
- Software Version Description (MIL-STD-498 DI-IPSC-81442) generated from the repository by `scripts/svd.sh`, baselined on what the recipient has installed
- Release workflow attaches the SVD to the release

Placeholders, named in the [index](phases/README.md#lifecycle-stages-the-v) and without content yet: stakeholder expectations and concept of operations, architecture and design, integration, validation.

### Cross-cutting processes

#### [Decision Documentation](phases/cross-cutting/decisions.md)
- Formal decision memoranda for design choices
- Template-wrapper pattern for consistency
- Minimum two options considered per decision
- Rationale with regulatory references
- Markdown or LaTeX; the four sections are the requirement, not the file format

#### [Configuration Management](phases/cross-cutting/configuration-management.md)
- Git as audit trail (NIST SP 800-53 CM-3)
- Semantic versioning (semver.org)
- Changelog (keepachangelog.com)
- Change classes for projects under a control board: the board approves the classification table once, not each change

#### [Technical Data Management](phases/cross-cutting/technical-data-management.md)
- GitHub issues as structured interaction log (NIST SP 800-53 AU-2, AU-3, AU-12)
- Labels: `human-prompt`, `agent-output`, `decision`, and `needs-input` for what is blocked on a human
- Audit queries: every directive, deliverable, decision, and open question is one `gh issue list` away

#### [Risk Management](phases/cross-cutting/risk.md)
- Risk register in NIST SP 800-30 vocabulary: likelihood, impact, residual, response, owner, review trigger
- Controls are REQ ids; `scripts/risk.sh` fails when one does not exist, or is a deleted requirement on a risk that is not closed
- An accepted risk cites a decision memorandum, and the memorandum cites the risk
- Closing a risk is a status change with a reference, never a deletion
- Runs at every lifecycle stage: risks are identified, re-assessed and retired throughout

Placeholders, named in the [index](phases/README.md#cross-cutting-processes-technical-management) and without content yet: technical planning, requirements management, interface management, technical assessment.

## Standards Framework

The Access column says whether the full text can be read free of charge. Only openly published standards are normative by default ([Requirements](phases/lifecycle/requirements.md#default-only-openly-published-standards-are-normative)); a paywalled standard becomes normative only through a decision memorandum ([Decision Documentation](phases/cross-cutting/decisions.md#when-to-create-a-decision-memo)). The framework applies this to itself: no row marked Paywalled is normative here. Those rows are informative, they supply vocabulary and practices, and no requirement cites them as its `standard`. No open equivalent is named for them, because none was confirmed.

### Process Standards
| Standard | Application | Access |
|----------|------------|--------|
| IEEE 1028-2008 (inactive) | Software Reviews and Audits | Paywalled; context only |
| ISO/IEC/IEEE 29148 | Requirements Engineering | Paywalled; informative only |
| MIL-STD-498 (cancelled 1998, superseded by IEEE/EIA 12207) | Software Development and Documentation | Open, public domain: [ASSIST Quick Search](https://quicksearch.dla.mil/). Cited as an open reference |
| ISO/IEC 25010 | Software Quality | Paywalled; informative only |
| Scrum Guide | Iterative delivery framework | Open: [scrumguides.org](https://scrumguides.org/) |
| BCP 14 (RFC 2119 + RFC 8174) | Requirement level keywords | Open: [rfc-editor.org](https://www.rfc-editor.org/info/bcp14) |

### Security & Compliance Standards
| Standard | Application | Access |
|----------|------------|--------|
| NIST SP 800-53 | Security and Privacy Controls | Open: [Rev. 5](https://doi.org/10.6028/NIST.SP.800-53r5). Control text was read in release 5.2.0 |
| NIST SP 800-171 | Protecting CUI in Nonfederal Systems | Open: [Rev. 3](https://doi.org/10.6028/NIST.SP.800-171r3) |
| NIST SP 800-128 | Security-Focused Configuration Management | Open: [doi.org](https://doi.org/10.6028/NIST.SP.800-128) |
| NIST SP 800-53 AC-5 | Separation of Duties | Open, in SP 800-53 |
| NIST SP 800-53 SA-11 | Developer Testing and Evaluation (that evidence stays current is the project's reading) | Open, in SP 800-53 |
| NIST SP 800-53 CM-3 | Configuration Change Control | Open, in SP 800-53 |
| NIST SP 800-53 CM-9 | Configuration Management Plan | Open, in SP 800-53 |
| NIST SP 800-53 AU-2 | Event Logging | Open, in SP 800-53 |
| NIST SP 800-53 AU-3 | Content of Audit Records | Open, in SP 800-53 |
| NIST SP 800-53 AU-12 | Audit Record Generation | Open, in SP 800-53 |
| NIST SP 800-30 Rev. 1 | Risk Assessment (register vocabulary and scales) | Open: [doi.org](https://doi.org/10.6028/NIST.SP.800-30r1) |

## Traceability Model

```
 Standard   →  Requirement  →  Implementation  →    Evidence
    ↕              ↕                ↕                  ↕
 Standards      REQ JSON       Source line          VER doc
 register          ↕                ↕                  ↕
              GitHub issue     Git commit     `ver.sh --check`
```

Bidirectional traceability: auditors can start from any point and trace forward or backward to any other point. Decision memoranda (DM) and the risk register (RISK) sit beside the chain: a memorandum records why a choice was made, and every control in the register is a REQ id.

## Artifacts

| Artifact | Format | Convention |
|----------|--------|------------|
| Requirements | JSON | REQ-YYYY-NNN |
| Standards Register | Markdown | docs/standards.md |
| Decision Memoranda | Markdown (LaTeX or PDF at release if required) | DM-YYYY-NNN |
| Verification Documents | Markdown/JSON (LaTeX or PDF at release if required) | VER-YYYY-NNN |
| Risk Register | JSON, with a generated Markdown view | RISK-YYYY-NNN |
| Changelog | Markdown | CHANGELOG.md |
| Interaction Log | GitHub Issues | Labels `human-prompt`, `agent-output`, `decision`, `needs-input` |

## Key Principles

Two actors appear throughout: the **human**, who is accountable for the work, and the **AI**, which drafts it. "Agent" always means an AI agent, the AI running in a tool, and never a person. "Reviewer" and "author" are roles, not further actors.

1. **Review over authoring**: AI drafts, human reviews. The human's role is reviewer, not author.
2. **Separation of duties**: Reviewers cannot modify what they audit (NIST SP 800-53 AC-5).
3. **Everything is traceable**: Every artifact traces to a standard, every change traces to a decision, every decision traces to a human directive.
4. **Process refines iteratively**: The methodology itself evolves during active development, documented in the issue trail.
5. **Cross-project learning**: Patterns from one project propagate to others via agent instruction ingestion.
6. **Model-agnostic**: The process is independent of any specific AI vendor or model.

## Applicability

This process framework applies to any domain requiring documented engineering rigor:

- Federal information security (NIST, FIPS, CUI)
- Safety-critical systems (DO-178C, IEC 61508)
- Information-critical systems (HIPAA, SOX)
- CAD and construction engineering
- Hardware/software integration
- Any project where auditors need evidence of process

## License

MIT — see [LICENSE](LICENSE). The framework is intended to be lifted into other projects, including commercial and government work.

## Status

This repository is private, and its git history holds sensitive (not CUI) text that the current files no longer carry. Before any part of it becomes public, follow the [pre-publication rule](docs/pre-publication-rule.md).

Active research. This framework is being refined iteratively across multiple concurrent projects. See the research-paper repository (private; link when public) for academic documentation of the methodology.
