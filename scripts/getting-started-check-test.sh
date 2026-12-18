#!/usr/bin/env bash
# Tests for scripts/getting-started-check.sh. Each test takes a clean copy of
# this repository's files in a temp directory, seeds one defect in what a new
# adopter would follow, and expects the check to fail and name it. The last
# test runs the check on this repository, so this file is also the regression
# check: it fails when the README's Getting Started commands stop running.
#
# Usage:  scripts/getting-started-check-test.sh        (exit 0 = all passed)
#
# Exit:   0 all passed, 1 a test failed, 2 the copy could not be made.
#
# Requires: bash 3.2+, python3, tar, git and jq (without jq or git the check
# is skipped and so are these tests). Nothing is fetched and nothing outside
# the temp directory is written.

set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
root="$(dirname "$here")"
check="$here/getting-started-check.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

fails=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fails=$((fails + 1)); }
expect() {
  local desc="$1" want="$2" got; shift 2
  "$@" >"$work/out.txt" 2>&1; got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc"; else bad "$desc (exit $got, wanted $want)"; cat "$work/out.txt"; fi
}
has() { if grep -qF -- "$2" "$work/out.txt"; then ok "$1"; else bad "$1 (missing: $2)"; cat "$work/out.txt"; fi; }

for tool in git jq; do
  command -v "$tool" >/dev/null 2>&1 || { echo "skipped: $tool is not installed"; exit 0; }
done

mkdir "$work/base"
if git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  (cd "$root" && git ls-files -z --cached --others --exclude-standard \
    | while IFS= read -r -d '' f; do [ -e "$f" ] && printf '%s\0' "$f"; done \
    | tar --null -T - -cf -) | tar -xf - -C "$work/base" || exit 2
else
  (cd "$root" && tar --exclude .git --exclude _site -cf - .) | tar -xf - -C "$work/base" || exit 2
fi
n=0
fresh() { n=$((n + 1)); t="$work/case$n"; cp -R "$work/base" "$t"; }
run() { "$check" --root "$t" "$@"; }
edit() {
  python3 - "$t/$1" "$2" <<'EOF'
import sys
path, expression = sys.argv[1], sys.argv[2]
s = open(path, encoding="utf-8").read()
new = eval(expression)
if new == s:
    sys.exit("edit changed nothing: %s" % path)
open(path, "w", encoding="utf-8").write(new)
EOF
}

echo "# usage"
expect "--help exits 0" 0 "$check" --help
has "and prints the usage" "Usage:  scripts/getting-started-check.sh"
expect "an unknown argument is a usage error" 2 "$check" --nonsense
expect "a root with no README is exit 2" 2 "$check" --root "$work"

echo "# the copy is clean"
fresh
expect "an unmodified copy passes" 0 run
has "and says how many commands ran" "README command(s) and the toy project passed"

echo "# seeded defects in the README"
fresh; edit README.md 's.replace("`./scripts/bootstrap-labels.sh owner/repo`", "`./scripts/bootstrap-all-labels.sh owner/repo`", 1)'
expect "a command that names a script that is not there fails" 1 run
has "and names the command" "README: ./scripts/bootstrap-all-labels.sh owner/repo"
fresh; edit README.md 's.replace("(`scripts/ver.sh docs/REQ-2026-001.json`, and", "(`scripts/ver.sh`, and", 1)'
expect "a command with no arguments, which only prints usage, fails" 1 run
has "and names it" "README: scripts/ver.sh (exit 2)"
fresh; edit README.md 's.replace("(`scripts/risk.sh docs/RISK-2026-001.json docs/REQ-2026-001.json`)", "(`scripts/risk.sh docs/RISK-2026-001.json docs/REQ-9999-999.json`)", 1)'
expect "a command whose argument is not a file fails" 1 run
has "and names it" "README: scripts/risk.sh docs/RISK-2026-001.json docs/REQ-9999-999.json"
fresh; chmod -x "$t/scripts/bootstrap-labels.sh"
expect "a script the README runs as ./scripts/... that is not executable fails" 1 run
has "and names it" "README: ./scripts/bootstrap-labels.sh owner/repo"
fresh; edit README.md 's.replace("`./scripts/bootstrap-labels.sh owner/repo`", "the label script", 1).replace("(`scripts/ver.sh docs/REQ-2026-001.json`, and `scripts/ver.sh --check docs/REQ-2026-001.json` in CI)", "", 1).replace(" (`scripts/risk.sh docs/RISK-2026-001.json docs/REQ-2026-001.json`)", "", 1)'
expect "a Getting Started section with no runnable command fails" 1 run
has "and says so" "has no command that starts with scripts/"
fresh; edit README.md 's.replace("## Getting Started", "## Starting", 1)'
expect "a README with no Getting Started section is exit 2" 2 run
has "and says so" "no Getting Started section"

echo "# seeded defects in the chain"
fresh; printf '#!/usr/bin/env bash\necho "Wrote nothing"\nexit 0\n' >"$t/scripts/ver.sh"
expect "a ver.sh that no longer fails on a missing anchor fails the toy project" 1 run
has "and names the step" "toy: ver.sh fails when the evidence anchor is gone"
fresh; printf '#!/usr/bin/env bash\nexit 0\n' >"$t/scripts/risk.sh"
expect "a risk.sh that accepts a control that is not a requirement fails the toy project" 1 run
has "and names the step" "toy: risk.sh fails when a control is not a requirement"
fresh; printf '#!/usr/bin/env bash\nexit 1\n' >"$t/scripts/svd.sh"
expect "an svd.sh that cannot describe the toy commit fails" 1 run
has "and names the step" "toy: svd.sh describes the commit"

echo "# this repository"
expect "the Getting Started commands run on this repository" 0 "$check"

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; fi
[ "$fails" -eq 0 ]
