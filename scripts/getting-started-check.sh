#!/usr/bin/env bash
# Check that README.md's Getting Started commands run, and that a new project
# can follow the chain from them. Kept from the systems engineering method
# review of 2026-11-23 (docs/reviews/, issue #122), where a new adopter
# starting a toy project from the README had to guess how to get the scripts
# and what arguments they take.
#
# Two parts, both offline, both in a temporary directory:
#   1. Every command in the Getting Started section of README.md (an inline
#      code span that starts with scripts/ or ./scripts/) is run in a temporary
#      copy of the repository, exactly as written, with a stub `gh` that
#      records its arguments and succeeds. Each has to exit 0, and
#      bootstrap-labels.sh has to ask for the six labels.
#   2. A toy project (a git repository with one source file, one requirement
#      with an evidence anchor, one open requirement and one risk) is taken
#      down the chain with the scripts called by path: ver.sh, ver.sh --check,
#      risk.sh, risk.sh --check, svd.sh. Then the anchor is removed and ver.sh
#      has to fail, so the chain is shown to be enforced, not only to run.
#
# Usage:  scripts/getting-started-check.sh [--root DIR]
#           --root DIR  check the tree at DIR (default: this repository)
# (end of usage)
#
# Exit:   0 passed, 1 a command or step failed (named, with its output),
#         2 usage or a file the check reads is missing, 3 skipped because jq
#         or git is not installed.
#         -h or --help prints this usage on stdout and exits 0.
#
# Requires: bash 3.2+, python3, tar, git and jq (without them the check is
# skipped). Nothing is fetched and nothing outside the temporary directory is
# written.

set -uo pipefail

print_usage() { sed -n '/^# Usage:/,/^# (end of usage)/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'; }
usage() { print_usage >&2; exit 2; }

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/.." && pwd)"
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || usage; root="$2"; shift 2 ;;
    -h|--help) print_usage; exit 0 ;;
    *) echo "getting-started-check.sh: unknown argument: $1" >&2; usage ;;
  esac
done
[ -f "$root/README.md" ] || { echo "getting-started-check.sh: $root/README.md is missing" >&2; exit 2; }
root="$(cd "$root" && pwd)"
for tool in git jq python3 tar; do
  command -v "$tool" >/dev/null 2>&1 || { echo "skipped: $tool is not installed"; [ "$tool" = python3 ] && exit 2; exit 3; }
done

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fails=0
bad() { echo "FAIL  $1"; [ -z "${2:-}" ] || sed 's/^/        /' "$2" | head -n 12; fails=$((fails + 1)); }

# --- part 1: the commands as written, in a copy of the repository -----------
copy="$tmp/copy"
mkdir "$copy" "$tmp/bin"
if git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1 && [ "$(git -C "$root" rev-parse --show-prefix)" = "" ]; then
  (cd "$root" && git ls-files -z --cached --others --exclude-standard \
    | while IFS= read -r -d '' f; do [ -e "$f" ] && printf '%s\0' "$f"; done \
    | tar --null -T - -cf -) | tar -xf - -C "$copy" || { echo "getting-started-check.sh: could not copy $root" >&2; exit 2; }
else
  (cd "$root" && tar --exclude .git --exclude _site -cf - .) | tar -xf - -C "$copy" || { echo "getting-started-check.sh: could not copy $root" >&2; exit 2; }
fi
cat >"$tmp/bin/gh" <<EOF
#!/bin/sh
echo "\$*" >>"$tmp/gh.log"
exit 0
EOF
chmod +x "$tmp/bin/gh"
: >"$tmp/gh.log"

python3 - "$copy/README.md" >"$tmp/commands.txt" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
start = text.find("## Getting Started")
if start < 0:
    sys.exit("no Getting Started section")
end = text.find("\n## ", start + 1)
section = text[start:end if end > 0 else len(text)]
# A span that is the text of a link ([`scripts/ver.sh`](scripts/ver.sh)) names a
# script; it is not a command. Find every span first, then look at its context.
for found in re.finditer(r"`([^`\n]+)`", section):
    span = found.group(1)
    if section[found.start() - 1:found.start()] == "[" and section[found.end():found.end() + 2] == "](":
        continue
    if re.match(r"(?:\./)?scripts/[\w.-]+(?:\s|$)", span):
        print(span)
PY
[ $? -eq 0 ] || { echo "getting-started-check.sh: README.md has no Getting Started section" >&2; exit 2; }
if [ ! -s "$tmp/commands.txt" ]; then
  bad "README.md's Getting Started section has no command that starts with scripts/ or ./scripts/"
fi

count=0
while IFS= read -r cmd || [ -n "$cmd" ]; do
  [ -n "$cmd" ] || continue
  count=$((count + 1))
  if (cd "$copy" && PATH="$tmp/bin:$PATH" bash -c "$cmd") >"$tmp/cmd.out" 2>&1; then
    echo "ok    README: $cmd"
  else
    bad "README: $cmd (exit $?)" "$tmp/cmd.out"
  fi
done <"$tmp/commands.txt"
if grep -q 'bootstrap-labels' "$tmp/commands.txt"; then
  made="$(grep -c '^label create' "$tmp/gh.log" || true)"
  if [ "$made" -eq 6 ]; then echo "ok    bootstrap-labels.sh asked for 6 labels"; else bad "bootstrap-labels.sh asked for $made labels, not 6"; fi
fi

# --- part 2: a toy project, scripts called by path --------------------------
toy="$tmp/toy"
mkdir -p "$toy/docs" "$toy/src"
(cd "$toy" && git init -q . && git config user.email toy@example.com && git config user.name toy) >/dev/null 2>&1 \
  || { bad "git init failed in the toy project"; }
cat >"$toy/src/greet.py" <<'EOF'
def greet(name):
    return "hello " + name  # [REQ-1.1]
EOF
cat >"$toy/docs/REQ-2026-001.json" <<'EOF'
{"document_id": "REQ-2026-001", "title": "Toy", "version": "1.0", "date": "2026-01-01",
 "categories": [{"name": "Greeting", "standard": "Toy standard", "requirements": [
  {"id": "REQ-1.1", "standard": "Toy standard", "section": "1", "text": "The tool SHALL greet.",
   "priority": "mandatory", "verification": "inspection",
   "evidence": [{"file": "src/greet.py", "pattern": "[REQ-1.1]"}]},
  {"id": "REQ-1.2", "standard": "Toy standard", "section": "1", "text": "The tool SHOULD be polite.",
   "priority": "recommended", "verification": "test", "status": "open", "tracking": "#1"}]}]}
EOF
cat >"$toy/docs/RISK-2026-001.json" <<'EOF'
{"document_id": "RISK-2026-001", "title": "Toy risks", "version": "1.0", "date": "2026-01-01",
 "risks": [{"id": "RISK-1", "title": "Rude", "statement": "If the tool is rude, then users are upset.",
  "source": "Toy review", "likelihood": "Low", "impact": "Low", "controls": ["REQ-1.1"],
  "control_note": "Greeting only.", "residual_likelihood": "Very Low", "residual_impact": "Low",
  "response": "mitigate", "owner": "Owner", "status": "open", "review": "At each release",
  "references": ["#1"]}]}
EOF
step() {  # step <description> <expected exit> <command...>, run in the toy project
  local desc="$1" want="$2" got; shift 2
  (cd "$toy" && "$@") >"$tmp/step.out" 2>&1; got=$?
  if [ "$got" -eq "$want" ]; then echo "ok    toy: $desc"; else bad "toy: $desc (exit $got, wanted $want)" "$tmp/step.out"; fi
}
step "ver.sh writes the matrix" 0 bash "$root/scripts/ver.sh" docs/REQ-2026-001.json
step "ver.sh --check passes on a fresh matrix" 0 bash "$root/scripts/ver.sh" --check docs/REQ-2026-001.json
step "risk.sh writes the view" 0 bash "$root/scripts/risk.sh" docs/RISK-2026-001.json docs/REQ-2026-001.json
step "risk.sh --check passes on a fresh view" 0 bash "$root/scripts/risk.sh" --check docs/RISK-2026-001.json docs/REQ-2026-001.json
(cd "$toy" && git add -A && git commit -q -m "baseline") >/dev/null 2>&1 || bad "git commit failed in the toy project"
step "svd.sh describes the commit" 0 bash "$root/scripts/svd.sh" "$tmp/toy.svd.md"
[ -s "$tmp/toy.svd.md" ] || bad "svd.sh wrote no document"
printf 'def greet(name):\n    return "hello " + name\n' >"$toy/src/greet.py"
step "ver.sh fails when the evidence anchor is gone" 1 bash "$root/scripts/ver.sh" docs/REQ-2026-001.json
sed 's/REQ-1.1/REQ-9.9/' "$toy/docs/RISK-2026-001.json" >"$tmp/risk-bad.json" && cp "$tmp/risk-bad.json" "$toy/docs/RISK-2026-001.json"
step "risk.sh fails when a control is not a requirement" 1 bash "$root/scripts/risk.sh" docs/RISK-2026-001.json docs/REQ-2026-001.json

echo
if [ "$fails" -eq 0 ]; then echo "getting-started-check: $count README command(s) and the toy project passed"; exit 0; fi
echo "getting-started-check: $fails failure(s)"
exit 1
