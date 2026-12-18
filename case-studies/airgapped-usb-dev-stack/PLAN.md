# Airgapped USB Dev Stack — Plan (stub)

**Status:** Stub (2026-11-22). Design text only; nothing is built, and nothing here has been run. This material was §1–§3 and the live-USB parts of §4 and §6–§10 of the [Tier 3 Windows laptop plan](../windows-laptop-dev-stack/PLAN.md) until that plan was restructured around a single track (#91). It was moved with as little rewording as possible, so it reads in the voice of the original plan and still carries that plan's open inconsistencies (§10).
**Owner:** the repository owner
**Audience:** Whoever picks the network-airgapped design up. Read the [laptop case study](../windows-laptop-dev-stack/README.md) first: the workflow, the model choice and the runtime are specified there and are not repeated here.

---

## 1. What this is

An airgapped, open-source equivalent of the Claude Code workflow that the owner uses today. The intent is **not** to clone Claude Code feature-for-feature — local open models are meaningfully weaker than frontier hosted models, so the design compensates by pushing intelligence into **deterministic scripts that wrap existing documented desk instructions**, and using the local LLM for orchestration, drafting, and analysis narration.

The deployment vehicle is a **two-USB pattern**:

1. **USB 1 (tools)** — a live Ubuntu image carrying opencode, llama.cpp (`llama-server`), the chosen model(s), the agent harness configuration, the script libraries, the local reference corpus, **and the target Git repo(s) pre-cloned onto the USB**. The live OS **never connects to the internet during a work session**. All online work — repo clone, model pull, wheel mirror, reference sync — happens during the **USB build phase** on a separate, trusted, internet-connected machine. The build phase is the only network event in the lifecycle.
2. **USB 2 (data)** — connected *after* the host has booted from USB 1. Carries the CUI-or-equivalent dataset to be analyzed (typically CSV files; could also be Excel, JSON, parquet, log dumps). Mounted with controlled write paths so derived products land in known locations with appropriate markings.

The canonical task shape is the same as in the laptop case study: **given an analysis script library and a new dataset, update or extend the scripts to answer a specific question, run them, and produce a marked output.**

## 2. Relation to the laptop case study

The two case studies share a workflow and differ in where the boundary is.

| | [Tier 3 Windows laptop](../windows-laptop-dev-stack/README.md) | This case study |
|---|---|---|
| Host | A Company-issued, Company IT-managed Windows laptop | A host booted from a live Ubuntu USB; the host class is not decided (§10) |
| Network | Permanently online | Never connected during a work session |
| Airgap | Data: CUI is processed only by the local model | Network and data |
| Built | Phase 0 runbook and two PowerShell scripts, not yet run on Windows | Nothing |

Taken from the laptop plan by reference, not restated here:

- **Conceptual frame** — Flight Node and Equivalent Node (laptop plan §1.5). The host in this case study would be a Flight Node.
- **Success metric, open-source posture, risk model** — laptop plan §2.5, §2.6, §2.7.
- **Agent harness, runtime, model family** — laptop plan §4.1 to §4.3, and [`LLAMA-CPP-RUNTIME.md`](../windows-laptop-dev-stack/LLAMA-CPP-RUNTIME.md). The model sizing in §4.3 is for Tier 3 hardware; the host here is different (§5.6).
- **Workflow primitives and the anonymizer** — laptop plan §5. The anonymizer (§5.6 there) is described in outline and not built.

**Why the network-airgapped variant exists** (from the original §2):

- The Company's payload work often must run on networks where hosted AI services are unreachable or prohibited.
- A portable, reproducible, airgapped stack means the same workflow survives the network boundary, with an auditable trail (every action either lives in a Git commit or in a GitHub issue).

## 3. Non-goals

- Not a general-purpose corporate Linux distro. Single-purpose: drive the team's deterministic tooling under human supervision.
- Not internet-connected during work sessions. Bootstrap-only network access.
- Not a Company IT-blessed image yet. That review is a separate workstream.

---

## 4. Stack — where it differs from the laptop

### 4.1 Git host

The original plan carried this section twice, with a different third bullet each time. Both are kept.

- **Preferred:** GitHub Enterprise Server on-prem (if the team has a license).
- **Fallback:** Gitea or Forgejo self-hosted on the same airgapped LAN. `gh`-compatible CLIs exist; the `/task` and `/needs-update` commands (laptop plan §5) need to be ported to whichever CLI is chosen.
- **Single-engineer model:** if no on-prem host is available, USB 1 ships with the repo(s) pre-cloned and commits stay local until USB 1 is moved to the trusted online machine for push.
- **Transient model:** for a single engineer with no on-prem host, the USB clones from public GitHub during the bootstrap window, then operates on the local clone only. Pushes happen on the next bootstrap.

### 4.2 Capability tiers and the live-USB pattern

The capability table from the original §4.5, with the column that says which tiers fit a live USB. The sidebar that precedes it, on why local inference needs hardware that a hosted subscription does not, stays in the laptop plan (§4.5).

| Tier | Best open-weight model | Quality vs. Opus 4.7 (coding) | Required hardware | Approx. cost | Fits live-USB pattern? |
|---|---|---|---|---|---|
| Floor — laptop fallback | Qwen2.5-Coder-7B Q4 | ~30–40% | 16 GB RAM, iGPU only | ~$2,000 | Yes |
| Developer laptop (laptop plan §4.3 default) | Qwen2.5-Coder-14B Q4 | ~50–55% | 32 GB RAM, 8 GB VRAM dGPU *(Unconfirmed, see #129: the laptop plan §4.3 says 6–8 GB.)* | ~$3,000–$5,000 | Yes |
| High-end laptop / mobile workstation | Qwen2.5-Coder-32B Q4 | ~60–65% | 32 GB RAM, 16 GB+ VRAM dGPU | ~$5,000–$8,000 | Marginal — load time and overlay overhead get heavy |
| **Dedicated airgapped workstation** | **Llama 3.3 70B or Qwen2.5-72B Q4** | **~70–80%** | **Mac Studio M2/M3 Ultra, 64–128 GB unified memory** | **~$4,000–$7,000** | **No — drops live-USB, switches to dedicated-host model** |
| Aspirational airgapped workstation | DeepSeek-V3 671B-MoE Q4 (~200 GB) | ~80–90% | Mac Studio Ultra 192 GB+, or multi-GPU server | ~$8,000–$15,000 (Mac); $50K+ (GPU) | No |
| Server-room / frontier parity | Llama 4 (expected 2026), or DeepSeek successors | ~85–95% | 4–8× H100 80GB | $50,000–$200,000 | No |

Quality percentages are calibrated guesses from public benchmarks (MMLU, HumanEval, SWE-bench) and informal coding-task evaluations. They are directional, not precise — and they tighten every few months as open models advance.

The original plan recommended the dedicated-workstation tier for anyone whose goal is to approximate the frontier model, and then said:

> The deployment pattern shifts: the workstation itself is the airgap, USB 2 (data) plugs in fresh each session, no live-USB scaffolding needed.
>
> This is a meaningfully different deployment path than §6 and should be documented as a **parallel Path B**, not a replacement for Path A:
>
> - **Path A (laptop + live USB)** — maximizes portability and zero-host-persistence. Caps at ~60–65% of Opus 4.7 quality with the 32B model on a high-end laptop.
> - **Path B (Mac Studio + data USB)** — maximizes script quality. Caps at ~80–90% of Opus 4.7 quality with DeepSeek-V3 on a 192 GB Mac Studio Ultra. Less portable; "the airgap" is the workstation, not the USB.
>
> Which path the team wants depends on whether **portability** or **script quality** is the harder constraint. They are not the same answer.

"§6" there is §5 here. Whether a dedicated workstation belongs in this case study, or is a third one, is open (§10).

---

## 5. Deployment — live Ubuntu boot

**Live Ubuntu boot on a dedicated SBC-class machine.** A dedicated single-purpose machine (mini-PC, NUC-class, small-form-factor box — *not* a managed laptop) boots a live Ubuntu image and serves as a Flight Node distinct from any engineer's primary laptop. Cheaper per unit (~$300–$2,000 depending on inference performance targeted), easier to wipe and re-image, scales to additional users without provisioning more Tier 3 laptops, single-purpose by construction.

**Note on the hardware class.** "SBC-class" is shorthand for *dedicated single-purpose single-board-computer-style hardware*, which spans a wide cost/performance range:

- True SBCs (Raspberry Pi 5, Orange Pi, etc.) — $50–$150. CPU-only inference; useful only for 3B-class models and orchestration roles. *(Unconfirmed, see #129: the runtime document excludes the 3B size on licence, `LLAMA-CPP-RUNTIME.md` §3.1.)* Not a serious Flight Node candidate alone.
- NUC / mini-PC class with capable iGPU (Intel NUC with Arc, AMD Ryzen 7/9 mini-PCs with Radeon, Vulkan-accelerated `llama.cpp`) — $300–$800. Runs 7B–14B models at acceptable speed.
- Mini-PC with discrete GPU (Beelink GTi, MinisForum HX-series with mobile dGPU) — $1,000–$2,000. Comparable to Tier 3 performance, often better thermally because the box exists to be a workstation, not a laptop.

The plan does not currently lock a specific hardware class. That decision waits until there's a concrete use case demanding it.

### 5.1 Network model (the key design constraint for live-USB SBC deployment)

The live OS is **never** connected to the network during a work session. The only network event in the lifecycle is the **build phase**, which happens on a separate trusted machine.

```
   === BUILD PHASE (separate trusted online machine) ===
        - clone target Git repo(s) onto USB 1
        - fetch registered GGUF model files onto USB 1, verify SHA-256
        - mirror Python wheels onto USB 1
        - sync local reference corpus onto USB 1
        - build llama-server from source; install it, opencode, gh CLI onto USB 1 image
        - checksum and seal the image
        |
        v   (USB physically moves)
   === RUNTIME PHASE (target host, airgapped) ===
        [USB 1 inserted, host boots]
                |
                v
        [Live OS comes up — network stays disabled at boot]
                |
                v
        [Verify network is down] <-- belt-and-suspenders check
                |
                v
        [USB 2 (data) inserted, mounted with controlled write paths]
                |
                v
        [Offline work session]
              - opencode + llama-server + deterministic scripts
              - scripts on USB 1 process data on USB 2
              - derived products written to USB 2 output area
              - all code changes committed locally to USB 1's repo clone
              - agent-blocked items captured as local issues
                |
                v
        [End of session]
              - USB 2 disconnected first
              - host shut down
              - USB 1 retained for next session, or returned for sync

   === SYNC-BACK PHASE (separate trusted online machine, deliberate) ===
        - USB 1 moved back to the build/sync machine
        - local commits pushed to GHES / GitHub / Gitea
        - new issues filed for `agent-blocked` items if appropriate
        - models / refs / wheels refreshed
        - USB 1 re-sealed
```

Two consequences worth calling out:

- **No `bootstrap-online.sh` at runtime.** The agent and scripts start from a fully self-contained USB. Anything they need must already be on the USB at boot time.
- **Sync-back is a deliberate human action**, not an end-of-session automation. Physically moving USB 1 to the trusted online machine is the audit boundary.

### 5.2 Base image

- **Ubuntu 24.04 LTS** (current LTS, well-supported drivers, 5-year support window).
- Built via `mkusb` + `casper-rw` persistence, or **Ventoy** with a persistence plugin. Ventoy is easier to update.
- Encrypted persistence partition (LUKS) — required if the USB will ever leave a secured space.

### 5.3 Config-driven self-setup with default-deny firewall

The SBC is **not** hand-configured. It boots, reads a single configuration file from the USB persistence partition, and applies that configuration to bring itself into its operational state. Everything about the box's behavior — services running, network interfaces enabled, firewall rules, repo paths, model selection, audit destinations — is declared in the config file and applied at boot by an init script.

**Why declarative config:**

- **Reproducibility.** Two SBCs built from the same image with the same config file produce identical behavior.
- **Auditability.** The config file is a versioned artifact; reviewers see exactly what the box is allowed to do without inspecting hidden state.
- **Drift detection.** Pre-session verification (§6.1, §6.2) re-applies the config and confirms the running state matches; any deviation triggers an alert and aborts the session.

**Default-deny firewall posture:**

- Linux `nftables` starts with **default-deny** on input, output, and forward chains.
- The bootstrap script applies *only* the rules explicitly listed in the config file's `firewall.allow` section.
- Typical airgapped operational profile: **zero external network rules.** No outbound or inbound allows. Loopback-only rules for the `llama-server` ↔ opencode IPC. The box does not connect to anything ever, and nothing connects to it.
- Sync-back mode (different config file, different boot profile) may relax the policy briefly for explicit Git push operations — but the operational config is fully closed.

**Minimum ports and protocols:**

- Operationally: only `lo` (loopback) is up. No DHCP request, no NTP query, no mDNS, no Bluetooth. RTC handles time; clock skew is a known cost.
- Loopback ports: `llama-server` bound to `127.0.0.1` only, on port 8080, with both host and port passed explicitly (the upstream default port has changed between releases). opencode talks to `llama-server` through loopback. No other listeners.
- If any service tries to bind a non-loopback interface, the bootstrap script logs the attempt and **aborts session start**.

**Config file shape (illustrative — the schema is not specified, and specifying it is not planned):**

```yaml
flight_node:
  id: "flight-node-01"
  audit_log: /usb1/audit

network:
  interfaces:
    - { name: "lo", state: "up" }
    - { name: "*",  state: "down" }
  firewall:
    default: deny
    allow:
      - { chain: input,  src: 127.0.0.1, dport: 8080, proto: tcp }
      - { chain: output, dst: 127.0.0.1, dport: 8080, proto: tcp }

services:
  llama_server:                 # one key per llama-server flag
    binary: /usb1/bin/llama-server
    binary_sha256: "<from the build record>"
    model: /usb1/refs/models/qwen2.5-coder-14b-instruct-q4_k_m.gguf
    model_sha256: c1e659736d89ac1065fb495330fb824d94001974a4bfa78e7270e43476a8d940
    alias: qwen2.5-coder-14b
    chat_template: /usb1/bin/qwen2.5-coder-tool-calls.jinja   # --chat-template-file
    chat_template_sha256: c47ad7f123f00f1f608884c40ea908ff0d69e402c560676e93e1ee545102ac7a
    bind: 127.0.0.1:8080
    ctx_size: 8192          # -c
    gpu_layers: 24          # -ngl
    batch_size: 2048        # -b
    ubatch_size: 512        # -ub
    threads: 6              # -t
    parallel: 1             # -np
    cache_type_k: q8_0      # -ctk
    cache_type_v: q8_0      # -ctv
    flash_attn: "on"        # -fa
  opencode:
    workspace: /usb1/repos/form-review
    model_endpoint: http://127.0.0.1:8080/v1

usb:
  data_usb_mount: /mnt/usb2
  data_usb_writable: true
  output_dir: /mnt/usb2/output/${session_id}
  manifest_required: true
```

This is illustrative; the actual schema is not written and not planned. The point is that **the SBC's behavior is one file, version-controlled, reviewable** — not the residue of many manual setup steps.

**The `llama_server` keys.** The block carries the same parameters as the laptop's launch line ([`LLAMA-CPP-RUNTIME.md`](../windows-laptop-dev-stack/LLAMA-CPP-RUNTIME.md) §5.1), one key per flag, so that the session script builds the command line from the reviewed config and from nothing else. The session script hashes the binary, the chat template and the model before launch and aborts on a mismatch (§6.2). The session script is not written; the two template keys record what it has to check. The build record and the chat-template file are specified in that document (§2.4, §3.4). This paragraph and the full key set were §5.2 of that document until #91.

### 5.4 What's pre-installed on the persistence partition

- `llama-server` (built from source, with its build record and SHA-256 — [`LLAMA-CPP-RUNTIME.md`](../windows-laptop-dev-stack/LLAMA-CPP-RUNTIME.md) §2)
- `opencode` (binary + global config, with `AGENTS.md` and memory dir pre-seeded)
- `gh` CLI (or Gitea/Forgejo CLI) — used at sync-back time only
- `git`, `python3`, `pipx`, `uv`
- Curated Python wheels mirror (`refs/wheels/`) for offline `pip install`
- GGUF model files from the model register, with their `LICENSE` and checksums (`refs/models/`)
- Local reference corpus (`refs/docs/`)
- **Target Git repo(s) pre-cloned** at `repos/<name>/` — full history, ready to commit against offline
- The build and lifecycle scripts themselves (see §6 and §7)

### 5.5 Host treatment — zero persistence on host

The target host is a **generic laptop with no persistent storage capability used by this stack**. The host is treated as a disposable compute substrate. Concretely:

- The live OS does **not** mount the host's internal drives by default. If detection is unavoidable, internal drives are mounted **read-only** at most, and never written to.
- **No swap** is configured on host disk. The system runs entirely from RAM; if it OOMs, that's a signal the model is too large for this host, not a reason to add swap.
- `/tmp` and other write paths point at `tmpfs` (RAM-backed) or at USB 1's persistence partition. Nothing falls back to the host filesystem.
- At shutdown, **nothing about the work session remains on the host**. Pull both USBs, walk away, the laptop is unchanged.
- This is verified by a startup check that lists all mounts and fails the session start if any host-disk write mount is present.

### 5.6 Minimum hardware specification (SBC class)

"Generic laptop" needs a concrete floor. Below the floor, the workflow degrades to unusable; above the recommended tier, returns diminish.

| Component | Floor (works, will feel slow) | Recommended (workflow flows) | Comfortable |
|---|---|---|---|
| CPU arch | x86_64 with **AVX2** | Intel 11th gen / Ryzen 5000+ | Intel 12th+ / Ryzen 7000+ |
| CPU cores | 4c / 8t | 8c / 16t | 8c+ / 16t+ |
| RAM | **16 GB** (hard floor for 7B) | 32 GB | 32 GB+ |
| GPU | Integrated only acceptable | 6–8 GB VRAM dGPU (NVIDIA preferred for CUDA) *(Unconfirmed, see #129: the runtime document makes Vulkan the default backend and CUDA the exception, `LLAMA-CPP-RUNTIME.md` §2.3.)* | 12 GB+ VRAM dGPU |
| Model that fits | Qwen2.5-Coder-7B Q4 | Qwen2.5-Coder-7B Q4, comfortable | Qwen2.5-Coder-14B Q4 |
| USB ports | 2x USB 3.0+ | 2x USB 3.2 Gen 2 | 2x USB 3.2 Gen 2 |
| Expected throughput | 5–10 tok/s | 20–40 tok/s | 40+ tok/s |
| Host storage | Not used | Not used | Not used |

**Hard disqualifiers — the stack will not work on:**

- Less than 16 GB RAM (force-downgrade to 3B fallback, but agent quality drops sharply) *(Unconfirmed, see #129: the runtime document excludes the 3B size on licence, `LLAMA-CPP-RUNTIME.md` §3.1.)*
- CPU without AVX2 (pre-2013-ish hardware) — inference is unusably slow
- USB 2.0 only — model load times make session startup intolerable
- Locked-down UEFI without ability to disable Secure Boot or trust a signed image — can't boot the USB

**Other host requirements:**

- UEFI boot from USB, with Secure Boot either disabled or the image signed appropriately. This is often a Company IT consideration in practice.
- BIOS settings allow USB boot priority. Some corporate laptops have this locked.
- GPU detection on Optimus laptops can be flaky on Linux live boots; validate per laptop model before committing.

**USB hardware:**

- USB 1 (tools): treat as the workstation drive. A small SSD in a USB-C enclosure (USB 3.2 Gen 2, 256+ GB) is strongly preferred over any thumb drive — startup speed and longevity both matter.
- USB 2 (data): a USB 3.0 thumb drive is usually fine since CSV files are small.

---

## 6. Secure factory reset & data integrity assurance

The lifecycle of an airgapped session has three integrity boundaries that must be verifiable: (1) the **host** is in a known clean state before and after the session, (2) **USB 1 (tools)** has not been tampered with between sessions, and (3) **USB 2 (data)** is authentic on intake, and its derived products are correctly attributed on output.

This section applies to both deployment paths (live-USB on a generic laptop, or a dedicated Mac mini workstation); path-specific differences are called out where they matter.

### 6.1 Host clean-state guarantee

The live-USB pattern is mostly self-cleaning by construction: nothing the live OS does writes to host disk, and RAM is gone on power-off. But "by construction" isn't evidence — the stack produces explicit checks at session start and session end.

**Pre-session (`verify-host-clean.sh`, runs immediately after the live OS boots):**

- Enumerate all block devices and their mount state. Fail the session start if any host-internal drive is mounted writable.
- Confirm `/etc/fstab` and current `mount` show only USB-backed and `tmpfs` write targets.
- Confirm no swap is configured (`swapon --show` returns empty), or swap is on `tmpfs` / USB 1 only.
- Confirm `/tmp`, `/var/tmp`, and `/var/log` are `tmpfs` or on USB 1.
- Confirm no unexpected network interfaces are up (`ip -br link` shows only `lo` as `UP`).
- Log all results to `audit/<session-id>/pre-host-check.log` on USB 1.

**Post-session (`secure-shutdown.sh`, runs at session end):**

- `shred` any tmpfs files that were marked CUI during the session.
- Flush filesystem caches (`sync && echo 3 > /proc/sys/vm/drop_caches`).
- Unmount USB 2 first, then USB 1.
- `poweroff` (not `reboot` — full power-off clears DRAM in seconds on modern hardware).
- Optional cold-boot-attack mitigation: wait 30 seconds after power-off before removing USBs.

**For a dedicated host (Mac mini path):**

- Factory reset (DFU restore on Apple Silicon, or full reinstall on a PC) happens at **intake** and **decommission**, not per session.
- A SHA-256 baseline of the OS volume is captured after initial install and stored offline (printed and sealed, or on a separate trusted machine).
- Pre-session: re-hash the OS volume, compare to baseline. Drift = forensic event, not an auto-recoverable error.

### 6.2 USB 1 (tools) integrity

USB 1 is the trusted boot medium. Tampering between sessions is the primary threat.

- **Build-phase:** the build script produces a SHA-256 of the sealed rootfs partition and prints it for transcription onto a physical seal applied to the drive case. The hash is also stored inside the partition itself (so the device can self-verify) and on a separate sealed manifest.
- **Read-mostly runtime:** the rootfs partition is mounted **read-only** during the session. Writes go to a `casper-rw` overlay file on a separate writable partition (audit logs, session work product, repo commits).
- **Pre-session verification (`verify-usb1.sh`):** re-hash the rootfs partition and the model files, compare to the build manifest. Mismatch = abort, do not start the session.
- **Sync-back-phase:** after pushing commits to GHES/Gitea, the writable overlay can be wiped (`mkfs` the overlay partition) to return USB 1 to a known clean baseline for the next session.

### 6.3 USB 2 (data) integrity and output marking

USB 2 is the variable input. Each session's data must be authenticated on intake, and the derived products must carry correct attribution and markings.

**Intake (`accept-usb2.sh`, runs when USB 2 is inserted):**

- Compute SHA-256 of every file on USB 2.
- Compare against a `MANIFEST.sha256` file that must be present on USB 2 — provided by the data owner through a known-good channel.
- Refuse to mount USB 2 writable until manifest verification passes. Mount read-only on failure so the session can still produce a clean report of what was received and why it was rejected.
- Log all hashes and verification status to the session audit log.

**Output discipline (enforced by the script library, not optional):**

- Derived products land in `USB2:/output/<session-id>/` — never mixed with input files.
- Every output file carries a CUI / classification banner appropriate to the input, mirroring the highest marking of any input it derived from.
- Every output file's SHA-256 is recorded in `USB2:/output/<session-id>/MANIFEST.sha256`.
- Every output references the script path, Git commit hash, and input file hashes that produced it — in a CSV header comment or sidecar JSON for binary outputs.

**End-of-session attestation:**

- A one-page Markdown attestation is auto-generated listing: session ID, host machine identifier, USB 1 hash, USB 2 input hashes, all output hashes, all Git commits made, all `agent-blocked` issues filed.
- This attestation is the unit of evidence handed to a reviewer.

### 6.4 Audit trail

Every session produces a directory at `USB1:/audit/<session-id>/` containing:

- `pre-host-check.log` — output of `verify-host-clean.sh`
- `usb1-verify.log` — output of `verify-usb1.sh`
- `usb2-intake.log` — manifest verification of USB 2
- `commands.log` — full transcript of every shell command (via `script(1)` or equivalent)
- `opencode-transcript.jsonl` — the agent's tool-use and message log
- `commits.log` — `git log` of every commit made during the session
- `outputs.manifest` — copy of the USB 2 output manifest
- `attestation.md` — the human-readable summary

At sync-back time, audit directories can be pushed to GHES/Gitea as release assets or a separate `audit/` branch for long-term retention.

### 6.5 Threats this design does **not** mitigate

Honest list, so a reviewer knows the boundary:

- **Firmware-level malware on the host** (UEFI/SMM implants, hypervisor-below-the-OS attacks). Live USB doesn't help. Mitigated only by host hardware choice and BIOS update discipline.
- **Compromised USB 1 build machine.** Hashes on USB 1 only mean "what we built is what we boot." Build-machine hygiene is the upstream control.
- **Insider with physical access** swapping drives, photographing the screen, or capturing display output. Physical security and procedure, not a stack-layer concern.
- **Side channels** (acoustic, EM, power, thermal). Beyond scope here.

These exclusions are intentional — calling them out explicitly is part of the integrity story.

---

## 7. Scripts to build (none written)

Listed so the scope is visible. The list is the original plan's and has a known inconsistency with §5.1 (§10).

1. **`build-usb.sh`** — produces a fresh USB image with all pre-baked content. Runs on a connected machine. Pulls models, mirrors wheels, copies reference corpus.
2. **`bootstrap-online.sh`** — runs on first boot during the online window. Clones the configured target repo, verifies model hashes, syncs reference updates.
3. **`go-offline.sh`** — disables all network interfaces (`nmcli radio all off`, `rfkill block all`), confirms with `ip a` that nothing is up, logs the timestamp. Idempotent.
4. **`start-session.sh`** — verifies the `llama-server` binary and model hashes, launches `llama-server` with the flags from the config, waits for `/health`, then launches opencode with the correct model and project context loaded. Stops `llama-server` when the session ends.
5. **`opencode-commands/task.md`** — slash command implementing §5.1 of the laptop plan.
6. **`opencode-commands/needs-update.md`** — slash command implementing §5.2 of the laptop plan.
7. **`reconnect-and-push.sh`** — explicit, user-invoked. Re-enables networking, runs `git push`, then either re-disconnects or shuts down per flag.

---

## 8. Roadmap

No phases are planned for this case study. The original roadmap had two phases that concern the USB image; they followed the script-library and reference-corpus phases that are now in the laptop plan (§9 there).

- **Build the USB image** (`build-usb.sh`): not planned. Boot it on a clean machine over the air gap. Run the same task. Confirm parity with the laptop's end-to-end run (the reference-corpus phase of the laptop plan, §9).
- **Company IT review** of the USB image: not planned. Address findings. Document the approved configuration.

---

## 9. Tradeoffs and risks

- **Live USB friction.** Boot time, USB write speed, and GPU detection vary by host machine. Expect 1–2 days per new host to validate.
- **Company IT.** A bootable USB with persistence is a security-sensitive artifact. The image will need review and probably a signed-and-checksummed distribution mechanism before broad use.

The capability gap, maintenance, backlog-discipline and human-engagement risks in the laptop plan (§10 there) apply here as well.

---

## 10. Open questions and known inconsistencies

**Open questions for the owner** (from the original plan):

1. Target host machine(s) — Company-issued laptop, dedicated workstation, or "any host that boots a USB"? Affects driver and GPU strategy.
2. Persistence partition encryption — LUKS passphrase per engineer, or a managed key escrow?
3. Is the goal a personal single-engineer USB first, then a team-shareable image? Or team-shareable from day one?

**Known inconsistencies, carried over with the text.** The [documentation review](../../docs/reviews/2026-11-21-documentation-review.md) found these in the original plan. They are recorded here and not resolved:

- **The host class is stated three ways** (finding C-08): a "generic laptop" (§5.5, §5.6), a dedicated SBC-class machine that is "not a managed laptop" (§5), and a dedicated "Mac mini" or "Mac Studio" workstation (§6, §4.2).
- **Online bootstrap** (finding C-05): §5.1 says there is no `bootstrap-online.sh` at runtime and that the build phase on a separate machine is the only network event. §7 lists `bootstrap-online.sh`, `go-offline.sh` and `reconnect-and-push.sh`, which assume the live host goes online. §4.1's "transient model" bullet assumes the same.
- **Dedicated workstation.** §4.2 and §6 describe a workstation that is itself the airgap, with no live USB. Whether that belongs here or is a third case study is not decided.
- **Dated statements** (finding T-03): the capability table is "current as of 2026-05", and Ubuntu 24.04 is called the current LTS.

**What would turn this stub into a case study:** a decision on the host class, a resolved network lifecycle (§5.1 against §7), and a first build of the USB image.
