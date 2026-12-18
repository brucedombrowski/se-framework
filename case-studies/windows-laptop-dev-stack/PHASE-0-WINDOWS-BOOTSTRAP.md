# Phase 0 — Tier 3 Windows Flight Node bootstrap

**Status:** Draft for validation. None of these steps have been executed on an actual Tier 3 Company laptop yet, and neither script has run on Windows. Treat as a runbook to be executed and refined, not a finished SOP.

**Scope:** the single track of this case study (`PLAN.md` §6) — bringing up local AI development capability on a Company-issued Tier 3 Windows developer laptop, starting from a **baseline Windows load** (none of this stack's tooling pre-installed). Tier 3 is permanently connected to the Company network, internet, Government Agency VPN, and the enterprise Git host *(Unconfirmed, see #129: **Network access — design considerations** below says a VPN is not always required.)* — this is a *data* airgap, not a network airgap (`PLAN.md` §6). Which of those routes a given session actually needs depends on where the laptop is; see **Network access — design considerations** below.

**The baseline install is delivered from a USB drive**, not from public installers fetched over the network. Every Tier 3 laptop gets the same versions, the install works regardless of network state, and IT can review one USB kit once instead of approving each download per laptop.

The four baseline artifacts on the USB:

1. **Python** (3.11+) installer
2. **Git for Windows** installer
3. **`llama-server.exe`**, built from llama.cpp source on the kit-assembly machine, with its build record
4. **The local model GGUF file** (Qwen2.5-Coder-14B-Instruct Q4_K_M, 8.99 GB, Apache 2.0), with its `LICENSE` and SHA-256

The runtime and the model are specified in [`LLAMA-CPP-RUNTIME.md`](LLAMA-CPP-RUNTIME.md): build flags (§2), model register (§3), launch flags (§5). This runbook installs what that document specifies and does not restate it. The runtime was Ollama in earlier drafts; it was replaced under issue #2.

Everything else (opencode, gh CLI, Node.js, custom slash commands, working repos) is the **agent-harness layer**, installed after the baseline is verified.

**Time estimate:** ~20–30 minutes for the baseline, another ~20–30 minutes for the agent-harness layer.

---

## Storage model — two external drives

The install uses **two distinct external drives**, each with a clear role. Nothing about the work session is stored on Tier 3 internal storage (the same "host is disposable" principle as the [airgapped USB case study](../airgapped-usb-dev-stack/README.md) — if a Tier 3 laptop has to be re-imaged, no work is lost).

| Drive | Purpose | Lifecycle |
|---|---|---|
| **Bootstrap USB** | Carries installers (Python, Git) + `llama-server.exe` + the model GGUF + `bootstrap.ps1`. Used during initial setup. | Delivered physically once. Can be removed after Step 1 succeeds *(Unconfirmed, see #129: Step 4 installs from the same USB kit.)*; kept on hand for re-bootstrapping or new laptops. |
| **External work drive** | Carries the working repo(s), all session outputs, audit logs, and opencode/AGENTS configuration. Always attached during a work session. | Plugged in when the engineer sits down to work, unplugged when done. Survives Tier 3 re-imaging. |

**Recommended external work drive:** USB-C SSD enclosure, ≥256 GB, USB 3.2 Gen 2. The work drive holds repos and session outputs; size depends on dataset volume, but 256 GB comfortably handles years of accumulated derived products from CSV-scale analysis work.

**Default Tier 3 internal storage usage:**

- Python, Git **runtime binaries** and `llama-server.exe` (at `C:\Stack\bin\`) — yes, internal (one-time install).
- The **model file** — by default internal at `C:\Stack\models\`. Optionally kept on the external work drive instead, by passing a different path to `-m`, if the engineer wants Tier 3 fully disposable; cost is the engineer must attach the work drive before any AI usage (vs. ad-hoc local AI working without it).
- **Repos, outputs, audit, agent config** — never on internal storage. Always on the external work drive.

The remainder of this runbook assumes the work drive is mounted at `E:\` (substitute the actual drive letter on the laptop).

---

## Prerequisites — confirm with Company IT before starting

- Local administrator rights on the Tier 3 laptop.
- Tier 3 laptop is cleared to run a local AI Coding Assistant, **and specifically to run `llama-server.exe`**: an unsigned executable built in-house from open source. The existing precedent, an email-assistant project (a separate private repo), was cleared with Ollama's vendor installer, so it does not automatically cover this binary. Bring IT the build record and the source pin (`LLAMA-CPP-RUNTIME.md` §2).
- A target repo with appropriate IP / CUI handling clearance for the work the engineer will do.
- A bootstrap USB drive (≥16 GB, USB 3.0+ preferred for model-file copy speed, formatted **exFAT or NTFS** because the model file is larger than FAT32's 4 GiB limit) prepared per **USB kit assembly** below.
- A non-CUI smoke-test dataset for first-run validation (no real CUI until the stack itself is verified).

If any prerequisite fails, **stop and resolve before proceeding** — do not work around IT policy.

---

## USB kit assembly (done once, on a separate trusted online machine)

Build the bootstrap USB on a non-Tier-3 machine that has internet access. The USB is delivered physically to the engineer afterward.

**USB layout:**

```
bootstrap-usb/
├── installers/
│   ├── python-3.11.x-amd64.exe        (from python.org/downloads/windows/)
│   └── Git-2.x.x-64-bit.exe           (from git-scm.com/download/win)
├── runtime/
│   ├── llama-server.exe                (built from source — LLAMA-CPP-RUNTIME.md §2)
│   ├── BUILD-RECORD.txt                (tag, commit, flags, compiler, SHA-256 — §2.4)
│   ├── LICENSE-llama.cpp               (MIT)
│   ├── qwen2.5-coder-tool-calls.jinja  (replacement chat template — §3.4)
│   ├── verify-functions.ps1            (the hash checks both scripts load)
│   └── start-llama-server.ps1          (checks three hashes, then the launch line from §5.1)
├── models/
│   ├── qwen2.5-coder-14b-instruct-q4_k_m.gguf
│   ├── LICENSE                         (Apache 2.0, from the model repository)
│   └── SHA256SUMS                      (from the model register — §3)
├── bootstrap.ps1                       (PowerShell installer — see Step 1)
└── README.txt                          (one-page how-to)
```

**The two scripts** are in this repository under [`bootstrap-usb/`](bootstrap-usb/), at the paths the layout shows: [`bootstrap.ps1`](bootstrap-usb/bootstrap.ps1) and [`runtime/start-llama-server.ps1`](bootstrap-usb/runtime/start-llama-server.ps1). Both load their hash checks from [`runtime/verify-functions.ps1`](bootstrap-usb/runtime/verify-functions.ps1) and stop without it. Copy all three to the USB unchanged, together with [`runtime/qwen2.5-coder-tool-calls.jinja`](bootstrap-usb/runtime/qwen2.5-coder-tool-calls.jinja), the chat template that sits beside the launch script. The template must arrive byte for byte: both scripts check its SHA-256 against `LLAMA-CPP-RUNTIME.md` §3.4, and a copy with converted line endings fails that check. They are written for Windows PowerShell 5.1, the version on a baseline Windows load, and were checked on a macOS build machine only (`LLAMA-CPP-RUNTIME.md` §8). [`scripts/bootstrap-usb-test.sh`](../../scripts/bootstrap-usb-test.sh) repeats that check under PowerShell 7 against a synthetic kit; nothing that exists only on Windows is tested.

**Register the installers before copying `bootstrap.ps1`.** The script runs an installer as Administrator only if its file name is in `$InstallerRegister`, near the top of `bootstrap.ps1`, with the SHA-256 the file hashes to. The register is empty in this repository, because no installer version is pinned here: add one row for each file in `installers/`, with the SHA-256 the publisher prints for that download, and check the downloaded file against it. With no row, the script refuses to run the installer.

**To produce the runtime:** build `llama-server.exe` on a Windows build machine with the flags in `LLAMA-CPP-RUNTIME.md` §2.2 and §2.3, and write the build record (§2.4). The Windows build has not been run yet (see open assumptions).

**To produce the model file:** fetch it from the pinned Hugging Face revision and check it against the register, exactly as in `LLAMA-CPP-RUNTIME.md` §3.3. No runtime is needed to obtain the file, and nothing is copied out of another tool's internal store. An assembly machine that already holds the weights in an old Ollama install can extract them with [`scripts/extract-gguf-from-ollama.sh`](../../scripts/extract-gguf-from-ollama.sh), but the extracted file goes on the USB only if its SHA-256 equals the register value.

Hash the USB once assembled. Print the SHA-256 on a label affixed to the drive case.

---

## Step 1 — Baseline install (python, git, llama-server, model) — from USB

Insert the bootstrap USB into the Tier 3 laptop. Open **PowerShell as Administrator** from the USB drive root.

Run the bootstrap script:

```powershell
.\bootstrap.ps1
```

What the script does (each substep is idempotent — safe to re-run):

1. **Install Python 3.11** from `installers\python-3.11.x-amd64.exe` if `python --version` does not report a 3.11+ install.
2. **Install Git** from `installers\Git-2.x.x-64-bit.exe` if `git --version` is absent. Both installers run silently, and only if the file is in the installer register with a matching SHA-256 and carries a valid Authenticode signature; the signer and the installer's SHA-256 go in the log.
3. **Stage the runtime** by copying `runtime\` from the USB to `C:\Stack\bin\`. Compare the SHA-256 of `llama-server.exe` with the value in `BUILD-RECORD.txt`, and the SHA-256 of the chat template `qwen2.5-coder-tool-calls.jinja` with its register row (`LLAMA-CPP-RUNTIME.md` §3.4); stop on a mismatch.
4. **Stage the model** by copying `models\` from the USB to `C:\Stack\models\`. Compare the SHA-256 of the `.gguf` with `SHA256SUMS`; stop on a mismatch. Skip the copy if a file with the right hash is already present. The script also carries the model register: a `.gguf` that is not in the register, or a `SHA256SUMS` line that disagrees with it, stops the install.

The kit is checked before anything is installed. A file already at the destination with a wrong hash is deleted first, and each large file is copied under a temporary name and renamed only when its hash matches, so once the script has tried a copy, no wrong file is left where the launch script would load it. The script refuses to run without administrator rights, makes no network request, and writes a timestamped log to `E:\Work\audit\bootstrap-<timestamp>.log`, or to the temp directory when the work drive is not attached.

There is no installer, no service and no registry entry for the runtime: it is one executable in one directory.

**Verify:**

```powershell
python --version          # should report 3.11.x
git --version             # should report 2.x
C:\Stack\bin\llama-server.exe --version      # should report the version and commit in BUILD-RECORD.txt
(Get-FileHash C:\Stack\models\qwen2.5-coder-14b-instruct-q4_k_m.gguf -Algorithm SHA256).Hash.ToLower()
# should print c1e659736d89ac1065fb495330fb824d94001974a4bfa78e7270e43476a8d940
```

If the hash does not match, the copy did not land intact — re-copy from the USB. Do not load a file whose hash is wrong, and do not substitute a download from another source: the register names one file.

---

## Step 2 — Start the local model and verify connectivity

The laptop is not network-airgapped; this step confirms the existing networking is in the expected state and the local model is reachable on loopback. **No firewall lockdown.**

Start the server in its own PowerShell window (no elevation needed). It runs in the foreground and stops when the window closes or on Ctrl+C:

```powershell
C:\Stack\bin\start-llama-server.ps1
```

The script holds the launch line from `LLAMA-CPP-RUNTIME.md` §5.1: model path, `--host 127.0.0.1 --port 8080`, context size, GPU layers, the chat template (`--chat-template-file`), and the log file. Before it starts the server it re-checks the SHA-256 of `llama-server.exe`, of the chat template and of the model, which takes on the order of a minute for the 14B file. Loading the model takes a while on first start; how long on Tier 3 is unmeasured.

The default log path is on the work drive. Until the work drive exists (Step 5), pass a local one:

```powershell
C:\Stack\bin\start-llama-server.ps1 -LogFile C:\Stack\llama-server.log
```

`-GpuLayers`, `-Threads` and `-CtxSize` set `-ngl`, `-t` and `-c`. The host and the port cannot be changed from the command line.

In a second window:

```powershell
# Local model on loopback:
Invoke-RestMethod http://127.0.0.1:8080/health                  # status: ok
(Invoke-RestMethod http://127.0.0.1:8080/v1/models).data.id     # qwen2.5-coder-14b

# Listening on loopback only:
Get-NetTCPConnection -State Listen -LocalPort 8080 | Select-Object LocalAddress   # 127.0.0.1

# Enterprise Git host (substitute your host):
Test-NetConnection -ComputerName <enterprise-git-host> -Port 443 -InformationLevel Quiet

# If the Government Agency VPN is the route to the resources this session needs,
# confirm the VPN client is connected. Whether it is needed depends on location
# and network; see "Network access — design considerations" below.
```

If `/health` does not answer, `llama-server` is not running or is still loading — read the server window and the log file. Unlike the earlier Ollama-based draft there is no background service to restart: if the window is closed, the model is not loaded.

### Network access — design considerations

Which network route a session needs is not fixed. It depends on the device, where it is, and which resource it is reaching. These nuances are recorded because they shape the software, not only the runbook:

- **A VPN is not always required.** A Company laptop that is onsite, on the Company network, might not need the Company VPN at all. The same laptop offsite does.
- **The Company network and the Government Agency VPN are separate routes.** Being on one says nothing about the other. A resource may be reachable through one, both, or neither.
- **So tooling should test the resource, not the route.** A script that needs the enterprise Git host should check that the host answers (as the `Test-NetConnection` line above does), not check whether a VPN client is connected. "VPN connected" is neither necessary nor sufficient.
- **Failure messages should name what was unreachable.** "Cannot reach `<enterprise-git-host>`" lets the engineer work out whether the fix is a VPN, a different network, or nothing they control. "Connect to the VPN" is a guess.

Which resources sit behind which route in the target environment is an open question; see **Open questions from review** below.

---

## Step 3 — Baseline smoke test

With the server from Step 2 still running:

```powershell
$body = @{
  messages    = @(@{ role = "user"; content = "Write a Python function that returns the sum of an array of integers." })
  max_tokens  = 200
  temperature = 0
} | ConvertTo-Json -Depth 4

$r = Invoke-RestMethod http://127.0.0.1:8080/v1/chat/completions -Method Post -ContentType "application/json" -Body $body
$r.choices[0].message.content
$r.usage
```

- Confirm the response is a coherent Python function.
- Watch Task Manager — `llama-server.exe` should consume CPU and (if a GPU is present and the build has a GPU backend) GPU.
- Read the top of the log file: confirm the model path, the context size, and the number of layers offloaded to the GPU. **Record tokens per second** from the timing lines; this is the first Tier 3 data point for the bake-off in `LLAMA-CPP-RUNTIME.md` §7.
- Tune `-ngl` with the `-GpuLayers` parameter of `start-llama-server.ps1` per `LLAMA-CPP-RUNTIME.md` §5.1 and record the value that was kept.

This is the **end of the baseline phase**. The laptop now has a working local LLM and the four core tools (python, git, llama-server, model). Everything beyond this point is the agent-harness layer.

---

## Step 4 — Agent harness layer (opencode + gh + Node)

The baseline above is sufficient for ad-hoc local-AI usage. The agent-harness layer adds the structured agent workflow described in `PLAN.md` §5 — opencode (the terminal-native agent), GitHub CLI for issue management, and Node.js (opencode's runtime if installing via npm).

Add these installers to the same USB kit alongside the baseline, then run from PowerShell as Administrator:

```powershell
.\installers\node-vXX.X.X-x64.msi
.\installers\gh_x.xx.x_windows_amd64.msi
npm install -g opencode-ai
```

(Or, since Tier 3 is internet-connected, fall back to `winget install OpenJS.NodeJS.LTS` and `winget install GitHub.cli` if the USB doesn't carry these — pick one approach and document the choice in `README.txt`.)

Configure opencode to use the local model — create `%USERPROFILE%\.config\opencode\config.json`:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "share": "disabled",
  "update": "disable",
  "provider": {
    "llama-cpp": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "llama-server (local)",
      "options": {
        "baseURL": "http://127.0.0.1:8080/v1"
      },
      "models": {
        "qwen2.5-coder-14b": { "name": "qwen2.5-coder-14b" }
      }
    }
  },
  "model": "llama-cpp/qwen2.5-coder-14b"
}
```

The model id is the `--alias` that `llama-server` was started with. `share` and `update` turn off session sharing and the update check.

**Tested with opencode 1.19.6 on macOS** against `llama-server` `v1.0.0`, with a different port and a smaller model (`LLAMA-CPP-RUNTIME.md` §6.1). Not tested on Windows. The earlier form of this block (`"type": "openai-compatible"`, `"url": ...`) fails with `Error: Invalid URL`. opencode's published schema marks `provider` as deprecated in favour of `providers`; 1.19.6 accepts `provider`, and `providers` was not tried.

Start the server with `-CtxSize 16384` for opencode sessions: opencode's own prompt takes about 7,300 tokens (`LLAMA-CPP-RUNTIME.md` §5.1).

**Read §6.1 before relying on the agent.** In that test the two small Qwen2.5-Coder models never produced a tool call that `llama-server` could parse, so opencode could not read or edit a file with them. The 14B model was then tested on an Apple Silicon Mac and has the same fault (`LLAMA-CPP-RUNTIME.md` §9.5): opencode could not read or edit a file with it. A follow-up run found a fix (`LLAMA-CPP-RUNTIME.md` §9.9): with the replacement chat template `runtime/qwen2.5-coder-tool-calls.jinja`, passed to `llama-server` as `--chat-template-file`, the 14B model's tool calls parse and opencode read and edited files in 6 of 6 runs on that Mac. The owner confirmed the 14B model with that template as the pick on 2026-11-22 (issue #56), and **`start-llama-server.ps1` now passes the flag**, after checking the template's SHA-256. The evidence is narrow: that one Mac, two one-step tasks, three runs each. The template has not been tried on Windows, and the wired script has not yet started a real server, so treat agent tool use on Tier 3 as expected and unproven. In the same run opencode's first request was about 11,300 prompt tokens, more than the 7,300 above.

---

## Step 5 — Clone working repo to the external work drive

Attach the external work drive (assume `E:\`). Repos and all session work product live here, not on Tier 3 internal storage.

```powershell
mkdir E:\Work\repos
mkdir E:\Work\outputs
mkdir E:\Work\audit
cd E:\Work\repos
gh auth login              # first time only; choose enterprise hostname if applicable
gh repo clone <owner>/<repo>
cd <repo>
```

In the repo root, create or update `AGENTS.md` to give opencode project-specific context (analogous to `CLAUDE.md` in the Claude Code workflow). Start with whatever convention the repo already uses; refine as you find the agent missing context.

An earlier draft of this step set `workspace` and `audit_log` keys in opencode's config. Neither key exists in opencode's published config schema (checked 2026-11-21), so they are removed. opencode works in the directory it is started from, which Step 7 already sets. Where its session data goes, and how to put that on the work drive, is open.

---

## Step 6 — Issue-as-contract slash commands

Per `PLAN.md` §5.1 and §5.2:

- `/task <description>` — calls `gh issue create` first, captures the issue number, then proceeds with code changes referencing it.
- `/needs-update <area> <reason>` — files an issue tagged `agent-blocked` (the framework's `needs-input`) and stops, returning the decision to a human.

opencode reads custom commands from `%USERPROFILE%\.config\opencode\commands\`. Author `task.md` and `needs-update.md`. Exact syntax follows opencode's slash-command docs.

---

## Step 7 — Full agent smoke test

Confirm the external work drive is attached, then:

```powershell
cd E:\Work\repos\<repo>
opencode
```

In the opencode session:

1. **Read-only sanity check:** ask the agent to list files and read a known script. Confirm `llama-server.exe` consumes resources during the response.
2. **Edit + commit:** ask the agent to make a trivial whitespace fix in a comment, commit it locally, show `git log`.
3. **Issue creation:** `/task Test the bootstrap flow`. Confirm an issue is created on the enterprise Git host.
4. **Failure path:** ask the agent to do something out of scope (e.g., reach a public URL not configured for it). Confirm it does not silently succeed.

---

## Step 8 — Capture as a reproducible script

The roadmap is `PLAN.md` §9. The script that is not written yet, `agent-harness.ps1`, is not placed in a phase there.

The runbook should ultimately collapse into three PowerShell scripts on the USB:

- `bootstrap.ps1` — does Step 1 end-to-end. **Written**: [`bootstrap-usb/bootstrap.ps1`](bootstrap-usb/bootstrap.ps1). Not yet run on Windows.
- `start-llama-server.ps1` — the launch line from `LLAMA-CPP-RUNTIME.md` §5.1. It re-checks the three hashes (executable, chat template, model), then starts the server. Kept separate and short so that the flags a reviewer reads are the flags that run. **Written**: [`bootstrap-usb/runtime/start-llama-server.ps1`](bootstrap-usb/runtime/start-llama-server.ps1). Not yet run on Windows.
- `agent-harness.ps1` — does Step 4 end-to-end. Not written.

The two installers (`bootstrap.ps1`, `agent-harness.ps1`) should:

- Idempotently detect already-installed components and skip them.
- Log every action with timestamps to `E:\Work\audit\bootstrap-<timestamp>.log` (or fall back to a temp dir if the work drive isn't attached during bootstrap).
- Refuse to run if local admin rights aren't present.
- Print a clear next-step prompt at completion.

The USB itself is then the reproducible artifact — **IT-reviewable once, deployable many times.**

---

## Open assumptions to validate

1. **`llama-server.exe` is allowed to run.** It is an unsigned, in-house build. Application control on the Company image (AppLocker, WDAC, or endpoint protection) may block it or quarantine it. Confirm with IT before staging; the alternatives are an IT-signed build or an IT-run build from the same source pin and flags.
2. **Local admin rights.** Steps 1 and 4 require admin. If admin is unavailable, IT runs the install or grants an elevation window.
3. **GPU backend and vendor.** `PLAN.md` §4.3 says "6–8 GB VRAM dGPU" without naming a vendor. `LLAMA-CPP-RUNTIME.md` §2.3 defaults to the Vulkan backend, which is vendor-neutral, and treats CUDA as a recorded exception. Starting `-ngl` and `-c` values for other GPU-memory sizes are in §5.3 of that document. No Windows build of either has been run. The 14B model does not fit in VRAM whole, so throughput under partial offload is unmeasured; if it is unusable, fall back to the registered 7B model.
4. **opencode for Windows.** opencode is actively developed; install method and config schema may have changed since this draft. The provider block in Step 4 was tested with 1.19.6 on macOS only. Pin the opencode version on the USB and retest the block when the pin moves.
5. **Tool calls from the 14B model on Tier 3.** With its embedded template the 14B model has the same fault as the 0.5B and 1.5B Qwen2.5-Coder models: no tool call that `llama-server` parses (`LLAMA-CPP-RUNTIME.md` §6.1, §9.5). With the replacement chat template its calls parse on one Apple Silicon Mac (§9.9). That has not been tried on Windows or on Tier 3 hardware. If they do not parse there, Steps 4 to 7 do not work and the model choice has to be reopened.
6. **PowerShell execution policy.** A baseline Windows client refuses to run unsigned scripts. `bootstrap.ps1` and `start-llama-server.ps1` are unsigned. Ask IT whether they sign the two scripts or allow a per-process bypass; do not change the machine policy to get past this.
7. **USB installer signing.** Company IT may require signed installers; the python.org and git-scm.com signed installers should pass (the runtime is covered by item 1), but confirm before staging.

---

## Open questions from review

Raised while reviewing this document (#82). They are recorded as questions. None is answered here, and the runbook does not depend on a particular answer yet.

1. **Does this payload have hardware?** The context of this case study is payload development. Whether the payload in question includes hardware, or is software only, is not stated anywhere in the case study.
2. **Which resources need which network route?** The runbook lists the Company network, the internet, the Government Agency VPN and the enterprise Git host. It does not say which of the resources a work session uses sit behind which route, or which routes are needed onsite versus offsite.

---

## What this runbook does **not** cover (yet)

- USB kit assembly automation (`assemble-usb.ps1` on the trusted online build machine; not placed in a roadmap phase, `PLAN.md` §9).
- Anonymizer setup and the Equivalent Node side of the workflow (separate doc; role and status in `PLAN.md` §5.6).
- LoRA fine-tuning workflow (separate non-CUI training machine; not placed in a roadmap phase, `PLAN.md` §9).
- CUI / PII audit tooling for the public GitHub repo (separate workstream).
- Per-project `AGENTS.md` content patterns (project-specific).

Each gets its own sibling doc as it lands.
