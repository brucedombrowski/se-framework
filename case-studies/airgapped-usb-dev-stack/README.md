# Airgapped USB Dev Stack — case study (stub)

A network-airgapped variant of the local AI-assisted development stack: a host boots a live Ubuntu image from a tools USB, never connects to a network during a work session, and reads its dataset from a second, data USB.

**Status: stub.** Nothing is built and nothing here has been run. The design text was written as part of the [Tier 3 Windows laptop case study](../windows-laptop-dev-stack/README.md), whose plan described both designs at once. A case study has exactly one track, so the live-USB material was moved here (#91) and the laptop case study now covers only what is built. The text was moved with as little rewording as possible. It has not been developed since, and it still has the open inconsistencies listed in `PLAN.md` §10.

## Terms

This case study is de-identified in the same way as the laptop case study and uses the same terms: **Company**, **Government Agency**, **payload**, **Tier 3**, **desk instruction**, **the owner**, **`agent-blocked`** (the framework's `needs-input` label), and **Flight Node / Equivalent Node**. They are defined in that case study's [Terms table](../windows-laptop-dev-stack/README.md#terms).

**Before any of this becomes public**, read the [pre-publication rule](../../docs/pre-publication-rule.md): the git history still holds the earlier, identified text.

## Documents

- **[PLAN.md](PLAN.md)** — the moved design: the two-USB pattern, the offline network lifecycle (build, runtime, sync-back), the declarative boot configuration with a default-deny firewall, the host clean-state and USB integrity checks, the scripts it would need, and its open questions.

Everything the two case studies share is specified in the laptop case study and referenced from `PLAN.md` §2, not copied: the Flight Node / Equivalent Node frame, the workflow primitives, the model choice, and the runtime ([`LLAMA-CPP-RUNTIME.md`](../windows-laptop-dev-stack/LLAMA-CPP-RUNTIME.md)).

## How the two case studies differ

| | [Tier 3 Windows laptop](../windows-laptop-dev-stack/README.md) | Airgapped USB (this one) |
|---|---|---|
| Host | Company-issued, Company IT-managed Windows laptop | A host booted from a live Ubuntu USB; host class not decided |
| Network | Permanently online | Never connected during a work session |
| Airgap | Data only: CUI is processed by the local model and never sent to a hosted one | Network and data |
| State | Phase 0 runbook and two PowerShell scripts written; not yet run on Windows | Design text only |

## What it would take to develop this

`PLAN.md` §10 lists it: a decision on the host class, a resolved network lifecycle, and a first build of the USB image.
