# Pattern: Reproducible SBOM with a CI drift check, plus a dependency policy (Rust)

## Problem

A project needs a Software Bill of Materials: an auditor asks for the component inventory, or a release document cites one. Someone runs a generator, commits the file, and moves on.

What happens next:

1. **The SBOM drifts from the lockfile.** A dependency is bumped, the lockfile changes, nobody regenerates. The committed SBOM now describes a build that no longer exists, and nothing says so.
2. **Regenerating produces a diff even when nothing changed.** The generator stamps the current time and, in some tools, a random serial number. Every regeneration looks like a change, so nobody can tell a real one from noise, and "regenerate and compare" is not available as a check.
3. **The inventory records what ships but nothing says what may ship.** A copyleft licence, a git dependency from an unreviewed fork, or a crate with a published advisory arrives transitively and is faithfully listed in an SBOM nobody reads.
4. **Advisories are published after the merge.** A dependency that was clean on the day of the pull request gets an advisory a month later. CI that runs only on code changes never notices.

## Solution

Treat the SBOM exactly like a lockfile: a **generated file that is committed, and that CI regenerates and compares**. Pair it with a policy file that fails the build on what the project is not willing to ship. Three files:

| File | Role |
|---|---|
| `scripts/sbom.sh` | Regenerates `sbom.cdx.json` deterministically; `--check` fails if the committed file is stale |
| `deny.toml` | `cargo-deny` policy: advisories, licence allowlist, bans, sources |
| `.github/workflows/supply-chain.yml` | Runs both on push, on pull request, and on a weekly schedule |

The SBOM says what the project ships. The policy says what it is willing to ship. The schedule covers the case where neither changed but the world did.

### Why determinism is the whole trick

A drift check is a byte comparison, so the generator has to produce the same bytes from the same lockfile, on any machine. Four things make that true:

- **Pin the generator version.** A different version may order fields differently or add one. The script refuses to run on any other version, and CI installs the same one.
- **Fix the timestamp.** `cargo-cyclonedx` honours `SOURCE_DATE_EPOCH`. Without it, the metadata timestamp is the wall clock.
- **No serial number.** `cargo-cyclonedx` omits it by default. Do not turn it on.
- **No checkout path.** `cargo-cyclonedx` identifies each workspace member by the absolute path of its directory. The script rewrites that prefix to `.`, so the bytes are the same on a laptop and on the CI runner.

### `scripts/sbom.sh`

The layout assumed is a workspace with members under `crates/` and one application crate, `crates/app`, whose dependency tree covers everything that ships. Change the variables at the top for another layout.

```bash
#!/usr/bin/env bash
# Generate the Software Bill of Materials (SBOM) at sbom.cdx.json.
#
#   scripts/sbom.sh            # regenerate
#   scripts/sbom.sh --check    # fail if the committed file is out of date
#
# CycloneDX 1.6 JSON covering every crate the application depends on, for
# every target, including build dependencies. It is derived entirely from
# Cargo.lock and crate metadata, so the same lockfile always yields the same
# bytes. CI runs --check so the SBOM cannot drift from the lock.
#
# Requires jq, and the generator at the version pinned below:
#   cargo install cargo-cyclonedx --version 0.5.10 --locked
set -euo pipefail

# Anything but no argument or --check is a mistake (--chek, a second
# argument). Stop, so that a mistyped --check does not regenerate the file.
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != "--check" ) ]]; then
  echo "usage: scripts/sbom.sh [--check]" >&2
  exit 2
fi

generator_version="0.5.10"   # pinned: another version can change output bytes
app_crate="crates/app"       # the crate whose dependency tree is what ships
out="sbom.cdx.json"

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

installed="$(cargo cyclonedx --version 2>/dev/null | awk '{print $2}' || true)"
if [[ "$installed" != "$generator_version" ]]; then
  echo "cargo-cyclonedx $generator_version required (found '${installed:-none}')." >&2
  echo "  cargo install cargo-cyclonedx --version $generator_version --locked" >&2
  exit 1
fi

# cargo-cyclonedx writes one file per workspace member, next to each manifest.
# Only the application crate's file is kept; the rest are removed on exit.
tmp="$app_crate/sbom.tmp"
cleanup() { find crates -name 'sbom.tmp*' -delete; }
trap cleanup EXIT

# A fixed timestamp keeps the output byte-for-byte reproducible. Freshness is
# tracked by git, not by this field.
SOURCE_DATE_EPOCH=0 cargo cyclonedx \
  --manifest-path "$app_crate/Cargo.toml" \
  --format json \
  --spec-version 1.6 \
  --target all \
  --all \
  --override-filename sbom.tmp \
  --quiet

# Workspace members get a bom-ref of the form
#   path+file:///absolute/path/to/checkout/crates/app#name@version
# The checkout path differs between a laptop and the CI runner, so left alone
# the check could only pass on the machine that generated the file, and the
# committed SBOM would publish a local directory name. Take the prefix from
# the generator's own output, so it is spelled exactly as it was emitted, and
# replace it with "." everywhere.
ref="$(jq -r '.metadata.component."bom-ref"' "$tmp.json")"
prefix="${ref%"/$app_crate#"*}"
if [[ "$prefix" == "$ref" || "$prefix" != path+file://* ]]; then
  echo "Cannot find the checkout path in bom-ref '$ref'." >&2
  echo "The generator's output format has changed; the SBOM would not be portable." >&2
  exit 1
fi
PREFIX="$prefix" awk '
  BEGIN { p = ENVIRON["PREFIX"]; n = length(p) }
  {
    while ((i = index($0, p)) > 0) $0 = substr($0, 1, i - 1) "path+file://." substr($0, i + n)
    print
  }
' "$tmp.json" > "$tmp.norm"
mv "$tmp.norm" "$tmp.json"

if [[ "${1:-}" == "--check" ]]; then
  if cmp -s "$tmp.json" "$out"; then
    echo "$out is up to date."
  else
    diff -u "$out" "$tmp.json" | head -40 || true
    echo "$out is stale. Run scripts/sbom.sh and commit the result." >&2
    exit 1
  fi
else
  mv "$tmp.json" "$out"
  echo "Wrote $out ($(jq '.components | length' "$out") components)."
fi
```

### `deny.toml`

```toml
# Dependency policy, enforced by `cargo deny check` locally and in CI.
#
#   cargo install cargo-deny --locked
#   cargo deny check
#
# Four checks: known vulnerabilities (advisories), licence allowlist,
# duplicate or wildcard versions (bans), and where crates may come from
# (sources). sbom.cdx.json records what we ship; this file says what we are
# willing to ship.

[graph]
# Check every target the project builds for, not just the CI host.
targets = [
  "x86_64-unknown-linux-gnu",
  "aarch64-apple-darwin",
  "x86_64-pc-windows-msvc",
]
all-features = true

[advisories]
# RustSec advisory database. Fails on any vulnerability, unmaintained crate
# or yanked version.
db-urls = ["https://github.com/rustsec/advisory-db"]
yanked = "deny"
# Anywhere in the graph, not only direct dependencies. This was the default
# up to cargo-deny 0.21; from 0.22.0 the default is "workspace".
unmaintained = "all"
# Every entry carries a reason and the issue that tracks removing it. An
# ignore with no issue is a permanent exception nobody decided to make.
ignore = [
  # { id = "RUSTSEC-0000-0000", reason = "transitive via <crate>; no upstream fix yet; tracked in #NN" },
]

[licenses]
# Permissive licences only. Anything not listed fails the build, so a new
# dependency under a copyleft or unknown licence is caught at review time.
allow = [
  "0BSD",
  "Apache-2.0",
  "Apache-2.0 WITH LLVM-exception",
  "BSD-2-Clause",
  "BSD-3-Clause",
  "ISC",
  "MIT",
  "Unicode-3.0",
  "Unlicense",
  "Zlib",
]
confidence-threshold = 0.8

[bans]
# Several versions of one crate widen the audit surface, but are usually
# transitive and not ours to fix, so warn rather than fail.
multiple-versions = "warn"
# A wildcard version means "whatever is newest", which defeats lockfile review.
wildcards = "deny"
# Workspace members reference each other by path, with no version. That is
# not a registry wildcard. Applies to private crates only; see Gotchas.
allow-wildcard-paths = true
highlight = "all"
# Crates that would falsify a claim the project makes about itself. Each
# entry carries the reason, so the failure message explains itself.
deny = [
  # { crate = "openssl", reason = "project uses platform TLS only; see DM-YYYY-NNN" },
]

[sources]
# Only crates.io. A dependency from an arbitrary git URL or a second registry
# is exactly what a security review wants to see before it lands.
unknown-registry = "deny"
unknown-git = "deny"
allow-registry = ["https://github.com/rust-lang/crates.io-index"]
```

The allowlist above is a starting point, not a recommendation. Which licences a project may ship under is a decision for the project's owner, and belongs in a decision memorandum ([Decision Documentation](../phases/cross-cutting/decisions.md)).

### `.github/workflows/supply-chain.yml`

```yaml
name: Supply chain

on:
  push:
    branches: [main]
  pull_request:
  schedule:
    # Weekly, so newly published advisories are caught even when nothing
    # in the repository changes.
    - cron: "17 6 * * 1"
  workflow_dispatch:

permissions:
  contents: read

jobs:
  sbom:
    name: SBOM is current
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: dtolnay/rust-toolchain@stable
      - uses: Swatinem/rust-cache@v2
      - name: Install cargo-cyclonedx
        # Pinned: a different generator version can change the output bytes.
        # Keep in step with generator_version in scripts/sbom.sh.
        run: cargo install cargo-cyclonedx --version 0.5.10 --locked
      - name: Regenerate and compare
        run: scripts/sbom.sh --check

  deny:
    name: cargo deny
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: EmbarkStudios/cargo-deny-action@v2
        with:
          command: check
```

The two jobs are separate on purpose. On the weekly run the SBOM job should always pass, since nothing changed; the `deny` job is the one that can newly fail, and a red `cargo deny` beside a green `SBOM is current` reads at a glance as "the world changed, not the code".

## Gotchas

- **`SOURCE_DATE_EPOCH=0` puts 1970 in the SBOM's timestamp field.** That is the price of byte-for-byte reproducibility. The NTIA minimum elements include a timestamp, so say in the release document that the SBOM's date of record is the git commit that last changed it. Do not assume the generated file satisfies every NTIA element (supplier name in particular); inspect it once against the list.
- **The generator writes the checkout path into the SBOM.** A workspace member's `bom-ref` is `path+file:///absolute/path/crates/app#name@version`. Unhandled, a file generated in `/Users/you/project` never matches the one CI generates in `/home/runner/work/...`, so the drift check fails on every pull request, and the committed file publishes a home directory name. The script reads the prefix from the generator's own output and replaces it with `.`; it stops with an error if it cannot find the prefix, which is what a change of format in a later generator version would look like. Running the script twice on one machine does not show this problem. Step 2 below does.
- **One file per workspace member.** `cargo-cyclonedx` writes an SBOM next to every member's manifest. Keep the application crate's and delete the rest, or the working tree fills with untracked files. The `trap` does this even when the run fails.
- **`allow-wildcard-paths` does not apply to publishable crates.** `cargo-deny` still reports a path dependency in a public crate as a wildcard. Set `publish = false` in the `[package]` table of application crates that will never go to a registry.
- **`cargo-deny` is not pinned, and its defaults move.** `cargo install cargo-deny --locked` and `cargo-deny-action@v2` both take the newest release. 0.22.0 narrowed the default of `advisories.unmaintained` from `all` to `workspace`, which silently stops reporting unmaintained transitive crates; the file above sets the key so the policy does not depend on the default. Read the changelog when the tool updates, and prefer stating a key to relying on its default.
- **Compound licence expressions need every leaf allowed.** `(MIT OR Apache-2.0) AND Unicode-3.0` fails unless `Unicode-3.0` is in the allowlist, even though the `OR` is satisfied.
- **The generator version lives in two places**, the script and the workflow. The script's version guard makes a mismatch fail loudly in CI instead of producing a spurious diff.
- **Bumping the generator is a change in its own right.** Do it in a commit that changes only the pin and the regenerated SBOM, so the diff shows what the new version did.
- **The `[graph] targets` list and the SBOM's `--target all` answer different questions.** The SBOM inventories every target; the policy checks only the targets listed. A crate pulled in solely for an unlisted target is inventoried but not policed. List every target the project releases for.
- **A scheduled failure has no pull request to block.** Decide in advance who is told and who acts on it.

## What this buys

- The SBOM in the repository is the SBOM of the lockfile in the repository, at every commit, enforced rather than promised.
- A dependency change shows up in review twice: once in `Cargo.lock`, and once as component entries in the SBOM diff.
- Every policy exception is written down with a reason and an issue number, in a file under change control.
- New advisories surface within a week without anyone remembering to look.

## What goes wrong if you don't have this

- A release document cites an SBOM that describes a different build.
- Licence and provenance problems are found by the auditor instead of by the pull request.
- An advisory against a shipped dependency is learned about from outside the project.
- `ignore` entries accumulate with no record of why, and nobody dares remove one.

## Standards

| Reference | What it asks for | How this pattern answers |
|---|---|---|
| NIST SP 800-53 CM-8 | A current, accurate inventory of system components | The committed SBOM, kept current by the drift check |
| NIST SP 800-218 (SSDF v1.1) PS.3.2 | Collect, safeguard, maintain and share provenance data for all components of each software release, for example in an SBOM | The SBOM at the release's commit |
| NTIA minimum elements for an SBOM | Supplier, component name, version, unique identifier, dependency relationship, author, timestamp | CycloneDX output; see the timestamp gotcha |
| ECMA-424, 1st edition (June 2024) | CycloneDX 1.6 as the interchange format. The 2nd edition (December 2025) is CycloneDX 1.7 | `--spec-version 1.6` |

## Files in this template

- `reproducible-sbom-and-dependency-policy.md` (this doc; the three files are embedded above)

When adopting in a new project:
1. Copy `scripts/sbom.sh`, set `app_crate`, and `chmod +x` it. It needs `jq`.
2. Run it twice. The second run must leave `git status` clean; if it does not, something in the output is still non-deterministic and the drift check will be noise. Then run `scripts/sbom.sh --check` in a second clone at a different path, which must also pass.
3. Commit `sbom.cdx.json`.
4. Copy `deny.toml`, set `targets`, and run `cargo deny check`. Expect failures on the first run; each is either a dependency to change or a decision to record.
5. Record the licence allowlist and any `ignore` or `deny` entries in a decision memorandum.
6. Add the workflow, and confirm that a pull request which bumps a dependency without regenerating the SBOM fails.

## Provenance and verification status

Extracted from a private source project at commit `e6c2add` (`scripts/sbom.sh`, `deny.toml`, `.github/workflows/security.yml`), where the workflow runs in CI. The versions here are generalized: project-specific targets, bans, ignores and jobs are removed.

**Verified on 2026-11-21** by extracting the three snippets from this document and running them on a throwaway synthetic workspace (two members under `crates/`, both `publish = false`; `serde`, `serde_json`, `anyhow` and `clap` as dependencies; 30 components):

| Tool | Version |
|---|---|
| cargo, rustc | 1.99.1, `aarch64-apple-darwin` |
| cargo-cyclonedx | 0.5.10 |
| cargo-deny | 0.20.2 and 0.22.0 |
| bash, jq | 3.2.57, 1.7.1 |

- `scripts/sbom.sh`: two runs gave byte-identical output. `--check` passed on the unchanged workspace, from another working directory, through a symlink, and on a copy at a different path with a space in it. It failed, as it should, after a dependency change without regeneration, with no committed file, and with the pin set to a version other than the installed one. No stray files were left behind in any case.
- The copy at a different path is what found the checkout-path problem. As first written the script failed there; the path rewriting was added in response.
- `deny.toml`: `cargo deny check` passed on both versions. Each check was then made to fail on both: a licence off the allowlist, a `*` version, a git source, a `[bans] deny` entry in the commented form, and a path dependency in a crate without `publish = false`. The commented `ignore` form parses. The only warnings on the clean run were `license-not-encountered` for allowlist entries the small graph does not use.
- The `cargo-deny` changelog was read through 0.22.0 (2026-11-19). No key in this file was removed or renamed. The one change that affects it is the `unmaintained` default, now set explicitly.

**The usage error at the top of `scripts/sbom.sh` was added on 2026-11-22, after the runs above, and is unverified with `cargo`** (script review J-07, #117). Before it, `scripts/sbom.sh --chek` regenerated and overwrote `sbom.cdx.json`. The change is text only: `cargo` and `cargo-cyclonedx` were not installed where it was made, so the script as it now reads has not generated or checked an SBOM. What was run, by [`scripts/snippets-test.sh`](../scripts/snippets-test.sh) with a stub `cargo` under bash 3.2: an unknown argument or a second argument exits 2 before `cargo` is called and writes nothing, and no argument and `--check` both get past the new lines to the generator-version check. Re-run the verification above on a machine with `cargo` before relying on the record for this text.

**The workflow has not run in GitHub Actions.** It parses as YAML, the commands in its `run` steps are the ones exercised above, and `actions/checkout@v7` is the current major (v7.0.1). An attempt on 2026-11-21 in a private throwaway repository was refused by GitHub (billing), so the checks below were run locally instead (issue #47). Step 6 above is still the test of the workflow itself.

**Run in a local Linux container on 2026-11-21** (Ubuntu 24.04, arm64 image, under podman 6.1.2 on an Apple-silicon Mac; rustc and cargo 1.100.0, cargo-cyclonedx 0.5.10, cargo-deny 0.20.2 and 0.22.0, GNU bash 5.2.21, jq 1.7, mawk 1.3.4 and gawk 5.2.1, git 2.43.0), on the same synthetic workspace, copied to a different path:

- The `sbom.cdx.json` generated on macOS (above) passed `scripts/sbom.sh --check` on Linux, unchanged. Regenerating on Linux, twice, gave a file byte-identical to the macOS one (32 components), under mawk and under gawk. This is the cross-operating-system claim that had only been reasoned about; `--target all` and the path rewriting do make it hold. A committed file with a component removed failed `--check` with exit 1.
- `cargo deny check` passed on Linux with 0.20.2 and with 0.22.0, with only the `license-not-encountered` warnings noted above. With the [charter-enforcement](charter-enforcement.md) bans merged into `deny.toml`, adding `reqwest` failed `bans` on both versions with the same nine errors as on macOS.
- Nothing behaved differently from macOS, and no change to the snippets was needed. The Rust toolchain was newer on Linux (1.100.0, against 1.99.1) and made no difference to the output.

**Not covered:** the container is not a GitHub-hosted runner. It is a plain `ubuntu:24.04` with the tools above installed by hand, on arm64 where `ubuntu-latest` is x86_64, and it did not use `dtolnay/rust-toolchain`, `Swatinem/rust-cache`, `actions/checkout` or `cargo-deny-action`. `cargo-deny` came from the release tarball, not the action. The workflow's own steps, and a pull request that bumps a dependency without regenerating, remain unobserved.

## Maps to Configuration Management and Verification

The SBOM is a configuration item under the same change control as the code ([Configuration Management](../phases/cross-cutting/configuration-management.md), CM-8), and both `sbom.cdx.json` and `deny.toml` are citable evidence: a verification entry can point at a component entry or a policy line by file and line ([Verification](../phases/lifecycle/verification.md)).
