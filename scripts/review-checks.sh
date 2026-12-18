#!/usr/bin/env bash
# Run every review check in one command.
#
# Each deep review (docs/reviews/) leaves its checks here, so that a class of
# finding that was once found by reading is found by a command from then on.
# Run this before merging: a check that passed on main and fails on a branch
# is a regression. docs/reviews/checklists/ says what each check covers and
# what still needs a reader.
#
# Usage:  scripts/review-checks.sh [--list] [--strict] [--root DIR] [CHECK...]
#           (no CHECK)  run every check
#           --list      print the checks and what each one needs, and stop
#           --strict    a check that is skipped because its tool is missing
#                       counts as a failure
#           --root DIR  check the tree at DIR instead of this repository
#
#         Checks:
#           tests     every scripts/*-test.sh passes
#           shell     shellcheck (severity warning and above) on every shell
#                     script, on every fenced bash/sh block that is a whole
#                     script, and on every workflow `run:` step; plus
#                     review-lint.py shell
#           python    every .py file parses, the ones under scripts/ as
#                     Python 3.9 (the python3 of an unmodified Mac)
#           pwsh      every .ps1 file parses in PowerShell
#           yaml      every workflow file and fenced yaml block parses
#           json      every .json file and fenced json block parses (a
#                     block that shows one "key": value member is parsed
#                     inside braces)
#           links     review-lint.py links: relative links and anchors resolve
#           generated the committed VER matrix and risk view match a fresh run
#           viewer    templates/requirements-viewer-smoke-test.py passes in
#                     headless Chromium, and leaves no fixture in the tree
#           sensitivity  sensitivity-check.py: no home path, email address,
#                     account name, session link, internal host or private
#                     address; no PDF Author that is a person; every file on
#                     the Pages include list clean; and, when the private
#                     pattern file is there, none of its patterns. Without
#                     that file the generic rules still run and the check
#                     counts as skipped
#           pins      review-lint.py pins: one ref per action
#           keywords  review-lint.py keywords: BCP 14 keywords in ALL CAPS in
#                     phases/ and in every requirements document
#           records   review-lint.py records: decision memoranda, risk
#                     references, ids never lost, usage reviews
#           policy    review-lint.py policy: docs/loop-policy.toml within its
#                     allowed values; the contract names only knobs it has
#           fixtures  review-lint.py fixtures: example addresses are reserved
#                     ones
#           method    consistency-check.py method: phases/README.md's stage
#                     and process tables, V pairings and handbook
#                     cross-reference agree with the files, and two paired
#                     stages link each other. Nothing to check in a tree
#                     with no phases/README.md
#           getting-started  getting-started-check.sh: the commands in
#                     README.md's Getting Started run in a temporary copy,
#                     and a toy project goes down the chain (ver.sh, risk.sh,
#                     svd.sh). Nothing to check in a tree whose README has
#                     no such section; skipped when jq or git is missing
# (end of usage)
#
# An advisory check prints what it finds and never fails the run. A check
# moves out of ADVISORY below once main is clean for it. None is advisory
# now: pins left the list when the last odd pin was fixed (J-06, #117).
#
# Exit:   0 every check passed (or was skipped, without --strict),
#         1 at least one check failed, 2 usage.
#         -h or --help prints this usage on stdout and exits 0.
#
# Requires: bash 3.2+, python3. Optional, each skipped with a note when
# absent: shellcheck, pwsh, PyYAML (python3 -c 'import yaml'), jq, git,
# Playwright with its Chromium (python3 -m playwright install chromium), and
# the private pattern file of sensitivity-check.py (default
# ~/.config/systems-engineering/sensitive-patterns.tsv, or $SENSITIVITY_PATTERNS,
# or .sensitive-patterns; scripts/sensitive-patterns.example is the template).

set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
lint="$here/review-lint.py"
ALL="tests shell python pwsh yaml json links generated viewer sensitivity pins keywords records policy fixtures method getting-started"
ADVISORY=""

# --help prints the usage on stdout and exits 0. A usage error prints it on
# stderr and exits 2.
print_usage() { sed -n '/^# Usage:/,/^# (end of usage)/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'; }
usage() { print_usage >&2; exit 2; }

root="$(cd "$here/.." && pwd)"
strict=0
list=0
checks=""
while [ $# -gt 0 ]; do
  case "$1" in
    --list) list=1; shift ;;
    --strict) strict=1; shift ;;
    --root) [ $# -ge 2 ] || usage; root="$2"; shift 2 ;;
    -h|--help) print_usage; exit 0 ;;
    -*) echo "review-checks.sh: unknown option: $1" >&2; exit 2 ;;
    *)
      case " $ALL " in
        *" $1 "*) checks="$checks $1" ;;
        *) echo "review-checks.sh: unknown check: $1 (checks: $ALL)" >&2; exit 2 ;;
      esac
      shift ;;
  esac
done
[ -d "$root" ] || { echo "review-checks.sh: --root: not a directory: $root" >&2; exit 2; }
root="$(cd "$root" && pwd)"
[ -n "$checks" ] || checks="$ALL"

if [ "$list" -eq 1 ]; then
  sed -n '/^#         Checks:/,/^# (end of usage)/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'
  exit 0
fi
command -v python3 >/dev/null 2>&1 || { echo "review-checks.sh: python3 is required" >&2; exit 2; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# files <extension>: tracked files with that extension, one per line
files() {
  python3 - "$root" "$1" <<'PY'
import os, subprocess, sys
root, ext = sys.argv[1], sys.argv[2]
try:
    out = subprocess.run(["git", "-C", root, "ls-files", "-z"], check=True,
                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout.decode().split("\0")
    top = subprocess.run(["git", "-C", root, "rev-parse", "--show-prefix"], check=True,
                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout.strip()
    if top:
        raise OSError
    names = [p for p in out if p and os.path.isfile(os.path.join(root, p))]
except (OSError, subprocess.CalledProcessError):
    names = []
    for folder, dirs, found in os.walk(root):
        dirs[:] = [d for d in dirs if d != ".git"]
        names += [os.path.relpath(os.path.join(folder, f), root) for f in found]
for name in sorted(names):
    if name.endswith(ext):
        print(name)
PY
}

# Each check prints its findings and returns 0 (pass), 1 (fail) or 3 (skipped).
check_tests() {
  local status=0 found=0 t
  for t in "$root"/scripts/*-test.sh; do
    [ -f "$t" ] || continue
    found=1
    if /usr/bin/env bash "$t" >"$tmp/test.out" 2>&1; then
      echo "  pass  ${t#"$root"/}: $(tail -n 1 "$tmp/test.out")"
    else
      echo "  FAIL  ${t#"$root"/}"
      grep -E '^(FAIL|[0-9]+ failed)' "$tmp/test.out" | sed 's/^/        /'
      status=1
    fi
  done
  [ "$found" -eq 1 ] || { echo "  no scripts/*-test.sh found"; return 1; }
  return "$status"
}

check_shell() {
  local status=0 f
  python3 "$lint" shell --root "$root" | sed 's/^/  /'
  [ "${PIPESTATUS[0]}" -eq 0 ] || status=1
  if ! command -v shellcheck >/dev/null 2>&1; then
    echo "  skipped: shellcheck is not installed (review-lint.py shell still ran)"
    [ "$status" -eq 0 ] && return 3
    return 1
  fi
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    shellcheck -S warning "$root/$f" >"$tmp/sc.out" 2>&1 || { sed 's/^/  /' "$tmp/sc.out"; status=1; }
  done <<EOF
$(files .sh)
EOF
  # Snippets: a fenced bash/sh block that starts with #! is a whole script;
  # a workflow run: step is one too. Fragments are not linted.
  python3 "$lint" snippets "$tmp/snip" --root "$root" >"$tmp/snip.list" || status=1
  while IFS= read -r f || [ -n "$f" ]; do
    case "$f" in
      *.run.sh) ;;
      *.bash|*.sh) head -n 1 "$f" | grep -q '^#!' || continue ;;
      *) continue ;;
    esac
    # SC2296: ${{ ... }} in a run: step is expanded by the workflow runner.
    shellcheck -S warning -s bash -e SC2296 "$f" >"$tmp/sc.out" 2>&1 \
      || { sed -e "s|$tmp/snip/||" -e 's/^/  /' "$tmp/sc.out"; status=1; }
  done <"$tmp/snip.list"
  return "$status"
}

check_python() {
  files .py >"$tmp/py.list"
  python3 - "$root" "$tmp/py.list" <<'PY'
import ast, sys
root, status = sys.argv[1], 0
for name in open(sys.argv[2]).read().split("\n"):
    if not name:
        continue
    with open("%s/%s" % (root, name), "rb") as handle:
        source = handle.read()
    version = (3, 9) if name.startswith("scripts/") else None
    try:
        ast.parse(source, name, feature_version=version)
    except SyntaxError as error:
        print("  %s:%s: %s%s" % (name, error.lineno, error.msg,
                                  " (as Python 3.9)" if version else ""))
        status = 1
sys.exit(status)
PY
}

check_pwsh() {
  files .ps1 >"$tmp/ps.list"
  [ -s "$tmp/ps.list" ] || return 0
  command -v pwsh >/dev/null 2>&1 || { echo "  skipped: pwsh is not installed"; return 3; }
  cat >"$tmp/parse.ps1" <<'PS'
param([string]$Root, [string]$List)
$status = 0
foreach ($name in Get-Content -LiteralPath $List) {
    if (-not $name) { continue }
    $tokens = $null; $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile((Join-Path $Root $name), [ref]$tokens, [ref]$errors)
    foreach ($e in $errors) {
        Write-Output ("  {0}:{1}: {2}" -f $name, $e.Extent.StartLineNumber, $e.Message)
        $status = 1
    }
}
exit $status
PS
  pwsh -NoProfile -NonInteractive -File "$tmp/parse.ps1" -Root "$root" -List "$tmp/ps.list"
}

check_yaml() {
  python3 -c 'import yaml' >/dev/null 2>&1 || { echo "  skipped: PyYAML is not installed"; return 3; }
  python3 "$lint" snippets "$tmp/ysnip" --root "$root" >"$tmp/ysnip.list" || return 1
  { files .yml; files .yaml; } >"$tmp/yml.list"
  python3 - "$root" "$tmp/yml.list" "$tmp/ysnip.list" "$tmp/ysnip/" <<'PY'
import sys, yaml
root, status = sys.argv[1], 0
paths = [(n, "%s/%s" % (root, n)) for n in open(sys.argv[2]).read().split("\n") if n]
paths += [(n[len(sys.argv[4]):], n) for n in open(sys.argv[3]).read().split("\n")
          if n.endswith((".yaml", ".yml"))]
for shown, path in paths:
    try:
        with open(path, encoding="utf-8") as handle:
            list(yaml.safe_load_all(handle))
    except yaml.YAMLError as error:
        mark = getattr(error, "problem_mark", None)
        print("  %s:%s: %s" % (shown, mark.line + 1 if mark else "?", getattr(error, "problem", error)))
        status = 1
sys.exit(status)
PY
}

check_json() {
  python3 "$lint" snippets "$tmp/jsnip" --root "$root" >"$tmp/jsnip.list" || return 1
  files .json >"$tmp/json.list"
  python3 - "$root" "$tmp/json.list" "$tmp/jsnip.list" "$tmp/jsnip/" <<'PY'
import json, sys
root, status = sys.argv[1], 0
paths = [(n, "%s/%s" % (root, n)) for n in open(sys.argv[2]).read().split("\n") if n]
paths += [(n[len(sys.argv[4]):], n) for n in open(sys.argv[3]).read().split("\n") if n.endswith(".json")]
for shown, path in paths:
    try:
        with open(path, encoding="utf-8") as handle:
            text = handle.read()
        # A block that shows one member of an object ("key": value) is a
        # fragment; it has to parse once it is put back inside braces.
        json.loads(text if text.lstrip()[:1] in ("{", "[") else "{%s}" % text)
    except ValueError as error:
        print("  %s: %s" % (shown, error))
        status = 1
sys.exit(status)
PY
}

check_links() { python3 "$lint" links --root "$root" | sed 's/^/  /'; return "${PIPESTATUS[0]}"; }
check_pins()  { python3 "$lint" pins --root "$root" | sed 's/^/  /'; return "${PIPESTATUS[0]}"; }

# Dogfood checks (2026-11-22 review, #120): the repository against its own rules.
check_keywords() { python3 "$lint" keywords --root "$root" | sed 's/^/  /'; return "${PIPESTATUS[0]}"; }
check_records()  { python3 "$lint" records --root "$root" | sed 's/^/  /'; return "${PIPESTATUS[0]}"; }
check_policy()   { python3 "$lint" policy --root "$root" | sed 's/^/  /'; return "${PIPESTATUS[0]}"; }
check_fixtures() { python3 "$lint" fixtures --root "$root" | sed 's/^/  /'; return "${PIPESTATUS[0]}"; }

# Method checks (2026-11-23 review, #122): the framework as a systems engineering method.
check_method() {
  [ -f "$root/phases/README.md" ] || { echo "  nothing to check: no phases/README.md"; return 0; }
  python3 "$here/consistency-check.py" --root "$root" method >"$tmp/method.out" 2>&1
  local status=$?
  sed 's/^/  /' "$tmp/method.out"
  [ "$status" -eq 0 ] || return 1
}
check_getting_started() {
  grep -q '^## Getting Started' "$root/README.md" 2>/dev/null || { echo "  nothing to check: no Getting Started section in README.md"; return 0; }
  "$here/getting-started-check.sh" --root "$root" >"$tmp/gs.out" 2>&1
  local status=$?
  case "$status" in
    0) return 0 ;;
    3) sed 's/^/  /' "$tmp/gs.out"; return 3 ;;
    *) grep -v '^ok ' "$tmp/gs.out" | sed 's/^/  /'; return 1 ;;
  esac
}

check_generated() {
  local status=0 found=0 req reg base
  command -v jq >/dev/null 2>&1 || { echo "  skipped: jq is not installed"; return 3; }
  for req in "$root"/docs/REQ-*.json; do
    [ -f "$req" ] || continue
    found=1
    (cd "$root" && scripts/ver.sh --check "docs/$(basename "$req")") >"$tmp/gen.out" 2>&1 \
      || { sed 's/^/  /' "$tmp/gen.out"; status=1; }
  done
  for reg in "$root"/docs/RISK-*.json; do
    [ -f "$reg" ] || continue
    found=1
    base="$(basename "$reg" .json)"
    req="docs/REQ-${base#RISK-}.json"
    (cd "$root" && scripts/risk.sh --check "docs/$base.json" "$req") >"$tmp/gen.out" 2>&1 \
      || { sed 's/^/  /' "$tmp/gen.out"; status=1; }
  done
  [ "$found" -eq 1 ] || echo "  nothing to check: no docs/REQ-*.json or docs/RISK-*.json"
  return "$status"
}

check_viewer() {
  local test="$root/templates/requirements-viewer-smoke-test.py" status=0
  [ -f "$test" ] || { echo "  nothing to check: no templates/requirements-viewer-smoke-test.py"; return 0; }
  python3 -c 'import playwright' >/dev/null 2>&1 || { echo "  skipped: Playwright is not installed"; return 3; }
  if ! python3 "$test" >"$tmp/viewer.out" 2>&1; then
    if grep -q "playwright install" "$tmp/viewer.out"; then
      echo "  skipped: Playwright has no Chromium (python3 -m playwright install chromium)"
      status=3
    else
      grep -E 'FAIL|Error|error' "$tmp/viewer.out" | head -n 20 | sed 's/^/  /'
      status=1
    fi
  fi
  # The test writes a fixture into templates/ while it runs. It must not stay.
  if [ -e "$root/templates/_minimal.json" ]; then
    echo "  templates/_minimal.json was left in the tree"
    rm -f "$root/templates/_minimal.json"
    status=1
  fi
  return "$status"
}

check_sensitivity() {
  python3 "$here/sensitivity-check.py" --root "$root" --require-patterns >"$tmp/sens.out" 2>&1
  local status=$?
  grep -v '^note: ' "$tmp/sens.out" | sed 's/^/  /'
  case "$status" in
    0) return 0 ;;
    3) echo "  generic rules passed. skipped: the private patterns (no pattern file at the default path, \$SENSITIVITY_PATTERNS or .sensitive-patterns)"
       return 3 ;;
    *) return 1 ;;
  esac
}

failed=""; skipped=""; advised=""
for check in $checks; do
  echo "== $check"
  "check_${check//-/_}"
  case $? in
    0) echo "  ok" ;;
    3) skipped="$skipped $check" ;;
    *)
      case " $ADVISORY " in
        *" $check "*) echo "  advisory: reported, not counted as a failure"; advised="$advised $check" ;;
        *) echo "  FAILED"; failed="$failed $check" ;;
      esac ;;
  esac
done

echo
[ -z "$advised" ] || echo "advisory findings:$advised"
[ -z "$skipped" ] || echo "skipped (tool missing):$skipped"
if [ -n "$failed" ]; then echo "FAILED:$failed"; exit 1; fi
if [ "$strict" -eq 1 ] && [ -n "$skipped" ]; then echo "FAILED (--strict): skipped checks count"; exit 1; fi
echo "all review checks passed"
