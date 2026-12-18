#!/usr/bin/env bash
# Tests for scripts/review-checks.sh and scripts/review-lint.py. Builds a
# small synthetic tree in a temp directory, checks that a clean tree passes,
# then seeds one defect of each class and checks that the right check, and
# only that one, reports it.
#
# Usage:  scripts/review-checks-test.sh        (exit 0 = all passed)
#
# Checks whose tool is not installed (shellcheck, pwsh, PyYAML) are skipped
# here as they are in review-checks.sh, and the skip is reported.

set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
checks="$here/review-checks.sh"
lint="$here/review-lint.py"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work" || exit 2

fails=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fails=$((fails + 1)); }
expect() {
  local desc="$1" want="$2" got; shift 2
  "$@" >"$work/out.txt" 2>&1; got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc"; else bad "$desc (exit $got, wanted $want)"; cat "$work/out.txt"; fi
}
has()   { if grep -qF -- "$2" "$work/out.txt"; then ok "$1"; else bad "$1 (missing: $2)"; cat "$work/out.txt"; fi; }
lacks() { if grep -qF -- "$2" "$work/out.txt"; then bad "$1 (unexpected: $2)"; cat "$work/out.txt"; else ok "$1"; fi; }
have()  { command -v "$1" >/dev/null 2>&1; }

# --- a clean synthetic tree --------------------------------------------------
# fresh: (re)build the tree at $work/tree. The fence is written as $F so this
# file does not itself hold a fenced block.
F='```'
fresh() {
  rm -rf "$work/tree"
  mkdir -p "$work/tree/scripts" "$work/tree/docs/sub" "$work/tree/.github/workflows"
  cd "$work/tree" || exit 2
  cat >README.md <<EOF
# Sample Project

See [the guide](docs/guide.md), [its setup section](docs/guide.md#set-up-the-thing),
[a folder](docs/sub/), [this page](#sample-project) and <https://example.com/>.
An [external link](https://example.com/missing.md#nowhere) is not fetched.
Inline code is not a link: \`[x](missing.md)\`.

${F}sh
# a fragment, not a whole script, is not linted: \$(
${F}

${F}bash
#!/usr/bin/env bash
set -euo pipefail
echo "a whole script in a fence"
${F}

${F}yaml
jobs:
  build:
    steps:
      - uses: actions/checkout@v7
      - run: |
          for f in docs/*.md; do
            echo "\$f"
          done
${F}

${F}json
"member": {"of": "an object"}
${F}
EOF
  cat >docs/guide.md <<EOF
# Guide

## Set up the thing

Back to [the top](../README.md#sample-project). A [note](sub/note.md).

## Set up the thing

The second heading of that name is [here](#set-up-the-thing-1).
<a id="explicit"></a>An [explicit anchor](#explicit).

${F}
[not a link](nowhere.md) inside a fence
${F}
EOF
  echo "# Note" >docs/sub/note.md
  echo '{"ok": true}' >docs/data.json
  cat >scripts/tool.sh <<'EOF'
#!/usr/bin/env bash
# A sample tool.
#
# Usage:  scripts/tool.sh FILE
# Exit:   0 ok, 2 usage.
set -euo pipefail
[ $# -eq 1 ] || exit 2
while IFS= read -r line || [ -n "$line" ]; do
  echo "$line"
done <"$1"
EOF
  cat >scripts/tool-test.sh <<'EOF'
#!/usr/bin/env bash
# Tests for scripts/tool.sh.
echo "all passed"
EOF
  cat >scripts/helper.py <<'EOF'
#!/usr/bin/env python3
"""A sample helper, covered by tool-test.sh.

Usage: helper.py. Exit: 0 always.
"""
print("ok")
EOF
  # tool-test.sh has to mention helper.py for the "has a test" rule
  echo '# also covers scripts/helper.py' >>scripts/tool-test.sh
  cat >scripts/setup.ps1 <<'EOF'
param([string]$Name = 'x')
Write-Output "hello $Name"
EOF
  cat >.github/workflows/ci.yml <<'EOF'
name: CI
on: [push]
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - run: scripts/tool-test.sh
EOF
  cd "$work" || exit 2
}
run() { "$checks" --root "$work/tree" "$@"; }

echo "# a clean tree passes every check"
fresh
expect "all checks: exit 0" 0 run
has "says so" "all review checks passed"
for c in tests shell python pwsh yaml json links generated viewer sensitivity pins; do has "ran $c" "== $c"; done
for c in keywords records policy fixtures; do has "ran $c" "== $c"; done
for c in method getting-started; do has "ran $c" "== $c"; done
has "method has nothing to check in a tree with no phases/README.md" "nothing to check: no phases/README.md"
has "getting-started has nothing to check in a tree with no such section" "nothing to check: no Getting Started section"
lacks "nothing failed" "FAILED"
expect "--list prints the checks and exits 0" 0 "$checks" --list
has "with what each one does" "links     review-lint.py links"
expect "an unknown check exits 2" 2 run nonsense
expect "an unknown option exits 2" 2 run --nonsense
expect "--help exits 0 with the usage (J-09)" 0 "$checks" --help
"$checks" --help >"$work/help.out" 2>"$work/help.err"
if [ -s "$work/help.out" ] && [ ! -s "$work/help.err" ]; then ok "--help prints on stdout, nothing on stderr"; else bad "--help: stdout/stderr"; fi
"$checks" --root >"$work/usage.out" 2>"$work/usage.err"; code=$?
if [ "$code" -eq 2 ] && [ ! -s "$work/usage.out" ] && grep -q '^Usage:' "$work/usage.err"; then ok "a usage error still exits 2, with the usage on stderr"; else bad "usage error: exit $code"; fi
"$checks" --help >"$work/out.txt" 2>&1
has "usage" "Usage:  scripts/review-checks.sh"
expect "--root that does not exist exits 2" 2 "$checks" --root "$work/absent"
expect "one named check runs alone" 0 run links
lacks "the others do not run" "== tests"

echo "# links"
fresh; echo "See [gone](docs/gone.md)." >>tree/README.md
expect "a link to a file that does not exist fails" 1 run links
has "names file, line and target" "README.md:32: link target does not exist: docs/gone.md"
fresh; echo "See [gone](docs/guide.md#no-such-heading)." >>tree/README.md
expect "a link to an anchor that does not exist fails" 1 run links
has "names the anchor and the file" "no heading for #no-such-heading in docs/guide.md"
fresh; echo "See [out](../../outside.md)." >>tree/docs/guide.md
expect "a link that leaves the repository fails" 1 run links
has "says so" "link leaves the repository"
fresh; echo "See [gone](#not-here)." >>tree/docs/sub/note.md
expect "an anchor missing from the same file fails" 1 run links
fresh; printf '![shot](docs/shot.png)\n' >>tree/README.md
expect "a missing image fails" 1 run links
fresh; echo "See [a space](docs/a%20b.md)." >>tree/README.md; echo "# S" >"tree/docs/a b.md"
expect "a percent-encoded path resolves" 0 run links
fresh; echo "See [gone](docs/gone.md)." >>tree/README.md
expect "the other checks do not report a broken link" 0 run shell python json pins

echo "# shell: review-lint.py"
fresh; sed 's/ || \[ -n "\$line" \]//' tree/scripts/tool.sh >tree/scripts/t && mv tree/scripts/t tree/scripts/tool.sh
expect "a file-fed read loop without the last-line guard fails" 1 run shell
has "names the loop" "scripts/tool.sh:8: \`while read\` loop fed from a file"
fresh; printf 'while IFS= read -r x; do echo "$x"; done <<<"$1"\nprintf "a\\n" | while read -r y; do echo "$y"; done\n' >>tree/scripts/tool.sh
expect "a loop fed from a here-string or a pipe is not reported" 0 run shell
fresh; printf 'usage() { sed -n %s "$0"; }\n' "'4,5p'" >>tree/scripts/tool.sh
expect "usage text cut out by line number fails" 1 run shell
has "says why" "usage text is cut out by line number"
fresh; sed '/Exit:/d' tree/scripts/tool.sh >tree/scripts/t && mv tree/scripts/t tree/scripts/tool.sh
expect "a script with no exit codes in its header fails" 1 run shell
has "says so" "scripts/tool.sh:1: the header does not say what the exit codes mean"
fresh; printf '#!/usr/bin/env bash\n# Usage: scripts/orphan.sh\n# Exit: 0.\ntrue\n' >tree/scripts/orphan.sh
expect "a script that no test mentions fails" 1 run shell
has "says so" "scripts/orphan.sh:1: no scripts/*-test.sh mentions this script"

echo "# shell: shellcheck"
if have shellcheck; then
  fresh; printf 'rm -rf $1/*\nfor f in $(ls); do echo $f; done\n[ $# -eq 1 ] && exit\ncd /nonexistent\n' >>tree/scripts/tool.sh
  expect "a shellcheck warning in a script fails" 1 run shell
  has "with the code" "SC2045"
  fresh; printf '\n%sbash\n#!/bin/bash\ncd /nonexistent\nls\n%s\n' "$F" "$F" >>tree/README.md
  expect "a shellcheck warning in a fenced script fails" 1 run shell
  has "names the document and the line of the block" "README.md.L34.bash"
  fresh; printf '      - run: |\n          cd /nonexistent\n          ls\n' >>tree/.github/workflows/ci.yml
  expect "a shellcheck warning in a workflow run: step fails" 1 run shell
  has "names the workflow" ".github__workflows__ci.yml.L10.run.sh"
  fresh; printf '      - run: echo "${{ github.ref }}"\n' >>tree/.github/workflows/ci.yml
  expect "a workflow expression in a run: step is not a shell error" 0 run shell
else
  echo "skip - shellcheck not installed"
  fresh; expect "without shellcheck the shell check is skipped, not passed: --strict fails" 1 run --strict shell
fi

echo "# python"
fresh; printf 'def broken(:\n' >>tree/scripts/helper.py
expect "a syntax error fails" 1 run python
has "names the file" "scripts/helper.py:"
fresh; printf 'match x:\n    case 1:\n        pass\n' >>tree/scripts/helper.py
expect "syntax newer than Python 3.9 under scripts/ fails" 1 run python
has "says which version" "(as Python 3.9)"
if python3 -c 'import sys; sys.exit(sys.version_info < (3, 10))'; then
  fresh; mkdir tree/tools; printf 'x = 1\nmatch x:\n    case 1:\n        pass\n' >tree/tools/new.py
  expect "the same syntax outside scripts/ passes" 0 run python
else
  echo "skip - this python3 is older than 3.10, so it cannot parse the newer syntax at all"
fi

echo "# pwsh"
if have pwsh; then
  fresh; printf 'if ($x { Write-Output "unclosed"\n' >>tree/scripts/setup.ps1
  expect "a PowerShell parse error fails" 1 run pwsh
  has "names the file" "scripts/setup.ps1:"
else
  echo "skip - pwsh not installed"
  fresh; expect "without pwsh the check is skipped: exit 0, and 1 under --strict" 0 run pwsh
  has "and says it was skipped" "skipped (tool missing): pwsh"
  expect "--strict counts the skip" 1 run --strict pwsh
fi

echo "# yaml"
if python3 -c 'import yaml' >/dev/null 2>&1; then
  fresh; printf 'jobs:\n  a: [unclosed\n' >tree/.github/workflows/bad.yml
  expect "a workflow that does not parse fails" 1 run yaml
  has "names the file" ".github/workflows/bad.yml:"
  fresh; printf '\n%syaml\nkey: [unclosed\n%s\n' "$F" "$F" >>tree/docs/guide.md
  expect "a fenced yaml block that does not parse fails" 1 run yaml
  has "names the document" "docs__guide.md.L"
else
  echo "skip - PyYAML not installed"
fi

echo "# json"
fresh; echo '{"ok": true,}' >tree/docs/data.json
expect "a .json file that does not parse fails" 1 run json
has "names the file" "docs/data.json:"
fresh; printf '\n%sjson\n{"a": 1 "b": 2}\n%s\n' "$F" "$F" >>tree/docs/guide.md
expect "a fenced json block that does not parse fails" 1 run json

echo "# pins"
fresh; sed 's/checkout@v7/checkout@v4/' tree/.github/workflows/ci.yml >tree/t && mv tree/t tree/.github/workflows/ci.yml
expect "two refs for one action fail the run (J-06: pins is no longer advisory)" 1 run pins
has "the odd one out is named" ".github/workflows/ci.yml:7: actions/checkout@v4, where 1 other use(s) say @v7"
has "as a failure" "FAILED: pins"
lacks "not as advisory" "advisory"
expect "and fail a run of every check" 1 run
has "by name" "FAILED: pins"
expect "review-lint.py pins itself exits 1" 1 "$lint" pins --root "$work/tree"

echo "# tests"
fresh; printf '#!/usr/bin/env bash\necho "FAIL - seeded"\necho "1 failed"\nexit 1\n' >tree/scripts/broken-test.sh
expect "a failing test suite fails the run" 1 run tests
has "names the suite" "FAIL  scripts/broken-test.sh"
has "and still reports the suite that passed" "pass  scripts/tool-test.sh: all passed"
fresh; rm tree/scripts/tool-test.sh
expect "a tree with no test suite fails" 1 run tests

echo "# generated"
if have jq; then
  fresh
  cp "$here/ver.sh" "$here/risk.sh" tree/scripts/
  echo 'the anchor line' >tree/docs/anchored.txt
  cat >tree/docs/REQ-2026-001.json <<'EOF'
{"document_id": "REQ-2026-001", "version": "1.0", "categories": [{"requirements": [
  {"id": "REQ-1.1", "standard": "S", "section": "1", "priority": "mandatory", "verification": "test",
   "evidence": [{"file": "docs/anchored.txt", "pattern": "the anchor line"}]}]}]}
EOF
  cat >tree/docs/RISK-2026-001.json <<'EOF'
{"document_id": "RISK-2026-001", "title": "Synthetic", "version": "1.0", "risks": []}
EOF
  (cd tree && scripts/ver.sh docs/REQ-2026-001.json && scripts/risk.sh docs/RISK-2026-001.json docs/REQ-2026-001.json) >/dev/null 2>&1
  expect "fresh generated files pass" 0 run generated
  { echo 'a new first line'; cat tree/docs/anchored.txt; } >tree/t && mv tree/t tree/docs/anchored.txt
  expect "a stale verification matrix fails" 1 run generated
  has "with ver.sh's message" "is stale"
  (cd tree && scripts/ver.sh docs/REQ-2026-001.json) >/dev/null 2>&1
  echo "edited by hand" >>tree/docs/RISK-2026-001.md
  expect "a risk view edited by hand fails" 1 run generated
else
  echo "skip - jq not installed"
fi

echo "# sensitivity"
# The seeded values are invented and written in two pieces, so that this file
# holds nothing sensitivity-check.py reports.
mkdir -p "$work/nohome"   # an empty HOME: the real default pattern file is never read
printf 'employer\t%s\n' "Acme""Rocketry" >"$work/patterns"
fresh
expect "a clean tree with a pattern file passes" 0 env SENSITIVITY_PATTERNS="$work/patterns" "$checks" --root "$work/tree" sensitivity
lacks "and is not skipped" "skipped"
expect "with no pattern file the generic rules run and the check is skipped" 0 env -u SENSITIVITY_PATTERNS HOME="$work/nohome" "$checks" --root "$work/tree" sensitivity
has "says what was skipped" "skipped: the private patterns"
expect "--strict counts that skip" 1 env -u SENSITIVITY_PATTERNS HOME="$work/nohome" "$checks" --root "$work/tree" --strict sensitivity
fresh; printf 'Built in /Us%s/jsmith/work.\n' "ers" >>tree/README.md
expect "a home path fails the sensitivity check" 1 env HOME="$work/nohome" "$checks" --root "$work/tree" sensitivity
has "names file, line and rule" "README.md:"
has "the rule" "[home-path]"
lacks "and not the text" "jsmith"
fresh; printf 'For %s.\n' "Acme""Rocketry" >>tree/docs/guide.md
expect "a private pattern fails it" 1 env SENSITIVITY_PATTERNS="$work/patterns" "$checks" --root "$work/tree" sensitivity
has "by label" "[employer]"
expect "and only that check" 0 env SENSITIVITY_PATTERNS="$work/patterns" "$checks" --root "$work/tree" links

# --- Dogfood checks (2026-11-22 review, #120) --------------------------------
# Seeded values that the fixtures check would report in this file itself (an
# address, a mailbox, a MAC) are put together by printf from two halves.

echo "# keywords: BCP 14 casing"
phase() { mkdir -p tree/phases; printf '# Stage\n\n%s\n' "$1" >tree/phases/stage.md; }
reqdoc() {  # reqdoc TEXT PRIORITY [CONVENTION]
  printf '{"document_id": "REQ-2026-009", "keyword_convention": "%s", "categories": [{"requirements": [\n  {"id": "REQ-1.1", "text": "%s", "priority": "%s", "verification": "test"}]}]}\n' \
    "${3-BCP 14 (RFC 2119 + RFC 8174)}" "$1" "$2" >tree/docs/reqs.json
}
fresh; phase 'The tool must run. The agent SHALL log.'
expect "a lowercase must in phases/ fails" 1 run keywords
has "names file, line and word" "phases/stage.md:3: \"must\" in normative text is not in ALL CAPS"
fresh; phase 'Each agent Shall log.'
expect "a mixed-case Shall fails too" 1 run keywords
fresh; phase 'The tool MUST run and SHALL NOT stop. Type `must` in code. RFC 2119 says "shall" is a keyword. It may, and it should.'
printf '\n%s\nit must not count inside a fence\n%s\n' "$F" "$F" >>tree/phases/stage.md
echo 'A template must not be checked: it is not under phases/.' >>tree/docs/guide.md
expect "ALL CAPS, code, a quotation, a fence, lowercase may and should, and text outside phases/ pass" 0 run keywords
fresh; phase 'The tool must run.'
expect "the other checks do not report a keyword" 0 run links records policy fixtures
fresh; reqdoc 'The system SHALL log every write.' mandatory
expect "a requirement with its keyword in ALL CAPS passes" 0 run keywords
fresh; reqdoc 'The system shall log every write.' mandatory
expect "a requirement whose only keyword is lowercase fails" 1 run keywords
has "names the document, the line and the id" "docs/reqs.json:2: REQ-1.1: \"shall\" in the requirement text is not in ALL CAPS"
has "and says no keyword is left" "REQ-1.1: the requirement text has no BCP 14 keyword in ALL CAPS"
fresh; reqdoc 'The system SHOULD log every write.' mandatory
expect "a priority that disagrees with the keyword fails" 1 run keywords
has "names both" "REQ-1.1: priority \"mandatory\" but the text says SHOULD"
fresh; reqdoc 'The system MAY log reads.' optional ''
expect "a requirements document with no keyword_convention fails" 1 run keywords
has "says so" "docs/reqs.json:1: no keyword_convention that names BCP 14"

echo "# records: memoranda, risk references, ids, usage reviews"
dm() {
  printf '# DM-2026-001: Pick one\n\n## Purpose\n\nWhy.\n\n## Options Considered\n\n1. One.\n2. Two.\n\n## Decision\n\nOne. It accepts RISK-1.\n\n## Rationale\n\nBecause.\n' >tree/docs/DM-2026-001.md
}
risk() {  # risk REFERENCE
  printf '{"document_id": "RISK-2026-009", "risks": [\n  {"id": "RISK-1", "response": "accept", "status": "open", "references": ["%s"]}]}\n' "$1" >tree/docs/RISK-2026-009.json
}
review() {  # review NAME HEADING-DATE WRITTEN
  mkdir -p tree/docs/usage-reviews
  printf '# Usage review: %s\n\n| | |\n|---|---|\n| **Written** | %s |\n| **Author** | Dev Lead |\n| **Period** | Since the start |\n| **Trigger** | Ten dispatches |\n\nText.\n' "$2" "$3" >"tree/docs/usage-reviews/$1"
}
fresh; dm; risk docs/DM-2026-001.md; review 2026-01-10.md 2026-01-10 2026-01-10T12:00:00Z
expect "a memorandum, a register that cites it and a usage review pass" 0 run records
fresh; dm; risk docs/DM-2026-007.md
expect "a risk that cites a memorandum that is not there fails" 1 run records
has "names the risk and the file" "docs/RISK-2026-009.json:2: RISK-1: cites docs/DM-2026-007.md, which is not in the repository"
fresh; dm; risk '#12'
expect "an accepted risk that cites no memorandum file fails" 1 run records
has "says so" "RISK-1: accepted, but cites no decision memorandum file"
fresh; dm; risk docs/DM-2026-001.md; sed 's/RISK-1/the risk/' tree/docs/DM-2026-001.md >tree/t && mv tree/t tree/docs/DM-2026-001.md
expect "a memorandum that does not name the accepted risk back fails" 1 run records
has "says so" "accepted under docs/DM-2026-001.md, which does not name RISK-1 back"
fresh; dm; sed '/^## Rationale/,$d' tree/docs/DM-2026-001.md >tree/t && mv tree/t tree/docs/DM-2026-001.md
expect "a memorandum with no Rationale section fails" 1 run records
has "names the section" "docs/DM-2026-001.md:1: no \"## Rationale\" section"
fresh; dm; sed '/^2\. Two/d' tree/docs/DM-2026-001.md >tree/t && mv tree/t tree/docs/DM-2026-001.md
expect "a memorandum with one option fails" 1 run records
has "says so" "docs/DM-2026-001.md:7: fewer than two options considered"
fresh; dm; sed '1s/.*/# Pick one/' tree/docs/DM-2026-001.md >tree/t && mv tree/t tree/docs/DM-2026-001.md
expect "a memorandum whose heading lacks its id fails" 1 run records
fresh; review 2026-01-10.md 2026-01-10 '2026-01-10 12:00'
expect "a usage review whose Written is not a UTC time fails" 1 run records
has "gives the form" "docs/usage-reviews/2026-01-10.md:5: Written is not a UTC time in the form"
fresh; review 2026-01-10.md 2026-01-10 2026-01-11T00:10:00Z
expect "a usage review named for another day than it was written fails" 1 run records
fresh; review 2026-01-10.md 2026-01-09 2026-01-10T12:00:00Z
expect "a usage review whose heading has another date fails" 1 run records
fresh; review 2026-01-10.md 2026-01-10 2026-01-10T12:00:00Z; sed '/Trigger/d' tree/docs/usage-reviews/2026-01-10.md >tree/t && mv tree/t tree/docs/usage-reviews/2026-01-10.md
expect "a usage review with no Trigger row fails" 1 run records
has "names the row" "the review's table has no **Trigger** row"
fresh; review january.md 2026-01-10 2026-01-10T12:00:00Z
expect "a usage review not named by date fails" 1 run records
if have git; then
  fresh
  printf '{"document_id": "REQ-2026-001", "categories": [{"requirements": [\n  {"id": "REQ-1.1", "text": "A SHALL."},\n  {"id": "REQ-1.2", "text": "B SHALL."}]}]}\n' >tree/docs/REQ-2026-001.json
  risk '#12'; sed 's/"accept"/"mitigate"/' tree/docs/RISK-2026-009.json >tree/t && mv tree/t tree/docs/RISK-2026-009.json
  (cd tree && git init -q . && git add . \
    && git -c user.name=Tester -c user.email=tester@example.com commit -q --no-gpg-sign -m baseline) >/dev/null 2>&1
  expect "ids that are all still there pass" 0 run records
  grep -v 'REQ-1.2' tree/docs/REQ-2026-001.json | sed 's/"A SHALL."},/"A SHALL."}]}]}/' >tree/t && mv tree/t tree/docs/REQ-2026-001.json
  expect "a requirement id that an earlier commit had and is now gone fails" 1 run records
  has "names the id" "docs/REQ-2026-001.json:1: REQ-1.2 was in this file at commit"
  (cd tree && git checkout -q docs/REQ-2026-001.json)
  sed 's/RISK-1/RISK-2/' tree/docs/RISK-2026-009.json >tree/t && mv tree/t tree/docs/RISK-2026-009.json
  expect "a risk id that was renumbered fails" 1 run records
  has "names the id" "docs/RISK-2026-009.json:1: RISK-1 was in this file at commit"
else
  echo "skip - git not installed"
fi

echo "# policy: values within their allowed range"
policy() {  # policy MODE AGENTS AT_WARNING
  printf '[pacing]\n# Allowed: "fast" | "slow".  set: direct\nmode = "%s"\n\n[capacity]\n# Allowed: integer 0-3.\nagents = %s\n\n# Allowed: integer 0-2, never above `agents`.\nagents_at_limit_warning = %s\n\n[backoff]\n# Allowed: integer 1-60.\nactive = 5\n# Allowed: integer from active to 240.\nidle = 30\n' \
    "$1" "$2" "$3" >tree/docs/loop-policy.toml
  printf '# Contract\n\nKeep at most `capacity.agents` agents; see `pacing.mode`, `backoff.*` and `scripts/tool.sh`.\n' >tree/docs/agent-contract.md
}
fresh; policy fast 2 2
expect "a policy file within its allowed values passes" 0 run policy
fresh; policy turbo 2 2
expect "a value that is not one of the allowed words fails" 1 run policy
has "names the knob and the choices" "docs/loop-policy.toml:3: pacing.mode = \"turbo\": not one of \"fast\" | \"slow\""
fresh; policy fast 4 2
expect "a number outside the allowed range fails" 1 run policy
has "gives the range" "capacity.agents = 4: outside the allowed range 0 to 3"
fresh; policy fast 1 2
expect "a value above the knob it may never exceed fails" 1 run policy
has "names both knobs" "capacity.agents_at_limit_warning = 2: above capacity.agents = 1"
fresh; policy fast 2 2; sed 's/^idle = 30/idle = 3/' tree/docs/loop-policy.toml >tree/t && mv tree/t tree/docs/loop-policy.toml
expect "a value below the knob that is its lower bound fails" 1 run policy
fresh; policy fast two 2
expect "a word where a number is allowed fails" 1 run policy
has "says so" "capacity.agents = two: not an integer"
fresh; policy fast 2 2; { printf '[first]\nloose = 1\n\n'; cat tree/docs/loop-policy.toml; } >tree/t && mv tree/t tree/docs/loop-policy.toml
expect "a knob with no Allowed comment fails" 1 run policy
has "says so" "first.loose = 1: no \"Allowed:\" comment above it"
fresh; policy fast 2 2; echo 'The cap is `capacity.workers`.' >>tree/docs/agent-contract.md
expect "a knob the contract names and the file lacks fails" 1 run policy
has "names it" "docs/agent-contract.md:4: names the knob capacity.workers, which docs/loop-policy.toml does not have"

echo "# fixtures: example values are reserved values"
fresh; echo 'Clause 4.3.1.1. Hosts 192.0.2.7, 198.51.100.20, 203.0.113.9, 127.0.0.1 and 0.0.0.0. Version 1.40.29.' >>tree/docs/guide.md
echo 'Write to a@example.com or b@host.invalid from 00:00:5E:00:53:1A; clone git@github.com:example/repo.git.' >>tree/docs/guide.md
expect "documentation addresses, a clause number, reserved domains and the documentation MAC pass" 0 run fixtures
fresh; printf 'The server is at %s.%s.\n' 10.20 30.40 >>tree/docs/guide.md
expect "an address outside the documentation ranges fails" 1 run fixtures
has "names file, line and address" "docs/guide.md:15: 10.20.30."
has "and says why" "is not a documentation address (RFC 5737"
fresh; printf 'Mail ops%s%s.\n' @ corp-mail.io >>tree/docs/guide.md
expect "a mailbox at a domain that is not reserved fails" 1 run fixtures
has "names the domain" "e-mail address at corp-mail.io"
fresh; printf 'Card %s:%s.\n' 3C:22:FB 11:22:33 >>tree/docs/guide.md
expect "a MAC address outside the documentation range fails" 1 run fixtures
has "says why" "is not in the documentation MAC range 00:00:5E:00:53:00 to FF"
fresh; printf 'The server is at %s.%s.\n' 10.20 30.40 >>tree/docs/guide.md
expect "the other checks do not report an address" 0 run links keywords records policy

echo "# method and getting-started: on a copy of this repository (#122)"
# The synthetic tree has no phases/ and no Getting Started section, so these two
# checks run on a copy of the real files. The seeded defects are the ones the
# review found by reading; consistency-check-test.sh and
# getting-started-check-test.sh hold the full set.
repo="$(dirname "$here")"
rm -rf "$work/real"; mkdir "$work/real"
if git -C "$repo" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  (cd "$repo" && git ls-files -z --cached --others --exclude-standard \
    | while IFS= read -r -d '' f; do [ -e "$f" ] && printf '%s\0' "$f"; done \
    | tar --null -T - -cf -) | tar -xf - -C "$work/real"
else
  (cd "$repo" && tar --exclude .git --exclude _site -cf - .) | tar -xf - -C "$work/real"
fi
real() { rm -rf "$work/real2"; cp -R "$work/real" "$work/real2"; }
real
expect "a copy of this repository passes method and getting-started" 0 "$checks" --root "$work/real2" method getting-started
has "method ran" "== method"
lacks "and the check is not skipped" "nothing to check"
real; printf '# Validation\n' >"$work/real2/phases/lifecycle/validation.md"
expect "a placeholder stage that gained a file fails method" 1 "$checks" --root "$work/real2" method
has "names it" "Validation is a placeholder, and phases/lifecycle/validation.md is its file"
has "as a failure" "FAILED: method"
real; python3 - "$work/real2/phases/lifecycle/verification.md" <<'EOF'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
open(p, "w", encoding="utf-8").write(s.replace("](requirements.md", "](#requirements-md"))
EOF
expect "paired stages that do not link each other fail method" 1 "$checks" --root "$work/real2" method
has "names the pairing" "Verification is paired with Requirements on the V"
real; sed 's/Empty cells, 12 of 96/Empty cells, 13 of 96/' "$work/real2/phases/README.md" >"$work/t" && mv "$work/t" "$work/real2/phases/README.md"
expect "a wrong count in the handbook cross-reference fails method" 1 "$checks" --root "$work/real2" method
real; sed 's|`./scripts/bootstrap-labels.sh owner/repo`|`./scripts/bootstrap-labels-all.sh owner/repo`|' "$work/real2/README.md" >"$work/t" && mv "$work/t" "$work/real2/README.md"
expect "a Getting Started command that does not run fails getting-started" 1 "$checks" --root "$work/real2" getting-started
has "names the command" "README: ./scripts/bootstrap-labels-all.sh owner/repo"
has "as a failure" "FAILED: getting-started"
expect "and fails a run of method and getting-started together, by name" 1 "$checks" --root "$work/real2" method getting-started
has "only getting-started" "FAILED: getting-started"
lacks "not method" "FAILED: method"
if ! have jq; then echo "     (jq is not installed: getting-started is skipped, and the two tests above that fail it were not exercised)"; fi

echo "# review-lint.py on its own"
fresh
expect "snippets writes one file per fenced block and run: step" 0 "$lint" snippets "$work/snips" --root "$work/tree"
has "a fenced script" "README.md.L13.bash"
has "a run: step from a fenced workflow" "README.md.L24.run.sh"
has "a run: step from a committed workflow" ".github__workflows__ci.yml.L8.run.sh"
if grep -q 'for f in docs' "$work/snips/README.md.L24.run.sh"; then ok "the step's script is dedented"; else bad "run: step body"; fi
expect "snippets without a directory exits 2" 2 "$lint" snippets --root "$work/tree"
expect "an unknown check exits 2" 2 "$lint" nonsense
expect "links on the clean tree exits 0 and prints nothing" 0 "$lint" links --root "$work/tree"
if [ -s "$work/out.txt" ]; then bad "links printed something on a clean tree"; cat "$work/out.txt"; else ok "no output"; fi

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
