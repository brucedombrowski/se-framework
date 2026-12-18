#!/usr/bin/env bash
# Tests for scripts/risk.sh. Builds a synthetic register and requirements
# document in a temp directory (no real risks, requirements, or identifiers),
# then exercises validation, rendering and --check against them.
#
# Usage:  scripts/risk-test.sh        (exit 0 = all passed)
#
# Requires: bash 3.2+, jq 1.6+.

set -uo pipefail

risk="$(cd "$(dirname "$0")" && pwd)/risk.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work" || exit 2

fails=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fails=$((fails + 1)); }
# expect <description> <expected exit> <command...>; output kept in out.txt
expect() {
  local desc="$1" want="$2" got; shift 2
  "$@" >out.txt 2>&1; got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc"; else bad "$desc (exit $got, wanted $want)"; cat out.txt; fi
}
has()   { if grep -qF -- "$2" "$3"; then ok "$1"; else bad "$1 (missing: $2)"; fi; }
lacks() { if grep -qF -- "$2" "$3"; then bad "$1 (unexpected: $2)"; else ok "$1"; fi; }
same()  { if cmp -s "$2" "$3"; then ok "$1"; else bad "$1"; fi; }

mkdir -p docs
REG=docs/RISK-2026-001.json
REQ=docs/REQ-2026-001.json
MD=docs/RISK-2026-001.md

# REQ-1.3 uses the open/tracking fields from the evidence-anchor schema;
# the other two carry only the base Requirements fields.
cat >"$REQ" <<'F'
{
  "document_id": "REQ-2026-001",
  "title": "Synthetic Requirements Specification",
  "version": "1.0",
  "date": "2026-01-01",
  "categories": [
    {
      "name": "Supply chain",
      "standard": "NIST SP 800-53 Rev. 5",
      "requirements": [
        {"id": "REQ-1.1", "standard": "NIST SP 800-53 Rev. 5", "section": "SR-4",
         "text": "Every component SHALL be pinned by checksum.",
         "priority": "mandatory", "verification": "inspection"},
        {"id": "REQ-1.2", "standard": "NIST SP 800-53 Rev. 5", "section": "RA-5",
         "text": "An advisory scan SHALL run weekly.",
         "priority": "mandatory", "verification": "test"},
        {"id": "REQ-1.3", "standard": "NIST SP 800-53 Rev. 5", "section": "CM-3",
         "text": "Every change SHALL be reviewed by a person other than its author.",
         "priority": "mandatory", "verification": "inspection",
         "status": "open", "tracking": "#9", "note": "Practised, not yet enforced."}
      ]
    }
  ]
}
F

# The sound register. Each failure case below is this file with one edit.
cat >base.json <<'F'
{
  "document_id": "RISK-2026-001",
  "title": "Synthetic Risk Register",
  "version": "1.0",
  "date": "2026-01-01",
  "method": "NIST SP 800-30 Rev. 1.",
  "scale": "Very Low | Low | Moderate | High | Very High",
  "risks": [
    {
      "id": "RISK-1",
      "title": "Compromise of the public component registry",
      "statement": "If a malicious version is published, then the next update could pull it in.",
      "source": "Threat-model review",
      "likelihood": "Low", "impact": "High",
      "controls": ["REQ-1.1", "REQ-1.2"],
      "control_note": "Checksums protect pinned versions; the scan sees it after disclosure.",
      "residual_likelihood": "Very Low", "residual_impact": "High",
      "response": "accept", "owner": "Repository owner", "status": "open",
      "review": "At each release",
      "references": ["docs/DM-2026-005.md"]
    },
    {
      "id": "RISK-2",
      "title": "Review is practised | not enforced",
      "statement": "If a change merges unreviewed, then an error reaches the main line.",
      "source": "REQ-1.3 open",
      "likelihood": "Moderate", "impact": "Moderate",
      "controls": ["REQ-1.3"],
      "control_note": "The only control is not yet met.",
      "residual_likelihood": "Moderate", "residual_impact": "Moderate",
      "response": "mitigate", "owner": "Technical lead", "status": "open",
      "review": "When REQ-1.3 carries evidence",
      "references": ["#9"]
    },
    {
      "id": "RISK-3",
      "title": "Unmaintained component",
      "statement": "If a component stops receiving fixes, then a later flaw has no upstream remedy.",
      "source": "Advisory scan",
      "likelihood": "Low", "impact": "Low",
      "controls": [],
      "residual_likelihood": "Very Low", "residual_impact": "Low",
      "response": "mitigate", "owner": "Technical lead", "status": "closed",
      "review": "Re-opens if the scan reports a new unmaintained advisory",
      "references": ["#6"]
    }
  ]
}
F

# The memorandum RISK-1 cites has to exist (J-13 of the 2026-11-22 script review).
printf '# DM-2026-005: Synthetic decision\n' >docs/DM-2026-005.md

# edit <jq filter>: write the register as base.json with one change.
edit() { jq "$1" base.json >"$REG"; }
# rejects <description> <jq filter> <expected message fragment>
rejects() {
  edit "$2"
  rm -f "$MD"
  expect "$1: exit 1" 1 "$risk" "$REG" "$REQ"
  has "$1: message" "$3" out.txt
  if [ -f "$MD" ]; then bad "$1: view written despite defect"; else ok "$1: view not written"; fi
}

echo "# render"
cp base.json "$REG"
expect "sound register renders" 0 "$risk" "$REG" "$REQ"
has "reports the count" "3 risk(s)" out.txt
has "title line" "# RISK-2026-001: Synthetic Risk Register" "$MD"
has "names its sources" "from \`$REG\` version 1.0" "$MD"
has "row with controls" "| RISK-1 | **Compromise of the public component registry** | Low | High | REQ-1.1, REQ-1.2 | Very Low / High | accept | Repository owner | open |" "$MD"
has "open requirement is marked on the control" "REQ-1.3 (open)" "$MD"
has "pipe in a title is escaped in the table" 'practised \| not enforced' "$MD"
has "empty controls render as none" "| Low | Low | none |" "$MD"
has "detail carries the statement" "**Statement.** If a malicious version is published" "$MD"
has "detail carries the review trigger" "**Review.** At each release" "$MD"
lacks "absent control_note prints no empty heading" "**Controls.** null" "$MD"
has "summary: risks" "| Risks | 3 |" "$MD"
has "summary: open" "| Open | 2 |" "$MD"
has "summary: closed" "| Closed | 1 |" "$MD"
has "summary: accepted" "| Accepted (response = accept) | 1 |" "$MD"
has "summary: open risk whose only control is open" "| Open with no control in effect | 1 |" "$MD"

echo "# reproducible"
cp "$MD" first.md
expect "second run succeeds" 0 "$risk" "$REG" "$REQ"
same "second run is byte-identical" first.md "$MD"
expect "--check passes on a fresh view" 0 "$risk" --check "$REG" "$REQ"
expect "explicit output path" 0 "$risk" "$REG" "$REQ" other.md
same "explicit output matches the default" first.md other.md

echo "# --check"
edit '.risks[0].residual_likelihood = "Low"'
expect "--check fails when the register changed" 1 "$risk" --check "$REG" "$REQ"
has "stale message" "is stale" out.txt
same "--check does not rewrite the view" first.md "$MD"
rm -f "$MD"
cp base.json "$REG"
expect "--check fails when the view is missing" 1 "$risk" --check "$REG" "$REQ"
has "missing message" "does not exist" out.txt

echo "# defects"
rejects "unknown control" '.risks[0].controls += ["REQ-9.9"]' 'RISK-1 names unknown control "REQ-9.9"'
# A deleted requirement keeps its id (ids are permanent), so it is not an
# unknown control. It fails an open risk and is allowed on a closed one.
jq '.categories[0].requirements += [{"id": "REQ-1.4", "status": "deleted",
  "deleted_in": "1.1", "note": "Withdrawn."}]' "$REQ" >req-deleted.json
edit '.risks[0].controls += ["REQ-1.4"]'
rm -f "$MD"
expect "deleted control on an open risk: exit 1" 1 "$risk" "$REG" req-deleted.json
has "deleted control on an open risk: message" 'RISK-1 names control "REQ-1.4", a deleted requirement' out.txt
lacks "deleted control is not reported as unknown" "unknown control" out.txt
if [ -f "$MD" ]; then bad "deleted control: view written despite defect"; else ok "deleted control: view not written"; fi
edit '.risks[1].controls = ["REQ-1.4"]'
expect "deleted requirement as the only control of an open risk: exit 1" 1 "$risk" "$REG" req-deleted.json
edit '.risks[2].controls = ["REQ-1.4"]'
expect "deleted control on a closed risk passes" 0 "$risk" "$REG" req-deleted.json
has "and the view marks it" "| Low | Low | REQ-1.4 (deleted) |" "$MD"
expect "and --check agrees" 0 "$risk" --check "$REG" req-deleted.json
cp base.json "$REG"
expect "a deleted requirement no risk names changes nothing" 0 "$risk" "$REG" req-deleted.json
lacks "and no control is marked deleted" "(deleted)" "$MD"

rejects "controls not an array" '.risks[0].controls = "REQ-1.1"' "RISK-1 controls is not an array"
rejects "controls missing" 'del(.risks[2].controls)' "RISK-3 controls is not an array"
rejects "rating off the scale" '.risks[0].likelihood = "Medium"' 'RISK-1 likelihood is "Medium"'
rejects "residual rating missing" 'del(.risks[1].residual_impact)' "RISK-2 residual_impact is null"
rejects "unknown response" '.risks[1].response = "ignore"' 'RISK-2 response is "ignore"'
rejects "unknown status" '.risks[1].status = "deleted"' 'RISK-2 status is "deleted"'
rejects "no owner" '.risks[0].owner = " "' "RISK-1 has no owner"
rejects "no review trigger" 'del(.risks[0].review)' "RISK-1 has no review"
rejects "no statement" 'del(.risks[1].statement)' "RISK-2 has no statement"
rejects "accepted without a decision memo" '.risks[0].references = ["#4"]' "RISK-1 is accepted but cites no decision memorandum"
rejects "accepted with no references" 'del(.risks[0].references)' "RISK-1 is accepted but cites no decision memorandum"
rejects "closed without a reference" '.risks[2].references = []' "RISK-3 is closed with no reference"
rejects "duplicate id" '.risks[2].id = "RISK-1"' "RISK-1 appears 2 times"
rejects "missing id" 'del(.risks[1].id)' "risks[1] has no id"
# J-13: the RISK-N form, and a cited memorandum that exists.
rejects "an id that is not RISK-N" '.risks[1].id = "R2"' "R2: id is not of the form RISK-N"
rejects "an id with a suffix" '.risks[1].id = "RISK-2a"' "RISK-2a: id is not of the form RISK-N"
rejects "an id that is a number" '.risks[1].id = 2' "2: id is not of the form RISK-N"
rejects "an accepted risk whose memorandum is not a file" '.risks[0].references = ["docs/DM-2026-099.md"]' \
  "RISK-1 cites DM-2026-099, but there is no file docs/DM-2026-099.md"
rejects "a memorandum cited by a risk that is not accepted" '.risks[1].references = ["#9", "docs/DM-2026-098.md"]' \
  "RISK-2 cites DM-2026-098, but there is no file docs/DM-2026-098.md"
rejects "a bare id is looked for beside the register" '.risks[0].references = ["DM-2026-097"]' \
  "RISK-1 cites DM-2026-097, but there is no file docs/DM-2026-097.md"
rejects "the template placeholder is not a memorandum" '.risks[0].references = ["docs/DM-YYYY-NNN.md"]' \
  "RISK-1 is accepted but cites no decision memorandum"
edit '.risks[0].references = ["DM-2026-005"]'
expect "a bare id whose file is beside the register passes" 0 "$risk" "$REG" "$REQ"
edit '.risks[0].references = ["see docs/DM-2026-005.md, section 2", "#4"]'
expect "a path inside a longer reference passes" 0 "$risk" "$REG" "$REQ"
mv docs/DM-2026-005.md docs/DM-2026-005.away
cp base.json "$REG"
expect "the sound register fails once its memorandum is gone" 1 "$risk" "$REG" "$REQ"
has "and says which file" "RISK-1 cites DM-2026-005, but there is no file docs/DM-2026-005.md" out.txt
mv docs/DM-2026-005.away docs/DM-2026-005.md
# J-19: the example register in the risk phase passes when it is copied, once
# the memorandum it cites exists and the REQ document has its three controls.
phase="$(dirname "$risk")/../phases/cross-cutting/risk.md"
mkdir -p copied/docs
awk '/^```json$/ { on = 1; next } /^```$/ { if (on) exit } on' "$phase" >copied/docs/RISK-example.json
jq '.categories[0].requirements |= map(.id |= (if . == "REQ-1.1" then "REQ-1.5" elif . == "REQ-1.2" then "REQ-1.6" else "REQ-3.2" end))' \
  "$REQ" >copied/docs/REQ-example.json
printf '# DM-2026-001: Synthetic decision\n' >copied/docs/DM-2026-001.md
if grep -q '"references": \["docs/DM-2026-001.md"\]' copied/docs/RISK-example.json; then ok "the phase's example cites a memorandum by a real id"; else bad "the phase's example does not cite docs/DM-2026-001.md"; fi
(cd copied && "$risk" docs/RISK-example.json docs/REQ-example.json) >out.txt 2>&1; code=$?
if [ "$code" -eq 0 ]; then ok "the phase's example register passes risk.sh as copied"; else bad "the phase's example fails risk.sh (exit $code)"; cat out.txt; fi
rejects "references not an array" '.risks[1].references = "#9"' "RISK-2 references is not an array"
rejects "risk is not an object" '.risks += ["RISK-4"]' "risks[3] is not an object"

edit '.risks[0].controls += ["REQ-9.9"] | .risks[1].status = "deleted"'
expect "several defects: exit 1" 1 "$risk" "$REG" "$REQ"
has "several defects: all reported" "2 defect(s)" out.txt

echo "# usage and input"
cp base.json "$REG"
expect "no arguments" 2 "$risk"
expect "register only" 2 "$risk" "$REG"
expect "missing register" 2 "$risk" docs/absent.json "$REQ"
expect "missing requirements" 2 "$risk" "$REG" docs/absent.json
echo 'not json' >broken.json
expect "register is not JSON" 2 "$risk" broken.json "$REQ"
edit 'del(.document_id)'
expect "no document_id" 2 "$risk" "$REG" "$REQ"
edit 'del(.risks)'
expect "no risks array" 2 "$risk" "$REG" "$REQ"
cp base.json "$REG"
echo '{"document_id": "REQ-2026-002"}' >noreq.json
expect "requirements without categories" 2 "$risk" "$REG" noreq.json

expect "--check after the paths exits 2" 2 "$risk" "$REG" "$REQ" --check
has "and says where it goes" "--check comes before RISK.json" out.txt
if [ -e ./--check ]; then bad "a file named --check was written"; rm -f ./--check; else ok "no file named --check is written"; fi
expect "an unknown flag exits 2" 2 "$risk" --chek "$REG" "$REQ"
# J-09 of the 2026-11-22 script review: --help is not an error.
expect "--help exits 0 with the usage text" 0 "$risk" --help
"$risk" --help >help.out 2>help.err
if [ -s help.out ] && [ ! -s help.err ]; then ok "--help prints on stdout, nothing on stderr"; else bad "--help: stdout/stderr"; fi
expect "-h does the same" 0 "$risk" -h
"$risk" >usage.out 2>usage.err; code=$?
if [ "$code" -eq 2 ] && [ ! -s usage.out ] && grep -q '^Usage:' usage.err; then ok "a usage error still exits 2, with the usage on stderr"; else bad "usage error: exit $code"; fi
"$risk" --help >out.txt 2>&1
has "usage, first line" "Usage:  scripts/risk.sh [--check] RISK.json REQ.json [RISK.md]" out.txt
has "usage, last line" 'written with a leading "./".' out.txt
lacks "usage stops before the exit codes" "Exit:" out.txt
lacks "usage leaves out its end marker" "(end of usage)" out.txt
cp base.json ./-dash.json
expect "a register path that starts with - is refused by name" 2 "$risk" -dash.json "$REQ"
expect "the same file as ./-dash.json is read" 0 "$risk" ./-dash.json "$REQ" dash.md
mkdir -p "dir with space"
cp base.json "dir with space/RISK 1.json"; cp "$REQ" "dir with space/REQ 1.json"
expect "paths with spaces render" 0 "$risk" "dir with space/RISK 1.json" "dir with space/REQ 1.json"
if [ -f "dir with space/RISK-2026-001.md" ]; then ok "and the default output lands beside the register"; else bad "no output beside a register path with spaces"; fi
edit '.document_id = "RISK-/../../escaped"'
expect "a document_id that holds a path exits 2" 2 "$risk" "$REG" "$REQ"
has "and says why" "contains '/'" out.txt
edit '.risks[1].title = "Caf\u00e9 \u2014 review" | .risks[1].owner = "Technical lead\nsecond line"'
expect "non-ASCII text and a newline in a field render" 0 env LC_ALL=C "$risk" "$REG" "$REQ"
has "the newline does not break the table row" "| Technical lead second line | open |" "$MD"
cp base.json "$REG"

echo "# empty register"
edit '.risks = []'
expect "a register with no risks renders" 0 "$risk" "$REG" "$REQ"
has "empty summary" "| Risks | 0 |" "$MD"

echo
if [ "$fails" -eq 0 ]; then echo "All passed."; else echo "$fails failed."; exit 1; fi
