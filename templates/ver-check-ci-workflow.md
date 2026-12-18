# Pattern: CI check that the verification matrix is current

## Problem

[Verification](../phases/lifecycle/verification.md) generates the verification matrix (`VER-YYYY-NNN.md`) from the evidence anchors in the REQ document, and `scripts/ver.sh --check` says whether the committed matrix still matches the code. A check that somebody has to remember to run is not a control:

1. **The matrix goes stale on an unrelated commit.** Adding a line above an anchored line changes its `File:Line`. The author was not thinking about verification and has no reason to regenerate.
2. **Evidence disappears quietly.** A refactor renames the call an anchor points at. The requirement is now unverified, and the committed matrix still says PASS.
3. **A new requirement lands with no evidence.** It is in the REQ document, absent from the matrix, and nothing fails.

## Solution

Run `scripts/ver.sh --check` on every pull request and on every push to the main branch, and make the job a required status check. One file:

| File | Role |
|---|---|
| `.github/workflows/verification.yml` | Regenerates the matrix for every REQ document and fails if a committed matrix differs, an anchor is missing, a requirement has neither evidence nor an open or deleted status, an open requirement has no tracking issue, a deletion record is incomplete, an ID is used twice, a `priority` or `verification` value is not one of those listed, or an anchor matches more than one line |

### `.github/workflows/verification.yml`

```yaml
name: Verification

on:
  push:
    branches: [main]
  pull_request:
  workflow_dispatch:

permissions:
  contents: read

jobs:
  ver:
    name: VER matrix is current
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - name: Regenerate and compare
        # Every REQ document is checked, and all failures are reported in
        # one run. With no REQ document the glob stays literal and ver.sh
        # exits 2 and the job fails, so a check that checks nothing does not
        # pass.
        run: |
          status=0
          for req in docs/REQ-*.json; do
            scripts/ver.sh --check "$req" || status=1
          done
          exit "$status"
```

There is no `paths:` filter on purpose. An anchor can point at any file in the repository, so any commit can move one.

The job needs nothing installed: `ver.sh` uses bash, `jq` and `grep`, and GitHub's `ubuntu-latest` image ships all three. It needs no secrets and no write permission, so it is safe to run on pull requests from forks.

### The workflow as its own evidence

A project that requires this check can anchor the requirement on the workflow, so removing the step fails the check that the step runs:

```json
{
  "id": "REQ-4.1",
  "standard": "NIST SP 800-53 Rev. 5",
  "section": "SA-11",
  "text": "Continuous integration SHALL fail when the committed verification matrix does not match the code.",
  "priority": "mandatory",
  "verification": "test",
  "evidence": [
    {"file": ".github/workflows/verification.yml", "pattern": "scripts/ver.sh --check"}
  ]
}
```

## Gotchas

- **A red check is fixed by regenerating, not by editing the matrix.** Run `scripts/ver.sh docs/REQ-YYYY-NNN.json` and commit the result with the change that moved the line. If the generator itself fails, the code or the anchor is wrong; fix that first.
- **Two green pull requests can merge into a stale main.** Each one regenerated against its own base, and both touch the same anchored file. The `push` trigger catches it after the fact. To prevent it, require branches to be up to date before merging in the branch protection rule.
- **The check is only a gate if it is required.** Add `VER matrix is current` to the required status checks. Otherwise it is a red mark that can be merged past.
- **`ver.sh` must be executable in git.** `git update-index --chmod=+x scripts/ver.sh` if the step fails with `Permission denied`.
- **Run from the repository root.** Anchor paths are relative to the working directory, which is the root after `actions/checkout`. Change the glob if REQ documents live somewhere other than `docs/`.
- **`--check` also fails on an ambiguous anchor.** An anchor whose pattern matches more than one line of its file fails the job even when the committed matrix is current (issue #28). Lengthen the pattern until it matches one line.
- **Flags come before the REQ document.** `scripts/ver.sh "$req" --check` exits 2. Before the 2026-11-22 script review it wrote a file named `--check` and exited 0, so a job written that way passed whatever the matrix said.
- **Pin the action deliberately.** `@v7` follows the major version. A project whose policy requires immutable references pins the full commit SHA instead.
- **A green check does not mean the evidence is right.** It means every anchor string is at the recorded line. Whether that line satisfies the requirement is still the human review in Verification.

## What this buys

- The matrix in the repository describes the code in the repository at every commit on main, enforced rather than promised.
- A change that removes a requirement's evidence fails in the pull request that makes it, with the requirement named.
- The Verification criterion "file paths and line numbers are current, not stale" has a machine behind it.

## Files in this template

- `ver-check-ci-workflow.md` (this doc; the workflow is embedded above)
- [`scripts/ver.sh`](../scripts/ver.sh) (the generator the workflow calls)

When adopting in a new project:
1. Copy `scripts/ver.sh`, and commit a REQ document with evidence anchors ([Requirements](../phases/lifecycle/requirements.md#evidence-anchors)) and its generated matrix.
2. Add the workflow as `.github/workflows/verification.yml`.
3. Open a pull request that adds a line above an anchored line without regenerating, and confirm the check fails.
4. Make the check required on the main branch.

## Verification status

The `run:` step was executed locally under `bash -e` against a synthetic project: it exits 0 on a current matrix, 1 on a stale one, 1 when one of two REQ documents is stale, and non-zero when there is no REQ document. The YAML parses. **The workflow has not been run on GitHub Actions**; step 3 above is that test.

On 2026-11-21 the same `run:` block was extracted from the YAML above and run again, locally (issue #47; GitHub Actions was unavailable, so this is not an Actions run):

- **Run in a local Linux container** (Ubuntu 24.04, arm64 image, under podman 6.1.2 on an Apple-silicon Mac; GNU bash 5.2.21, GNU grep 3.11, jq 1.7). A matrix generated on macOS passed `--check` on Linux unchanged. Inserting a line above an anchored line made the job exit 1 with the stale-matrix message. With a second REQ document that had no matrix, the job reported it and exited 1 while the first document still passed. `scripts/ver-test.sh` passed. Nothing behaved differently from macOS.
- **With no REQ document the job exits 1, not 2.** `ver.sh` does exit 2 on the literal glob, but the loop turns every failure into `status=1`. The job still fails, which is the point; the step comment above is reworded to say so.
- **Run locally on macOS** (bash 3.2.57): `scripts/ver-test.sh` passed.
- **Not covered:** `actions/checkout` and the claim that the `ubuntu-latest` image ships `bash`, `jq` and `grep`. The container is a plain `ubuntu:24.04` with `jq` installed by hand, on arm64 where `ubuntu-latest` is x86_64, so it is not the hosted runner.

## Maps to Verification and Configuration Management

This is step 8 of the [Verification](../phases/lifecycle/verification.md) process, "keep it current" (the project's reading of NIST SP 800-53 SA-11). The matrix is a configuration item, and the check makes a change to anchored code and the matching change to the matrix land in the same reviewed commit ([Configuration Management](../phases/cross-cutting/configuration-management.md), CM-3).
