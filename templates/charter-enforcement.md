# Pattern: Enforce a charter prohibition as a dependency ban (CM-7 by absence of capability)

## Problem

Some requirements are prohibitions: "the system SHALL NOT have capability X". No network access, no telemetry, no dynamic code loading, no cryptography of its own. A prohibition that holds for the life of the project is a **charter item**: no change request of a lower class can lift it, because a change to the charter is always in the top change class ([Configuration Management](../phases/cross-cutting/configuration-management.md#change-classes)).

A charter item is usually enforced by review, and review is the wrong tool for it:

1. **The capability arrives transitively.** Nobody adds an HTTP client. Someone adds a crate that depends on one, three levels down, and the diff the reviewer sees is one line in a manifest.
2. **The capability is already half present.** A permitted crate has an optional feature that provides the prohibited thing. Whether that feature is on is not visible in any file a reviewer reads.
3. **The claim is repeated in every delivery.** A release document says "this software has no network capability". Without tooling behind it, that sentence is a promise carried forward from the last release, and nobody re-derives it.
4. **A prohibition has no test.** Positive requirements get a test that exercises the behaviour. "Does not do X" has no behaviour to exercise, so it tends to end up with no verification entry at all.

## Solution

Turn the prohibition into the **absence of the components that would provide the capability**, and make the build fail when one appears. NIST SP 800-53 CM-7 (Least Functionality) asks a system to provide only essential capabilities and to restrict the rest. The strongest form of that control is to have nothing to restrict: no setting to audit, no flag that could be flipped.

Three layers, each covering what the one before cannot see:

| Layer | Covers | Artifact |
|---|---|---|
| 1. Dependency ban | Third-party code, including transitive dependencies and optional features | `deny.toml`, `[bans]` |
| 2. Source check | The project's own code, which a dependency policy never looks at | A CI job that greps the source tree |
| 3. Decision and claim | Why the prohibition exists, what enforces it, and what the enforcement cannot see | Decision memorandum, and the claim in the release document |

The worked example throughout is a Rust project whose charter is "never any network capability", using `cargo-deny`. The shape carries to any ecosystem with a dependency-policy tool that can ban a named package.

### Layer 1: ban the crates that would make the claim false

This layer adds to the `[bans]` table of a `deny.toml`. The rest of that file (advisories, licences, sources) and the workflow that runs `cargo deny check` are in [reproducible-sbom-and-dependency-policy](reproducible-sbom-and-dependency-policy.md), which leaves the `deny` array empty for this purpose. Do not keep two policy files.

```toml
[bans]
# Charter: this application never has network capability (DM-YYYY-NNN,
# decided in issue #NN). Every release document claims that none of these
# crates is present. A dependency that pulls one in, even transitively,
# fails CI.
deny = [
  { crate = "reqwest", reason = "HTTP client; charter forbids network capability (#NN)" },
  { crate = "hyper", reason = "HTTP; charter forbids network capability (#NN)" },
  { crate = "hyper-util", reason = "HTTP; charter forbids network capability (#NN)" },
  { crate = "ureq", reason = "HTTP client; charter forbids network capability (#NN)" },
  { crate = "attohttpc", reason = "HTTP client; charter forbids network capability (#NN)" },
  { crate = "isahc", reason = "HTTP client; charter forbids network capability (#NN)" },
  { crate = "surf", reason = "HTTP client; charter forbids network capability (#NN)" },
  { crate = "curl", reason = "HTTP client; charter forbids network capability (#NN)" },
  { crate = "curl-sys", reason = "HTTP client; charter forbids network capability (#NN)" },
  { crate = "tungstenite", reason = "WebSocket; charter forbids network capability (#NN)" },
  { crate = "tokio-tungstenite", reason = "WebSocket; charter forbids network capability (#NN)" },
  { crate = "async-tungstenite", reason = "WebSocket; charter forbids network capability (#NN)" },
  { crate = "quinn", reason = "QUIC transport; charter forbids network capability (#NN)" },
  { crate = "rustls", reason = "TLS implies a network peer; charter forbids network capability (#NN)" },
  { crate = "native-tls", reason = "TLS implies a network peer; charter forbids network capability (#NN)" },
  { crate = "openssl", reason = "TLS implies a network peer; charter forbids network capability (#NN)" },
  { crate = "openssl-sys", reason = "TLS implies a network peer; charter forbids network capability (#NN)" },
  { crate = "socket2", reason = "raw sockets; charter forbids network capability (#NN)" },
  { crate = "mio", reason = "socket polling; charter forbids network capability (#NN)" },
  { crate = "hickory-resolver", reason = "DNS; charter forbids network capability (#NN)" },
  { crate = "trust-dns-resolver", reason = "DNS; charter forbids network capability (#NN)" },
]

# Crates the project legitimately depends on that have optional networking.
# The crate is allowed; these features of it are not.
[[bans.features]]
crate = "tokio"
deny = ["net", "full"]

[[bans.features]]
crate = "web-sys"
deny = ["Request", "Response", "Headers", "WebSocket", "XmlHttpRequest", "EventSource", "RtcPeerConnection", "RtcDataChannel", "WebTransport"]
```

Two things make this more than a list:

- **Every entry carries its reason and the decision it comes from.** When the build fails, the message names the charter and the issue, so the person who hit it does not need to ask whether the ban is still wanted.
- **The feature bans are where review cannot follow.** In the source project `tokio` was already present transitively with only its runtime feature. A reviewer cannot see from a manifest diff that `net` is off. The tool can.

### Layer 2: check the project's own source

A dependency policy inspects the dependency graph. It says nothing about a socket opened through the standard library in the project's own code. A CI job covers that:

```yaml
  no-network:
    name: No network code in our source
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - name: Charter check (DM-YYYY-NNN)
        # deny.toml covers third-party crates. This covers our own code.
        run: |
          src="crates"
          pattern='std::net|TcpStream|TcpListener|UdpSocket|\.fetch\(|XmlHttpRequest|WebSocket'
          if [[ ! -d "$src" ]]; then
            echo "::error::$src/ not found. The charter check has nothing to search, which is a failure, not a pass." >&2
            exit 1
          fi
          # grep exits 0 on a match, 1 on none, 2 or more when it could not
          # read something. Only 1 is a pass.
          status=0
          grep -rnE "$pattern" "$src" || status=$?
          if [[ "$status" -eq 0 ]]; then
            echo "::error::Network code found in $src/. The charter forbids it; see DM-YYYY-NNN." >&2
            exit 1
          fi
          if [[ "$status" -ne 1 ]]; then
            echo "::error::grep failed (exit $status) while searching $src/. A search that could not read the source is a failure, not a pass." >&2
            exit 1
          fi
          echo "No match for the charter pattern in $src/."
```

This is a job to add to the workflow that already runs the dependency policy, not a workflow of its own. The directory guard and the check of `grep`'s exit status are not in the source project's version; see the first gotcha.

### Layer 3: the decision memorandum and the claim

The first two layers are mechanisms. The third is what lets someone outside the project rely on them.

**The decision memorandum** ([Decision Documentation](../phases/cross-cutting/decisions.md)) records:

- The options considered. "Prohibit by policy only, and rely on review" should be one of them, with the reason it was rejected.
- That the item is a charter item. It cannot be changed by a change request of a lower class, only by a new decision memorandum approved as a Major change. A project that later needs the capability is asking for a different project, and the control board decides it as one.
- The control mapping: CM-7, and which other control families become not applicable as a result.
- What enforces it: the policy file and the CI job, by name.
- **The known limits of the enforcement**, stated plainly, and the residual control for each (normally second-person review).

**The release document** then states the claim in terms of what was checked, and cites the memorandum. "No dependency on the banned list is present and the source check passed at this commit; see DM-YYYY-NNN" is a claim an auditor can re-run. "The software has no network capability" is a wider statement than these checks support. The release document does not make it.

The requirement itself is an ordinary `SHALL NOT` entry in the requirements baseline ([Requirements](../phases/lifecycle/requirements.md)), verified by inspection of the policy file and the CI job rather than by a test.

## Gotchas

- **A check that finds nothing to search must fail.** `if grep -rnE ... crates/; then fail; fi` treats a missing directory as clean: `grep` exits 2, the condition is false, and the job goes green. Rename the source directory and the charter check passes forever. The guard above closes this, and the job reads `grep`'s exit status for the cases the guard does not cover (a file it cannot read): 0 is a match, 1 is clean, and anything else fails the job. The same reasoning applies to the ban list: prove once that it can fail, by adding a banned crate on a scratch branch and watching the build go red.
- **Ban the crate, not the concept.** `tokio` is not a network crate; its `net` feature is. Banning the crate would have broken a legitimate transitive dependency and taught the team that the policy is something to work around.
- **Check which features of a permitted crate are already enabled before denying any.** `cargo tree -e features -i web-sys` lists what the current graph turns on. In the source project the windowing library needed `Navigator`, so that feature stayed allowed. Deny first and the build breaks for a reason unrelated to the charter.
- **A deny list names known crates.** It does not recognise a networking crate published next month or one nobody thought of. The list supports the claim "none of these is present", which is why the release document should be worded that way. `cargo-deny` also documents an `allow` list under `[bans]`, which inverts the default; it was not tried for this template, and on a graph of any size it is a large list to maintain.
- **The source check is a text search, and text can be written another way.** Run against synthetic one-line sources (see Provenance), the pattern above:

  | Source line | Result |
  |---|---|
  | `use std::net::TcpStream;` | caught |
  | `use std::net as wire;` | caught, on the import line |
  | `use std::{io, net as wire};` then `wire::TcpStream::connect(..)` | caught, on the type name |
  | `use std::{io, net as wire};` then `wire::ToSocketAddrs` only | **missed** |
  | `use std::{io, net::*};` | **missed** |
  | `window.fetch_with_str(url)` | **missed** (`\.fetch\(` wants the bare name) |
  | `use std::os::unix::net::UnixStream;` | **missed** |
  | `Command::new("curl")` | **missed** |
  | `extern "C" { fn socket(..) -> i32; }` | **missed** |
  | `// we deliberately have no WebSocket support` | caught (false positive) |

  The grouped-import form is the practical gap, since it is what an automatic import formatter can produce. Subprocesses and foreign-function calls are a different capability reached a different way; decide whether the charter covers them and, if it does, extend the pattern or name them as residual risk. Neither layer can show that the software cannot reach the network. A project that needs that claim needs a sandbox or a syscall policy that denies network access at run time. That is the stronger option, and this pattern does not provide it. Whichever misses remain, **list them in the decision memorandum**. An undocumented gap is the difference between a control with a known limit and a claim that is false.
- **False positives are the cheap direction.** A comment or a doc string that mentions a banned name fails the job. Reword the comment. Narrowing the search to code only is where the real misses get introduced.
- **The source check does not read generated code** that is produced at build time and never committed, such as the output of a build script.
- **Only the targets listed under `[graph] targets` are policed.** A banned crate pulled in solely for an unlisted target is not seen. This is the same gotcha as in the dependency-policy template, and it matters more here because a charter ban has no exceptions.
- **Exceptions defeat the pattern.** An advisory can be ignored with a reason and a tracking issue. A charter ban cannot: the day one entry is removed "temporarily", the release claim is false. If the capability is needed, that is a new decision memorandum that supersedes the old one.

## What this buys

- A prohibition with a verification entry: a file and line for the ban, and a CI job for the source check.
- A release claim that is re-derived at every commit instead of copied from the last release.
- Every control family that exists to manage the capability (for a network: boundary protection, transmission confidentiality) becomes not applicable with a one-line justification that points at the policy file.
- A recurring request ("could we just add an update check?") is answered by a build failure that cites the decision.

## What goes wrong if you don't have this

- The capability arrives through a transitive dependency and is first noticed by someone outside the project.
- The release document keeps asserting something nobody has checked since the first release.
- The prohibition is relitigated every time it is inconvenient, because nothing records that it was decided.
- An auditor asks how "SHALL NOT" is verified, and the answer is "we would have noticed".

## Standards

| Reference | What it asks for | How this pattern answers |
|---|---|---|
| NIST SP 800-53 CM-7 | Provide only essential capabilities; prohibit or restrict the rest | The components that would provide the capability are absent, so there is nothing to restrict. The ban list and the source check are the evidence, within their documented limits |
| NIST SP 800-53 SA-11 | Developer testing and evaluation | The policy check and the source check run in CI on every change |
| BCP 14 (RFC 2119, RFC 8174) | `SHALL NOT` as an absolute prohibition | The requirement is written as one, and verified by inspection |

## Files in this template

- `charter-enforcement.md` (this doc; the two snippets are embedded above)

When adopting in a new project:
1. Write the prohibition as a `SHALL NOT` requirement, and decide whether it is a charter item or an ordinary requirement that a change request could lift. Only a charter item needs all of this.
2. List the packages that provide the capability in your ecosystem, grouped by how they provide it (for a network: HTTP, TLS, sockets, WebSocket, QUIC, DNS).
3. For each permitted dependency with an optional feature that provides it, check what is enabled today, then deny the rest.
4. Add the bans to the dependency policy, each with a reason that cites the decision.
5. Prove the policy can fail: add one banned package on a scratch branch and confirm the build goes red.
6. Add the source check with patterns for your language, and confirm it fails on a deliberate violation and on a missing source directory.
7. Write the decision memorandum, including the misses you found in step 6 and any you can reason about.
8. State the claim in the release document in terms of what was checked.

## Provenance and verification status

Extracted from a private source project at commit `e6c2add` (`deny.toml`; `.github/workflows/security.yml`, job `no-network`; `docs/DM-2026-001.md`). In that project the policy runs in CI, and adding an HTTP client to the application was confirmed to fail the policy on three crates.

For this template:

- **The `deny.toml` fragment was run locally on 2026-11-21**, with `cargo-deny` 0.20.2 and cargo 1.99.1 on `aarch64-apple-darwin` (issue #47). It was merged into the `deny.toml` of [reproducible-sbom-and-dependency-policy](reproducible-sbom-and-dependency-policy.md) in place of the empty `deny` array, in a synthetic two-crate workspace that depends on `tokio` with only the `rt` feature. `cargo deny check bans` passed on that graph. Adding `reqwest` 0.12 to the application made it exit 2 with eight `banned` errors (`reqwest`, `hyper`, `hyper-util`, `native-tls`, `openssl`, `openssl-sys`, `socket2`, `mio`), each printing its reason, and one `feature-banned` error for `tokio`'s `net`. Turning on `tokio`'s `net` feature alone also failed: `feature-banned` for `net`, and `banned` for `mio` and `socket2`, which that feature pulls in. The `web-sys` feature bans were not exercised, since nothing in the graph depends on it. **Run in a local Linux container on 2026-11-21** (Ubuntu 24.04, arm64 image, under podman 6.1.2; cargo 1.100.0, `cargo-deny` 0.20.2 and 0.22.0): the same graph passed `cargo deny check bans` on both versions, and with `reqwest` 0.12 added both gave the same nine errors as on macOS (eight `banned`, one `feature-banned` for `tokio`'s `net`); `tokio` with `net` alone gave `feature-banned` plus `banned` for `mio` and `socket2`. Nothing behaved differently. The ban entries are the source project's with the issue number replaced by a placeholder.
- **The workflow job has not been run in GitHub Actions.** Its `run` block was executed as a standalone script on 2026-11-21 against synthetic one-line source files, under bash 3.2 with BSD `grep`; the CI runner has GNU `grep`. The table in Gotchas is the observed result. The missing-directory guard was confirmed to fail, and the unguarded form confirmed to pass, on a tree with no `crates/`. A run on `ubuntu-latest` was attempted on 2026-11-21 in a private throwaway repository with synthetic content (since archived): the job was added to the dependency-policy workflow and pushed, but GitHub did not allocate a runner, so no job started. The job has therefore not run on a GitHub-hosted runner. **It was run in a local Linux container on 2026-11-21** instead (Ubuntu 24.04, arm64 image, under podman 6.1.2 on an Apple-silicon Mac; GNU bash 5.2.21, GNU `grep` 3.11; issue #47): the `run` block, extracted from the YAML above, exited 0 on the synthetic workspace's `crates/`, exited 1 with the "not found" error on a tree with no `crates/`, and exited 1 and printed the offending line after `use std::net::TcpStream;` was appended to a source file. The ten-line table in Gotchas came out identical under GNU `grep` 3.11 and under macOS's BSD `grep` 2.6.0: every `caught` and `missed` matched, and the unguarded form still exits 2 and would pass. Nothing behaved differently on Linux, and no change to the job was needed. This was not a GitHub Actions run: the container is a plain `ubuntu:24.04` with tools installed by hand, on arm64 where `ubuntu-latest` is x86_64, and `actions/checkout` was not exercised. That repository holds a script that replays the ten lines of the Gotchas table (`scripts/charter-grep-table.sh`); under BSD `grep` 2.6.0 it reproduces the table.
- The directory guard, the `src` and `pattern` variables, and the wording of the pass message are additions to the source project's job.
- **The exit-status check was added on 2026-11-22, after the runs above** (script review J-08, #117). The runs recorded above are of the earlier `if grep …; then` form. The new form was run on macOS only (bash 3.2, BSD `grep` 2.6.0) by [`scripts/snippets-test.sh`](../scripts/snippets-test.sh), which extracts the `run` block from this document: it exits 0 on a clean tree, 1 on a match, 1 with no `crates/`, and 1 when `grep` exits 2 (a stub `grep`, and a file made unreadable). It has not been run again in the Linux container or under GNU `grep`, and the ten-line table in Gotchas was not replayed; the pattern and the `grep` options are unchanged.

## Maps to Implementation, Decision Documentation and Verification

The ban is an implementation constraint that tooling holds ([Implementation](../phases/lifecycle/implementation.md)). The decision memorandum is what makes it a charter item instead of a habit ([Decision Documentation](../phases/cross-cutting/decisions.md)). The policy line and the CI job are the evidence a verification entry cites for a requirement that has no behaviour to test ([Verification](../phases/lifecycle/verification.md)). Pairs with [reproducible-sbom-and-dependency-policy](reproducible-sbom-and-dependency-policy.md): that template says what the project ships and what it is willing to ship; this one says what it has decided never to ship.
