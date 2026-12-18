#!/usr/bin/env bash
# Tests for scripts/consistency-check.py. Each test takes a clean copy of this
# repository's files in a temp directory, seeds one inconsistency of a class
# the check is meant to find, and expects the check to fail and name it. The
# last test runs the check on this repository, so this file is also the
# regression check: it fails when the framework stops agreeing with itself.
#
# Usage:  scripts/consistency-check-test.sh        (exit 0 = all passed)
#
# Exit:   0 all passed, 1 a test failed, 2 the copy could not be made.
#
# Requires: bash 3.2+, python3 3.8+, tar. git is used when the repository is
# a git checkout. Nothing is fetched and nothing outside the temp directory
# is written.

set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
root="$(dirname "$here")"
check="$here/consistency-check.py"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

fails=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fails=$((fails + 1)); }
# expect <description> <expected exit> <command...>; output kept in $work/out.txt
expect() {
  local desc="$1" want="$2" got; shift 2
  "$@" >"$work/out.txt" 2>&1; got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc"; else bad "$desc (exit $got, wanted $want)"; cat "$work/out.txt"; fi
}
has()   { if grep -qF -- "$2" "$work/out.txt"; then ok "$1"; else bad "$1 (missing: $2)"; cat "$work/out.txt"; fi; }
lacks() { if grep -qF -- "$2" "$work/out.txt"; then bad "$1 (unexpected: $2)"; else ok "$1"; fi; }

# A clean copy of the files the check would read: what git tracks plus what is
# new and not ignored, or everything when this is not a git checkout.
mkdir "$work/base"
if git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  (cd "$root" && git ls-files -z --cached --others --exclude-standard \
    | while IFS= read -r -d '' f; do [ -e "$f" ] && printf '%s\0' "$f"; done \
    | tar --null -T - -cf -) | tar -xf - -C "$work/base" || exit 2
else
  (cd "$root" && tar --exclude .git --exclude _site -cf - .) | tar -xf - -C "$work/base" || exit 2
fi

n=0
# fresh: a new copy to seed a defect in; sets $t
fresh() { n=$((n + 1)); t="$work/case$n"; cp -R "$work/base" "$t"; }
run()   { python3 "$check" --root "$t" "$@"; }
# edit <file> <python expression over s>: rewrite a file in the copy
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

echo "# the copy is clean"
fresh
expect "an unmodified copy passes" 0 run
has "and says so" "nothing found"
expect "--list names the checks" 0 run --list
has "terms is one of them" "terms"
expect "an unknown check is a usage error" 2 run nonsense
fresh; rm "$t/scripts/ver.sh"
expect "a file the check reads is missing: exit 2" 2 run schema
has "and the file is named" "scripts/ver.sh is missing"

echo "# terms"
fresh; printf '\nSee Phase 2 for the constraints.\n' >>"$t/phases/lifecycle/verification.md"
expect "a numbered phase in a phase file fails" 1 run terms
has "it is reported with file and line" "phases/lifecycle/verification.md:"
has "as phase-number" "[phase-number]"
fresh; printf '\nSee `phases/02-implementation.md`.\n' >>"$t/templates/bug-reporter.md"
expect "an old numbered path in a template fails" 1 run terms
has "as phase-number" "templates/bug-reporter.md"
fresh; printf '\n- **Phase 9** is a roadmap phase of this case study.\n' >>"$t/case-studies/windows-laptop-dev-stack/PLAN.md"
expect "a case study may number its own roadmap phases" 0 run terms
fresh; printf '\nSee `phases/02-implementation.md`.\n' >>"$t/case-studies/windows-laptop-dev-stack/PLAN.md"
expect "but an old framework path in a case study fails" 1 run terms
fresh; printf '\nPut the reason in the `notes` field.\n' >>"$t/phases/lifecycle/requirements.md"
expect "\`notes\` for the note field fails" 1 run terms
has "as notes-field" "[notes-field]"
fresh; printf '\nThe engineer reviews the draft.\n' >>"$t/README.md"
expect "\"engineer\" for the human in the README fails" 1 run terms
has "as human-term" "[human-term]"
fresh; printf '\nSystems engineering and an engineering review are fine.\n' >>"$t/README.md"
expect "\"engineering\" does not" 0 run terms
fresh; printf '\nThe agent reads CLAUDE.md first.\n' >>"$t/phases/lifecycle/implementation.md"
expect "a vendor file name in a phase file fails" 1 run terms
has "as vendor-term" "[vendor-term]"
fresh; printf '\nThis was Track B.\n' >>"$t/case-studies/airgapped-usb-dev-stack/PLAN.md"
expect "a retired track name in a case study fails" 1 run terms
has "as retired-track" "[retired-track]"

echo "# schema"
fresh; printf '%s\n' "waiver=\"\$(jq -r '.waiver // \"\"' <<<\"\$r\")\"" >>"$t/scripts/ver.sh"
expect "ver.sh reads a REQ field the phase file does not document" 1 run schema
has "the field is named" "ver.sh reads the REQ field \`waiver\`"
fresh; edit phases/lifecycle/requirements.md 's.replace("| `tracking` |", "| `owner_role` | Who owns the gap |\n| `tracking` |", 1)'
expect "the phase file documents a REQ field ver.sh does not read" 1 run schema
has "the field is named" "documents the REQ field \`owner_role\`"
fresh; edit scripts/ver.sh "s.replace('\\'\"inspection\"\\'|', '\\'\"inspection\"\\'|\\'\"demonstration\"\\'|', 1)"
expect "ver.sh accepts a verification the phase file does not list" 1 run schema
has "the value is named" "ver.sh accepts verification \`demonstration\`"
fresh; edit phases/lifecycle/requirements.md 's.replace("`recommended` for a SHOULD", "`recommended` for a SHOULD, `desirable` for a wish", 1)'
expect "the phase file lists a priority ver.sh does not accept" 1 run schema
has "the value is named" "lists \`desirable\`, which ver.sh does not accept"
fresh; edit scripts/risk.sh 's.replace("\"transfer\", \"avoid\"]", "\"transfer\", \"share\", \"avoid\"]", 1)'
expect "risk.sh accepts a response the phase file does not list" 1 run schema
has "the value is named" "risk.sh accepts response \`share\`"
fresh; edit phases/cross-cutting/risk.md 's.replace("`High`, or `Very High`", "`High`, `Very High`, or `Critical`", 1)'
expect "the phase file lists a rating risk.sh does not accept" 1 run schema
has "the value is named" "lists \`Critical\`, which risk.sh does not accept"
fresh; printf '%s\n' "x=\"\$(jq -r '.risks[0].mitigation_plan' \"\$reg\")\"" >>"$t/scripts/risk.sh"
expect "risk.sh reads a RISK field the phase file does not document" 1 run schema
has "the field is named" "risk.sh reads the RISK field \`mitigation_plan\`"
fresh; edit phases/lifecycle/verification.md 's.replace("| Requirement | Standard | Evidence |", "| Requirement | Evidence |")'
expect "a VER table header that is not the one ver.sh writes" 1 run schema
has "is reported" "not the one ver.sh writes"
fresh; edit scripts/bootstrap-labels.sh 's.replace("  \"minor|", "  \"blocked|B60205|Blocked\"\n  \"minor|", 1)'
expect "a label the script creates and the docs do not list" 1 run schema
has "is reported against the label table" "creates \`blocked\`, which its label table does not list"
has "and against the README step" "creates \`blocked\`, which its Getting Started step does not list"
fresh; edit phases/cross-cutting/technical-data-management.md 's.replace("| `minor` |", "| `stale` | Old | Either |\n| `minor` |", 1)'
expect "a label the docs list and the script does not create" 1 run schema
has "is reported" "lists \`stale\`, which bootstrap-labels.sh does not create"
fresh; edit templates/requirements-source-register.md 's.replace("| `level` |", "| `keyword` |", 1)'
expect "a source-register column renamed in the template only" 1 run schema
has "is reported against the corpus build" "the corpus build writes the columns"
fresh; printf '%s\n' 'OWNER = lambda row: row.get("reviewed_by")' >>"$t/scripts/clause-hash.py"
expect "clause-hash.py reads a column the template does not document" 1 run schema
has "the column is named" "reads the register column \`reviewed_by\`"
fresh; printf '\n[regions]\nnorth = "v1.0.0"\n' >>"$t/templates/deployments.example.toml"
expect "a deployments table svd.sh does not read" 1 run schema
has "is reported" "[regions] table, which svd.sh does not name"
fresh; edit docs/loop-policy.toml 's.replace("max_dispatches_per_day = ", "burst = 1\nmax_dispatches_per_day = ", 1)'
expect "a knob the contract does not name" 1 run schema
has "is reported" "the knob \`pacing.burst\` is not named"
fresh; printf '\nThe loop also reads `pacing.turbo`.\n' >>"$t/docs/agent-contract.md"
expect "a knob the contract names that is not in the policy file" 1 run schema
has "is reported" "names the knob \`pacing.turbo\`"

echo "# index"
fresh; printf '# Validation\n\n## Purpose\n\nText.\n' >"$t/phases/lifecycle/validation.md"
expect "a new stage file that nothing lists" 1 run index
has "the phases index does not link it" "phases/README.md: [index] does not link to phases/lifecycle/validation.md"
has "the README does not link it" "has no link [Validation](phases/lifecycle/validation.md)"
has "the file count is stale" "with a file\"; there are"
fresh; edit docs/DI-SE-001-process-overview.tex 's.replace("Technical data management", "Issue log")'
expect "the overview source drops a process that has a file" 1 run index
has "is reported" "docs/DI-SE-001-process-overview.tex: [index] does not name \"Technical Data Management\""
fresh; edit docs/DI-SE-001-process-overview.tex 's.replace("v0.1.0", "v0.0.9")'
expect "the overview carries another version than the README" 1 run index
has "is reported" "does not carry README.md's version"
fresh; printf '#!/usr/bin/env bash\n' >"$t/scripts/new-tool.sh"
expect "a script the README does not name" 1 run index
has "is reported" "README.md does not name scripts/new-tool.sh"
fresh; printf '#!/usr/bin/env bash\n' >"$t/scripts/new-tool-test.sh"
expect "a test script needs no README entry" 0 run index
fresh; mkdir "$t/tools"; printf 'x\n' >"$t/tools/x.md"
expect "a top-level directory with no repository-map row" 1 run index
has "is reported" "no row for \`tools/\`"
fresh; printf '# A review\n' >"$t/docs/reviews/2099-01-01-example.md"
expect "a review record the reviews README does not list" 1 run index
has "is reported" "does not list the record docs/reviews/2099-01-01-example.md"
fresh; printf '# A checklist\n' >"$t/docs/reviews/checklists/example.md"
expect "a checklist the reviews README does not list" 1 run index
has "is reported" "does not list the checklist docs/reviews/checklists/example.md"
fresh; edit case-studies/windows-laptop-dev-stack/README.md 's.replace("| **Tier 3** |", "| **Subcontractor** | A second employer. |\n| **Tier 3** |", 1)'
expect "a Terms-table term the case study never uses" 1 run index
has "is reported" "defines \"Subcontractor\", which this case study never uses"

echo "# changelog"
fresh; edit CHANGELOG.md 's.replace("### Changed\n", "### Changed\n- `scripts/gone.sh` is faster.\n", 1)'
expect "an Unreleased entry names a path that is not there" 1 run changelog
has "is reported" "names \`scripts/gone.sh\`, which is not in the repository"
fresh; edit CHANGELOG.md 's.replace("### Changed\n", "### Changed\n- `docs/REQ-YYYY-NNN.json` and `scripts/*-test.sh` are patterns, not paths.\n", 1)'
expect "a placeholder or a glob is not a path" 0 run changelog

echo "# method: the V model against the files"
fresh
expect "the method check passes on an unmodified copy" 0 run method
fresh; printf '# Validation\n' >"$t/phases/lifecycle/validation.md"
expect "a placeholder that has gained a file" 1 run method
has "is reported" "Validation is a placeholder, and phases/lifecycle/validation.md is its file"
fresh; edit phases/README.md 's.replace("(lifecycle/verification.md) | 7. Product", "(lifecycle/verify.md) | 7. Product", 1)'
expect "a stage-table row that names a file that is not there" 1 run method
has "is reported" "the row names phases/lifecycle/verify.md, which is not a stage or process file"
fresh; edit phases/cross-cutting/risk.md 's.replace("# Risk Management", "# Risk Register", 1)'
expect "a file whose title is not its row's name" 1 run method
has "is reported" "the row's file phases/cross-cutting/risk.md is titled \"Risk Register\""
fresh; edit phases/README.md 's.replace("| Architecture and design | Integration | Both placeholders |", "| Architecture and design | Integration | Exists |", 1)'
expect "a pairing of two placeholders that is not called that" 1 run method
has "is reported" "the State says \"Exists\", and Architecture and design and Integration have no file"
fresh; edit phases/README.md 's.replace("| Stakeholder expectations and concept of operations | Validation |", "| Validation | Stakeholder expectations and concept of operations |", 1)'
expect "a pairing with its two sides the wrong way round" 1 run method
has "is reported" "Validation is on the Right of the V in the stage table, and in the left column here"
fresh; edit phases/lifecycle/verification.md 's.replace("](requirements.md", "](#requirements-md", s.count("](requirements.md"))'
expect "a pairing whose right-hand file does not link its partner" 1 run method
has "is reported" "Verification is paired with Requirements on the V"
fresh; edit phases/lifecycle/requirements.md 's.replace("](verification.md", "](#verification-md", s.count("](verification.md"))'
expect "a pairing whose left-hand file does not link its partner" 1 run method
has "is reported" "Requirements is paired with Verification on the V"
fresh; edit phases/README.md 's.replace("| Right | Validation | Placeholder, no content yet | 8. Product Validation (§5.4) |", "", 1)'
expect "a right-side stage that is in the stage table no more, but is still paired" 1 run method
fresh; edit phases/README.md 's.replace("17. Decision Analysis (§6.8)", "Decision Analysis (§6.8)", 1)'
expect "a process number that is in no row" 1 run method
has "is reported" "process number 17 is in 0 rows"
fresh; edit phases/README.md 's.replace("8 with a file and 9\nnamed placeholders", "9 with a file and 8\nnamed placeholders", 1)'
expect "a count of files and placeholders that is wrong" 1 run method
has "is reported" "says \"9 with a file and 8 named placeholders\"; the tables have 8 processes with a file and 9 placeholders"
fresh; edit phases/README.md 's.replace("Empty cells, 12 of 96", "Empty cells, 11 of 96", 1)'
expect "a count of empty cross-reference cells that is wrong" 1 run method
has "is reported" "the cross-reference has 12 empty of 96"
fresh; python3 - "$t/phases/README.md" <<'EOF'
import re, sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
open(p, "w", encoding="utf-8").write(re.sub(r"\n\| Validation \| §5\.4[^\n]*", "", s, count=1))
EOF
expect "a stage with no row in the handbook cross-reference" 1 run method
has "is reported" "Validation has no row in the handbook cross-reference"
fresh; edit README.md 's.replace("integration, validation.", "integration.", 1)'
expect "a README placeholders sentence that leaves a placeholder out" 1 run method
has "is reported" "does not name \"validation\""
fresh; edit README.md 's.replace("technical planning, requirements management", "technical planning, risk management, requirements management", 1)'
expect "a README placeholders sentence that names a process that has a file" 1 run method
has "is reported" "names \"risk management\", which the index does not list as a placeholder"
fresh; printf '# Architecture and design\n' >"$t/phases/lifecycle/architecture.md"
expect "the whole check also reports a placeholder that has a file" 1 run
fresh; printf 'method\tphases/README.md\tprocess number 17\tA reason\n' >>"$t/docs/consistency-allow.tsv"
expect "an exception that suppresses nothing in method fails" 1 run method
has "and is reported" "this exception suppresses nothing"

echo "# exceptions"
fresh; printf 'changelog\tCHANGELOG.md\t^scripts/never-there\\.sh$\tA reason\n' >>"$t/docs/consistency-allow.tsv"
expect "an exception that suppresses nothing fails" 1 run
has "and is reported" "this exception suppresses nothing"
fresh; edit CHANGELOG.md 's.replace("### Changed\n", "### Changed\n- `scripts/gone.sh` is removed.\n", 1)'
printf 'changelog\tCHANGELOG.md\t^scripts/gone\\.sh$\tRemoved on purpose\n' >>"$t/docs/consistency-allow.tsv"
expect "an exception with a reason lets a removed path through" 0 run
fresh; printf 'changelog\tCHANGELOG.md\n' >>"$t/docs/consistency-allow.tsv"
expect "a malformed exception row fails" 1 run
has "and is reported" "expected 4 tab-separated fields"

echo "# this repository"
expect "the framework is consistent with itself" 0 "$check"

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; fi
[ "$fails" -eq 0 ]
