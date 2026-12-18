#!/usr/bin/env bash
# Tests for scripts/bootstrap-labels.sh, with gh replaced by a stub that
# records its arguments. Nothing here reaches GitHub or needs a login.
#
# Usage:  scripts/bootstrap-labels-test.sh        (exit 0 = all passed)

set -uo pipefail

tool="$(cd "$(dirname "$0")" && pwd)/bootstrap-labels.sh"
docs="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work" || exit 2

fails=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fails=$((fails + 1)); }
expect() {
  local desc="$1" want="$2" got; shift 2
  "$@" >out.txt 2>&1; got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc"; else bad "$desc (exit $got, wanted $want)"; cat out.txt; fi
}
has()   { if grep -qF -- "$2" "$3"; then ok "$1"; else bad "$1 (missing: $2)"; cat "$3"; fi; }
lacks() { if grep -qF -- "$2" "$3"; then bad "$1 (unexpected: $2)"; else ok "$1"; fi; }

# The stub: one line per call in $GH_LOG, arguments separated by "|".
# GH_EXISTING lists labels that already exist, so `label create` fails for
# them as the real gh does. GH_BROKEN=1 makes every call fail.
mkdir stub
cat >stub/gh <<'STUB'
#!/bin/sh
( IFS='|'; echo "$*" ) >>"$GH_LOG"
[ "${GH_BROKEN:-}" = 1 ] && { echo "gh: not logged in" >&2; exit 4; }
if [ "$1 $2" = "label create" ]; then
  case " ${GH_EXISTING:-} " in *" $3 "*) echo "label already exists" >&2; exit 1 ;; esac
fi
exit 0
STUB
chmod +x stub/gh
export GH_LOG="$work/gh.log"
run() { PATH="$work/stub:$PATH" /bin/bash "$tool" "$@"; }

echo "# a repository with no labels yet"
: >"$GH_LOG"
expect "runs with exit 0 and no argument, under bash 3.2's set -u" 0 run
lacks "no unbound-variable error from the empty argument array" "unbound variable" out.txt
for label in human-prompt agent-output decision critical minor needs-input; do
  has "creates $label" "label|create|$label|--color|" "$GH_LOG"
  has "and says so" "created  $label" out.txt
done
if [ "$(wc -l <"$GH_LOG" | tr -d ' ')" = 6 ]; then ok "six calls, one per label"; else bad "expected 6 gh calls"; cat "$GH_LOG"; fi
lacks "no --repo is passed when none is given" "--repo" "$GH_LOG"
has "a description with spaces stays one argument" "--description|Waiting on a human answer before work can continue" "$GH_LOG"

echo "# an explicit repository"
: >"$GH_LOG"
expect "runs with owner/repo" 0 run example-owner/example-repo
if [ "$(grep -c -- '--repo|example-owner/example-repo$' "$GH_LOG")" = 6 ]; then ok "every call names the repository"; else bad "--repo not on every call"; cat "$GH_LOG"; fi

echo "# labels that already exist are updated, so a second run is safe"
: >"$GH_LOG"
GH_EXISTING="decision minor" expect "runs with exit 0" 0 run
has "an existing label is edited instead" "label|edit|decision|--color|5319E7" "$GH_LOG"
has "and reported as updated" "updated  decision" out.txt
has "the others are still created" "created  critical" out.txt

echo "# a gh that fails stops the script"
: >"$GH_LOG"
GH_BROKEN=1 expect "exits with gh's status" 4 run
lacks "and does not claim the label was made" "created" out.txt
lacks "nor updated" "updated" out.txt

echo "# the labels the documents name are the labels the script creates"
for label in human-prompt agent-output decision needs-input; do
  has "technical-data-management.md queries $label" "--label $label" "$docs/phases/cross-cutting/technical-data-management.md"
done
for label in human-prompt agent-output decision critical minor needs-input; do
  has "README.md names $label" "\`$label\`" "$docs/README.md"
done

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
