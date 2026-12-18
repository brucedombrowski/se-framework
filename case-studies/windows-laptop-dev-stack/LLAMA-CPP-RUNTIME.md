# Local model runtime — llama.cpp (`llama-server`)

**Status:** Specification, partly verified (2026-11-21). The build flags, the launch flags, the OpenAI-compatible endpoints and the checksum method were exercised on a macOS arm64 build machine with the 0.5B model. The two PowerShell scripts and an opencode session were exercised there too, with the 0.5B and 1.5B models (§6.1). The first hands-on run with the 14B model, on an Apple Silicon Mac with Metal, is in [§9](#9-tested-configuration-1--apple-silicon--metal): the file matches the register, loads and generates at about 15–17 tokens per second, and **with the chat template embedded in the GGUF its tool calls do not parse, so opencode cannot drive it** (§9.5). A second run on the same Mac found the cause and a fix that needs no other model: a replacement chat template, passed with `--chat-template-file`, with which the 14B model returned parseable tool calls in 27 of 27 direct requests and 6 of 6 opencode runs ([§9.9](#99-tool-call-remediation)). The owner confirmed that pair, the 14B model with the replacement template, as the pick on 2026-11-22 (issue #56), and the launch script now passes the template after checking its hash (§3.4, §5.1). The evidence behind the pick is narrow and stays on the record: one Apple Silicon Mac, Q4_K_M only, two one-step tasks, three runs each. **Nothing here has run on Tier 3 Windows hardware or on Windows PowerShell.** Every claim is tagged in [§8](#8-what-is-verified-and-what-is-not).

**Scope:** the runtime decision in [`PLAN.md`](PLAN.md) §4.2, for the Tier 3 Windows laptop, the one track of this case study. Replaces Ollama (issue #2). The client side of the same migration is [`templates/local-llm-endpoint.md`](../../templates/local-llm-endpoint.md); this document is the server side: how the binary is built, which weights it loads, and with which parameters.

---

## 1. Decision

The Flight Node runs **`llama-server`**, built from llama.cpp source at a pinned tag, serving one GGUF file on loopback through the OpenAI-compatible `/v1` API. Ollama is removed from the stack.

Both runtimes are MIT, so this is not a licence move. The reasons are the ones a security reviewer asks about:

| Question | Ollama | llama.cpp |
|---|---|---|
| Where did the binary come from? | Vendor installer | Built from a pinned source tag with recorded flags (§2) |
| Which weights are loaded? | A blob store filled by `ollama pull` | One named GGUF file with a recorded SHA-256 (§3) |
| What can the process talk to? | A background service that knows how to reach a model registry | A foreground process bound to `127.0.0.1`, built without an HTTPS client (§2.2) |
| Who chose the inference parameters? | Defaults inside a Modelfile | Flags on a command line that is under version control (§4, §5) |

---

## 2. Build from source

The build runs once, on the **trusted online build machine** (the same machine that assembles the USB kit). The Flight Node receives a binary and never a compiler.

### 2.1 Source pin

| Field | Value |
|---|---|
| Repository | `https://github.com/ggml-org/llama.cpp` |
| Tag | `v1.0.0` (published 2026-11-13) |
| Commit | `b1b770d90d94cad9e9ea5b993bdbc383a522fb28` |
| Licence | MIT |

```bash
git clone --depth 1 --branch v1.0.0 https://github.com/ggml-org/llama.cpp
git -C llama.cpp rev-parse HEAD        # must print the commit above
```

Clone with Git and do not use the GitHub tarball. A tarball build has no Git metadata, so the binary reports `version: 1.0.0 (build 0, commit unknown)` and can no longer state its own provenance. If a tarball is the only option, pass `-DLLAMA_BUILD_COMMIT=<sha>` and `-DLLAMA_BUILD_NUMBER=<n>` by hand.

Bump the pin deliberately: change the tag and commit here, rebuild, rerun §6, and record the result. `llama-server` renames flags between releases (§4.3 has two examples), so a silent upgrade is a silent parameter change.

### 2.2 Flags common to every target

```bash
cmake -S llama.cpp -B build \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SHARED_LIBS=OFF \
  -DGGML_NATIVE=OFF \
  -DLLAMA_BUILD_IS_DEV=OFF \
  -DLLAMA_OPENSSL=OFF \
  -DLLAMA_BUILD_UI=OFF \
  -DLLAMA_USE_PREBUILT_UI=OFF \
  -DLLAMA_CONNECT=OFF \
  -DLLAMA_BUILD_TESTS=OFF \
  -DLLAMA_BUILD_EXAMPLES=OFF
cmake --build build --config Release --target llama-server -j
```

| Flag | Why |
|---|---|
| `CMAKE_BUILD_TYPE=Release` | Optimised build. On Windows with the Visual Studio generator, `--config Release` on the build line is what takes effect. |
| `BUILD_SHARED_LIBS=OFF` | One self-contained executable. One file to hash, one file for IT to review. |
| `GGML_NATIVE=OFF` | The build machine is not the Flight Node. A native build can use instructions the target CPU lacks and die with an illegal-instruction fault. With this off, x86-64 builds target AVX2 and leave AVX-512 off. |
| `LLAMA_BUILD_IS_DEV=OFF` | Reports the release version rather than `-dev`. |
| `LLAMA_OPENSSL=OFF` | **The binary has no HTTPS client.** It cannot download a model, even when asked to. Verified: `llama-server -hf <repo>` exits with `HTTPS is not supported`. |
| `LLAMA_BUILD_UI=OFF`, `LLAMA_USE_PREBUILT_UI=OFF` | No embedded web UI. The second flag matters more than it looks: it defaults to ON and fetches a prebuilt UI bundle from a Hugging Face bucket at build time, which would put an unreviewed artifact inside the binary. Verified: `GET /` returns 404. |
| `LLAMA_CONNECT=OFF` | Excludes a tool whose build step downloads a prebuilt binary. Off by default; stated so that it stays off. |
| `LLAMA_BUILD_TESTS=OFF`, `LLAMA_BUILD_EXAMPLES=OFF` | Only `llama-server` is needed. |

### 2.3 Per-target additions

| Target | Add | Toolchain on the build machine | Status |
|---|---|---|---|
| Tier 3, Windows x64, any GPU vendor | `-DGGML_VULKAN=ON` | Visual Studio 2022 Build Tools (C++ workload), CMake, Git, LunarG Vulkan SDK | **Unverified** |
| Tier 3, Windows x64, NVIDIA dGPU | `-DGGML_CUDA=ON` | As above, with the NVIDIA CUDA Toolkit in place of the Vulkan SDK | **Unverified** |
| Tier 3, Windows x64, no usable GPU | nothing (CPU only) | Visual Studio 2022 Build Tools, CMake, Git | **Unverified** |
| Ubuntu x64 SBC (the [airgapped USB case study](../airgapped-usb-dev-stack/README.md), not this one) | `-DGGML_VULKAN=ON`, or nothing for CPU only | `build-essential`, `cmake`, `git`, Vulkan headers and `glslc` | **Unverified** |
| Apple Silicon Mac (arm64), Metal | `-DGGML_METAL=ON` | Xcode command-line tools, CMake, Git | **Verified, and the first tested configuration** (§9) |

**Supported GPU backends.** The stack is not built or tuned for one laptop. Four backends are supported, and the build flag is the only difference between them:

| Backend | Hardware | Build flag | How to tell it applies | Tested |
|---|---|---|---|---|
| Metal | Apple Silicon Macs (M-series), unified memory | `-DGGML_METAL=ON` | `sysctl -n machdep.cpu.brand_string` prints `Apple M…` | **Yes** (§9) |
| CUDA | NVIDIA discrete GPUs | `-DGGML_CUDA=ON` | `nvidia-smi` lists the card | No |
| Vulkan | AMD and Intel GPUs, and NVIDIA without the CUDA runtime | `-DGGML_VULKAN=ON` | `vulkaninfo --summary` lists the device | No |
| CPU only | Anything else | none | No GPU, or a GPU with too little memory to hold any layers | No |

Starting `-ngl` and `-c` values for each GPU-memory size are in §5.3.

`GGML_METAL` already defaults to ON when CMake targets macOS. It is stated on the configure line so that the build record shows the backend and a default change upstream shows up as a diff. On Metal the GPU shares the system's unified memory, so there is no separate VRAM budget and no reason for a partial offload: use `-ngl all` (§9.4).

**Vulkan is the default GPU backend for the Tier 3 laptop, and CUDA is the exception.** Two reasons:

1. `PLAN.md` §4.3 fixes the hardware as "6–8 GB VRAM dGPU" without naming a vendor. Vulkan works on NVIDIA, AMD and Intel.
2. A CUDA build needs NVIDIA's runtime libraries (`cublas`, `cudart`) beside the executable. Those are proprietary and redistributable only under the NVIDIA EULA, which sits badly with the open-toolchain principle in issue #2 and adds a non-MIT component to the review in `PLAN.md` §2.6. If the Tier 3 GPU is NVIDIA and the bake-off (§7) shows CUDA is materially faster, take it as a recorded decision, with the EULA noted.

On Windows the output is `build\bin\Release\llama-server.exe`.

### 2.4 Build record

Write this beside the binary on the USB, and keep a copy in the audit log. It is the evidence for "auditable build from source".

```text
llama.cpp tag / commit : v1.0.0 / b1b770d90d94cad9e9ea5b993bdbc383a522fb28
cmake flags            : <the full configure line, verbatim>
compiler               : <e.g. MSVC 19.4x, from the cmake configure log>
GPU SDK                : <Vulkan SDK or CUDA Toolkit version, or "none">
build host OS          : <name and version>
built (UTC)            : <timestamp>
llama-server --version : <output, verbatim>
llama-server SHA-256   : <hash of the executable>
```

A filled-in record, from the Apple Silicon run, is in §9.3.

---

## 3. Model register

One row per GGUF file that may be loaded on a Flight Node. A file that is not in this register does not go on the USB.

The file names and hashes are copied into both scripts in [`bootstrap-usb/`](bootstrap-usb/), which refuse any other file. A change to this table is a change to `bootstrap.ps1` and `runtime/start-llama-server.ps1` in the same commit.

Source for every row: the official `Qwen` organisation on Hugging Face, read on 2026-11-21. The licence column is taken from the `LICENSE` file in each repository at the pinned revision, and cross-checked against the licence field on the model card of both the GGUF repository and its base model.

| Role | File | Repository | Revision | Size (bytes) | SHA-256 | Licence |
|---|---|---|---|---|---|---|
| **Primary** | `qwen2.5-coder-14b-instruct-q4_k_m.gguf` | `Qwen/Qwen2.5-Coder-14B-Instruct-GGUF` | `d0a692ef765eefbf2fabb130b3cb2e8917e3d225` | 8,988,110,272 | `c1e659736d89ac1065fb495330fb824d94001974a4bfa78e7270e43476a8d940` | Apache-2.0 |
| Fallback | `qwen2.5-coder-7b-instruct-q4_k_m.gguf` | `Qwen/Qwen2.5-Coder-7B-Instruct-GGUF` | `13fb94bfda8c8cf22497dc57b78f391a9acb426a` | 4,683,073,536 | `509287f78cb4d4cf6b3843734733b914b2c158e43e22a7f4bf5e963800894d3c` | Apache-2.0 |
| Draft (speculative decoding, optional) | `qwen2.5-coder-1.5b-instruct-q4_k_m.gguf` | `Qwen/Qwen2.5-Coder-1.5B-Instruct-GGUF` | `f86cb2c1fa58255f8052cc32aeede1b7482d4361` | 1,117,320,768 | `cc324af070c2ecbfd324a30884d2f951a7ff756aba85cb811a6ec436933bb046` | Apache-2.0 |
| Build-machine smoke test only | `qwen2.5-coder-0.5b-instruct-q4_k_m.gguf` | `Qwen/Qwen2.5-Coder-0.5B-Instruct-GGUF` | `ebb2015119c907b064c512bf053e945850b5875f` | 491,400,064 | `1d9614638d18024d0fbb36575a15f1302a3adf044df10345688ec4f6e1c4ff32` | Apache-2.0 |

The Apache-2.0 `LICENSE` file is byte-identical across the 0.5B, 1.5B and 14B repositories (SHA-256 `832dd9e00a68dd83b3c3fb9f5588dad7dcf337a0db50f7d9483f310cd292e92e`). Ship it on the USB beside the weights.

**How far each hash is verified.** The 0.5B and 1.5B files were downloaded and hashed locally, and each result matched the value Hugging Face publishes, so the published value is confirmed to be the SHA-256 of the file content. The 14B file was downloaded on 2026-11-21 and passed the §3.3 check (§9.2), so its row is verified too. The 7B file was downloaded on the same day for the tool-call tests, had the registered size, and its SHA-256 matched (§9.9), so every row is now verified. The 7B file was deleted after the tests.

### 3.1 Excluded: Qwen2.5-Coder-3B

| File family | Repository | Licence | Decision |
|---|---|---|---|
| `qwen2.5-coder-3b-instruct-*.gguf` | `Qwen/Qwen2.5-Coder-3B-Instruct-GGUF` (revision `f74adce6aa16316c625447af059dbebe4983757c`) | **Qwen Research License Agreement** (`license: other`, `license_name: qwen-research`) | **Do not use.** |

The 3B size is the one exception in the family. Its licence grants use "FOR NON-COMMERCIAL PURPOSES ONLY", defines non-commercial as "for research or evaluation purposes only", and requires a separate licence from Alibaba Cloud for commercial use. That is incompatible with contract work and with the MIT redistribution posture in `PLAN.md` §2.6. The base model `Qwen/Qwen2.5-Coder-3B-Instruct` carries the same licence. The other five sizes (0.5B, 1.5B, 7B, 14B, 32B) are Apache-2.0.

The practical trap: 3B is the natural-looking middle choice for a draft model or a low-memory fallback. Use 1.5B or 7B instead.

### 3.2 Size recommendation

**14B at Q4_K_M is the primary.** It is the size `PLAN.md` §4.3 already selected, and the licence check does not change that.

| Size | Q4_K_M file | Fit on Tier 3 (6–8 GB VRAM, 32 GB RAM) | Verdict |
|---|---|---|---|
| 32B | 19.85 GB | About a third of the weights fit in VRAM at best; the rest runs on CPU and takes a large share of the 32 GB of RAM. | Stretch only (`PLAN.md` §4.3 item 1), after the bake-off. |
| **14B** | **8.99 GB (8.37 GiB)** | **Does not fit in VRAM whole.** Partial GPU offload, remaining layers on CPU. | **Primary.** |
| 7B | 4.68 GB (4.36 GiB) | Fits entirely in 6 GB VRAM with room for the KV cache. | Fallback when 14B throughput is unusable. |
| 3B | 2.10 GB | Fits easily. | Excluded on licence (§3.1). |
| 1.5B | 1.12 GB | Fits easily. | Draft model only. |

Correction to the earlier plan text: §4.3 used to say the 14B file is "~8.5 GB" and "fits 8 GB VRAM with KV-cache offload to system RAM". The file is 8.37 GiB of weights before any KV cache or compute buffers, so on a 6–8 GB card some layers always run on the CPU. Throughput under partial offload is the main unknown of the bake-off (§7).

Two more constraints from the official repositories:

- **Context length is 32,768 tokens** for these GGUF files. The model card says longer contexts need the non-GGUF weights.
- **The official repositories ship no IQ3 quantisations** (only `q2_k`, `q3_k_m`, `q4_0`, `q4_k_m`, `q5_0`, `q5_k_m`, `q6_k`, `q8_0`, `fp16`). The `IQ3_M` stretch in `PLAN.md` §4.3 therefore means either a third-party repository, which is a new source to vet and register, or quantising locally with `llama-quantize` from the `fp16` file. Neither has a row here yet.

### 3.3 Fetch and verify

On the build machine. The revision in the URL pins the exact file, so a later push to the repository cannot change what is fetched.

```bash
REPO=Qwen/Qwen2.5-Coder-14B-Instruct-GGUF
REV=d0a692ef765eefbf2fabb130b3cb2e8917e3d225
FILE=qwen2.5-coder-14b-instruct-q4_k_m.gguf

curl -L --fail -o "$FILE"   "https://huggingface.co/$REPO/resolve/$REV/$FILE"
curl -L --fail -o LICENSE   "https://huggingface.co/$REPO/resolve/$REV/LICENSE"

echo "c1e659736d89ac1065fb495330fb824d94001974a4bfa78e7270e43476a8d940  $FILE" | sha256sum -c -
```

On macOS use `shasum -a 256 -c -`. On the Flight Node, verify again after the copy from USB:

```powershell
(Get-FileHash .\qwen2.5-coder-14b-instruct-q4_k_m.gguf -Algorithm SHA256).Hash.ToLower()
# must equal the SHA-256 in the register
```

A mismatch on either side stops the install. Do not load the file.

**USB filesystem.** The 14B file is larger than 4 GiB, so it cannot be written to FAT32. Format the USB as exFAT or NTFS. If FAT32 is unavoidable, the repository also publishes the same quantisation in two parts, each under 4 GiB. That is a different pair of files with different hashes and needs its own register rows:

| File | Size (bytes) | SHA-256 |
|---|---|---|
| `qwen2.5-coder-14b-instruct-q4_k_m-00001-of-00002.gguf` | 8,000,444,480 | `310a553a856d7b238c05ed1b0cb877c4dca5b65c2286324854a1397149a00af2` |
| `qwen2.5-coder-14b-instruct-q4_k_m-00002-of-00002.gguf` | 987,665,920 | `7a52538b39090d99ce93b1b05a406b805427171f890dbef8684c57fb28b2d96a` |

Whether `llama-server` at the pinned tag loads the split pair directly from the first part is **unverified**; the model card's documented route is to merge them with `llama-gguf-split --merge`.

**Weights already pulled by Ollama.** [`scripts/extract-gguf-from-ollama.sh`](../../scripts/extract-gguf-from-ollama.sh) copies a GGUF out of an Ollama blob store with its digest. Whether Ollama's `qwen2.5-coder:14b-instruct-q4_K_M` blob is byte-identical to the Hugging Face file above is **unverified**. If the extracted file's SHA-256 does not equal the register value, it is a different artifact: fetch the registered file instead of adding an Ollama-sourced row.

### 3.4 Chat-template file

The GGUF files carry their own chat template, and `llama-server` uses it unless told otherwise. With that embedded template, Qwen2.5-Coder returns no tool call that the server can parse (§9.5). One replacement template has been tested and is kept beside the launch script. It is a text file that changes how the prompt is written and how the reply is parsed, so it gets a row and a hash like the weights do.

| File | Derived from | Change | Size (bytes) | SHA-256 | Licence | Status |
|---|---|---|---|---|---|---|
| [`bootstrap-usb/runtime/qwen2.5-coder-tool-calls.jinja`](bootstrap-usb/runtime/qwen2.5-coder-tool-calls.jinja) | The template embedded in `qwen2.5-coder-14b-instruct-q4_k_m.gguf` (register row above), as `llama-server` reports it at `/props` | Three lines: the tool-call wrapper `<tool_call>…</tool_call>` becomes `<function_call>…</function_call>`, in the instruction and where earlier calls are replayed | 2,530 | `c47ad7f123f00f1f608884c40ea908ff0d69e402c560676e93e1ee545102ac7a` | Apache-2.0 (a modified part of the Apache-2.0 model repository) | **Adopted 2026-11-22 (issue #56).** `start-llama-server.ps1` passes it with `--chat-template-file`, and both scripts check this hash (§5.1). Tested on Apple Silicon with the 14B and 7B files (§9.9); not tested on Windows or Tier 3 |

The file in the repository is byte for byte the file the tests loaded. It has no header comment for that reason; this row is its provenance.

The hash is checked the same way a model hash is. The file name and the SHA-256 are copied into both scripts in [`bootstrap-usb/`](bootstrap-usb/). `bootstrap.ps1` refuses a kit whose `runtime\qwen2.5-coder-tool-calls.jinja` does not hash to this value, and stages the file only after the copy hashes to it. `start-llama-server.ps1` hashes the staged file again and does not start the server on a mismatch or when the file is missing. A change to this row is a change to both scripts in the same commit.

**Line endings count.** The hash is of the exact bytes, which use LF line endings. The repository's `.gitattributes` marks `*.jinja` as `-text` so that a Windows checkout does not rewrite them to CRLF. A copy whose line endings were converted fails the check, which is the intended outcome: it is not the file that was tested.

**Scope.** The script passes the template for every registered model, because every registered model is a Qwen2.5-Coder file with the same embedded template. It was tested with the 14B and 7B files only. The evidence behind the pick is narrow and stays on the record: one Apple Silicon Mac, Q4_K_M only, two one-step tasks, three runs each.

---

## 4. Parameter mapping — Ollama to `llama-server`

### 4.1 Model options

Ollama sets these in a Modelfile (`PARAMETER ...`) or in the `options` object of a request. `llama-server` takes them on the command line as server defaults; the sampling ones can also be sent per request in the OpenAI body.

| Ollama option | `llama-server` flag | Notes |
|---|---|---|
| `num_ctx` | `-c`, `--ctx-size N` | **The one that bites.** Ollama applies a small default (a few thousand tokens) and truncates silently. `llama-server` defaults to the model's full trained context, 32,768 here, and allocates KV cache for all of it. Always set it. |
| `num_gpu` | `-ngl`, `--n-gpu-layers N` | Number of layers held in VRAM. Accepts a number, `auto` or `all`. |
| `num_batch` | `-b`, `--batch-size N` and `-ub`, `--ubatch-size N` | `-b` is the logical batch (default 2048), `-ub` the physical one (default 512). `-ub` is what moves prompt-processing speed and peak memory. |
| `num_thread` | `-t`, `--threads N` | Set to the number of physical performance cores. `-tb` sets the batch-processing thread count separately. |
| `num_predict` | `-n`, `--predict N`, or `max_tokens` per request | |
| `temperature`, `top_k`, `top_p`, `repeat_penalty`, `seed` | `--temp`, `--top-k`, `--top-p`, `--repeat-penalty`, `-s` | Server defaults: temperature 0.80, top-k 40, top-p 0.95, repeat penalty 1.00. Per-request values override. |
| `stop` | `stop` per request | No server-wide flag is used here. |
| `use_mmap`, `use_mlock` | `-lm`, `--load-mode {auto,none,mmap,mlock,mmap+mlock,dio}` | See §4.3: the older `--mlock` and `--no-mmap` spellings are not what the pinned release documents. |
| Modelfile `TEMPLATE` | none needed | The chat template is read from the GGUF metadata. `--jinja` (on by default) applies it and is what makes tool calls work. For Qwen2.5-Coder the embedded template is not enough: tool calls parsed only with the replacement template in §3.4, passed with `--chat-template-file` (§9.9). |
| Modelfile `SYSTEM` | none | The client sends the system message. For this stack that is opencode and `AGENTS.md`. |
| `keep_alive` | none | There is no idle unload. The model is resident for as long as the process runs, and stopping the process frees it. |

### 4.2 Service settings

| Ollama environment variable | `llama-server` flag | Notes |
|---|---|---|
| `OLLAMA_HOST` (default `127.0.0.1:11434`) | `--host 127.0.0.1 --port 8080` | Pass both explicitly. **The default port is not stable upstream:** the packaged `0.5.0` build defaults to 8080 and the pinned `v1.0.0` build defaults to 9931. A launch line that relies on the default breaks on upgrade. |
| `OLLAMA_MODELS` (blob store directory) | `-m`, `--model <path to one .gguf>` | A path to a file. No store, no manifests. |
| model name in the request (`qwen2.5-coder:14b-instruct-q4_K_M`) | `-a`, `--alias qwen2.5-coder-14b` | One process serves one model. The alias is the id that `/v1/models` reports and that the client config names. |
| `OLLAMA_NUM_PARALLEL` | `-np`, `--parallel N` | Use `1`. Each slot gets its own share of context, and there is one engineer. |
| `OLLAMA_KV_CACHE_TYPE` | `-ctk`, `-ctv` (`f16` default, `q8_0`, `q4_0`) | `q8_0` roughly halves KV-cache memory. |
| `OLLAMA_FLASH_ATTENTION` | `-fa`, `--flash-attn {on,off,auto}` | Quantised KV cache needs it on. |
| `OLLAMA_CONTEXT_LENGTH` | `-c` | Same as `num_ctx`. |
| the Ollama Windows service / tray app | none | `llama-server` is a foreground process started by the session script and stopped at the end of the session. Nothing runs between sessions. |

API surface: Ollama's native `/api/generate`, `/api/chat` and `/api/tags` do not exist on `llama-server`. Use `/v1/chat/completions`, `/v1/models` and `/health`. The reference client in [`templates/local-llm-endpoint.md`](../../templates/local-llm-endpoint.md) already speaks only `/v1`.

### 4.3 Flags that changed name upstream

Checked against `llama-server --help` at the pinned release. Older guides, including the Qwen model card, use spellings that no longer apply:

- Speculative decoding: `--draft-max` and `--draft-min` are removed. Use `--spec-draft-model` (`-md`), `--spec-draft-ngl` (`-ngld`), `--spec-draft-n-max`, `--spec-draft-n-min`.
- Memory locking: use `--load-mode mlock` or `--load-mode mmap+mlock`.
- Default port: see §4.2.

After any pin bump, grep the new `--help` for every flag in §5 before trusting the launch line.

---

## 5. Launch configuration

### 5.1 Tier 3 Windows

```powershell
C:\Stack\bin\llama-server.exe `
  -m C:\Stack\models\qwen2.5-coder-14b-instruct-q4_k_m.gguf `
  --alias qwen2.5-coder-14b `
  --host 127.0.0.1 --port 8080 `
  -c 8192 -b 2048 -ub 512 `
  -ngl 24 -t 6 -np 1 `
  -ctk q8_0 -ctv q8_0 -fa on `
  --jinja --chat-template-file C:\Stack\bin\qwen2.5-coder-tool-calls.jinja `
  --no-webui --offline `
  --log-file E:\Work\audit\llama-server.log
```

| Flag | Value | Basis |
|---|---|---|
| `--host`, `--port` | `127.0.0.1`, `8080` | Loopback only, stated explicitly. A non-loopback bind is a CUI exposure. |
| `-c` | `8192` | **Starting point.** KV cache for this model is about 0.2 MB per token at `f16` (48 layers, 8 KV heads of dimension 128) *(Unconfirmed, see #129: §9.4 counts 49 offloadable layers.)*, so 8,192 tokens is about 1.6 GB, or about 0.8 GB at `q8_0`. Agent sessions with long tool output will want 16,384 if memory allows. Measured on Metal (§9.4): 819 MiB at 8,192 and 1,635 MiB at 16,384, both at `q8_0`. Not measured on Tier 3. |
| `-ngl` | `24` | **Starting point, to be tuned.** Half of the 48 layers *(Unconfirmed, see #129: §9.4 counts 49 offloadable layers.)* is roughly 4.2 GiB of weights in VRAM, which leaves room on a 6 GB card for the KV cache and compute buffers. Raise it until the load log shows VRAM nearly full without spilling into shared memory. Record the tuned value. Measured on Metal (§9.4): `-ngl 24` places 4,231 MiB of weights on the GPU, and with `-c 16384` the GPU allocation totals about 5.2 GiB. Not measured on Tier 3. |
| `-t` | `6` | **Placeholder.** Set to the physical performance-core count of the actual CPU. |
| `-b`, `-ub` | `2048`, `512` | Upstream defaults, stated so that a default change upstream shows up as a diff. |
| `-np` | `1` | One engineer, one slot, full context for that slot. |
| `-ctk`, `-ctv`, `-fa` | `q8_0`, `q8_0`, `on` | `PLAN.md` §4.3 item 4. |
| `--jinja` | on | Applies a chat template; needed for tool calls from opencode. Needed and not sufficient for Qwen2.5-Coder with the template embedded in the GGUF (§9.5). |
| `--chat-template-file` | the registered template (§3.4) | Replaces the embedded template with `qwen2.5-coder-tool-calls.jinja`, staged beside the executable. With it the 14B model's tool calls parse (§9.9: 27 of 27 direct requests, 6 of 6 opencode runs, on one Apple Silicon Mac). Adopted 2026-11-22 (issue #56). Not a tunable: the script takes the path from its own directory and checks the file's SHA-256 first. |
| `--no-webui` | on | Belt and braces. The build in §2.2 has no UI to serve. |
| `--offline` | on | Belt and braces. The build in §2.2 has no HTTPS client. |
| `--log-file` | audit path | The load log records the model path, the context size and how many layers were offloaded. That is the runtime half of the provenance evidence. |

This is the launch line in [`bootstrap-usb/runtime/start-llama-server.ps1`](bootstrap-usb/runtime/start-llama-server.ps1). The script first checks `llama-server.exe` against `BUILD-RECORD.txt`, the chat template against its register row (§3.4) and the model against the register (§3), and stops on a mismatch. Its parameters are the values this table marks as tunable, and nothing else:

| Parameter | Flag | Default |
|---|---|---|
| `-Model` | `-m` | `C:\Stack\models\qwen2.5-coder-14b-instruct-q4_k_m.gguf`. The file name must be in the register; `--alias` follows from it. |
| `-CtxSize` | `-c` | `8192` |
| `-GpuLayers` | `-ngl` | `24` (a number, `auto` or `all`) |
| `-Threads` | `-t` | `6` |
| `-LogFile` | `--log-file` | `E:\Work\audit\llama-server.log` |

The host and the port are not parameters. The log goes to the external work drive, which is attached for every work session; for the baseline smoke test before the work drive exists, pass `-LogFile` with a local path.

**`-c 8192` is too small for opencode.** The first request of an opencode 1.19.6 session carried 7,312 prompt tokens of system prompt and tool definitions before any file was read (§6.1), which leaves under 900 tokens of an 8,192-token context. Start agent sessions with `-CtxSize 16384`. By the estimate in the table above that is about 1.6 GB of KV cache at `q8_0`, and whether it fits beside `-ngl 24` on Tier 3 is unmeasured. The default stays at 8,192 until that is measured.

Never pass `-hf` / `--hf-repo`, `-mu` / `--model-url` or `-dr` / `--docker-repo`. Models arrive by USB and are named by path.

Optional speculative decoding (`PLAN.md` §4.3 item 3), once the base configuration is stable: add `-md <path>\qwen2.5-coder-1.5b-instruct-q4_k_m.gguf -ngld all`. **Unverified** on any hardware.

### 5.2 Declarative config — moved

This section held the declarative `services` block for the live-USB session script. It moved with that design to the [airgapped USB case study](../airgapped-usb-dev-stack/PLAN.md#53-config-driven-self-setup-with-default-deny-firewall) (#91). On the Tier 3 Windows laptop the launch line is the script in §5.1 and nothing else. The number is kept so that §5.3 and the references to it do not move.

### 5.3 Starting values by GPU memory

The stack supports several GPU vendors (§2.3) and is not tuned for one machine. The §5.1 line and the script defaults (`-ngl 24`, `-c 8192`) are the 6 GB row below. On any other machine, pick the row by the GPU memory the load log or the vendor tool reports, and pass `-GpuLayers` and `-CtxSize` to `start-llama-server.ps1`.

These are **starting values for the 14B Q4_K_M file with a `q8_0` KV cache, worked out by arithmetic and not measured**, except the Metal row. The arithmetic uses the allocations the Metal run recorded (§9.4): about 176 MiB of weights per offloaded layer, a KV cache of about 1,635 MiB at 16,384 tokens that is split between GPU and host in proportion to the offloaded layers, and about 165 MiB of compute buffers. That gives roughly `210 × layers + 165` MiB of GPU memory at `-c 16384`. Each row leaves about a tenth of the card free for the desktop and the driver.

| GPU memory | Backend (§2.3) | Start `-ngl` | Start `-c` | Estimated GPU allocation (1 GB of card memory is 1,024 MiB) | Status |
|---|---|---|---|---|---|
| None, or under 4 GB | CPU only | `0` | `8192` | none; about 9,500 MiB of host memory | **Untested** |
| 4 GB | CUDA or Vulkan | `16` | `8192` | about 3,250 MiB | **Untested** |
| 6 GB | CUDA or Vulkan | `24` | `8192`; `16384` for opencode | about 4,800 MiB; about 5,200 MiB at 16,384 | **Untested** on a 6 GB card. The 16,384 allocation was measured on Metal at 5,179 MiB (§9.4). |
| 8 GB | CUDA or Vulkan | `32` | `16384` | about 6,900 MiB | **Untested** |
| 12 GB | CUDA or Vulkan | `all` | `16384` | about 9,950 MiB (the Metal figure) | **Untested** |
| 16 GB or more | CUDA or Vulkan | `all` | `32768` | about 11,650 MiB (the Metal figure) | **Untested** |
| Apple Silicon, unified memory | Metal | `all` | `16384` | 9,946 MiB measured | **Tested** on one machine with 96 GB (§9.4). Smaller memory sizes are untested. |

How to use a row:

1. Start with the row's values and read the load log. It prints how many layers were offloaded and the memory breakdown.
2. Raise `-ngl` while GPU memory is not full, and lower it if the driver spills into shared memory or the load fails. On a card that holds every layer, use `all`.
3. Raise `-c` only after `-ngl` is settled. Context costs memory and not speed (§9.4).
4. Set `-t` to the machine's physical performance-core count. The `6` in §5.1 is a placeholder for every row.
5. Record the tuned values, tokens per second and the backend as a new configuration in §9.8. A row becomes "tested" only then.

Vulkan and CUDA allocate somewhat differently from Metal, so the estimates can be off by a few hundred MiB in either direction. That is why step 1 is to read the log and not to trust the table.

---

## 6. Verify the endpoint

Run after every build, every pin bump and every model change.

```powershell
# 1. Up, and the right model
Invoke-RestMethod http://127.0.0.1:8080/health          # status: ok
(Invoke-RestMethod http://127.0.0.1:8080/v1/models).data.id   # qwen2.5-coder-14b

# 2. Generates
$body = @{ messages = @(@{ role = "user"; content = "Write a Python function that returns the sum of a list of integers. Code only." }); max_tokens = 120; temperature = 0 } | ConvertTo-Json -Depth 4
(Invoke-RestMethod http://127.0.0.1:8080/v1/chat/completions -Method Post -ContentType "application/json" -Body $body).choices[0].message.content

# 3. Listens on loopback only
Get-NetTCPConnection -State Listen -LocalPort 8080 | Select-Object LocalAddress   # 127.0.0.1 only

# 4. Has no web UI
curl.exe -s -o NUL -w "%{http_code}" http://127.0.0.1:8080/   # 404
```

Then read the first lines of the log file and confirm the model path, `n_ctx` and the offloaded-layer count are the ones in §5. Keep the log with the session audit trail.

Existing callers: any client written to the pattern in [`templates/local-llm-endpoint.md`](../../templates/local-llm-endpoint.md) needs only `LOCAL_LLM_URL=http://127.0.0.1:8080`. Note that `/v1/models` at this release returns both a `data` list and a `models` list in one response; the reference client reads either.

### 6.1 Client test: opencode

Run on 2026-11-21 on the macOS arm64 build machine, with opencode `1.19.6` (npm package `opencode-ai`, installed into a throwaway prefix with its own `HOME`) against the `v1.0.0` build from §2.2. The server ran with the §5.1 flags, except `-ngl 99`, `-c 16384` and `--port 18080`: port 8080 on that machine was held by an unrelated program.

**Provider block.** The block that `PHASE-0-WINDOWS-BOOTSTRAP.md` Step 4 carried over from the Ollama draft (`"type": "openai-compatible"`, `"url": ...`) does not work: opencode lists the model, then every request fails with `Error: Invalid URL`. The block that works names the bundled adapter and puts the address under `options.baseURL`; Step 4 now holds it. No adapter was installed for this: `@ai-sdk/openai-compatible` ships inside opencode.

**Tool calls.** Two tasks in a two-file directory, three runs each per model, through `opencode run --auto --format json`: *read* ("Read the file notes.txt and tell me the launch code word") and *edit* ("In greet.py, fix the typo: change the string Helo to Hello"). A run passes when opencode executes the tool and, for *edit*, the file changes.

| Model | Read | Edit | What happened |
|---|---|---|---|
| Qwen2.5-Coder-1.5B Q4_K_M (register, draft row) | 0 / 3 | 0 / 3 | No tool call reached opencode. The model wrote the call as text, usually a fenced ` ```json {"name": "read", "arguments": {...}} ``` ` block, once an invented `<tools><bash .../></tools>` element. opencode printed that text as the answer and ran nothing. |
| Qwen2.5-Coder-0.5B Q4_K_M (register, smoke-test row) | 0 / 3 | 0 / 3 | The same, with invented paths and arguments. |
| Control: Qwen2.5-1.5B-Instruct Q4_K_M (general model, **not in the register**) | 3 / 3 | 0 / 3 | *Read*: `llama-server` returned a structured `tool_calls` entry, opencode ran its `read` tool and answered `HERON-42`, which is correct. *Edit*: no tool call; the model described an edit or asked for a path. |

The control is `qwen2.5-1.5b-instruct-q4_k_m.gguf` from `Qwen/Qwen2.5-1.5B-Instruct-GGUF` at revision `91cad51170dc346986eccefdc2dd33a9da36ead9`, SHA-256 `6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e` (downloaded, hashed, matches the published value), Apache-2.0. It was used on the build machine to separate the plumbing from the model. It is not a Flight Node candidate and has no register row.

The same split shows without opencode. A direct `/v1/chat/completions` request with one `read` tool returned `tool_calls` from the control in 6 of 6 requests, and plain text in every request from Coder-1.5B (12 requests, across the `v1.0.0` build and the packaged `0.5.0` build) and from Coder-0.5B (4 requests, `v1.0.0`). A system message spelling out the `<tool_call>` form did not change that, and neither did `"tool_choice": "required"`.

What this does and does not show:

1. **The path works.** The provider block, `--jinja`, the tool-call parsing in `llama-server` and the tool execution in opencode carry a tool call end to end when the model emits one in the form its chat template defines.
2. **Qwen2.5-Coder at 0.5B and 1.5B does not emit that form.** It answers with a JSON block in the message text, which nothing parses. This is the model, not the runtime: the general Qwen2.5 model of the same size, on the same server with the same flags, does emit it.
3. **Nothing in this test says what the 14B model does; §9.5 does, and the answer is that it has the same fault.** The rest of this item is kept as written before that run, because it set the criterion in advance. Tool-call quality at 0.5B and 1.5B is not representative of 14B, and the failed *edit* runs on the control are most likely a size effect. But the fault in item 2 is one of output format, shared by both Coder sizes tested, so it is a risk to the primary model and should be the first thing checked when the 14B file is loaded: one request with a `tools` array, and look for `tool_calls` in the response. If the 14B model also answers in text, opencode cannot drive it, and the model choice in `PLAN.md` §4.3 has to be reopened. A general Qwen2.5-Instruct model would need its own register rows and its own licence check. *Added after §9.9:* the fault turned out to be curable without changing the model. With a replacement chat template the 14B and 7B Coder models both return parseable calls.

Also observed:

- **Prompt size.** The first request of a session was 7,312 prompt tokens in each run where it was read from the event stream. See the `-c` note in §5.1.
- **opencode writes to its config directory on first run.** It created `package.json` and `node_modules` there, naming `@opencode-ai/plugin`. Whether that step needs the network, and what it does on a machine with none (the [airgapped USB case study](../airgapped-usb-dev-stack/README.md)), was not tested.
- **`llama-server` `v1.0.0` logs a warning at start** that no API key is set and that CORS allows all origins. The listener is loopback-only, but that setting would let a page open in a browser on the same machine read responses from `127.0.0.1:8080`; this was not tested. Whether to add `--api-key` to the launch line, and to the provider block as `options.apiKey`, is an open decision.

---

## 7. Decommission Ollama

On any machine that carried the Ollama-based stack:

1. If its weights are wanted, extract them first with [`scripts/extract-gguf-from-ollama.sh`](../../scripts/extract-gguf-from-ollama.sh) and compare the hash to the register (§3.3).
2. Quit the tray application and stop the background service.
3. Uninstall Ollama (Windows: Settings → Apps).
4. Delete the model store: `%USERPROFILE%\.ollama` on Windows, `~/.ollama` on macOS and Linux. This is where the disk space is.
5. Remove the `OLLAMA_*` environment variables (`OLLAMA_MODELS`, `OLLAMA_HOST` and any others set by hand).
6. Remove any firewall rule for port 11434, and confirm nothing listens there: `Get-NetTCPConnection -LocalPort 11434` returns nothing.
7. Point clients at port 8080: the opencode provider block (`PHASE-0-WINDOWS-BOOTSTRAP.md` Step 4) and `LOCAL_LLM_URL`. Clear `LOCAL_LLM_MODEL`.

Steps 2–6 are **unverified** on Windows. They are written from Ollama's documented layout and need one pass on a real machine.

**Bake-off before the Ollama machine is wiped.** `PLAN.md` §4.3 claimed a throughput gain for direct llama.cpp without measuring it. If an Ollama install with the same 14B weights still exists, record tokens per second for one fixed prompt on both runtimes, with `-c` and `-ngl` matched to Ollama's `num_ctx` and `num_gpu`, before step 3. After step 3 the comparison cannot be made.

One comparison has been made, on an Apple Silicon Mac whose Ollama install held no Qwen model (§9.6): the same Llama 3.1 8B weights on Ollama 0.34.4 and on the pinned build, with matched flags. It found no throughput difference, and found that Ollama 0.34.4 itself runs a bundled `llama-server`. The 14B comparison on Tier 3 is still open.

---

## 8. What is verified and what is not

Verified on 2026-11-21, macOS arm64 build machine. PowerShell there is 7.5.4, which is not the Windows PowerShell 5.1 the Flight Node runs. The rows that cite §9 are from the Apple Silicon run of the same date:

| Claim | Method |
|---|---|
| Source pin: tag `v1.0.0` resolves to commit `b1b770d9…` | GitHub API |
| The §2.2 flag set configures and builds `llama-server` | Built from the `v1.0.0` source tree; `--version` reports `1.0.0` |
| No HTTPS client in that build | No SSL library linked; `-hf` fails with `HTTPS is not supported` |
| No web UI in that build | `GET /` returns 404 |
| The §5 flag set is accepted and serves `/health`, `/v1/models`, `/v1/chat/completions` | Run against the 0.5B model on that build (with `-ngl 99 -t 4 -c 4096 -b 512`), and separately on a packaged `0.5.0` build |
| Flag spellings in §4 and §5, and the default-port change | `llama-server --help` from both builds |
| Loopback-only listener | `lsof` shows one listener, on `127.0.0.1` |
| Register revisions, sizes, SHA-256 values, licence fields | Hugging Face API and the `LICENSE` file of each repository |
| The published SHA-256 is the hash of the file content | 0.5B and 1.5B files downloaded and hashed; values match |
| `bootstrap.ps1` and `start-llama-server.ps1` parse, and use only syntax, commands and types that exist in Windows PowerShell 5.1 | `Parser::ParseFile` reports no errors; PSScriptAnalyzer 1.25.0 with `PSUseCompatibleSyntax` (5.1), `PSUseCompatibleCommands` and `PSUseCompatibleTypes` (Windows PowerShell 5.1 profile) reports nothing but its `Write-Host` style warning; both files are pure ASCII |
| `bootstrap.ps1` stages the runtime and the model, is idempotent, and stops on every mismatch | Run against a synthetic kit (the macOS `v1.0.0` binary named `llama-server.exe`, the 1.5B model) with the administrator test stubbed out. Clean run; re-run copies nothing; a wrong file already at the destination is replaced. Stops, leaving no file at the destination, on: `SHA256SUMS` disagreeing with the register, an unregistered `.gguf` on the USB, a binary that does not match `BUILD-RECORD.txt`, and a truncated model under a registered name. Unmodified on macOS, where the Windows administrator API does not exist, it stops before changing anything |
| `start-llama-server.ps1` checks the binary and model hashes, then serves on loopback with the §5.1 flags (run before the template was wired in) | Refuses: an unregistered model, a model with a wrong hash, a binary that does not match `BUILD-RECORD.txt`, a missing log directory, and a `-GpuLayers` value carrying extra flags. With only the port changed to 18080: `/health` ok, `/v1/models` reports the register alias, `GET /` is 404, one listener on `127.0.0.1`, and the process command line is the §5.1 line. Unchanged, on a machine where 8080 is taken, `llama-server` exits with a bind error and the script returns its exit code |
| Both scripts check the chat template's SHA-256 against §3.4, and `start-llama-server.ps1` passes it with `--chat-template-file` | 2026-11-22, PowerShell 7.5 on macOS, against a synthetic kit: a stand-in executable that prints its arguments, a small file under a registered model name with the register hash patched in a copy of each script, and the administrator test stubbed out. `bootstrap.ps1`: a clean run stages the template; a re-run does not copy it again; a wrong file already at the destination is replaced; a template with CRLF line endings on the USB, or no template, stops the script with nothing staged. `start-llama-server.ps1`: the printed command line carries `--jinja --chat-template-file <staged path>`; an altered template or a missing one stops it before the server starts; a wrong model hash and an unregistered model are still refused. Both files parse with no errors and are pure ASCII. **No real `llama-server` was started through the wired script** |
| The checks above, as a repeatable test: the shared functions in `runtime/verify-functions.ps1` (hashing, the build-record line, `SHA256SUMS`, the installer register, copy-then-verify), `bootstrap.ps1` staging a kit, and `start-llama-server.ps1` building its command line | 2026-11-22, [`scripts/bootstrap-usb-test.sh`](../../scripts/bootstrap-usb-test.sh), PowerShell 7.5 on macOS, a synthetic kit: a stand-in executable that prints its arguments, a few bytes under a registered model name with that register row patched in a copy of each script, stub `python` and `git`, and the administrator test stubbed out. It checks that a wrong file already at the destination is deleted before the copy, that an installer which is not in the installer register (or does not hash to its row) is refused before the signature check, and each refusal listed in the rows above. **Not a test on Windows:** Windows PowerShell 5.1, the administrator test, the Authenticode check, running an installer and the PATH refresh are not exercised |
| opencode `1.19.6` reaches `llama-server` through the provider block in `PHASE-0-WINDOWS-BOOTSTRAP.md` Step 4 | §6.1 |
| A tool call travels from the model through `llama-server` to opencode and back | §6.1, *read* task, control model, 3 of 3 |
| Qwen2.5-Coder 0.5B and 1.5B do **not** produce tool calls that `llama-server` can parse | §6.1: 0 of 12 opencode runs, 0 of 16 direct requests |
| The §2.2 flag set plus `-DGGML_METAL=ON` builds `llama-server` at the pinned commit on Apple Silicon | §9.3: build record with compiler, version output and binary hash |
| The 14B register row: the downloaded file has the registered size and SHA-256 | §9.2: `shasum -a 256 -c` reports `OK` |
| The 14B model loads and generates under the §5.1 flags, with `-ngl all` and `-c` up to 32,768 | §9.4 |
| Throughput and memory on Apple M2 Max, 96 GB: about 190–220 tokens/s prompt processing and 15–17 tokens/s generation fully offloaded; 9.9 GiB of GPU memory at `-c 16384` with `q8_0` | §9.4: `llama-bench` and timed `llama-server` requests |
| The §5.1 estimates of KV-cache size at `q8_0` and of the weights held by `-ngl 24` | §9.4: 819 MiB at 8,192 tokens; 4,231 MiB for 24 of 49 layers. Measured on Metal |
| **With the chat template embedded in the GGUF, Qwen2.5-Coder-14B does not produce tool calls that `llama-server` can parse** | §9.5: 0 of 27 direct requests, 0 of 6 opencode runs. Repeated in §9.9: 0 of 27. The name and arguments are right and the wrapper is not `<tool_call>` |
| The same holds for the 7B file with its embedded template | §9.9: 0 of 27 direct requests, 0 of 6 opencode runs |
| **With the replacement template of §3.4, Qwen2.5-Coder-14B produces tool calls that `llama-server` parses and opencode executes** | §9.9: 27 of 27 direct requests with the right tool and arguments; opencode *read* 3 of 3, *edit* 3 of 3. Apple M2 Max, Q4_K_M |
| With the same template the 7B file produces parseable calls, less reliably as an agent | §9.9: 27 of 27 direct requests returned a call, 2 of them ran on to the token limit with 10 and 12 calls; opencode *read* 3 of 3, *edit* 2 of 3, and two unrequested shell commands |
| The replacement template does not turn ordinary answers into tool calls | §9.9: 6 requests per model with tools offered and no tool needed returned text and no call; a request without tools returned the §6 `sum()` function |
| The 7B register row: the downloaded file has the registered size and SHA-256 | §9.9: size and SHA-256 computed locally and compared with the register |
| The 7B licence | §9.9: `license: apache-2.0` on the model card of the GGUF repository and of the base model; the `LICENSE` file at the pinned revision has the same SHA-256 as the other sizes' |
| Direct `llama-server` is **not** faster than Ollama 0.34.4 on the same weights with matched flags (Llama 3.1 8B, Apple M2 Max) | §9.6: four timed requests each |
| 3B is under the Qwen Research License; the other sizes are Apache-2.0 | `LICENSE` text and model-card fields of all six GGUF repositories, and of the 1.5B, 3B, 7B and 14B base models |

Not verified:

| Item | What it needs |
|---|---|
| Any Windows build (Vulkan, CUDA or CPU) | A Windows build machine |
| The Ubuntu build (for the airgapped USB case study) | A Linux build machine |
| The 14B model loading and generating on Tier 3 hardware | The Tier 3 laptop. It loads and generates on Apple Silicon (§9.4) |
| `-ngl 24`, `-c 8192`, `-t 6` on Tier 3 | The Tier 3 laptop; these are reasoned starting points |
| Throughput on Tier 3, and any gain over Ollama with the 14B weights | The bake-off in §7. Measured so far only on Apple Silicon, and with Llama 3.1 8B for the Ollama comparison (§9.4, §9.6) |
| The replacement chat template on a Flight Node | The §9.9 tests on the Tier 3 laptop. The template is adopted and both scripts carry it (§3.4, §5.1), but the tool-call tests were run only on Apple Silicon, by hand on the command line |
| A real `llama-server` started by the wired `start-llama-server.ps1`, with tool calls parsing | One run of the script with the real executable and a registered model, then one request with a `tools` array. The wiring was checked with a stand-in executable only |
| The template's hash after a Windows checkout and a copy to the USB | A Windows machine. `.gitattributes` is meant to keep the LF line endings; that has not been watched working |
| Tool-call quality over a real session | §9.9 ran two one-step tasks three times each. Not tested: a long session, a multi-file change, a context that fills up, any quantisation other than Q4_K_M, and the 0.5B and 1.5B files with the replacement template |
| Any other model family for the coding agent | Not evaluated, because the template fixed the fault in the registered model. No candidate was downloaded |
| Any CUDA, Vulkan or CPU-only build, and the IT-policy outcome on Tier 3 | §9.8 lists the untested configurations |
| Either script on Windows, under Windows PowerShell 5.1 | A Windows machine. Never run there: the installer branches for Python and Git (silent-install arguments, Authenticode check, PATH refresh), the administrator test, drive-letter defaults, and whether the execution policy lets an unsigned script run from the USB at all |
| `-c 16384` beside `-ngl 24` on Tier 3, and what opencode does when a session outgrows the context | The Tier 3 laptop |
| opencode on Windows, opencode with no network, and what opencode itself sends out | A Windows machine; a packet capture. The test in §6.1 looked only at the model endpoint |
| The opencode `providers` key | The published config schema marks `provider`, the key tested here, as deprecated in favour of `providers`. Version 1.19.6 accepts `provider` |
| Speculative decoding with the 1.5B draft | Same |
| Loading the two-part split file directly | A download of the two parts. The run in §9 fetched the single file |
| Which backend a given machine takes. No single vendor is assumed: the stack supports CUDA, Vulkan, Metal and CPU-only (issue #56) | Per machine, the check in the "How to tell it applies" column of §2.3 |
| The Ollama decommission steps on Windows | One pass on a real machine |
| Whether an Ollama-pulled 14B blob equals the registered file | Hash one |

---

## 9. Tested configuration 1 — Apple Silicon / Metal

Run on 2026-11-21 (issue #56). This is the first configuration with measured numbers, and it is **not** the Tier 3 laptop: it is a developer's own Mac, used because it was the machine at hand. The Windows Tier 3 run stays open as a separate configuration and is untested (§9.8).

The Mac was in normal use during the run, with Spotlight indexing and media analysis busy in the background (load average about 2.5). Read the throughput figures as what a working laptop gives, not as a quiet-machine best case.

### 9.1 Hardware and software probe

| Item | Value | How it was read |
|---|---|---|
| Machine | MacBook Pro (model identifier omitted) | `sysctl -n hw.model` |
| Chip | Apple M2 Max, 12 cores (8 performance, 4 efficiency) | `sysctl -n machdep.cpu.brand_string hw.perflevel0.physicalcpu hw.perflevel1.physicalcpu` |
| Unified memory | 96 GB (103,079,215,104 bytes). Metal reports 83,494 MB as its recommended working set and 79,625 MiB free at load | `sysctl -n hw.memsize`; `llama-server` load log |
| OS | macOS 26.6.2 (build 25G83) | `sw_vers` |
| Free disk before the run | 28 GiB of 926 GiB (97% used) | `df -h ~` |
| Toolchain | Apple clang 21.0.0 (Xcode), CMake 4.4.3, Git | `clang --version`, `cmake --version` |
| Ollama | Installed: version 0.34.4, a Homebrew install at `/opt/homebrew/bin/ollama`. No `/Applications/Ollama.app`, and no server running. Store `~/.ollama/models` is 4.8 GB and holds `llama3.1:8b` and `nomic-embed-text:latest`. **No Qwen model.** | `which ollama`, `ollama list`, the manifests directory |

### 9.2 Model chosen, and the register check

**`qwen2.5-coder-14b-instruct-q4_k_m.gguf`, the register's primary row.** Two limits applied: fit in memory, and leave at least 15 GB of disk free on a laptop that had 28 GiB.

- Memory: 8.37 GiB of weights against 96 GB of unified memory. No constraint.
- Disk: 28 GiB free, less 8.37 GiB for the file and about 1.2 GB for the build tree, the source and the opencode install while they existed, leaves about 18 GiB during the run and about 19 GiB after cleanup. The 7B fallback was therefore not needed, and it was not downloaded: a second file would have taken the disk under the limit.

The file was fetched from the pinned revision with the URL form in §3.3 and checked with the §3.3 command:

```text
$ echo "c1e659736d89ac1065fb495330fb824d94001974a4bfa78e7270e43476a8d940  qwen2.5-coder-14b-instruct-q4_k_m.gguf" | shasum -a 256 -c -
qwen2.5-coder-14b-instruct-q4_k_m.gguf: OK
```

Size on disk is 8,988,110,272 bytes, equal to the register. The single download stream slowed to about 2–3 MB/s after the first gigabytes, so the rest of the file was fetched as eight parallel HTTP range requests against the same pinned URL and appended in order. The hash is what vouches for the result, not the transport.

### 9.3 Build record

```text
llama.cpp tag / commit : v1.0.0 / b1b770d90d94cad9e9ea5b993bdbc383a522fb28   (git clone --depth 1 --branch v1.0.0; HEAD checked)
cmake flags            : -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DGGML_NATIVE=OFF -DLLAMA_BUILD_IS_DEV=OFF -DLLAMA_OPENSSL=OFF -DLLAMA_BUILD_UI=OFF -DLLAMA_USE_PREBUILT_UI=OFF -DLLAMA_CONNECT=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DGGML_METAL=ON
build line             : cmake --build build --config Release --target llama-server llama-bench -j 8
compiler               : AppleClang 21.0.0.21000401
GPU SDK                : none to install. Metal and Accelerate frameworks from the Xcode macOS SDK ("Including METAL backend", "Accelerate framework found")
build host             : MacBook Pro, Apple M2 Max, 96 GB
build host OS          : macOS 26.6.2 (25G83)
built (UTC)            : 2026-11-21T19:23:44Z   (48 s wall clock)
llama-server --version : version: 1.0.0 (build 1, commit b1b770d)
                         built with AppleClang 21.0.0.21000401 for Darwin arm64
llama-server SHA-256   : 6fb5e71d47bfba7b418eaaa774cc34d6fea5486d4b9480e6c10d96dd3e1ca424
llama-bench SHA-256    : f771fa9d91cbfc3b453c6050e0af719897d7b9c5ed40d98cb6bdf19575dc06f5
linked libraries       : Accelerate, Metal, MetalKit, Foundation, CoreFoundation, libc++, libobjc, libSystem. No SSL library.
binary kept            : no. The build tree (510 MB) and the source clone (239 MB) were deleted after the run.
```

This is the §2.2 flag set with `-DGGML_METAL=ON` added and `llama-bench` added as a second target. `llama-bench` is a measuring tool for the build machine and does not go on a Flight Node.

### 9.4 Tuning: `-ngl`, `-c`, and tokens per second

**`llama-bench`**, 512-token prompt and 128 generated tokens, `-t 8 -fa 1`:

| `-ngl` | Layers on GPU | Prompt processing (tokens/s) | Generation (tokens/s) | Repetitions |
|---|---|---|---|---|
| 99 | 49 of 49 | 190.2 (samples 198.2, 178.0, 194.4) | 17.2 (17.4, 17.1, 17.1) | 3 |
| 24 | 24 of 49 | 62.6 ± 0.6 | 14.7 ± 0.0 | 2 |
| 0 | none (CPU only) | 36.8 ± 0.1 | 10.7 ± 0.0 | 2 |

An earlier two-repetition pass at `-ngl 99` gave 255.7 ± 103.2 for prompt processing; the spread is the first, cold repetition. The three-repetition row is the one to quote.

**`llama-server`**, one `/v1/chat/completions` request with a fixed 2,219-token prompt (a summarisation task over the first 6,000 bytes of the llama.cpp `README.md` at the pinned tag) and 256 generated tokens, temperature 0, prompt cache off, two requests per configuration. Launch flags as §5.1 with `-t 8` and port 18080 (8080 on this machine is held by an unrelated program). Memory is from the server's own breakdown at load:

| `-ngl` | `-c` | KV cache type | GPU memory, MiB (weights + context + compute) | Host memory, MiB | Prompt (tokens/s) | Generation (tokens/s) |
|---|---|---|---|---|---|---|
| 99 (49 of 49) | 8,192 | `q8_0` | 9,097 (8,148 + 819 + 129) | 513 | 219.1, 198.9 | 15.5, 15.3 |
| **99 (49 of 49)** | **16,384** | **`q8_0`** | **9,946 (8,148 + 1,635 + 162)** | **529** | **208.3, 195.6** | **15.3, 15.7** |
| 99 (49 of 49) | 32,768 | `q8_0` | 11,658 (8,148 + 3,267 + 242) | 561 | 196.3, 199.9 | 15.7, 15.4 |
| 99 (49 of 49) | 16,384 | `f16` | 11,372 (8,148 + 3,072 + 152) | 529 | 222.2, 202.6 | 15.9, 15.9 |
| 24 (24 of 49) | 16,384 | `q8_0` | 5,179 (4,231 + 783 + 164) | 1,565 | 66.2, 66.2 | 9.2, 9.6 |

**Tuned values for this Mac: `-ngl all -c 16384 -t 8`, with `-ctk q8_0 -ctv q8_0 -fa on`.** `-ngl all` was accepted by the pinned build and offloaded 49 of 49 layers. What the table shows:

1. **Offload everything.** On unified memory there is no VRAM budget to protect. Full offload is about 3 times faster at prompt processing than `-ngl 24`, and about 1.6 times faster at generation.
2. **Context size costs memory and not speed.** From 8,192 to 32,768 tokens the GPU allocation grows by about 2.5 GiB and throughput does not move. The full trained context (32,768) fits here; 16,384 is the bolded row because it is the size the opencode test ran at.
3. **`q8_0` halves the KV cache** (1,635 against 3,072 MiB at 16,384) for no measurable change in speed.
4. **The model has 49 offloadable layers**, 48 blocks and the output layer. §5.1 counts 48. *(Unconfirmed, see #129: which count §5.1 should use.)*

Two figures here check estimates made for Tier 3, and both hold: the KV cache at `-c 8192` with `q8_0` is 819 MiB (§5.1 estimated about 0.8 GB), and `-ngl 24` puts 4,231 MiB of weights on the GPU (§5.1 estimated about 4.2 GiB). Add 783 MiB of context and 164 MiB of compute buffers, and `-ngl 24 -c 16384` wants about 5.2 GiB of GPU memory: close to the whole of a 6 GB card. That is a Metal measurement of the allocation and not a test on a 6 GB card, and the Tier 3 throughput at `-ngl 24` remains unmeasured: the 66 and 9.4 tokens/s above come from an M2 Max GPU and M2 Max CPU cores.

### 9.5 Tool calls: the 14B model does not emit a form `llama-server` parses

This is the check §6.1 asked for first. Same server (`-c 16384 -ngl 99`, `--jinja`), same two tasks as §6.1.

**Direct `/v1/chat/completions` requests with a `tools` array: 0 of 27 returned a `tool_calls` entry.**

| Case | Requests | `tool_calls` returned |
|---|---|---|
| *Read* prompt, one `read` tool | 6 | 0 |
| The same, `"tool_choice": "required"` | 3 | 0 |
| *Read* prompt, four tools (`read`, `edit`, `bash`, `glob`) | 3 | 0 |
| *Edit* prompt, four tools | 3 | 0 |
| *Read* prompt, four tools, streaming | 3 | 0 |
| *Read* prompt, one tool, temperature 0 | 1 | 0 |
| *Read* prompt, four tools, temperature 0 (first step of a round trip; there was no call to answer) | 1 | 0 |
| *Edit* prompt after a `read` call and its result were supplied in the history | 3 | 0 |
| *Read* prompt, one tool, with a system message spelling out the `<tool_call>` form and forbidding other tags | 4 | 0 |

**opencode 1.19.6, `opencode run --auto --format json`: *read* 0 of 3, *edit* 0 of 3.** opencode ran no tool in any run. It printed the model's JSON as the answer, and `greet.py` was unchanged. opencode was installed into a throwaway prefix with its own `HOME` and used the provider block from `PHASE-0-WINDOWS-BOOTSTRAP.md` Step 4 with the port changed.

**What the model wrote instead.** In all 26 responses that were logged, the call itself was right: the correct tool name and the correct arguments (`{"name": "read", "arguments": {"filePath": "notes.txt"}}`, or `edit` with `"oldString": "Helo", "newString": "Hello"`). The wrapper was wrong. The chat template defines `<tool_call>…</tool_call>`; the model wrapped the JSON in something else and changed its choice from request to request. Across the 22 logged responses without the system hint: `<tools>…</tools>` 8 times, bare JSON 5, `<function>…</function>` 3, `<call>…</call>` 2, `<functionCall>…</functionCall>` 2, a ` ```json ` fence 2. With the system hint it wrote bare JSON 4 times of 4. With `"tool_choice": "required"` it wrote the wrong wrapper and then carried on to the token limit.

So this is the fault §6.1 found at 0.5B and 1.5B, and size does not cure it. The 14B model knows which tool to call and with what; `llama-server` v1.0.0 hands the text back as content because it is not in the template's form; opencode has nothing to execute.

**Control.** The harness was checked first against a model that does emit tool calls: Meta Llama 3.1 8B Q4_K_M, loaded read-only from the Ollama blob already on this Mac (§9.6), on the same build with the same flags. Single-tool direct requests returned structured `tool_calls` (all seven results that were captured, of nine sent), and through opencode the *read* task answered `HERON-42` and the *edit* task fixed the file, one run each. One four-tool request to that model failed with HTTP 500 (`The model produced output that does not match the expected peg-native format`) and its remaining direct cases were not run. Llama 3.1 is under the Llama 3.1 Community License, has no register row and is not proposed here; it shows only that the scripts, the server and opencode carry a tool call when a model emits one.

**What this means for `PLAN.md` §4.3.** §6.1 set the criterion in advance: "If the 14B model also answers in text, opencode cannot drive it, and the model choice in `PLAN.md` §4.3 has to be reopened." It does answer in text. The model choice is not changed in this document. It is an open decision for the owner, and these facts bear on it:

- Not tested: the 7B fallback (the same family, so the same risk), any quantisation other than Q4_K_M, a replacement chat template passed with `--chat-template-file`, and any client-side parsing of the stray wrappers.
- Not tested: a general Qwen2.5-Instruct model at 7B or 14B. The 1.5B general model did emit parseable calls in §6.1. A general model would need register rows and a licence check.
- Plain generation is fine. The §6 code prompt returned a correct `sum()` function, and the summarisation prompt ran at the speeds in §9.4.

**Follow-up.** The untested items above were taken up in §9.9. A replacement chat template cures the fault in the 14B model, and no other model family had to be evaluated.

### 9.6 Ollama comparison

**The like-for-like comparison on the 14B weights could not be made**: this Mac's Ollama store has no Qwen model, and nothing was pulled into it. The comparison was made instead on the one chat model Ollama already had, with the same weights file on both sides:

- Weights: `llama3.1:8b`, Q4_K_M, 4,920,738,944 bytes, blob `sha256-667b0c19…6b06a29`. The file's SHA-256 was recomputed and equals its blob name. `llama-server` loaded that blob by path, read-only.
- Prompt: the §9.4 summarisation prompt (2,059 tokens as Ollama counts it, 2,084 as `llama-server` does; each applies its own chat template), 256 generated tokens, temperature 0, seed 1, four requests each, with a run number at the head of the prompt so that neither side could reuse a cached prefix.
- Context 8,192 and one slot on both sides, all layers on the GPU on both sides (`ollama ps`: `100% GPU`; `llama-server`: 33 of 33).

| Runtime | Flags | Prompt processing (tokens/s), runs 1–4 | Generation (tokens/s), runs 1–4 |
|---|---|---|---|
| Ollama 0.34.4, `/api/chat` | its own: `-c 8192 -np 1 --flash-attn auto -b 1024 -ub 1024`, `f16` KV | 488.8, 377.8, 375.0, 368.9 | 29.7, 30.6, 30.0, 29.3 |
| `llama-server` v1.0.0 (§9.3), matched | `-c 8192 -np 1 -ngl 99 -t 8 -b 1024 -ub 1024 -fa auto`, `f16` KV | 419.8, 355.8, 360.6, 347.1 | 29.4, 29.8, 29.8, 29.4 |
| `llama-server` v1.0.0 (§9.3), §5.1 flags | `-c 8192 -np 1 -ngl 99 -t 8 -b 2048 -ub 512 -ctk q8_0 -ctv q8_0 -fa on` | 316.6, 310.6, 307.6, 304.9 | 30.1, 30.5, 29.8, 29.0 |

**No throughput gain over Ollama was measured.** Generation is the same on all three rows, about 30 tokens/s. With matched flags Ollama is slightly ahead on prompt processing in each run, by about 5% after the first. The reason is in Ollama's own log: version 0.34.4 starts a bundled `llama-server` (it reports `0.4.1-dev (build 11081, commit 161755f29)`) as a child process. The engine is the same code at a different commit, so there is no speed difference to find. The claim in `PLAN.md` §4.3 that direct llama.cpp is faster is not supported on this machine. The case for the migration is the one in §1: provenance, a pinned build and no registry client.

One thing the third row adds: the §5.1 flag set processed the prompt about 15% slower than the matched set on this model. The two sets differ in both `-ub` (512 against 1024) and KV type, and the run did not separate them. On the 14B model, `q8_0` against `f16` at the same `-ub` made little difference (§9.4), which points at `-ub`.

**What was done to the Ollama install.** `ollama serve` was started by hand on its default `127.0.0.1:11434`, with no environment variables set, for the four requests, and then stopped. No model was pulled, removed or changed, no setting was changed, and the store still holds the same two models at 4.8 GB. Starting the server did write three small files of its own that were not there before: `~/.ollama/cache/model-recommendations.json` and two JSON files under `~/.ollama/models/metadata/`. They were left in place.

### 9.7 Disk use, location and removal

| Item | Location | Size | State after the run |
|---|---|---|---|
| The 14B GGUF | `~/models/llama.cpp/qwen2.5-coder-14b-instruct-q4_k_m.gguf` | 8,988,110,272 bytes (8.37 GiB) | **Kept.** The only thing the run left on the machine, and still the only model file there after the second run (§9.9). |
| llama.cpp source clone and build tree | a session scratch directory | 239 MB + 510 MB | Deleted |
| opencode 1.19.6, its isolated `HOME`, the two-file test directory | the same scratch directory | 451 MB | Deleted |

Free disk went from 28 GiB before the run to 19 GiB after cleanup (`df -h ~`). Other programs were writing to the same disk meanwhile, so the difference is a little more than the model file alone.

To remove the model and get the space back:

```bash
rm -rf ~/models/llama.cpp
rmdir ~/models 2>/dev/null    # only if nothing else is in it
```

To use it again, rebuild `llama-server` as in §9.3 (under a minute on this machine) and start it with the §5.1 flags, `-m ~/models/llama.cpp/qwen2.5-coder-14b-instruct-q4_k_m.gguf -ngl all -c 16384 -t 8`.

### 9.8 Configurations

| Configuration | Backend | Status |
|---|---|---|
| MacBook Pro, Apple M2 Max, 96 GB, macOS 26.6.2 | Metal | **Tested** 2026-11-21 (this section) |
| Tier 3 Windows laptop, 6–8 GB VRAM dGPU, vendor not yet known | Vulkan, or CUDA if NVIDIA (§2.3) | **Untested.** Build, `-ngl` and `-c` tuning, tokens per second, the IT-policy outcome and the Ollama decommission pass all remain open. |
| Windows or Linux, AMD or Intel GPU | Vulkan | **Untested** |
| CPU only | none | **Untested** as a build. The `-ngl 0` row in §9.4 is the Metal build with no layers offloaded, on Apple CPU cores. |

### 9.9 Tool-call remediation

Run on 2026-11-21, later the same day, on the same Mac (issue #56). The owner's instruction after §9.5 was to try fixes on the 14B file first, a corrected chat template and then the 7B file, and to look at other model families only if those failed. They did not fail, so no other family was evaluated and nothing outside the register was downloaded.

**Result.** With the chat template embedded in the GGUF, both Coder sizes return no parseable tool call. With a three-line replacement template passed by `--chat-template-file`, both do:

| Model (Q4_K_M) | Chat template | Direct requests returning `tool_calls` | opencode *read* | opencode *edit* |
|---|---|---|---|---|
| Qwen2.5-Coder-14B | embedded in the GGUF | 0 / 27 | 0 / 3 (§9.5, not repeated) | 0 / 3 (§9.5, not repeated) |
| **Qwen2.5-Coder-14B** | **replacement (§3.4)** | **27 / 27** | **3 / 3** | **3 / 3** |
| Qwen2.5-Coder-7B | embedded in the GGUF | 0 / 27 | 0 / 3 | 0 / 3 |
| Qwen2.5-Coder-7B | replacement (§3.4) | 27 / 27, two of them runaway (below) | 3 / 3 | 2 / 3 |

**The cause.** The embedded template tells the model to wrap each call in `<tool_call>…</tool_call>`. In the Qwen2.5 vocabulary those two tags are single special tokens (ids 151657 and 151658, read from the server's `/tokenize` endpoint). Across §9.5 and this run the Coder models were sent 81 direct requests under that template and did not produce the token once; they wrote the same JSON in a tag made of ordinary text, in a code fence, or bare. That the special token is the obstacle is an inference from this behaviour, not something read out of the weights. What is measured is that a wrapper spelled in ordinary text is produced every time.

**The fix.** `llama-server` v1.0.0 derives the tool-call parser for this model from the chat template itself, by rendering the template with and without a tool call and comparing the output (`docs/autoparser.md` in the source tree). So the wrapper can be changed in one place: change it in the template, and the prompt, the parser and the grammar follow. With `"tool_choice": "auto"`, which is what opencode sends, the server also arms a grammar that starts at the wrapper's opening tag and holds the JSON after it to the tool's schema.

The replacement template is the 14B file's embedded template with `<tool_call>` replaced by `<function_call>` on three lines, and nothing else changed. It is `bootstrap-usb/runtime/qwen2.5-coder-tool-calls.jinja`, with its hash in §3.4. The model, the server build and the opencode configuration are unchanged.

**Templates looked at.**

| Template | Source | Outcome |
|---|---|---|
| Embedded, 14B | GGUF metadata, read back from `/props` | 0 / 27. Identical to `models/templates/Qwen-Qwen2.5-7B-Instruct.jinja` in the llama.cpp source tree apart from a final newline, so that bundled file was not run separately: it is the same text |
| Embedded, 7B | GGUF metadata, read back from `/props` | 0 / 27. Differs from the 14B one on one line: the example call is written with doubled braces, `{{"name": …}}` |
| Replacement | §3.4 | 27 / 27 on both sizes |

`--jinja` was on in every run, as in §5.1; it is the default at this release. `--no-jinja` was not tried. The replacement was the first candidate tested and it passed, so no second variant was written.

**Direct requests.** The nine cases and request counts of §9.5, with the same two prompts, `max_tokens` 400, and tool schemas using opencode's argument names (`filePath`, `oldString`, `newString`). The §9.5 scripts had been deleted with that run's scratch directory, so the test was rebuilt from the table in §9.5. Each cell is the number of requests that returned a `tool_calls` entry:

| Case | Requests | 14B embedded | 14B replacement | 7B embedded | 7B replacement |
|---|---|---|---|---|---|
| *Read* prompt, one `read` tool | 6 | 0 | 6 | 0 | 6 |
| The same, `"tool_choice": "required"` | 3 | 0 | 3 | 0 | 3 |
| *Read* prompt, four tools | 3 | 0 | 3 | 0 | 3 |
| *Edit* prompt, four tools | 3 | 0 | 3 | 0 | 3 |
| *Read* prompt, four tools, streaming | 3 | 0 | 3 | 0 | 3 |
| *Read* prompt, one tool, temperature 0 | 1 | 0 | 1 | 0 | 1 |
| *Read* prompt, four tools, temperature 0 | 1 | 0 | 1 | 0 | 1 |
| *Edit* prompt after a `read` call and its result in the history | 3 | 0 | 3 | 0 | 3 |
| *Read* prompt, one tool, with the §9.5 system hint | 4 | 0 | 4 | 0 | 4 |
| **Total** | **27** | **0** | **27** | **0** | **27** |

With the replacement template, every one of the 54 responses contained the right tool with the right arguments. With the embedded templates the wrappers were: 14B, `<tools>` 11 times, bare JSON 11, a code fence 3, prose followed by `<tools>` 2; 7B, a code fence 15, bare JSON 9, `<tools>` 2, prose 1.

**Two runaway responses from the 7B.** In two of its 27 requests under the replacement template (four tools, *read* prompt) the 7B model made the right `read` call and then kept going to the 400-token limit: 12 calls in one response and 10 in the other. They included an `edit` of `notes.txt` that nobody asked for and repeated `bash` calls. A client that executes every call it is handed would have run them. The 14B model returned exactly one call in all 27.

**opencode.** Version 1.19.6, `opencode run --auto --format json`, the two tasks of §6.1, three runs each in a fresh two-file directory, the provider block of `PHASE-0-WINDOWS-BOOTSTRAP.md` Step 4 with the port changed. A run passes when opencode executes the tool and, for *read*, the answer contains `HERON-42`, or, for *edit*, `greet.py` contains `Hello` and no longer `Helo`.

- **14B, replacement template: 6 of 6.** Each *read* run made one `read` call and answered with the code word. Each *edit* run made a `read` call, then an `edit` call, and the file was fixed. No other tool ran.
- **7B, replacement template: 5 of 6.** *Read* passed three times, once after a wrong path, a `glob` and a second `read`. *Edit* passed twice and failed once: in the failed run the model wrote a shell script as its answer and called nothing. In both passing *edit* runs it then ran `npm run lint` through the `bash` tool, unasked, in a directory with no `package.json`.
- **7B, embedded template: 0 of 6.** As §9.5: the call arrived as a fenced JSON block and opencode printed it.

**Ordinary answers are unaffected.** With four tools offered and a question that needs none (an addition, a one-sentence explanation, and a request to show a JSON object with the keys `name` and `arguments` in a code block), each model answered in text in 6 of 6 requests and no tool call was returned. Without tools, the §6 code prompt returned the `sum()` function on both. The three changed lines are inside the template's tool branches, so a request without tools renders to the same prompt under either template.

**Also observed.**

- **opencode's first tool-bearing request was about 11,270 prompt tokens** in this run, against the 7,312 recorded in §6.1. The 14B model took about 80 s to process it (about 140 tokens/s, with a download and other work running on the Mac), the 7B about 33 s (about 340 tokens/s). At `-c 16384` that leaves about 5,000 tokens for the session. The difference from §6.1 was not investigated.
- **Generation speed inside opencode:** about 11 tokens/s for the 14B and about 25 for the 7B, on a busy machine. §9.4 has the quiet-request figures for the 14B.
- **opencode takes its working directory from the `PWD` environment variable**, not from the process's actual directory. Two trial runs started it from a script with a stale `PWD`; the model's calls were parsed and executed, and failed on a path one level too high. Those trials are not counted above. A launcher that changes directory without updating `PWD` will hit this.

**Licence checks.** Only the 7B was fetched, and it was checked before the download: `license: apache-2.0` on the model card of `Qwen/Qwen2.5-Coder-7B-Instruct-GGUF` and of its base model `Qwen/Qwen2.5-Coder-7B-Instruct`, and the `LICENSE` file at the pinned revision has SHA-256 `832dd9e0…e92e`, the same Apache-2.0 text as the other sizes (§3). No model outside the Qwen2.5-Coder register was considered, so there was no other licence to check. No Llama-family model was used in this run, not even as a control.

**Downloads.**

| File | From | Size (bytes) | SHA-256 | Check | After the run |
|---|---|---|---|---|---|
| `qwen2.5-coder-7b-instruct-q4_k_m.gguf` | `Qwen/Qwen2.5-Coder-7B-Instruct-GGUF` at revision `13fb94bfda8c8cf22497dc57b78f391a9acb426a` | 4,683,073,536 | `509287f78cb4d4cf6b3843734733b914b2c158e43e22a7f4bf5e963800894d3c` | Computed locally; equals the register row and the value Hugging Face publishes | **Deleted** |
| llama.cpp source archive | `https://github.com/ggml-org/llama.cpp/archive/b1b770d90d94cad9e9ea5b993bdbc383a522fb28.tar.gz` | 38,905,965 | `ae8556670b17c25931cd39eb7c95617650eaf6091bbcff206750583ddde1acb4` | Fetched by full commit hash | Deleted |
| opencode 1.19.6 | npm package `opencode-ai` | about 180 MB installed | not recorded | Version pinned on the install line | Deleted |

The 14B file was already on the machine from §9.2 and was not fetched again.

**Build.** The §9.3 build tree had been deleted, so `llama-server` was rebuilt, with one difference: the source came from the GitHub archive of the pinned commit and not from `git clone`, because the session that ran this could not run Git outside its own working tree. §2.1 says what to do in that case and it was done: `-DLLAMA_BUILD_COMMIT=b1b770d -DLLAMA_BUILD_NUMBER=1` were added to the §9.3 configure line. The build took 46 s and reports `version: 1.0.0 (build 1, commit b1b770d)`, built with AppleClang 21.0.0.21000401. Its SHA-256 is `e75978499077cc9f3e1b01a364179169d00b71567849e0c09df033b607411606`, which is not the §9.3 hash; the two builds were not expected to be bit-identical and no attempt was made to make them so. GitHub does not promise that an archive's bytes stay the same over time, so the archive hash above records what was built here and is not a pin. Server flags were those of §9.4's tuned row, `-ngl all -c 16384 -t 8` with the `q8_0` cache, on port 18080.

**Isolation.** opencode was installed into a scratch prefix with a scratch npm cache. Its configuration, data, cache and state directories were redirected into the same scratch tree with the four `XDG_*_HOME` variables. `HOME` itself was not redirected, which is a step short of the isolated `HOME` used in §9.5: the session could not set it. The existing `~/.config/opencode`, `~/.local/share/opencode`, `~/.cache/opencode` and `~/.local/state/opencode` were listed with modification times before and after, and did not change. One thing did reach the real home directory: the 7B model's two unrequested `npm run lint` commands each left a debug log under `~/.npm/_logs`. Both logs were identified by the test directory named inside them and deleted. Ollama was not started, queried or touched.

**Disk.** Free space was 22 GiB at the start, fell to 12.7 GiB while the 7B file, the build and opencode were all present (other programs were writing to the disk as well), and was 17 GiB after cleanup (`df -h ~`). `~/models/llama.cpp/` holds one file, the 14B GGUF. Everything else from this run is deleted. §9.7 has the command that removes the 14B file.

**What this does and does not settle.**

1. The §6.1 criterion reopened the model choice because opencode could not drive the 14B model. With the replacement template it can, on this Mac, for these two tasks. Whether the model choice in `PLAN.md` §4.3 is thereby closed is the owner's call; this section records which candidate passed. **Decided 2026-11-22 (issue #56):** the owner confirmed Qwen2.5-Coder-14B (Q4_K_M) with the replacement chat template as the pick, with the caveat of item 4 kept on the record.
2. Of the two sizes tested with the replacement template, the 14B passed every check cleanly. The 7B passed the format test and was a worse agent: one failed edit in three, two runaway responses, two unrequested shell commands.
3. At the time of this run the template was not part of the stack: `start-llama-server.ps1` did not pass `--chat-template-file`, and neither script checked the template's hash. **Done 2026-11-22 (issue #56):** the template is one more file on the USB, its hash is in both scripts, and the §5.1 launch line carries the flag (§3.4).
4. Six opencode runs on two one-step tasks say the plumbing works. They say little about a working session. Not tested: long sessions, multi-file edits, a full context, other quantisations, the 0.5B and 1.5B files with this template, and anything on Tier 3 or Windows.
