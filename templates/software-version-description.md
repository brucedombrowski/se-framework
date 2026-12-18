# Pattern: Software Version Description generated from the repo, baselined on what the recipient has installed

## Problem

MIL-STD-498 5.12.2 and 5.13.3 ask for a Software Version Description (SVD, Data Item Description DI-IPSC-81442) for each site the software is delivered to: what is in this version, what changed, how to install it, what is known to be wrong. Written by hand it fails in two ways.

1. **It goes stale.** The file inventory, the checksums and the change list are all facts about one commit. A hand-maintained copy is wrong after the next merge, and nobody finds out until a recipient compares a checksum.
2. **Section 3.3 answers the wrong question.** "Changes installed" is written for a recipient, and releases outnumber installations. A site on 1.0 receiving 1.4 needs everything from 1.0 to 1.4, including the 1.1, 1.2 and 1.3 releases it never installed. An SVD that lists "changes since our last tag" tells that site about 1.3 to 1.4 and silently omits the rest.

The second failure is the worse one, because the document looks complete.

## Solution

[`scripts/svd.sh`](../scripts/svd.sh) generates the whole document from the repository at one commit, and takes the baseline for section 3.3 as an argument.

```sh
scripts/svd.sh                  # baseline = our previous tag
scripts/svd.sh --from v1.0.0    # baseline = what the recipient has installed
scripts/svd.sh --site north-depot   # the same, looked up in deployments.toml
```

With `--from`, section 3.3 covers `v1.0.0..HEAD` and names the releases in between as skipped, so the recipient can see that their changes are included:

```markdown
### 3.3 Changes installed

This section spans from **v1.0.0 (installed at the recipient)** to the version described
in 1.1. Everything listed here is new to a recipient on v1.0.0.

Releases made between the two that were **not** installed at the
recipient, whose changes are therefore included below:

| Skipped release | Date |
|---|---|
| v1.1.0 | 2026-01-03 |
| v1.2.0 | 2026-01-04 |
| v1.3.0 | 2026-01-05 |
```

(Values from the synthetic repository that `scripts/svd-test.sh` builds.)

### The installed version, by site

`--from` relies on someone remembering what each site has. `--site <name>` takes it from a committed `deployments.toml` at the repository root instead, so the record is versioned, reviewed, and the same for everyone who generates the document:

```toml
[sites]
north-depot = "v1.0.0"    # three releases behind
east-annex  = "v1.3.0"
west-lab    = "v1.4.0"
```

(Synthetic sites; the full example is [`deployments.example.toml`](deployments.example.toml).)

`scripts/svd.sh --site north-depot` then produces the document `--from v1.0.0` would, with the site named in the baseline: `v1.0.0 (installed at site north-depot, per deployments.toml)`. The default output is `build/svd/SVD-north-depot-v1.0.0-to-<version>-<commit>.md`. `--deployments <file>` names a different committed file.

The file is read from the build commit like every other input, so an uncommitted edit to it is not used. The script parses a small subset of TOML in portable shell and awk, with no TOML library:

- one `[sites]` table, each line `name = "ref"`;
- `name` is a bare key (letters, digits, `-`, `_`);
- `ref` is a tag or commit id in double quotes, on one line, with no `\` escapes;
- `#` comments (full-line or trailing) and blank lines;
- any other table is skipped, so the file can hold more than svd.sh reads.

Anything else inside `[sites]` (quoted or dotted keys, `'literal'` strings, inline tables, `[sites.<name>]` subtables, a site listed twice) stops the run with the line number. So do an unknown site (the message lists the known ones), a missing or uncommitted file, `--site` together with `--from`, and a recorded version that is not a known ref or not an ancestor of HEAD.

### Where each section comes from

| DI-IPSC-81442 section | Drawn from |
|---|---|
| 1.1 Identification | `--name`; the tag at HEAD, else `git describe`; `git rev-parse HEAD` |
| 1.2 System overview | `docs/svd/overview.md` |
| 2 Referenced documents | fixed: the standard and the DID; the SBOM when there is one |
| 3.1 Inventory of materials released | the commit, the SBOM with its SHA-256, this document; then `docs/svd/materials.md` |
| 3.2 Inventory of software contents | `git ls-tree -r` with the SHA-256 of each committed file; every component in the CycloneDX SBOM with its licence |
| 3.3 Changes installed | `git log <baseline>..HEAD`; skipped releases from `git tag --merged HEAD --no-merged <baseline>`; the baseline from `--from`, or from `deployments.toml` with `--site` |
| 3.4 Adaptation data | `docs/svd/adaptation.md` |
| 3.5 Related documents | `docs/svd/related.md` |
| 3.6 Installation instructions | `docs/svd/installation.md` |
| 3.7 Possible problems and known errors | `docs/svd/known-problems.md` |
| 4 Notes | `docs/svd/notes.md` |

Everything is read from the commit, never from the working tree or the clock: files through `git show <commit>:<path>`, dates from the commit. The same commit and arguments give the same bytes on any clone, which is what lets a recipient or an auditor regenerate the document and compare.

### The prose sections

Some sections cannot be derived: how to install, what the adaptation data is, what is known to be broken. Those are short Markdown fragments committed under `docs/svd/`, so they are versioned and reviewed with the code they describe, and included verbatim.

A fragment that does not exist is reported as exactly that:

```markdown
### 3.4 Adaptation data

Not recorded: `docs/svd/adaptation.md` does not exist at the build commit.
```

The generator never writes "None" for a prose section on its own. (It does say "none: first release" and "None: the baseline is the build commit" for the baseline and the change list, which it derives from git.) "No adaptation data" is a claim about the software, and a person has to make it by committing a file that says `None.` and why. A missing record is not a record of absence.

Where a section can be derived from something the project already enforces, generate the fragment instead of typing it. The project this was extracted from builds 3.7 from the accepted-advisory list in its dependency policy file, so the SVD's known problems and the CI gate cannot disagree.

## Rules to hold the line

1. **The SVD is a build output. Do not commit it.** It names its own commit, so committing it creates a new commit that the document does not describe. Write it under `build/svd/` (the default), ignore that directory, have CI upload it, and attach it to the release.
2. **The baseline is the recipient's installed version, not your last tag.** Use the default only when the recipient really is on the previous release. If you do not know what a site has installed, find out; do not guess.
3. **A bad baseline must fail.** `--from`, and the version `--site` finds, are checked with `git merge-base --is-ancestor`. A mistyped ref that happens to resolve, or a tag from an unmerged branch, would otherwise give a plausible document with the wrong change list.
4. **A shallow checkout must fail.** CI checkouts default to depth 1, with no tags and no history, which yields "first release, one change". The script refuses to run; give the release job the full history (GitHub Actions: `fetch-depth: 0`).
5. **A release is a tag.** Skipped releases are found by tag, so an untagged delivery is invisible to every later SVD.
6. **`deployments.toml` records what is installed, not what was sent.** Change a site's line when the site confirms the installation. A line updated at delivery makes the next SVD omit a release the site never installed, which is the failure this pattern exists to prevent.

## What goes wrong if you don't have this

- A recipient several releases behind gets a change list that omits most of what they are about to install, and their impact assessment is done against it.
- Checksums in the delivered document do not match the delivered files, and the discrepancy is found during installation at the site.
- The SVD is skipped or written late because it is tedious, and it is the one document the receiving configuration board reads.
- "Adaptation data: None" is carried forward from a template long after the software grew a configuration file.

## Files in this template

- `software-version-description.md` (this doc)
- [`scripts/svd.sh`](../scripts/svd.sh), the generator. Needs bash 3.2+, git, and `sha256sum` or `shasum`; `jq` only when the commit has an SBOM.
- [`scripts/svd-test.sh`](../scripts/svd-test.sh), which builds a synthetic repository with five releases and checks the baselines, the site lookup, the validation and byte-for-byte reproducibility.
- [`deployments.example.toml`](deployments.example.toml), a synthetic site-to-installed-version record for `--site`.

When adopting in a new project:
1. Copy `scripts/svd.sh`. It describes whichever repository it is run in.
2. Add `build/svd/` to `.gitignore`.
3. Write the fragments under `docs/svd/`. Start with `installation.md` and `known-problems.md`; a section whose fragment is missing says so in the output, so the gaps are visible.
4. If the project has a CycloneDX SBOM, commit it as `sbom.cdx.json` or pass `--sbom`.
5. In the release job, check out the full history and run `scripts/svd.sh`. Attach the result to the release. [`svd-release-workflow.md`](svd-release-workflow.md) is that job for GitHub Actions.
6. For a delivery to a site that is behind, run it again with `--from <their version>` and send that document instead.
7. With more than a couple of sites, copy `deployments.example.toml` to `deployments.toml` at the repository root, record each site's installed version, commit it, and use `--site <name>` in place of `--from`.

## Maps to Transition and Configuration Management

[Transition](../phases/lifecycle/transition.md) delivers the release, and [Configuration Management](../phases/cross-cutting/configuration-management.md) makes git the audit trail and a tag the release. The SVD is that trail rendered for one recipient: the tags decide which releases they skipped, and the commit log between two of them is the change record (NIST SP 800-53 CM-3) for exactly the span being installed. Pairs with [synthetic fixtures](synthetic-fixtures-for-cui-projects.md): the generator publishes commit subjects and file names, so those have to be clean before an SVD leaves the building.
