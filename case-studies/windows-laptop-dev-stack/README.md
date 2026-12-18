# Windows Laptop Dev Stack — case study

A worked example of applying this systems-engineering framework to a specific real-world project: bringing AI-assisted development capability to a CUI-bearing payload-engineering workflow on Company-issued Tier 3 Windows hardware, with a bounded escalation path to a frontier model via anonymizers.

**One track.** This case study covers the Tier 3 Windows laptop and nothing else. The laptop is permanently online, so the only airgap here is a *data* airgap: CUI is processed only by the local model and is never sent to a hosted one (`PLAN.md` §6). The network-airgapped design that the plan used to describe alongside it, a live-Linux USB on a host that never connects, is a separate case study: [Airgapped USB Dev Stack](../airgapped-usb-dev-stack/README.md), currently a stub. This directory was `case-studies/airgapped-dev-stack/` until #91; the airgapped name now belongs to that study.

## Terms

This case study is de-identified. It names roles, not organizations, and uses the same few terms throughout:

| Term | Meaning |
|---|---|
| **Company** | The engineer's employer. It issues and manages the Tier 3 laptop ("Company-issued", "Company IT", "Company network", "Company VPN"). |
| **Government Agency** | The customer agency whose program the work supports. "Government Agency VPN" is that agency's network route, separate from the Company network. |
| **payload** | The system under development. "Payload" is the general term, and the framework applies to payloads of any kind. The concrete example behind this case study is an International Space Station (ISS) payload, and ISS is named where it is the actual example (`PLAN.md` §1.5). The ISS program and its public documents are not sensitive; for instance, the interface requirements for ISS pressurized payloads are public: SSP 57000 Rev. R, *Pressurized Payloads Interface Requirements Document*, [NTRS 20190001390](https://ntrs.nasa.gov/citations/20190001390). No specific payload is named. |
| **Flight Unit / Payload Equivalent** | Generic engineering terms: the operational unit that carries real data, and the replica that is safe to experiment on. `PLAN.md` §1.5 maps them onto **Flight Node** and **Equivalent Node**. |
| **Tier 3** | This case study's own label for the class of laptop it targets: a Company-issued, Company IT-managed Windows developer laptop with modest hardware and the least freedom to change (the engineer cannot re-image it or swap its hardware). It is a label for this document, not any organization's official tier name. |
| **desk instruction** | A written work procedure for a recurring task. The case study refers to desk instructions by what they cover (for example "the form-quality-check desk instruction"), not by document number. |
| **the owner** | The person who owns this repo and wrote the plan. Named by role; authorship stays visible through git. |
| **`agent-blocked`** | The case study's issue label for work the local agent cannot finish and returns to a human. It is the framework's **`needs-input`** label ([Technical Data Management](../../phases/cross-cutting/technical-data-management.md)) under the name the plan was written with. |

The plan calls one person "engineer", "developer", "user" and "human" in different places, and this table defines Company as "the engineer's employer". *(Unconfirmed, see #129: which word the case study should use for that person.)*

Public documents are cited by their real titles. The Government Agency's own policy documents in `PLAN.md` §2.6 are described by role ("the agency's software release policy"), not by identifier. Team, project and repository names are described generically as well.

**Before any of this becomes public**, read the [pre-publication rule](../../docs/pre-publication-rule.md): the git history still holds the earlier, identified text.

## Documents

- **[PLAN.md](PLAN.md)** — Full plan and design for the single track, the Tier 3 Windows laptop. Source of truth for the project framing, constraints, and locked decisions. Uses **Flight Node** (Tier 3 + CUI) and **Equivalent Node** (MacBook + frontier model) vocabulary mapped onto the Flight Unit / Payload Equivalent paradigm from payload development.
- **[LLAMA-CPP-RUNTIME.md](LLAMA-CPP-RUNTIME.md)** — Local model runtime specification: `llama-server` built from llama.cpp source at a pinned tag with recorded flags, the model register (GGUF file, source revision, SHA-256, licence), the mapping from the former Ollama options to `llama-server` flags, launch configuration, and endpoint verification. Partly verified on a build machine; not yet run on Tier 3 hardware.
- **[bootstrap-usb/](bootstrap-usb/)** — the two PowerShell scripts the runbook calls for, laid out as on the bootstrap USB: `bootstrap.ps1` (baseline install with checksum verification against the model register) and `runtime/start-llama-server.ps1` (re-checks the executable, chat-template and model hashes, then runs the launch line on `127.0.0.1:8080`), plus `runtime/qwen2.5-coder-tool-calls.jinja`, the replacement chat template the launch line passes. Both load their hash checks from `runtime/verify-functions.ps1`. Checked under PowerShell 7 on macOS with a synthetic kit, by `scripts/bootstrap-usb-test.sh`; not yet run on Windows.
- **[PHASE-0-WINDOWS-BOOTSTRAP.md](PHASE-0-WINDOWS-BOOTSTRAP.md)** — Concrete bootstrap runbook for the Tier 3 Windows Flight Node, using a bootstrap USB (installers + `llama-server` + model) and an external work drive (repos + outputs + audit). Draft pending validation on actual hardware.

## How this case study uses the parent framework

**The worked example produces none of the framework's records.** It predates them. There is no `REQ-YYYY-NNN` JSON, no `DM-YYYY-NNN` memorandum, no generated `VER-YYYY-NNN` matrix and no `RISK-YYYY-NNN` register here: requirements, decisions and risks are prose sections of `PLAN.md`, and verification is a prose section of the runtime document. The list below says where each stage's content sits. Converting it (REQ JSON, one decision memorandum for the runtime choice, a risk register from `PLAN.md` §10) is follow-up work, not done here. Transition, Risk Management and Technical Data Management have no counterpart yet beyond those prose sections.

- **Requirements.** `PLAN.md` captures binding constraints (CUI locality, Tier 3 hardware envelope, MIT-license posture, alignment with a published open-source release policy (§2.6), two-human workflow) in prose. It is this project's requirements capture, and it is not the framework's structured `REQ-YYYY-NNN` document.
- **Implementation.** `PHASE-0-WINDOWS-BOOTSTRAP.md` is the first implementation runbook. Deterministic Python scripts and anonymizers (per `PLAN.md` §5.3, §5.6) land in later phases of the roadmap, which is `PLAN.md` §9 and nowhere else; the anonymizer is described in outline and not built.
- **Decision documentation.** Key decisions are recorded as sections of `PLAN.md`, not as `DM-YYYY-NNN` memoranda: §4.2 (runtime: llama.cpp, replacing Ollama), §4.3 (model choice), §4.5 (compute requirements), §6 (deployment on the Tier 3 Windows laptop), §2.6 (open-source posture). `LLAMA-CPP-RUNTIME.md` §1 and §3.2 carry the rationale for the runtime and the model size.
- **Verification.** `LLAMA-CPP-RUNTIME.md` §8 lists what was verified on the build machine (build flags, endpoints, checksums, licences) and what is still open. Everything on actual Tier 3 hardware is deferred to Phase 0 validation.
- **Configuration management.** The case study is versioned in this repository's git history and has no baseline or release of its own.

## Status

Active design. Plan content is stable on the locked decisions (one track, the Tier 3 Windows laptop; Flight Node / Equivalent Node frame; Tier 3 hardware fixed; MIT licensing; anonymizer escalation). Bootstrap runbook is a draft pending validation.
