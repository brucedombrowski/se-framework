# Pattern: local LLM endpoint (llama.cpp)

**Status:** verified against llama.cpp build `b10470` (2026-08) with `llama3.1-8b` on macOS arm64.
**Supersedes:** the Ollama-based local-agent pattern. See issue #2.

## Why llama.cpp and not Ollama

Both are MIT ([`PLAN.md`](../case-studies/windows-laptop-dev-stack/PLAN.md) §2.6), so this is not a license move — it is a **security-review** move:

| | Ollama | llama.cpp |
|---|---|---|
| Build provenance | packaged installer from a vendor | built from source, flags recorded |
| Model provenance | opaque blob store, `ollama pull` leaves no artifact | explicit GGUF file + SHA-256 |
| Network posture | background daemon that can reach a model registry | a process serving loopback, nothing else |
| Governance | a company's product roadmap | community project, no registry |

On a node that holds CUI the question is never "is it open source" — it is "what can this binary talk to, and can you prove which weights are loaded." llama.cpp answers both; Ollama answers neither without extra work.

## The seam: use the OpenAI surface, not the vendor surface

`llama-server` **and** Ollama both serve `/v1/models` and `/v1/chat/completions`. A client written against `/v1/*` runs on either, so:

- the migration is a **config swap**, not a code change;
- **rollback is two environment variables** — real risk reduction on an airgapped node where you cannot iterate quickly;
- the old Ollama-only paths (`/api/generate`, `/api/tags`) are the only thing that has to die.

Copy the client below into the consumer project verbatim (suggested home:
`<pkg>/llm.py`). Stdlib only, so it ships with a stdlib analyzer.

```
llama.cpp   llama-server -m model.gguf -c 8192 --host 127.0.0.1 --port 8080
            LOCAL_LLM_URL=http://127.0.0.1:8080

Ollama      (legacy rollback)
            LOCAL_LLM_URL=http://localhost:11434
            LOCAL_LLM_MODEL=llama3.1:8b
```

Rolling back needs **both** variables. `llama-server` serves one GGUF and ignores
the model field, so `LOCAL_LLM_MODEL` can stay empty; Ollama exposes every pulled
model, and leaving it empty means an arbitrary one gets picked.

### Gotcha: `/v1/models` has two shapes

Verified, not assumed:

```
OpenAI / Ollama-compat   : {"data":   [{"id":   "..."}]}
some llama-server builds : {"models": [{"name": "..."}]}
```

The reference client reads both. Pinning to one shape is how this breaks on a server upgrade you cannot easily roll back.

### JSON output

`response_format: {"type":"json_object"}` works on `llama-server` via constrained decoding — verified returning parseable JSON on the first try. Keep the `json.loads` backstop anyway; a server that ignores the field still usually complies when the prompt asks.

### `llama-server` will change its default port

Build `b10470` warns the default moves from `:8080` to `:9931` in a future release ([llama.cpp#26508](https://github.com/ggml-org/llama.cpp/pull/26508)). **Always pass `--port` explicitly** and set `LOCAL_LLM_URL` to match. Do not rely on the default.

## Discipline this pattern must preserve

Carried over from the Ollama-era client — these are the contract, not implementation detail:

1. **Fail-safe.** Any error or unreachable endpoint returns `None`; the deterministic pipeline runs unchanged. The LLM only ever *adds* draft suggestions.
2. **CUI stays local.** A non-loopback URL is refused before any request is built. A cloud call would be CUI egress.
3. **Assist, not authority.** Output is a DRAFT for a human to sign, never the record.

Verified: with `LOCAL_LLM_URL=https://api.openai.com`, `models()` returns `[]` and `generate()` returns `None` without issuing a request.

## Moving the weights across the airgap

A machine that already ran `ollama pull` is holding the GGUF llama.cpp needs — Ollama's blobs *are* GGUF. [`scripts/extract-gguf-from-ollama.sh`](../scripts/extract-gguf-from-ollama.sh) copies it out byte-identically, verifies SHA-256 against the manifest digest, and writes a provenance record (digest, size, source manifest, chat template, license excerpt).

```bash
./scripts/extract-gguf-from-ollama.sh llama3.1:8b ./payload
```

No re-download, so no network event — and Verification gets the evidence that the model on the airgapped node is the model that was pulled.

## Model choice is a compliance decision, not a benchmark decision

**[`PLAN.md`](../case-studies/windows-laptop-dev-stack/PLAN.md) §2.6 says to avoid the Llama family**: the Llama Community License carries use restrictions and is *not* straightforwardly redistributable. §4.3 picks **Qwen2.5-Coder deliberately because it is Apache 2.0**, keeping MIT redistributability clean downstream.

The worked example of that decision is the model register in [`LLAMA-CPP-RUNTIME.md`](../case-studies/windows-laptop-dev-stack/LLAMA-CPP-RUNTIME.md) §3: one row per GGUF file with source revision, SHA-256 and the licence read from the repository, which is how the non-commercial licence on the 3B size was caught. The same document covers the server side of this pattern: build flags, and the mapping from Ollama options to `llama-server` flags.

`llama3.1:8b` is fine for *validating this pattern* — it is what was already on the machine, and it is what the verification above ran on. It should **not** be the shipped default on a node whose output has to be redistributable.

## Consumers to migrate

| Repo | File | Change |
|---|---|---|
| a telemetry-analysis dashboard repo | its `llm.py` | replace with the reference client; its prefixed LLM env vars → `LOCAL_LLM_*` |
| a payload telemetry dashboard repo | `vendor/analyst-dashboard/…/llm.py` | re-vendor after the above |
| an email-assistant project | `launch.bat` | drop the Ollama install path; stage `llama-server` + GGUF |
| an analyzer repo | `src/doc_onboarding.py` | `ollama_profile` and `ollama_digest_section` port cleanly. `ollama_describe_figure` sends a base64 `images` list, which `generate()` has no passthrough for — that path stays bespoke or needs an `images=` argument added. |

The telemetry-analysis dashboard repo and the payload telemetry dashboard repo share the client, so migrate the shared one first and re-vendor.

## The client

```python
"""Local LLM client — reference implementation of the project's STANDARD local agent.

Speaks the OpenAI-compatible surface (/v1/models, /v1/chat/completions), which
BOTH llama.cpp `llama-server` and Ollama serve. That is the whole point: the
runtime becomes a config swap instead of a code change, and a migration can be
rolled back by changing two environment variables.

    llama.cpp   llama-server -m model.gguf --host 127.0.0.1 --port 8080
                LOCAL_LLM_URL=http://127.0.0.1:8080
    Ollama      (legacy)  LOCAL_LLM_URL=http://localhost:11434

Preferred runtime is llama.cpp: MIT, built from source, no daemon contacting a
model registry, explicit GGUF provenance. See PLAN.md 2.6 and issue #2.

Discipline (unchanged from the Ollama-era client — these are the contract):
  - FAIL-SAFE: any error / unreachable endpoint -> None; the deterministic
    pipeline runs unchanged. The LLM only ever ADDS draft suggestions.
  - CUI STAYS LOCAL: a non-loopback URL is refused outright. A cloud call would
    be CUI egress; localhost inference keeps it on the box.
  - ASSIST, NOT AUTHORITY: callers treat output as DRAFT for the analyst to
    sign, never as the record.

Config via env:
    LOCAL_LLM_URL      default http://127.0.0.1:8080   (llama-server)
    LOCAL_LLM_MODEL    default ""  -> whatever the server has loaded
    LOCAL_LLM_TIMEOUT  seconds, default 120

Stdlib only (urllib) — no pip dependency, so it ships with a stdlib analyzer.
"""

import json
import os
import urllib.parse
import urllib.request

LLM_URL = os.environ.get("LOCAL_LLM_URL", "http://127.0.0.1:8080").rstrip("/")
LLM_MODEL = os.environ.get("LOCAL_LLM_MODEL", "")
_TIMEOUT = float(os.environ.get("LOCAL_LLM_TIMEOUT", "120"))

# "0.0.0.0" is a wildcard bind address rather than a loopback destination, but it
# is accepted because the Ollama-era client accepted it and the rollback path has
# to keep working. Tightening it is a separate decision.
_LOOPBACK = frozenset(("localhost", "127.0.0.1", "0.0.0.0", "::1"))

_models_cache = None


def is_local(url=None) -> bool:
    """True only for loopback endpoints — the guard against CUI egress.

    Parses the URL rather than substring-matching it. Substring matching passes
    hostile inputs like http://127.0.0.1.example.com/ and is the wrong tool for a
    security control; urlsplit().hostname lowercases and unwraps IPv6 brackets.
    """
    return urllib.parse.urlsplit(url or LLM_URL).hostname in _LOOPBACK


def models(timeout=2.0):
    """Model ids the server has loaded ([] if none / unreachable / non-local).

    llama-server reports the single loaded model; Ollama reports every pulled
    model. Callers must not assume more than one.
    """
    global _models_cache
    if _models_cache is not None:
        return _models_cache
    if not is_local():
        return []
    try:
        with urllib.request.urlopen(LLM_URL + "/v1/models", timeout=timeout) as r:
            data = json.loads(r.read().decode("utf-8"))
    except Exception:
        return []
    # Two shapes are in the wild under /v1/models. Read both rather than pinning
    # to a server version:
    #   OpenAI / Ollama-compat : {"data":   [{"id":   "..."}]}
    #   some llama-server builds: {"models": [{"name": "..."}]}
    entries = data.get("data") or data.get("models") or []
    found = [n for e in entries if isinstance(e, dict)
             and (n := e.get("id") or e.get("name"))]
    # Cache successes only. Caching [] would permanently disable the LLM path for
    # a process that started before the server was ready — silently, since every
    # failure here is indistinguishable from "no model".
    if found:
        _models_cache = found
    return found


def reset():
    """Drop the cached model list. For tests, and for daemons that outlive a
    server restart."""
    global _models_cache
    _models_cache = None


def available(timeout=2.0) -> bool:
    """True if a LOCAL endpoint answers with at least one model."""
    return bool(models(timeout))


def resolve_model(preferred=None, timeout=2.0):
    """The preferred model if loaded, else a same-family match, else the first
    available — so we use what the host actually has, not a hard-coded name.

    Returns "" when the server exposes nothing useful; llama-server ignores the
    model field entirely (it serves the one GGUF it was started with), so an
    empty string is a valid request.
    """
    want = preferred or LLM_MODEL
    avail = models(timeout)
    if not avail:
        return want
    family = want.split(":")[0]
    return next((m for m in avail if m.split(":")[0] == family), avail[0])


def generate(prompt, *, system="", model=None, json_format=True, temperature=0.0):
    """One-shot generation via /v1/chat/completions.

    Returns the parsed object when json_format else the text. None on ANY
    failure — the caller falls back to the deterministic path. Refuses
    non-loopback endpoints.
    """
    if not is_local():
        return None

    messages = []
    if system:
        messages.append({"role": "system", "content": system})
    messages.append({"role": "user", "content": prompt})

    body = {
        "model": resolve_model(model),
        "messages": messages,
        "stream": False,
        "temperature": temperature,
    }
    if json_format:
        # Honoured by llama-server (constrained decoding) and by Ollama's
        # OpenAI-compatible layer. Servers that ignore it still usually emit
        # JSON when the prompt asks for it; the parse below is the backstop.
        body["response_format"] = {"type": "json_object"}

    try:
        req = urllib.request.Request(
            LLM_URL + "/v1/chat/completions",
            data=json.dumps(body).encode("utf-8"),
            headers={"Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=_TIMEOUT) as r:
            resp = json.loads(r.read().decode("utf-8"))
        text = resp["choices"][0]["message"]["content"]
    except Exception:
        return None

    if not json_format:
        return text
    try:
        return json.loads(text)
    except Exception:
        return None
```

## Files in this template

- `local-llm-endpoint.md` (this doc) — the pattern, the gotchas, and the client above.
- [`scripts/extract-gguf-from-ollama.sh`](../scripts/extract-gguf-from-ollama.sh) — moves the weights across the airgap with a provenance record.

## Maps to Implementation, Decision Documentation and Verification

- **Implementation.** The `is_local()` guard is a constraint from the requirements baseline (CUI must not leave the node), implemented with a platform-provided parser rather than hand-rolled string matching, per `phases/lifecycle/implementation.md`.
- **Decision documentation.** The Ollama-vs-llama.cpp comparison above is decision rationale with two options considered. It should be filed as a `DM-YYYY-NNN` memorandum and linked from here rather than re-argued in the template.
- **Verification.** The provenance record from the extraction script is the evidence that the weights on the node are the weights that were pulled.

## Verification performed

| Check | Method | Result |
|---|---|---|
| GGUF extraction + checksum | live, against a real Ollama store | source and destination both match the manifest digest |
| `llama-server` inference | live, llama.cpp `b10470`, `llama3.1-8b`, macOS arm64 | `/health` ok; JSON and text generation both correct |
| Both `/v1/models` shapes | stub server serving each shape | parsed correctly in both cases |
| Model-list caching | stub, 50 repeat calls | 0 additional requests; empty results deliberately not cached |
| CUI-egress guard | direct assertions | cloud URL, `127.0.0.1.evil.com`, and `?host=localhost` all refused |
