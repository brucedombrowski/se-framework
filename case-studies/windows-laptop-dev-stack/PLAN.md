# Windows Laptop Dev Stack — Plan

**Status:** Draft for review (2026-05-14). Restructured 2026-11-22 around a single track, the Tier 3 Windows laptop (#91). The two Phase 0 bootstrap scripts are written and have not run on Windows (§8); nothing else is built.
**Owner:** the repository owner
**Audience:** Next engineer who picks this up — start here before reading any script.

---

## 1. What this is

A local, open-source equivalent of the Claude Code workflow that the owner uses today, for work whose data may not be sent to a hosted model. The intent is **not** to clone Claude Code feature-for-feature — local open models are meaningfully weaker than frontier hosted models, so the design compensates by pushing intelligence into **deterministic scripts that wrap existing documented desk instructions**, and using the local LLM for orchestration, drafting, and analysis narration.

**This case study has one track: a Company-issued Tier 3 Windows laptop.** The laptop is permanently connected to the Company network, the internet and the enterprise Git host. It is **not network-airgapped**. The airgap here is a *data* airgap: CUI stays on the laptop and is processed by a local model, served by `llama-server` on loopback, and is never sent to a hosted frontier model (§6). The network-airgapped design this plan used to open with, a live-Linux USB booted on a host that never connects, is a separate case study: [Airgapped USB Dev Stack](../airgapped-usb-dev-stack/README.md).

The deployment vehicle is **the laptop plus two external drives** ([`PHASE-0-WINDOWS-BOOTSTRAP.md`](PHASE-0-WINDOWS-BOOTSTRAP.md)):

1. **Bootstrap USB** — carries the installers (Python, Git), `llama-server.exe` built from llama.cpp source, the model GGUF file and `bootstrap.ps1`. It is assembled once on a separate, trusted, internet-connected machine, so every laptop gets the same versions and Company IT can review one kit.
2. **External work drive** — carries the working repo(s), all session outputs, the audit logs and the agent configuration. It is attached during a work session and survives a re-image of the laptop.

The canonical task shape is the same as what the owner's existing private repos already do: **given an analysis script library and a new dataset, update or extend the scripts to answer a specific question, run them, and produce a marked output.** The local agent's job is to read the desk instruction, decide which script to run or modify, invoke it, and narrate the result — with the human triaging anything outside the scripted scope via `agent-blocked` issues (the framework's `needs-input` label; see the Terms table in the [README](README.md#terms)).

## 1.5 Conceptual frame — Flight Unit and Payload Equivalent

The two-machine architecture in this plan maps directly onto a paradigm payload engineers already use every day: the **Flight Unit / Payload Equivalent** model from payload hardware development. The concrete example here is International Space Station (ISS) payload hardware. Adopting that vocabulary is not analogy for analogy's sake — it makes the audit story and the development discipline obvious to anyone who has worked a flight payload.

| ISS payload hardware practice | This dev stack |
|---|---|
| **Flight Unit** — on orbit, irreplaceable, carries real mission data; every change is audited and verified before it gets there | **Tier 3 laptop** — data-airgapped, carries CUI; the only machine where CUI is allowed to live, every commit and output audited |
| **Payload Equivalent** — ground-based replica, free to experiment on, no flight consequences; used for development and anomaly investigation | **The owner's MacBook + Claude Code** — connected, runs frontier model; used for problem-shape diagnosis on anonymized data and for non-CUI development |
| **Telemetry / downlinked anomalies** — what comes off the Flight Unit for diagnosis on the Equivalent | **Anonymized edge cases** — what crosses the data airgap from the Flight Node to the Equivalent Node, with CUI stripped (§5.6) |
| **Procedures / commands developed on Equivalent, uplinked to Flight** | **Code fixes developed against anonymized cases on the Equivalent Node, applied to the CUI-bearing scripts on the Flight Node** |
| **Pre-flight verification** — Equivalent runs the same procedures the Flight Unit will, so changes are de-risked | **Regression test suite** — anonymized edge cases become permanent unit tests (§5.6); every future change runs against them on the Flight Node before release |

Concrete benefits to using this framing:

1. **Familiar vocabulary.** Payload engineers don't need a new mental model — they already operate two-system development daily.
2. **Audit story is immediate.** The Equivalent-stays-separate-from-Flight discipline already exists in payload practice; this stack inherits its conventions.
3. **Naming.** From here on, this plan uses **Flight Node** for the Tier 3 + CUI laptop and **Equivalent Node** for the MacBook + frontier-model environment. Any tooling we build should use the same names.
4. **OS asymmetry as defense-in-depth.** The Flight Node runs **Windows** (Company-issued Tier 3); the Equivalent Node runs **macOS**. Different platforms by construction means binary tools don't trivially move between them, and any script that crosses must be deliberately cross-platform. The asymmetry also matches the owner's stated preference for *developing on Mac and deploying on Windows* — the discipline of writing code that works on both platforms catches bugs that a same-platform workflow would miss.

## 2. Why this exists

- The Company's payload work often involves CUI, and CUI may not be sent to a hosted AI service. (Where the network itself is closed, see the [airgapped USB case study](../airgapped-usb-dev-stack/README.md).)
- The owner's current workflow leans on Claude Code for: clarifying desk instructions, drafting deterministic Python tooling, filing GitHub issues per task, and elevating analysis output. Losing all of that for CUI work is a regression.
- A reproducible local stack means the same workflow survives the data boundary, with an auditable trail (every action either lives in a Git commit or in a GitHub issue).
- It also redefines the human role on the loop: the engineer's primary work becomes **managing the issue backlog and reviewing agent output**, not hand-coding everything or chasing developer teammates for updates.

## 2.5 Success metric — script quality is the goal

**The ultimate goal is the quality of the deterministic Python script library that this workflow produces.** Everything else — the bootstrap kit, the model, the agent harness — is scaffolding around that artifact.

Concretely, the system is succeeding when:

- An engineer can hand a new dataset to the stack and get back analysis output produced by a script that another engineer can read, audit, test, and trust.
- The scripts in `repos/<project>/scripts/` would pass code review on their own merits — clear naming, type hints, docstrings that explain *why* the logic is the way it is (per the owner's documentation practice), unit tests where the logic is non-trivial, and no LLM-generated noise.
- A reviewer can trace any output back to a specific commit, a specific script, a specific desk-instruction section, and a specific issue.
- Agent involvement leaves no signature in the final code: no boilerplate apologies, no over-engineered abstractions, no defensive code for impossible states, no comments restating what the code already says.

This metric is the lens for every other decision in this plan. If a choice makes the agent more impressive but the resulting scripts harder to review, reject the choice.

## 2.6 Open source posture — MIT-licensed payload software

The payload software developed against this stack — deterministic scripts, anonymizers, harness configurations, anonymized test fixtures — is released as **MIT-licensed open source**. This is a stance, not an afterthought, and it shapes several decisions.

**What it means in practice:**

- Every team-developed artifact in the script library carries an SPDX `MIT` identifier and a top-level `LICENSE` file.
- Every dependency must be license-compatible with MIT redistribution. The recommended stack already satisfies this:
  - opencode — MIT ✓
  - llama.cpp — MIT ✓
  - **Qwen2.5 / Qwen2.5-Coder — Apache 2.0** (MIT-compatible) ✓ — **except the 3B size**, which is under the non-commercial Qwen Research License and is excluded. The licence is checked per file in the model register ([`LLAMA-CPP-RUNTIME.md`](LLAMA-CPP-RUNTIME.md) §3).
  - DeepSeek-Coder, DeepSeek-V3 — MIT ✓
  - vLLM — Apache 2.0 ✓
  - **Llama 3.x family — Llama Community License** (has restrictions; *not* straightforwardly redistributable). Avoid as the default model family for that reason; document the tradeoff at any decision point that would require it.
- **Model weights are licensed separately from code.** A LoRA adapter fine-tuned on the team's data is a derivative work of the base model and inherits its license. Code that *uses* a model is MIT-licensable even if the model itself isn't.
- **No CUI in the public repository, ever.** Only anonymized or synthetic fixtures and the anonymizers themselves are committed. The anonymizer (§5.6) is the gate; its job is to ensure nothing it emits is CUI-bearing.

**Why this matters:**

- **Reuse.** This team is not the only organization with this problem. Government Agency partners, academic groups, and downstream missions can build on the same scaffolding. MIT removes the legal friction.
- **Quality pressure.** Open source means external review. The "script quality is the goal" metric (§2.5) effectively gains a third reviewer: the broader community.
- **Continuity.** When the team's engineers move on, the work doesn't get locked behind a corporate boundary. The next maintainer — inside the Company or out — has the full artifact.
- **Aligns with the broader trend.** Payload software is increasingly developed and released open. This plan fits that trajectory rather than fighting it.

**Policy basis — the Government Agency's published software-release policy:**

The open-source posture follows a published, publicly available government policy framework for releasing software as open source. The three documents are described here by role, not by identifier:

- **The agency's software release policy.** Defines Open Source Software, requires an OSI-approved license, sets contribution limits, and explicitly prohibits code contributions that contain export-controlled data, CUI, restricted computer software, or any other data that carries restrictions. The anonymizer-as-gate principle in §5.6 is the operational mechanism that satisfies this prohibition continuously, not just at release.
- **The agency's software engineering requirement on open source.** Translates the release policy into engineering-level practice (license selection, third-party contribution rules, release approval workflow).
- **The agency's open data policy.** The broader institutional stance: the agency defaults to making code and data freely available unless a specific restriction applies. Payload analysis software of this kind fits comfortably under a default like that.

The document identifiers and URLs are kept outside this plan (privately, with the review record for #82), because naming them would say which agency governs the work.

**Public GitHub hosting with continuous CUI/PII audit:**

The public artifact lives on **public GitHub**, not an internal mirror. The repository contains **no CUI by construction** (anonymizer-as-gate, §5.6), and it is **routinely audited** for CUI, PII, and other restricted-data leaks as an ongoing process — not a one-time pre-publication check. The audit posture matters because:

- The release policy's contribution prohibition is continuous, not a release gate. Any subsequent commit could in principle introduce a leak.
- Anonymizer bugs are a real risk. Periodic scanning catches what slipped through.
- Auditability of the audit itself — when scans ran, what they found, what was remediated — is part of the project's evidence trail.

Specific scanning tools and cadence (gitleaks-style pattern scanning, PII regex sweeps, manual review of fixture-file changes) are a separate workstream, not placed in a roadmap phase yet (§9).

**Implication for §4 dependency choices:** prefer Apache 2.0 / MIT / BSD-licensed model families. The default model recommendation in §4.3 (Qwen2.5-Coder) is deliberately Apache 2.0 to keep MIT redistributability clean downstream.

## 2.7 Risk model — human-in-the-loop is the feature, not the cost

The workflow described in this plan — two repos, two humans copying issue text between them, anonymizers, regression tests on every fix, agent-blocked escalation, supervised CUI handling — has a lot of moving parts. It looks like friction. It is friction, **deliberately**, and the case for accepting it rests on a specific risk framing.

**Scope of this stack is AI-assisted development of data analysis tools, not critical flight software.** Inside that scope, the blast radius of an AI agent making a wrong call is bounded:

- **Worst plausible outcome from a bad agent suggestion:** bad code lands in the script library, the developer notices it in review, the regression test suite catches it, or both. The change is reverted. Cost: minutes.
- **Worst plausible outcome from a bad agent action on Tier 3:** misconfigured environment, corrupted local state, runaway process. Cost: a Windows reboot, or at worst a Company IT re-image. Re-image is annoying, not expensive — the work product lives in Git and on the external work drive, and neither is destroyed. The whole laptop is replaceable in the time it takes to push the image again.
- **Worst plausible outcome from CUI mishandling:** this is the only failure mode that would actually hurt, which is why every CUI-touching step is human-gated by construction (§5, §7) and audited continuously (§2.6).

Compare to AI assistance in **critical flight software**: a bad suggestion that escapes review could ground a payload, damage a satellite, or cost mission-time that cannot be recovered. The blast radius is millions of dollars and irreversible. The same workflow shape would still need humans in the loop *more* tightly, not less.

The plan therefore takes two stances:

1. **Within the data-analysis-tool scope: accept the friction.** Two repos and human copy-paste look inefficient compared to a fully-automated pipe, but the apparent inefficiency *is* the audit story. The cost of friction is low (minutes per task) and the cost of getting it wrong unsupervised is large (CUI leak, regression that wastes a downstream engineer's day).
2. **Outside the data-analysis-tool scope: the workflow needs more gates, not fewer.** If this stack is ever extended to support code that runs on a flight unit or drives an operational system, every gate in this plan stays and additional ones get added. Do not generalize the friction away.

**The general principle: human-in-the-loop is the feature, not the friction to be optimized out.** Optimization targets are *quality of agent output* and *clarity of human review* — not *reduction of human touchpoints*.

## 3. Non-goals

- Not a replacement for Claude Opus on novel reasoning. Don't ask the local model to design new systems from scratch.
- Not a general-purpose AI assistant for the laptop. Single-purpose: drive the team's deterministic tooling under human supervision.
- Not network-airgapped. The laptop stays on the Company network; the control is that CUI is processed only by the local model (§6). The network-airgapped design is the [airgapped USB case study](../airgapped-usb-dev-stack/README.md).
- Not approved by Company IT yet. That review is a separate workstream; the points to raise with IT are the prerequisites and open assumptions in [`PHASE-0-WINDOWS-BOOTSTRAP.md`](PHASE-0-WINDOWS-BOOTSTRAP.md).

---

## 4. Recommended stack

### 4.1 Agent harness — `sst/opencode`

- Repo: `github.com/sst/opencode`
- License: MIT
- Why: terminal-native, talks to any OpenAI-compatible endpoint (which is what `llama-server` exposes), supports custom slash commands and an `AGENTS.md` convention that maps cleanly onto Claude Code's `CLAUDE.md` + skills model.
- Alternatives considered:
  - `aider` — more conservative, edit-focused; weaker as a general agent harness.
  - `continue.dev` — IDE-bound; less useful in a terminal-driven workflow.

### 4.2 Local model runtime — llama.cpp (`llama-server`)

- Repo: `github.com/ggml-org/llama.cpp`
- License: MIT
- Why: built from source at a pinned tag with recorded flags, loads one named `.gguf` file whose SHA-256 is on record, runs as a foreground process bound to loopback with no HTTPS client compiled in, and takes every inference parameter as an explicit flag. It serves the OpenAI-compatible `/v1` API, so the agent harness and the scripts need no runtime-specific code.
- **Specification: [`LLAMA-CPP-RUNTIME.md`](LLAMA-CPP-RUNTIME.md)** — build procedure and flags, model register (source, revision, checksum, licence), the mapping from the former Ollama options to `llama-server` flags, launch configuration, and endpoint verification.
- Previously: Ollama. It was chosen for install ergonomics and replaced (issue #2) because a packaged installer, an opaque blob store and a background service that can reach a model registry are each harder to defend in a security review than the equivalents above. Both are MIT; the change is about auditability and control, not licence.
- Alternative if multi-user serving becomes necessary: `vLLM`. A single engineer on one laptop doesn't need this.

### 4.3 Model — Tier 3 laptop, local only, maximum extraction

**Binding constraints (not tunable):**

- The developer node is a Company-issued **Tier 3 Windows developer laptop** (Intel i7 H-series, 32 GB RAM, 6–8 GB VRAM dGPU, Windows 11 Pro/Enterprise on a Company IT-managed image). Hardware *and OS* are fixed — this is not a generic-laptop live-Linux-USB target.
- **CUI data must never leave this machine.** It cannot be sent to a hosted frontier model (the owner's MacBook + Claude Code is not in scope for CUI work — that is a separate workflow for non-CUI tasks).
- The local model on this Tier 3 laptop is the **only** AI capability with direct access to CUI. A **bounded escalation path** exists for hard problems via anonymizers (see §5.6) — the *shape* of an edge case can be genericized and sent to frontier, while the *data* stays on Tier 3 — but the local model has to be strong enough to handle the bulk of the work unaided.

Given those constraints, the goal is to **extract maximum capability from Tier 3 hardware** using aggressive open-source inference techniques. Model selection is not "pick by leaderboard" — it is "find the largest, strongest model that runs usably on this exact hardware envelope, then push it harder with every available technique."

**Recommended baseline (Phase 0 starting point):**

- **Qwen2.5-Coder-14B-Instruct, Q4_K_M (8.99 GB, Apache 2.0)** — larger than the 6–8 GB of VRAM, so it runs with partial GPU offload and the remaining layers on CPU and system RAM. Strong coding ability, mature tool-use, well-supported by every runtime. Exact file, revision, checksum and licence are in the model register ([`LLAMA-CPP-RUNTIME.md`](LLAMA-CPP-RUNTIME.md) §3), with Qwen2.5-Coder-7B as the registered fallback if 14B throughput is unusable.
  - **Measured 2026-11-21 (Apple Silicon / Metal, not Tier 3):** the 14B file matches its registered SHA-256, loads, and generates at about 15–17 tokens/s fully offloaded on an M2 Max. **With the chat template embedded in the GGUF, its tool calls do not parse:** 0 of 27 direct requests and 0 of 6 opencode runs produced a tool call that `llama-server` v1.0.0 could hand to the client. The model names the right tool with the right arguments but wraps the JSON in tags other than the `<tool_call>` its chat template defines, so "mature tool-use" above does not hold out of the box. **With a three-line replacement chat template, passed by `--chat-template-file`, they do parse:** 27 of 27 direct requests, and opencode read a file in 3 of 3 runs and edited one in 3 of 3. The 7B fallback behaves the same way: 0 of 27 with its embedded template, 27 of 27 with the replacement, but as an agent it was less reliable (opencode edit 2 of 3, two responses that ran on to the token limit with unrequested calls, two unrequested shell commands). No other model family was evaluated, because the registered model passed once the template was changed. **Decided 2026-11-22 (issue #56): Qwen2.5-Coder-14B (Q4_K_M) with the replacement chat template is the pick, so the recommendation above stands with the template added.** The launch script passes the template and both scripts check its SHA-256 against the register. The evidence for the pick is narrow and is kept on the record: one Apple Silicon Mac, Q4_K_M only, two one-step tasks, three runs each. Nothing has been run on Tier 3 or Windows. Details: [`LLAMA-CPP-RUNTIME.md`](LLAMA-CPP-RUNTIME.md) §9, and §9.9 for the template.

**Stretch techniques to push Tier 3 toward its real ceiling:**

1. **Better quantization.** IQ3_M / IQ3_XS quantization lets **Qwen2.5-Coder-32B** (~13 GB at IQ3_M) run on a Tier 3 laptop with partial CPU offload at 5–15 tok/s. Quality is better than 14B Q4. This is the single biggest accessible upgrade.
2. **Reasoning-tuned variants.** **QwQ-32B-Preview** or **DeepSeek-R1-Distill-Qwen-32B** at IQ3 — slower per token but markedly stronger on multi-step reasoning. Route hard issues to these models selectively.
3. **Speculative decoding.** Pair Qwen2.5-Coder-1.5B (draft) with the 32B target — net 1.5–3× speedup on the larger model with no quality cost.
4. **KV cache quantization (Q4_0 / Q8_0 cache).** Halves cache memory pressure. Enables longer context or larger models in the same VRAM envelope.
5. **Domain fine-tuning via LoRA.** Train a LoRA adapter on team-specific docs, code patterns, and historical issue/PR pairs (training happens on a separate non-CUI machine using non-CUI data; only the adapter ships to Tier 3). Typically a **10–20 point quality bump on in-domain tasks** for a few GPU-hours of training — the single largest controllable lever after model choice.
6. **Direct runtime.** Adopted as the baseline, and not as a way to go faster: the stack runs `llama.cpp` directly (§4.2). The reasons are control and compliance. The binary is built from source at a pinned commit with recorded flags, the weights are one GGUF file whose provenance and SHA-256 are on record, and there is no background daemon and no client for a model registry. An earlier version of this item expected a throughput gain over a packaged runtime such as Ollama. That was not supported when measured: on an Apple M2 Max, the same weights ran at the same speed on Ollama 0.34.4 and on direct `llama-server` (about 30 tokens/s, Llama 3.1 8B), because that Ollama version itself starts a bundled `llama-server` ([`LLAMA-CPP-RUNTIME.md`](LLAMA-CPP-RUNTIME.md) §9.6). The comparison has not been made on Tier 3 or with the 14B weights; it stays in the Phase 0 bake-off (§7 there) as a measurement, and the migration does not depend on its outcome.

**Realistic ceiling on Tier 3 with all techniques applied: ~60–65% of Opus 4.7 quality on coding tasks.** This is the honest answer to "approximate the frontier." The gap is bounded by:

- The open-weight model itself trails the closed frontier by 1–2 generations.
- The 6–8 GB VRAM envelope caps which open-weight models can run usably.
- No amount of inference cleverness fully closes either gap.

The workflow design (§5: two-human, issue-as-contract, deterministic scripts wrapping desk instructions) is what compensates for the residual gap. Final output quality is a function of **model + workflow combined**, not model alone — and the workflow is the lever that's actually free to push on.

**Year-over-year trend lines push the ceiling up without touching the hardware:**

- Llama 4, Qwen3, DeepSeek successors are each expected to add ~10–15 points of quality at the same hardware envelope.
- 2-bit / 1.58-bit quantization research may fit 70B-class models on 8 GB VRAM within 2 years.
- The domain LoRA grows with every closed issue; periodic retraining adds quality without new hardware.
- Re-evaluate model selection annually. The model register and the launch script (§8) keep a model swap to a small, reviewable change: a register row and a model path.

### 4.4 Git host

- The laptop is permanently connected to the enterprise Git host (§6), so issues, commits and pushes go to it directly. There is no offline clone to sync back.
- **Preferred:** GitHub Enterprise Server on-prem (if the team has a license).
- **Fallback:** Gitea or Forgejo self-hosted on the Company network. `gh`-compatible CLIs exist; the `/task` and `/needs-update` commands described below need to be ported to whichever CLI is chosen.
- Which host the team has is open (§11, question 1). The offline variants (a pre-cloned repo on the USB, pushed at sync-back) belong to the [airgapped USB case study](../airgapped-usb-dev-stack/PLAN.md#41-git-host).

### 4.5 Honest capability picture: Tier 3 + open model vs. Opus 4.7

The stated goal is for the local stack to approximate the capability of **Claude Opus 4.7**, the frontier model the owner uses today. This is achievable only as an asymptote — open-weight models currently trail frontier closed models by roughly **1–2 generations**, and the gap moves on both sides. The honest task is **picking a point on the cost/quality curve** that matches the team's budget and risk tolerance, then revisiting yearly as the open frontier advances.

**Sidebar — why this requires expensive hardware that today's setup does not:**

In the owner's current Claude Code workflow, the MacBook contributes **almost nothing** to model quality. Claude Code is a thin client — the model runs on Anthropic's GPU cluster, and the laptop only runs the CLI, holds the file system, and streams tokens over the network. A five-year-old MacBook Air would produce the same quality output as a maxed-out M4 Max, because the model isn't local.

The subscription tiers the owner has used ($20 Pro, $100 Max 5×, $200 Max 20×) reinforce this. The observed difference between tiers is **usage caps and reset windows**, not model quality — every tier delivers Opus 4.7 with the same per-query compute. **What you pay monthly is quota, not capability.** Anthropic absorbs the per-query cost through fleet-wide amortization.

When the hosted model is off limits, two distinct things shift at once:

- **Capability** has to materialize locally. The open-weight model you can run locally is meaningfully weaker than Opus 4.7. That quality gap is a property of the *model*, not the *hardware* — no amount of GPU spend closes it fully on its own.
- **Quota** stops being a recurring cost. The local box runs as much as you want, with no resets. The recurring subscription line item is replaced by a one-time capital outlay.

So the comparison is **not** "$100/mo vs. $5K once" on a dollars-for-equivalent-service basis. It's:

| Today (hosted) | Local, on a dedicated workstation |
|---|---|
| $100/mo recurring | ~$5,000 one-time (Mac Studio Ultra + 70B model) |
| Full Opus 4.7 capability | ~70–80% of Opus 4.7 capability |
| Capped quota, resets every few hours | Unlimited local quota, no resets |
| Requires network | Fully offline |

Break-even on dollars alone is roughly **4 years**. But if keeping the data local is a hard work requirement, the dollar comparison is moot — you have to materialize compute locally regardless of subscription value, because the subscription isn't available to you in that environment at any price.

This is the right intuition for the table below: cost ≈ "the price of bringing model inference inside the data boundary," and quality is capped by how good the open-weight model is, not just by how much GPU you throw at it.

**Capability tiers (current as of 2026-05):**

| Tier | Best open-weight model | Quality vs. Opus 4.7 (coding) | Required hardware | Approx. cost |
|---|---|---|---|---|
| Floor — laptop fallback | Qwen2.5-Coder-7B Q4 | ~30–40% | 16 GB RAM, iGPU only | ~$2,000 |
| **Developer laptop (§4.3 default; this case study)** | Qwen2.5-Coder-14B Q4 | ~50–55% | 32 GB RAM, 8 GB VRAM dGPU *(Unconfirmed, see #129: §4.3 says 6–8 GB.)* | ~$3,000–$5,000 |
| High-end laptop / mobile workstation | Qwen2.5-Coder-32B Q4 | ~60–65% | 32 GB RAM, 16 GB+ VRAM dGPU | ~$5,000–$8,000 |
| **Dedicated workstation** | **Llama 3.3 70B or Qwen2.5-72B Q4** | **~70–80%** | **Mac Studio M2/M3 Ultra, 64–128 GB unified memory** | **~$4,000–$7,000** |
| Aspirational workstation | DeepSeek-V3 671B-MoE Q4 (~200 GB) | ~80–90% | Mac Studio Ultra 192 GB+, or multi-GPU server | ~$8,000–$15,000 (Mac); $50K+ (GPU) |
| Server-room / frontier parity | Llama 4 (expected 2026), or DeepSeek successors | ~85–95% | 4–8× H100 80GB | $50,000–$200,000 |

Quality percentages are calibrated guesses from public benchmarks (MMLU, HumanEval, SWE-bench) and informal coding-task evaluations. They are directional, not precise — and they tighten every few months as open models advance.

**Recommended target if the goal is to approximate Opus 4.7:**

The inflection point on this curve is the **dedicated workstation tier** — a Mac Studio Ultra running a 70B-class model. Reasoning:

- ~70–80% of Opus 4.7 quality is the first tier where the agent contributes positively to code review rather than being a net drag on script quality (§2.5).
- Apple Silicon's unified memory is the only sub-$10K way to run a 70B-class model with usable token throughput.
- The Mac Studio is procurable as a single line item, has a long Apple support window, runs silently, and fits on a desk.

**A dedicated workstation is not a track of this case study.** Tier 3 hardware is fixed (§4.3), so this case study sits on the developer-laptop row, with the 32B stretch of §4.3 as its ceiling. The table records what the fixed hardware costs in capability, not a second deployment path. The comparison this section used to end with, a live-USB laptop against a dedicated workstation, moved to the [airgapped USB case study](../airgapped-usb-dev-stack/PLAN.md#42-capability-tiers-and-the-live-usb-pattern).

**What changes year-over-year (favorable trend lines):**

1. **Open-weight frontier advances.** Llama 4, DeepSeek successors, and Qwen3 will likely each shift every tier above by 10–15 percentage points of quality without new hardware.
2. **Quantization improves.** AWQ, GPTQ, and emerging 2-bit / 1.58-bit schemes let larger models fit in smaller memory with diminishing quality loss. Re-evaluate quantization choices annually.
3. **Hardware memory grows.** Apple Silicon Ultra memory ceilings rise each generation. Consumer GPU VRAM ceilings rise on a slower cadence.

**Plan implication:** the model choice in §4.3 is a **snapshot**, not a permanent commitment. Model swaps should stay routine — drop in a new GGUF, add its register row — so the stack tracks the open frontier without a redesign every time something better ships.

---

## 5. Workflow primitives to preserve

These are the parts of the owner's current Claude Code workflow that must survive the port. Each gets a concrete realization on the local stack.

### 5.1 One GitHub issue per task

- Implementation: a custom opencode command `/task <description>`.
- Behavior: before any code change, the command calls `gh issue create` (or Gitea equivalent) with a templated body. The issue number is captured and referenced in subsequent commits and the eventual PR.
- This is a **hard gate**, not a convention. The command refuses to proceed if issue creation fails.

### 5.2 Agent self-sufficiency via "request updates"

- Implementation: a custom command `/needs-update <area> <reason>`.
- Behavior: when the local model hits a gap it cannot reasonably bridge (missing context, ambiguous desk instruction, capability beyond the local model), it files an issue tagged `agent-blocked` instead of guessing or producing low-confidence output.
- The human's backlog-management role lives on these tags. Triage = decide whether to feed more context, escalate to a teammate, or accept a deterministic fallback.

### 5.3 Deterministic scripts wrap documented desk instructions

- Pattern: every recurring team activity that has a written desk instruction gets a Python wrapper. The wrapper is **the** source of truth for *how* the work is done; the LLM's job is to *invoke* it correctly and *narrate* the result.
- Example shape:
  - `scripts/form_quality_check.py` — implements the rules of the form-quality-check desk instruction directly.
  - The agent reads the desk instruction, decides which script to run, runs it, and analyzes the output.
  - If a rule is missing from the script, the agent files a `/needs-update` issue rather than re-implementing the rule in chat.

### 5.4 Local reference corpus (no WebFetch)

- Mirror needed documents into a versioned local directory (e.g. `refs/`):
  - The desk instructions being wrapped, relevant ICDs, program documents where releasable, internal style guides.
- The agent greps `refs/` instead of fetching from the web.
- This is **a feature, not a workaround** — the corpus becomes auditable and reproducible.

### 5.5 Memory equivalent

- opencode `AGENTS.md` files in each repo root hold project-specific context (analogous to `CLAUDE.md`).
- A `~/.config/opencode/memory/` directory holds user/feedback/project memory files in the same shape Claude Code uses today. The system prompt loads an index file at session start.
- Same hygiene rules as today: short index, semantic organization, no duplicates, prune stale entries.

### 5.6 Anonymizer — bounded escalation to the Equivalent Node

**Status: described in outline, not built.** No anonymizer code, specification or test exists in this repository. This section collects the role the rest of the plan gives the anonymizer, from the places that refer to it, and adds no design detail beyond them. Until 2026-11-22 the plan pointed to "§5.6" seven times and the section did not exist ([documentation review](../../docs/reviews/2026-11-21-documentation-review.md), finding C-03).

**Role, as the rest of the plan states it:**

- **Gate.** The anonymizer is the only path by which anything derived from CUI leaves the Flight Node. Its job is to ensure nothing it emits is CUI-bearing (§2.6).
- **Escalation.** When a problem is beyond the local model, the *shape* of the edge case is genericized and sent to the Equivalent Node, where the frontier model works on it. The *data* stays on Tier 3 (§4.3).
- **Return path.** The fix is developed against the anonymized case on the Equivalent Node and applied to the CUI-bearing scripts on the Flight Node (§1.5).
- **Regression tests.** Each anonymized edge case becomes a permanent unit test, and every later change runs against those tests on the Flight Node before release (§1.5).
- **Run by a human.** A person runs the anonymizer and carries its output across; no automated component decides alone what may leave (§2.7, §10).
- **Not trusted absolutely.** Anonymizer bugs are a real risk, so its output and the public repository are audited continuously (§2.6).
- **Open source.** The anonymizers and the anonymized or synthetic fixtures are committed under MIT. CUI never is (§2.6).

**Not decided, and not written anywhere:**

- What is anonymized and by which rules.
- The form of the tool: one anonymizer or one per data shape, and how its own correctness is tested.
- How its output is reviewed before it crosses to the Equivalent Node.
- The audit tooling and cadence (§2.6 calls it a separate workstream).
- Which roadmap phase builds it. §9 has none, and the Phase 0 runbook lists anonymizer setup as not covered.

A related pattern in this repository, for tests when the real inputs are CUI, is [`templates/synthetic-fixtures-for-cui-projects.md`](../../templates/synthetic-fixtures-for-cui-projects.md). It is not the anonymizer.

---

## 6. Deployment — the Tier 3 Windows laptop

The Flight Node is a **native install on the existing Tier 3 Windows laptop**. The Tier 3 laptop is **permanently connected** to the Company network, internet, and enterprise Git host — it is **not network-airgapped**. The "airgap" is a *data* airgap: CUI stays on the Tier 3 laptop and is processed by the local model (served by `llama-server`) rather than being exfiltrated to a hosted frontier model. CUI segregation is enforced by the Company's existing data-classification policy, endpoint DLP, audit logging, and user discipline — *not* by network isolation. Zero new procurement. **Concrete install steps are in [`PHASE-0-WINDOWS-BOOTSTRAP.md`](PHASE-0-WINDOWS-BOOTSTRAP.md)** — currently a draft runbook with open assumptions to validate on an actual Tier 3 environment.

This section summarizes that runbook and does not restate it.

### 6.1 Network model — a data airgap

- The laptop keeps its existing networking. The Phase 0 runbook applies **no firewall lockdown** (its Step 2).
- `llama-server` binds `127.0.0.1:8080` and nothing else. The launch script does not take the host or the port as parameters, and the runbook checks that the listener is on loopback only.
- The agent harness talks to the model through loopback. Issue and Git traffic goes to the enterprise Git host over the laptop's normal route.
- Which network route a session needs (Company network, Company VPN, Government Agency VPN) depends on where the laptop is. The runbook's **Network access — design considerations** section records that, and the rule that tooling tests the resource, not the route.
- An earlier draft said the default-deny, declarative-config posture of the live-USB design would apply to this laptop too, through Windows Defender Firewall in default-deny outbound mode and PowerShell DSC. The Phase 0 runbook as written does neither. Whether to add them is open (§11, question 4).

### 6.2 Storage model — two external drives

| Drive | Purpose |
|---|---|
| **Bootstrap USB** | Installers, `llama-server.exe`, the model GGUF, `bootstrap.ps1`. Used for the initial install; kept for re-bootstrapping and for new laptops. |
| **External work drive** | Working repo(s), session outputs, audit logs, agent configuration. Attached during a work session; survives a Tier 3 re-image. |

Tier 3 internal storage holds the installed binaries and, by default, the model file. Repos, outputs, audit logs and agent configuration are never on internal storage.

### 6.3 What is installed

- **Baseline, from the bootstrap USB:** Python 3.11+, Git for Windows, `llama-server.exe` with its build record, and the registered model GGUF with its licence and SHA-256. The runtime and the model are specified in [`LLAMA-CPP-RUNTIME.md`](LLAMA-CPP-RUNTIME.md).
- **Agent-harness layer, after the baseline is verified:** opencode, the `gh` CLI, Node.js, the `/task` and `/needs-update` commands (§5.1, §5.2), and the working repo(s) on the work drive.

### 6.4 Hardware

Fixed: the Tier 3 envelope in §4.3. There is no hardware choice to make on this track, and no minimum-specification table.

---

## 7. Integrity and audit

This section used to describe the integrity design of the live-USB stack: host clean-state checks, sealing of the tools USB, manifest-checked intake of the data USB, output marking and a session attestation. That design moved to the [airgapped USB case study](../airgapped-usb-dev-stack/PLAN.md#6-secure-factory-reset--data-integrity-assurance). What follows is what this track has.

**In place** (written; not yet run on Windows — [`LLAMA-CPP-RUNTIME.md`](LLAMA-CPP-RUNTIME.md) §8):

- **The kit is checked before anything is installed.** `bootstrap.ps1` runs an installer only if its SHA-256 is in the script's installer register and it carries a valid Authenticode signature, and compares the SHA-256 of `llama-server.exe` with its build record, of the chat template with its register row, and of the model file with `SHA256SUMS` and the model register. It stops on a mismatch.
- **The same three hashes are re-checked at every launch** by `start-llama-server.ps1`, before the server starts.
- **Loopback only.** The launch script fixes the bind address and the port (§6.1).
- **Logs go to the work drive.** The bootstrap log and the `llama-server` log are written under the work drive's audit directory.
- **The assembled bootstrap USB is hashed**, and the hash goes on a label on the drive case (runbook, USB kit assembly).

**Not in place on this track, and not designed for it:**

- A check of the host's state before or after a session.
- Manifest verification of input data, enforced output marking, and a per-session attestation.
- Capture of the agent's session transcript. Where opencode keeps its session data on Windows is open (runbook, Step 5).

Whether any of these carry over from the live-USB design is open (§11, question 6).

**What this track relies on instead.** The laptop is online, so network isolation is not a control here. CUI handling rests on the Company's data-classification policy, endpoint DLP and audit logging, on user discipline (§6), and on the human gates in §5. Nothing in this stack stops another program, or the user, from sending data off the laptop.

---

## 8. Scripts

**Written.** Both are in [`bootstrap-usb/`](bootstrap-usb/). They were checked under PowerShell 7 on macOS with a synthetic kit and have not run on Windows.

1. **`bootstrap.ps1`** — the baseline install from the bootstrap USB, with the checks in §7.
2. **`runtime/start-llama-server.ps1`** — re-checks the hashes, then runs the launch line from [`LLAMA-CPP-RUNTIME.md`](LLAMA-CPP-RUNTIME.md) §5.1. It passes the replacement chat template `runtime/qwen2.5-coder-tool-calls.jinja`.

**Not written:**

3. **`agent-harness.ps1`** — installs the agent-harness layer (runbook, Steps 4 and 8).
4. **`assemble-usb.ps1`** — assembles the bootstrap USB on the trusted online machine (runbook, "does not cover").
5. **`opencode-commands/task.md`** — slash command implementing §5.1.
6. **`opencode-commands/needs-update.md`** — slash command implementing §5.2.
7. **The deterministic script library** (§5.3) — Phase 1.
8. **The anonymizer** (§5.6).

The live-USB scripts this section used to list (`build-usb.sh`, `bootstrap-online.sh`, `go-offline.sh`, `start-session.sh`, `reconnect-and-push.sh`) moved to the [airgapped USB case study](../airgapped-usb-dev-stack/PLAN.md#7-scripts-to-build-none-written).

---

## 9. Phased roadmap

Incremental. Each phase ends with something testable before moving on. **This section is the one list of roadmap phases for the case study.** The runbook, the README and the airgapped USB stub refer to it and do not number phases of their own.

- **Phase 0 — Bring the stack up on the Tier 3 Windows laptop**, following [`PHASE-0-WINDOWS-BOOTSTRAP.md`](PHASE-0-WINDOWS-BOOTSTRAP.md).
  Install the baseline from the bootstrap USB (`llama-server` built from source, the registered Qwen2.5-Coder-14B GGUF), add opencode, run it against an existing team repo, confirm `/task` and `/needs-update` workflows feel right. Tune prompts. The runbook and its two scripts are written; none of it has run on Tier 3.
- **Phase 1 — Deterministic script library** for one desk instruction (suggest: the form-quality-check desk instruction, since an existing form-review repo already has the rule logic). Prove the "agent invokes script, narrates result" pattern.
- **Phase 2 — Reference corpus and `AGENTS.md`** assembled for the target project. Memory directory populated. Run a full task end-to-end under the new harness.
- **Phase 3 — Company IT review** of the bootstrap USB kit and the laptop configuration. Address findings. Document the approved configuration.
- **Phase 4 — Hand-off doc** so another engineer can rebuild from scratch in a day.

Not placed in a phase yet: the anonymizer (§5.6); the CUI / PII audit tooling for the public repository (§2.6); the scripts of §8 that are not written (`agent-harness.ps1`, `assemble-usb.ps1`, the two slash commands); and LoRA fine-tuning (§4.3 item 5). The phase that built and booted the live-USB image moved to the [airgapped USB case study](../airgapped-usb-dev-stack/PLAN.md#8-roadmap).

---

## 10. Honest tradeoffs and risks

- **Capability gap.** Qwen2.5-Coder-32B is roughly 30–40% as strong as Claude Opus on novel reasoning. *(Unconfirmed, see #129: the baseline of §4.3 is the 14B model, and 32B is the stretch.)* The "deterministic scripts wrap desk instructions" pattern is the primary mitigation. Tasks that fall outside the scripted scope will need a `/needs-update` issue, not a heroic local-model attempt.
- **Company IT.** The stack puts an unsigned executable built in-house, and two unsigned PowerShell scripts, on a managed laptop. Whether application control and the execution policy allow that is open ([`PHASE-0-WINDOWS-BOOTSTRAP.md`](PHASE-0-WINDOWS-BOOTSTRAP.md), open assumptions 1, 6 and 7).
- **Maintenance.** Models, opencode, and llama.cpp all update on their own cadences. llama.cpp in particular renames flags and has changed its default port between releases, so the pin is bumped deliberately and re-verified, never floated. The bootstrap USB kit needs a rebuild cadence (suggest: quarterly, or whenever a target model has a meaningful upgrade).
- **Backlog discipline.** The human-on-the-loop pattern only works if the engineer actually triages the `agent-blocked` issues. If those pile up, the system degrades into "agent guesses badly." This is a process risk, not a technical one.
- **Human-engagement burden.** This workflow forces the human to engage with the software at every meaningful step — file issues against observed failures, run anonymizers, escalate to the Equivalent Node, apply fixes back, capture regression tests, audit outputs. The friction is real and it is **not a bug**. It is the price of operating on CUI without trusting any single automated component to make a CUI-handling decision unsupervised. Reducing it further would require either trusting the anonymizer absolutely (we don't — it gets continuously audited) or trusting the local LLM with CUI-bearing decisions (the data airgap forbids this by construction). Accept the engagement burden as the design's deliberate cost; do not optimize for "fewer human touches" if that comes at the expense of supervised CUI handling.

---

## 11. Open questions for the owner

1. Git host — is GHES available on the team's network, or is this Gitea/Forgejo?
2. First desk instruction to wrap — the form-quality-check desk instruction (lifts directly from an existing form-review repo) or something else higher-priority?
3. Does the payload this work supports have hardware? §1.5 borrows the Flight Unit / Payload Equivalent vocabulary from payload *hardware* development; whether the frame reads as naturally for a software-only payload is not answered here. Raised in review (#82), recorded without an answer. Related review questions are in [`PHASE-0-WINDOWS-BOOTSTRAP.md`](PHASE-0-WINDOWS-BOOTSTRAP.md).
4. Firewall and declarative configuration on the laptop — should the Tier 3 install add a default-deny outbound firewall profile and a declared, re-applied configuration (§6.1), or is the Company's existing endpoint control enough? Raised by the single-track restructure (#91).
5. The anonymizer — who specifies it, and in which phase is it built (§5.6)? Raised by #91.
6. Which of the live-USB integrity controls should this track have: input manifests, output marking, session attestation, transcript capture (§7)? Raised by #91.

Three earlier questions (target host class, encryption of the persistence partition, personal or team-shareable USB) concern the live-USB design and moved to the [airgapped USB case study](../airgapped-usb-dev-stack/PLAN.md#10-open-questions-and-known-inconsistencies).

---

## 12. Where to look next

- Component documents in this directory: [`PHASE-0-WINDOWS-BOOTSTRAP.md`](PHASE-0-WINDOWS-BOOTSTRAP.md) (the install runbook), [`LLAMA-CPP-RUNTIME.md`](LLAMA-CPP-RUNTIME.md) (the runtime and the model register) and [`bootstrap-usb/`](bootstrap-usb/) (the two scripts).
- The network-airgapped design: [Airgapped USB Dev Stack](../airgapped-usb-dev-stack/README.md), a separate case study.
- Cross-reference: an existing form-review repo already has the form-quality-check rule logic that Phase 1 will lift from.
- Memory anchor: the owner's Claude Code memory directory is the source of the workflow conventions this plan ports.
