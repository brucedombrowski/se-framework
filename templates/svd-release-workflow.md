# Pattern: Release workflow that generates the SVD and attaches it to the release

## Problem

[`scripts/svd.sh`](../scripts/svd.sh) generates a [Software Version Description](software-version-description.md) from the repository at one commit. The document is a build output: it names its own commit, so it cannot be committed, and it has to reach the recipient some other way. Left as a step somebody runs by hand at release time, it fails in three ways.

1. **It is skipped.** The release goes out, the SVD is "coming", and the receiving configuration board has nothing to read.
2. **It describes the wrong commit.** Run from a developer's clone that is one commit past the tag, the script correctly reports a development build, and that is the document that gets sent.
3. **CI gets it wrong by default.** A CI checkout has depth 1: no tags, no history. `svd.sh` refuses to run there (exit 2) rather than write "first release, one change", so a release job that only adds the script fails until it asks for the full history.

## Solution

One workflow that runs when a release is published, checks out the release's tag with the full history, runs `scripts/svd.sh`, and uploads the result to that release as an asset. One file, and one line in `.gitignore`:

| File | Role |
|---|---|
| `.github/workflows/release-svd.yml` | On a published release: generate the SVD for the release tag and attach it to the release. On a manual run: do the same for an existing release, optionally with a recipient's baseline |
| `.gitignore` | `build/svd/`, so the generated document is never committed ([`gitignore-base`](gitignore-base) has the entry) |

### `.github/workflows/release-svd.yml`

```yaml
name: Release SVD

on:
  release:
    types: [published]
  workflow_dispatch:
    inputs:
      tag:
        description: Tag of an existing release to describe
        required: true
      from:
        description: Version the recipient has installed (blank = our previous tag)
        required: false

permissions:
  contents: read

jobs:
  svd:
    name: Generate and attach the SVD
    runs-on: ubuntu-latest
    permissions:
      contents: write # to upload the release asset; nothing is pushed
    env:
      TAG: ${{ github.event.release.tag_name || inputs.tag }}
      FROM: ${{ inputs.from }}
    steps:
      - uses: actions/checkout@v7
        with:
          ref: refs/tags/${{ github.event.release.tag_name || inputs.tag }}
          # svd.sh exits 2 on a shallow checkout: the default depth of 1 has
          # no tags and no history, so the baseline would be wrong.
          fetch-depth: 0
      - name: Generate the SVD
        run: |
          # The document must name the release it is attached to. Two tags
          # on one commit can make git describe pick the other one.
          described="$(git describe --tags --exact-match)"
          if [ "$described" != "$TAG" ]; then
            echo "HEAD is described as '$described', not '$TAG'" >&2
            exit 1
          fi
          # --name is explicit so the document does not depend on the name
          # of the directory the repository was cloned into.
          args=(--name "${GITHUB_REPOSITORY#*/}")
          if [ -n "$FROM" ]; then
            args+=(--from "$FROM")
          fi
          scripts/svd.sh "${args[@]}"
      - name: Attach the SVD to the release
        env:
          GH_TOKEN: ${{ github.token }}
        run: gh release upload "$TAG" build/svd/*.md --clobber
```

The job needs nothing installed. `svd.sh` uses bash, git and `sha256sum`, plus `jq` when the commit has an SBOM, and `gh` does the upload; GitHub's `ubuntu-latest` image ships all of them.

### Why `release: published` and not a tag push

The asset needs a release to be attached to. A tag push runs before any release exists, so a tag-triggered job would have to create the release itself and would then own its title, notes and draft state. Triggering on `published` leaves the release to whoever writes it, and the job only adds a file.

It also runs at the right moment: a draft release has no tag yet, and `published` fires when the draft is published, for pre-releases as well as full releases. [Rule 5 of the SVD pattern](software-version-description.md#rules-to-hold-the-line) says a release is a tag; this trigger adds that a delivery is a published release with its SVD attached.

### Which baseline

The automatic run uses the script's default: section 3.3 spans from the previous tag to this one. That is the right document only for a recipient who is on the previous release ([rule 2](software-version-description.md#rules-to-hold-the-line)).

For a recipient who is further behind, run the workflow by hand (Actions, Release SVD, Run workflow) with the release's `tag` and the version they have installed as `from`. That passes `--from`, and the output is named for both ends (`SVD-v1.0.0-to-v1.4.0-<commit>.md`), so it is attached next to the default document instead of replacing it. The release then carries one SVD per baseline that has been asked for.

If the project keeps the site-to-installed-version record that `svd.sh --site` reads (`deployments.toml`, issue #36), replace the `from` input with a `site` input and pass `--site "$SITE"` the same way. The baseline then comes from a committed file instead of from whoever is typing.

### The permission

`contents: write` is the narrowest permission that can upload a release asset, and it is granted to this one job; the workflow default stays `contents: read`. The same permission would allow a push, so keep the job to these three steps and do not add anything to it that runs code from outside the repository.

The tag and the baseline reach the script through `env:`, never by writing `${{ … }}` inside `run:`. A tag name is text somebody chose, and expanding it into the script would let it be executed.

## Gotchas

- **A release created by another workflow does not trigger this one.** Events caused by the default `GITHUB_TOKEN` do not start workflows. If a job creates the release with `gh release create`, either add these steps to that job, or have it start this workflow with `gh workflow run release-svd.yml -f tag=<tag>` (which needs `actions: write`).
- **Immutable releases cannot take the asset afterwards.** With GitHub's immutable-releases setting on, assets cannot be added once a release is published. Generate the SVD while the release is still a draft: a tag-push workflow that creates a draft release, uploads the SVD and leaves the publishing to a person.
- **The workflow file is read from the tag.** On a `release` event GitHub runs the workflow as it exists at the tagged commit. A release tagged before the workflow was added runs nothing; use the manual run, which takes the workflow from the branch selected in the form and the content from the tag.
- **`svd.sh` must be executable in git.** `git update-index --chmod=+x scripts/svd.sh` if the step fails with `Permission denied`.
- **A re-run replaces, it does not duplicate.** `--clobber` overwrites the asset of the same name. The document is reproducible from the commit, so a second run uploads the same bytes unless the script itself differs between runs.
- **The asset is as public as the release.** The SVD lists every file name and every commit subject in the span. Those have to be clean before the release is published; see [synthetic fixtures](synthetic-fixtures-for-cui-projects.md).
- **Pin the action deliberately.** `@v7` follows the major version. A project whose policy requires immutable references pins the full commit SHA instead.
- **Not on GitHub.** The two requirements carry over to any CI system: fetch the full history and the tags before running `svd.sh` (GitLab CI: `GIT_DEPTH: 0`), and publish `build/svd/*.md` with the release instead of committing it.

## What this buys

- Every published release gets its SVD attached by the act of publishing, generated from the tagged commit and from nothing else.
- The document a recipient downloads can be regenerated from the tag and compared byte for byte.
- A per-recipient SVD is a form with two fields, not a procedure to remember.

## Files in this template

- `svd-release-workflow.md` (this doc; the workflow is embedded above)
- [`scripts/svd.sh`](../scripts/svd.sh) (the generator the workflow calls)
- [`gitignore-base`](gitignore-base) (ignores `build/svd/`)

When adopting in a new project:
1. Adopt the [SVD pattern](software-version-description.md) first: copy `scripts/svd.sh` and write the fragments under `docs/svd/`.
2. Add `build/svd/` to `.gitignore`.
3. Add the workflow as `.github/workflows/release-svd.yml` and merge it before tagging, so the tag contains it.
4. Publish a pre-release from a throwaway tag and confirm the SVD appears among its assets, names that tag in section 1.1, and lists the previous tag as its baseline.
5. Run it by hand with `from` set to an older tag and confirm a second asset appears with the skipped releases listed.

## Verification status

The two `run:` steps were extracted from the YAML above and executed locally under `bash -e`, with the environment the workflow sets, against a clone of a synthetic repository with three tags, and with `gh` replaced by a stub that records its arguments:

- at `v1.1.0` with no `from`: writes `build/svd/SVD-v1.1.0-<commit>.md` with baseline `v1.0.0 (our previous release)`, and the upload step passes that one file to `gh release upload v1.1.0 … --clobber`;
- at `v1.2.0` with `from` = `v1.0.0`: writes `SVD-v1.0.0-to-v1.2.0-<commit>.md` listing `v1.1.0` as skipped;
- on a depth-1 clone: `svd.sh` exits 2, the step fails and nothing is uploaded;
- with `TAG` naming a different tag from the one checked out, and on a commit carrying two tags where `git describe` picks the other one: the step exits 1 before the script runs;
- with `from` naming a tag that does not exist: `svd.sh` exits 2 and nothing is uploaded.

The YAML parses and both steps pass `shellcheck`.

On 2026-11-21 the workflow was pushed to a private throwaway repository with synthetic content (since archived) and three pre-releases were published (issue #47):

- **The trigger fires.** Each pre-release started a `Release SVD` run on the `release` event, at the release's tag. That includes a release created as a draft and then published.
- **The job's steps have still not run on GitHub Actions.** No job in that repository was given a runner: GitHub did not allocate a runner, so no job started. The token's permission to upload and the behaviour of `actions/checkout` at a tag remain untested, and step 4 above is still that test.
- **The immutable-releases gotcha is confirmed**, with `gh` 2.101.0 run from a workstation in place of the job's last step, and the setting turned on for that repository only. `gh release upload` to a pre-release published with the setting on fails with `HTTP 422: Cannot upload assets to an immutable release.` The same upload to a pre-release published with the setting off succeeds. The draft route works: an asset uploaded while the release is a draft is accepted, the draft publishes with the asset attached, and a further upload after publishing gets the same 422.

**Also 2026-11-21, after GitHub Actions was unavailable, the checks above were repeated locally (issue #47). This is not a GitHub Actions run.**

- **Run in a local Linux container** (Ubuntu 24.04, arm64 image, under podman 6.1.2 on an Apple-silicon Mac; GNU bash 5.2.21, git 2.43.0, GNU coreutils 9.4 `sha256sum`, jq 1.7, shellcheck 0.9.0, Python 3.12.3). The two `run:` steps were extracted from the YAML above and executed with `gh` stubbed, against a synthetic repository with three tags, as in the list above. All cases behaved as described: the default baseline, `from` with a skipped release, the shallow-clone refusal (exit 2), the `git describe` guard on a doubly tagged commit, the mismatched tag, and the unknown `from`. `scripts/svd-test.sh` also passed. Nothing behaved differently from macOS, and no change to the template was needed.
- **Run locally on macOS** (bash 3.2.57): the same extraction test passed again.
- **Not covered by a local run:** the upload itself (`gh` was a stub), the token's `contents: write` permission, and `actions/checkout` at a tag. The container is not a GitHub-hosted runner: the image is a plain `ubuntu:24.04` with the tools above installed by hand, on arm64 where `ubuntu-latest` is x86_64, so the sentence that the runner image ships `bash`, `git`, `sha256sum`, `jq` and `gh` is still taken from GitHub's documentation, not observed. Step 4 above remains the real test.

## Maps to Transition and Configuration Management

[Transition](../phases/lifecycle/transition.md) cuts the release, and [Configuration Management](../phases/cross-cutting/configuration-management.md) makes a tag the release and git the audit trail. This workflow makes the SVD part of the release event itself (NIST SP 800-53 CM-3: the change record is produced by the act of releasing, not written up afterwards), and keeps the generated document out of the history it describes.
