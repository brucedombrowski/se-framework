# Checklist: script review

What a review of the scripts and their tests checks, how, and which parts a
command does for you. Start the next script review here, and update this file
when it ends.

- **Last run:** 2026-11-22, [record](../2026-11-22-scripts.md) (#117).
- **Scope:** everything under `scripts/`, every `*-test.sh`,
  `templates/corpus/*/build.sh`, `templates/requirements-viewer-smoke-test.py`,
  the shell, YAML and TOML snippets embedded in `templates/*.md`,
  `.github/workflows/`, and the PowerShell under `case-studies/`.

## 1. Run the automated checks first

```sh
scripts/review-checks.sh            # everything; exit 0 = pass
scripts/review-checks.sh --list     # what each check does
scripts/review-checks.sh links      # one check
scripts/review-checks.sh --strict   # a check skipped for a missing tool fails
```

Run it on macOS (`/bin/bash` is 3.2, the tools are BSD) and in a Linux
container. The container run used for the last review:

```sh
podman run --rm -v "$PWD":/src:ro docker.io/library/ubuntu:24.04 bash -c '
  apt-get update -qq && apt-get install -y -qq jq git python3 python3-yaml shellcheck curl >/dev/null
  cp -R /src /work && rm -rf /work/.git && cd /work && scripts/review-checks.sh'
```

To run the Python-backed suites on the Python an unmodified Mac has, put
`/usr/bin/python3` (3.9) first on `PATH` and run `scripts/clause-hash-test.sh`,
`corpus-test.sh` and `extract-gguf-test.sh`.

| Check | Finding class it holds | Needs |
|---|---|---|
| `tests` | Any behaviour a `scripts/*-test.sh` asserts. Among them `bootstrap-usb-test.sh` (the PowerShell, under `pwsh`; skipped without it) and `snippets-test.sh` (the charter job and the `sbom.sh` arguments, extracted from their templates) | bash; `jq`, `git`, `python3` for some suites; `pwsh` for one |
| `shell` | shellcheck warnings and errors in scripts, in fenced whole scripts and in workflow `run:` steps. A read loop that drops a last line with no newline. Usage text cut out by line number. A script with no usage or exit codes in its header. A script no test mentions | `shellcheck` for the first part |
| `python` | A `.py` file that does not parse; syntax newer than Python 3.9 under `scripts/` | `python3` |
| `pwsh` | A `.ps1` file that does not parse | `pwsh` |
| `yaml` | A workflow or a fenced `yaml` block that does not parse | PyYAML |
| `json` | A `.json` file or a fenced `json` block that does not parse | `python3` |
| `links` | A relative link to a file that is not there, or to a heading that is not there | `python3` |
| `generated` | A committed `VER-*.md` or `RISK-*.md` that differs from a fresh run | `jq` |
| `viewer` | The requirements viewer failing in a real browser; the test leaving its fixture behind | Playwright and Chromium |
| `pins` | Two different refs for one GitHub Action | `python3` |

**The ratchet.** A check that passes on `main` and fails on a branch is a
regression: fix it before merging. When a review finds a new class of
problem that a command can find, add the check to `scripts/review-lint.py`
(or a new test to the script's `*-test.sh`), add a seeded defect for it to
`scripts/review-checks-test.sh`, and add a row above.

## 2. Then read: what still needs a person

For each script, in this order. Tick each line in the review record.

**Against its documents**

- [ ] Read the header: usage, exit codes, requirements. Read the code. Note
      every place where they differ.
- [ ] Find every document that describes the script
      (`grep -rn 'name.sh' --include='*.md' .`) and check each sentence against
      the code: flags, file names, exit codes, output format, what it refuses.
- [ ] For a snippet embedded in a template: is its "verification status" still
      true of the text as it stands? Has the text changed since it was run?

**Hostile input.** Try each, and compare the exit code with the documented one.

- [ ] A flag after the positional arguments; an unknown flag; a flag with no value.
- [ ] A path with a space; a path that starts with `-`; a path that does not
      exist; a directory where a file is expected.
- [ ] An empty file; a file that is not the expected format; the right format
      with a wrong type inside (a string where a list is expected).
- [ ] A last line with no newline; CRLF line ends; a byte order mark.
- [ ] Non-ASCII text, run under `LC_ALL=C`.
- [ ] A value that reaches a file name or another command (`document_id`, a tag
      name, a site name, a model name): `/`, `..`, a leading `-`, a newline, `|`
      and a backtick where the value lands in a Markdown table.
- [ ] Anything that deletes or overwrites: what exactly, and can the argument
      point at something else?

**Exit codes**

- [ ] List every exit path. Does a crash (a `jq` error, a Python traceback)
      exit with a code that the documents give another meaning? Exit 1 means
      "drift" or "defect" in every script here, so a crash must not exit 1.
- [ ] With `set -e`: which commands can fail without stopping the script
      (the left side of `&&`, a command in a pipeline, `$(...)` in an argument)?

**Portability**

- [ ] bash 3.2: no associative arrays, no `mapfile`, no `${var,,}`, empty
      arrays under `set -u`.
- [ ] BSD and GNU differences: `sed -i`, `grep -P`, `date`, `stat`, `cp` flags,
      `sha256sum` or `shasum`, `mktemp`.
- [ ] Python: runs on 3.9? Any standard-library call newer than that? (The
      `python` check finds syntax, not library calls. S-04 in the 2026-11-22
      record was a library call.)

**Tests**

- [ ] For each claim in the header and the documents: which test fails if the
      claim stops being true? Break the code to check, if in doubt. List the
      claims with no such test in the record's "Untested claims" section.
- [ ] Does a failing case inside a subshell or a pipeline still count? (A
      counter incremented in a subshell is lost.)
- [ ] Is every fixture synthetic? No real names, documents, keys or data.

**PowerShell** (`scripts/bootstrap-usb-test.sh` runs the shared functions and
both scripts under `pwsh` on a synthetic kit. Everything that exists only on
Windows is still by reading: Windows PowerShell 5.1, the administrator test,
Authenticode, the installer run)

- [ ] Each hash that is compared: where does the expected value come from, and
      is that source itself checked?
- [ ] The registers in `bootstrap.ps1` and `start-llama-server.ps1` agree with
      each other and with `LLAMA-CPP-RUNTIME.md`.
- [ ] The chat template's SHA-256 matches the committed file
      (`shasum -a 256 …/runtime/*.jinja`).

**Workflows and action pins**

- [ ] Each `uses:` is the current major
      (`gh api repos/OWNER/ACTION/releases/latest -q .tag_name`).
- [ ] No `${{ … }}` inside a `run:` block; values reach the script through `env:`.
- [ ] `permissions:` is the narrowest that works.

## 3. Open from the last review

The judgment calls of the [2026-11-22 record](../2026-11-22-scripts.md#6-judgment-calls-for-the-owner),
J-01 to J-19, are all applied (#117); each status line names its test. Still
open from that record:

- its [untested claims](../2026-11-22-scripts.md#9-untested-claims);
- **J-07 and J-08 on a machine with `cargo` and GNU `grep`**: the `sbom.sh`
  usage error was never run with `cargo`, and the charter job's new exit-status
  check ran on macOS only;
- **J-04**: the installer register in `bootstrap.ps1` ships empty. Check that
  a real kit fills it;
- **J-16**: nothing has run on Windows.
