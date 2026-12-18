#!/usr/bin/env bash
# Tests for scripts/ver.sh. Builds a synthetic project in a temp directory
# (no real requirements, code, or identifiers), then exercises the generator
# and --check against it.
#
# Usage:  scripts/ver-test.sh        (exit 0 = all passed)

set -uo pipefail

ver="$(cd "$(dirname "$0")" && pwd)/ver.sh"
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

mkdir -p docs src ci
cat >src/audit.py <<'F'
# synthetic module
def write_entry(principal, outcome):
    record = {"principal": principal, "outcome": outcome}
    return append_only(record)
F
cat >ci/checks.yml <<'F'
steps:
  - run: scripts/inventory.sh --check
  - run: grep -E 'socket|urllib' src/ && exit 1
  - run: echo `date`
F

# write_req [extra]: extra is one more requirement object, with a leading comma.
write_req() {
cat >docs/REQ-2026-001.json <<F
{
  "document_id": "REQ-2026-001",
  "title": "Synthetic Requirements Specification",
  "version": "1.0",
  "date": "2026-01-01",
  "categories": [
    {
      "name": "Audit",
      "standard": "NIST SP 800-53 Rev. 5",
      "requirements": [
        {"id": "REQ-1.1", "standard": "NIST SP 800-53 Rev. 5", "section": "AU-3",
         "text": "The system SHALL record the principal and outcome of every write.",
         "priority": "mandatory", "verification": "inspection",
         "evidence": [
           {"file": "src/audit.py", "pattern": "\"principal\": principal"},
           {"file": "src/audit.py", "pattern": "append_only(record)"}
         ]},
        {"id": "REQ-1.2", "standard": "NIST SP 800-53 Rev. 5", "section": "SA-10; CM-3",
         "text": "Continuous integration SHALL fail when the inventory is out of date.",
         "priority": "mandatory", "verification": "test",
         "evidence": [
           {"file": "ci/checks.yml", "pattern": "scripts/inventory.sh --check"},
           {"file": "ci/checks.yml", "pattern": "socket|urllib"},
           {"file": "ci/checks.yml", "pattern": "- run: echo \`date\`"}
         ]},
        {"id": "REQ-1.3", "standard": "NIST SP 800-53 Rev. 5", "section": "CM-3",
         "text": "Every change SHALL be reviewed by a person other than its author.",
         "priority": "mandatory", "verification": "inspection",
         "status": "open", "tracking": "#9", "note": "Practised, not yet enforced."}
        ${1:-}
      ]
    }
  ]
}
F
}
extra() {  # extra <fields>: a REQ-1.4 with the given trailing fields
  printf ',{"id": "REQ-1.4", "standard": "NIST SP 800-132", "section": "5.1", "text": "The system SHALL x.", "priority": "mandatory", "verification": "test"%s}' "$1"
}
req=docs/REQ-2026-001.json
out=docs/VER-2026-001.md

echo "# generate"
write_req
expect "generates with exit 0" 0 "$ver" "$req"
lacks "unique anchors draw no warning" "warning" out.txt
has "default output path is beside the REQ" "# VER-2026-001: Verification matrix" "$out"
has "anchor resolves to file:line" '| REQ-1.1 | NIST SP 800-53 Rev. 5 AU-3 | `"principal": principal` | `src/audit.py:3` | inspection | PASS |' "$out"
has "second anchor omits the repeated ID" '|  | NIST SP 800-53 Rev. 5 AU-3 | `append_only(record)` | `src/audit.py:4` | inspection | PASS |' "$out"
has "pattern containing a flag is not read as an option" '`scripts/inventory.sh --check` | `ci/checks.yml:2`' "$out"
has "pipe in a pattern is escaped for the table" '`socket\|urllib` | `ci/checks.yml:3`' "$out"
has "backtick in a pattern gets a double-backtick span" '`` - run: echo `date` `` | `ci/checks.yml:4`' "$out"
has "open requirement renders OPEN with its issue" '| REQ-1.3 | NIST SP 800-53 Rev. 5 CM-3 | Practised, not yet enforced. | tracked in #9 | inspection | **OPEN** |' "$out"
has "summary counts anchors" '| Evidence anchors found | 5 |' "$out"
has "summary counts open requirements" '| Open requirements | 1 |' "$out"

echo "# --check"
expect "--check passes on a fresh matrix" 0 "$ver" --check "$req"
cp "$out" before.md
{ echo '# a new first line'; cat src/audit.py; } >src/audit.tmp && mv src/audit.tmp src/audit.py
expect "--check fails after an anchored line moves" 1 "$ver" --check "$req"
has "--check says the matrix is stale" "is stale" out.txt
same "--check does not modify the matrix" before.md "$out"
expect "regenerating clears the staleness" 0 "$ver" "$req"
has "regenerated matrix has the new line number" '`append_only(record)` | `src/audit.py:5`' "$out"
expect "--check passes again" 0 "$ver" --check "$req"
expect "--check fails when no matrix is committed" 1 "$ver" --check "$req" docs/absent.md
expect "explicit output path is honoured" 0 "$ver" "$req" docs/other.md
same "explicit output matches the default output" "$out" docs/other.md

echo "# defects"
cp "$out" before.md
sed 's/append_only(record)/store(record)/' src/audit.py >src/audit.tmp && mv src/audit.tmp src/audit.py
expect "missing anchor exits 1" 1 "$ver" "$req"
has "missing anchor is named" "MISSING REQ-1.1: 'append_only(record)' not in src/audit.py" out.txt
same "failed run leaves the committed matrix alone" before.md "$out"
expect "--check also exits 1 on a missing anchor" 1 "$ver" --check "$req"
sed 's/store(record)/append_only(record)/' src/audit.py >src/audit.tmp && mv src/audit.tmp src/audit.py

write_req "$(extra ', "evidence": [{"file": "src/absent.py", "pattern": "x"}]')"
expect "anchor in a nonexistent file exits 1" 1 "$ver" "$req"
has "nonexistent file is named" "MISSING REQ-1.4: 'x' not in src/absent.py" out.txt

write_req "$(extra '')"
expect "requirement with neither evidence nor open status exits 1" 1 "$ver" "$req"
has "orphan requirement is named" "ORPHAN REQ-1.4" out.txt

write_req "$(extra ', "evidence": []')"
expect "empty evidence array exits 1" 1 "$ver" "$req"

write_req "$(extra ', "evidence": [{"file": "src/audit.py", "pattern": ""}]')"
expect "empty pattern does not match line 1" 1 "$ver" "$req"

write_req "$(extra ', "evidence": [{"file": "src/audit.py", "pattern": "no such text\nappend_only(record)"}]')"
expect "a pattern that spans two lines is not found, even if one line of it matches" 1 "$ver" "$req"
has "and the message says why" "MISSING REQ-1.4: the pattern for src/audit.py spans more than one line" out.txt

write_req "$(extra ', "evidence": [{"file": "src/audit.py", "pattern": "append_only(record)"}]' | sed 's/"id": "REQ-1.4", //')"
expect "a requirement with no id exits 1" 1 "$ver" "$req"
has "and is reported" "IDRULE (no id): a requirement has no id" out.txt

echo "# non-unique anchors"
write_req "$(extra ', "evidence": [{"file": "ci/checks.yml", "pattern": "- run:"}]')"
expect "non-unique anchor still generates, exit 0" 0 "$ver" "$req"
has "warning names the requirement, pattern, count and file" "ver.sh: warning: REQ-1.4: '- run:' matches 3 lines in ci/checks.yml; first match (line 2) used" out.txt
has "first match is still the one recorded" '| REQ-1.4 | NIST SP 800-132 5.1 | `- run:` | `ci/checks.yml:2` | test | PASS |' "$out"
expect "--check exits 1 on a non-unique anchor, even with a fresh matrix" 1 "$ver" --check "$req"
has "--check names the non-unique anchor" "REQ-1.4: '- run:' matches 3 lines in ci/checks.yml" out.txt
has "--check says why it failed" "1 non-unique anchor(s)" out.txt
write_req "$(extra ', "evidence": [{"file": "ci/checks.yml", "pattern": "- run: scripts"}]')"
expect "narrowing the pattern to one line generates cleanly" 0 "$ver" "$req"
lacks "unique anchor draws no warning" "warning" out.txt
expect "--check passes once the anchor is unique" 0 "$ver" --check "$req"
lacks "unique anchor draws no warning under --check" "warning" out.txt

echo "# defects, continued"
write_req "$(extra ', "status": "open"')"
expect "open requirement without a tracking issue exits 1" 1 "$ver" "$req"
has "untracked open requirement is named" "UNTRACKED REQ-1.4" out.txt

echo "# deleted requirements"
del() {  # del <fields>: REQ-1.4 with status deleted and the given trailing fields
  extra ", \"status\": \"deleted\"$1"
}
write_req "$(del ', "deleted_in": "1.1", "superseded_by": ["REQ-1.1", "REQ-1.2"], "note": "Split in two."')"
expect "deleted requirement without evidence exits 0" 0 "$ver" "$req"
has "deleted requirement stays in the matrix as DELETED" '| REQ-1.4 | NIST SP 800-132 5.1 | Split in two. | deleted in 1.1; superseded by REQ-1.1, REQ-1.2 | test | DELETED |' "$out"
has "summary counts deleted requirements" '| Deleted requirements | 1 |' "$out"
has "run message counts deleted requirements" "1 deleted" out.txt
expect "--check passes with a deleted requirement" 0 "$ver" --check "$req"

write_req "$(del ', "deleted_in": "2026-03-01"')"
expect "deleted requirement with no successor exits 0" 0 "$ver" "$req"
has "no successor is stated, with a date as the baseline" '| deleted in 2026-03-01; no successor | test | DELETED |' "$out"

write_req "$(del ', "deleted_in": "1.1", "superseded_by": []')"
expect "empty superseded_by list exits 0" 0 "$ver" "$req"

write_req "$(del '')"
expect "deleted requirement without deleted_in exits 1" 1 "$ver" "$req"
has "missing deleted_in is named" "IDRULE REQ-1.4: status is deleted but deleted_in is empty" out.txt

write_req "$(del ', "deleted_in": "1.1", "superseded_by": ["REQ-9.9"]')"
expect "superseded_by naming an absent ID exits 1" 1 "$ver" "$req"
has "absent successor is named" "IDRULE REQ-1.4: superseded_by names REQ-9.9, which is not in" out.txt

write_req "$(del ', "deleted_in": "1.1", "superseded_by": ["REQ-1.4"]')"
expect "superseded_by naming itself exits 1" 1 "$ver" "$req"
has "self-reference is named" "IDRULE REQ-1.4: superseded_by names itself" out.txt

write_req "$(del ', "deleted_in": "1.1", "superseded_by": ["REQ-1.5"]'),$(del ', "deleted_in": "1.1"' | sed 's/^,//; s/REQ-1.4/REQ-1.5/')"
expect "superseded_by naming a deleted ID exits 1" 1 "$ver" "$req"
has "deleted successor is named" "IDRULE REQ-1.4: superseded_by names REQ-1.5, which is itself deleted" out.txt

write_req "$(del ', "deleted_in": "1.1", "evidence": [{"file": "src/audit.py", "pattern": "append_only(record)"}]')"
expect "deleted requirement that still lists evidence exits 1" 1 "$ver" "$req"
has "evidence on a deleted requirement is named" "IDRULE REQ-1.4: status is deleted but evidence is listed" out.txt

echo "# reused IDs"
write_req "$(extra ', "status": "open", "tracking": "#10"' | sed 's/REQ-1.4/REQ-1.1/')"
expect "an ID that appears twice exits 1" 1 "$ver" "$req"
has "duplicate ID is named" "IDRULE REQ-1.1: appears more than once" out.txt

if command -v git >/dev/null; then
  g() { git -c user.name=test -c user.email=test@example.invalid "$@"; }
  g init -q . && write_req "$(extra ', "status": "open", "tracking": "#10"')"
  g add "$req" && g commit -q -m "baseline 1.0"
  expect "--since passes when nothing changed" 0 "$ver" --since HEAD "$req"
  expect "--since and --check combine in either order" 0 "$ver" --since HEAD --check "$req"

  write_req "$(del ', "deleted_in": "1.1"'),$(extra ', "status": "open", "tracking": "#11"' | sed 's/^,//; s/REQ-1.4/REQ-1.5/')"
  expect "--since passes when an ID is deleted and a fresh one added" 0 "$ver" --since HEAD "$req"
  g add "$req" && g commit -q -m "baseline 1.1"

  write_req "$(extra ', "status": "open", "tracking": "#11"' | sed 's/REQ-1.4/REQ-1.5/')"
  expect "--since fails when an ID disappears" 1 "$ver" --since HEAD "$req"
  has "vanished ID is named" "IDRULE REQ-1.4: in $req at HEAD, now absent" out.txt
  expect "without --since the same document passes" 0 "$ver" "$req"

  write_req "$(extra ', "status": "open", "tracking": "#12"'),$(extra ', "status": "open", "tracking": "#11"' | sed 's/^,//; s/REQ-1.4/REQ-1.5/')"
  expect "--since fails when a deleted ID is live again" 1 "$ver" --since HEAD "$req"
  has "reused ID is named" "IDRULE REQ-1.4: deleted at HEAD, now live" out.txt

  expect "--since with an unknown ref exits 2" 2 "$ver" --since no-such-ref "$req"
  cp "$req" docs/REQ-new.json
  expect "--since passes for a REQ document absent at the ref" 0 "$ver" --since HEAD docs/REQ-new.json docs/new.md
  expect "--since without a ref exits 2" 2 "$ver" --since
else
  echo "skip - git not found, --since cases not run"
fi

write_req
expect "restored fixture generates cleanly again" 0 "$ver" "$req"

echo "# hostile and malformed input"
cp "$out" before.md
expect "a flag after the REQ document exits 2" 2 "$ver" "$req" --check
has "and says flags come first" "flags come before REQ.json" out.txt
if [ -e ./--check ]; then bad "a file named --check was written"; rm -f ./--check; else ok "no file named --check is written"; fi
same "and the matrix is left alone" before.md "$out"
expect "an unknown flag in place of the REQ document exits 2" 2 "$ver" --chek "$req"
cp "$req" ./-dash.json
expect "a REQ path that starts with - is refused by name" 2 "$ver" -dash.json
expect "the same file as ./-dash.json is read" 0 "$ver" ./-dash.json dash.md
mkdir -p "dir with space"
cp "$req" "dir with space/REQ 1.json"
expect "a path with spaces generates" 0 "$ver" "dir with space/REQ 1.json"
if [ -f "dir with space/VER-2026-001.md" ]; then ok "and the default output lands beside it"; else bad "no output beside a REQ path with spaces"; fi
echo 'not json' >broken.json
expect "a REQ document that is not JSON exits 2" 2 "$ver" broken.json
has "and says so" "is not a JSON object" out.txt
lacks "without a raw jq error" "jq: error" out.txt
echo '[]' >array.json
expect "a JSON array exits 2" 2 "$ver" array.json
echo '{"document_id": "REQ-2026-009"}' >nocat.json
expect "a document with no categories exits 2" 2 "$ver" nocat.json
has "and names what is missing" "needs a categories array" out.txt
echo '{"document_id": "REQ-2026-009", "categories": [{"requirements": [{"id": "REQ-1.1", "evidence": ["src/audit.py"]}]}]}' >evstr.json
expect "evidence that is not a list of objects exits 2" 2 "$ver" evstr.json
has "and names the field" "every evidence value must be a list" out.txt
echo '{"categories": []}' >noid.json
expect "a document with no document_id exits 2" 2 "$ver" noid.json
echo '{"document_id": "REQ-/../../escaped", "categories": []}' >docs/slash.json
expect "a document_id that holds a path exits 2" 2 "$ver" docs/slash.json
has "and says why" "contains '/'" out.txt
cat >pipe.json <<'F'
{"document_id": "REQ-2026-008", "version": "1.0", "categories": [{"requirements": [
  {"id": "REQ|1", "standard": "S", "section": "1", "priority": "mandatory", "verification": "test",
   "evidence": [{"file": "src/audit.py", "pattern": "append_only(record)"}]}]}]}
F
expect "an ID that holds a pipe generates" 0 "$ver" pipe.json pipe.md
has "and the pipe is escaped in the table" '| REQ\|1 | S 1 |' pipe.md
printf 'caf\303\251 \342\200\224 ok\n' >src/unicode.txt
printf '{"document_id": "REQ-2026-007", "categories": [{"requirements": [{"id": "REQ-1.1", "priority": "mandatory", "verification": "inspection", "evidence": [{"file": "src/unicode.txt", "pattern": "caf\303\251 \342\200\224"}]}]}]}' >unicode.json
expect "a non-ASCII anchor is found under LC_ALL=C" 0 env LC_ALL=C "$ver" unicode.json unicode.md
has "at its line" 'src/unicode.txt:1' unicode.md

echo "# priority and verification"
# field_req <fields>: a one-requirement document; <fields> replaces the two
# enumerated fields.
field_req() {
  printf '{"document_id": "REQ-2026-006", "version": "1.0", "categories": [{"requirements": [{"id": "REQ-1.1", "standard": "S", "section": "1", "text": "The system SHALL x.", %s "evidence": [{"file": "src/audit.py", "pattern": "append_only(record)"}]}]}]}' "$1" >field.json
  rm -f field.md
}
for p in mandatory recommended optional; do
  field_req "\"priority\": \"$p\", \"verification\": \"test\","
  expect "priority $p is accepted" 0 "$ver" field.json field.md
done
for v in inspection test analysis; do
  field_req "\"priority\": \"mandatory\", \"verification\": \"$v\","
  expect "verification $v is accepted" 0 "$ver" field.json field.md
done
has "the method reaches the matrix" "| analysis | PASS |" field.md
has "summary row for the two fields" "| Priority or verification values off the list | 0 |" field.md
field_req '"priority": "mandatory", "verification": "by guessing",'
expect "an unknown verification exits 1" 1 "$ver" field.json field.md
has "and names the value and the list" 'FIELD REQ-1.1: verification is "by guessing"; use inspection, test or analysis' out.txt
if [ -f field.md ]; then bad "matrix written despite an unknown verification"; else ok "and the matrix is not written"; fi
field_req '"priority": "high", "verification": "test",'
expect "an unknown priority exits 1" 1 "$ver" field.json field.md
has "and names the value and the list" 'FIELD REQ-1.1: priority is "high"; use mandatory, recommended or optional' out.txt
field_req '"priority": "Mandatory", "verification": "Inspection",'
expect "the values are case-sensitive" 1 "$ver" field.json field.md
has "both are reported" "2 defect(s)" out.txt
field_req '"priority": ["mandatory"], "verification": "test",'
expect "a priority that is not a string exits 1" 1 "$ver" field.json field.md
field_req '"verification": "test",'
expect "a live requirement with no priority exits 1" 1 "$ver" field.json field.md
has "and says so" "FIELD REQ-1.1: no priority" out.txt
field_req '"priority": "mandatory",'
expect "a live requirement with no verification exits 1" 1 "$ver" field.json field.md
has "and says so" "FIELD REQ-1.1: no verification" out.txt
write_req ',{"id": "REQ-1.4", "text": "The system SHALL x.", "status": "deleted", "deleted_in": "1.1"}'
expect "a deleted requirement may carry neither field" 0 "$ver" "$req"
write_req ',{"id": "REQ-1.4", "text": "The system SHALL x.", "verification": "demonstration", "status": "deleted", "deleted_in": "1.1"}'
expect "a deleted requirement with an unknown verification exits 1" 1 "$ver" "$req"
write_req "$(extra ', "status": "open", "tracking": "#9"' | sed 's/"verification": "test"/"verification": "review"/')"
expect "an open requirement with an unknown verification exits 1" 1 "$ver" "$req"
has "and names it" 'FIELD REQ-1.4: verification is "review"' out.txt
write_req
expect "the base document generates again" 0 "$ver" "$req"

echo "# usage"
expect "no arguments exits 2" 2 "$ver"
has "usage text is printed" "Usage:  scripts/ver.sh [--check] [--since REF] REQ.json [VER.md]" out.txt
has "usage text ends at its last line" "the REQ path is printed as given." out.txt
lacks "usage text stops before the next comment" "Requires:" out.txt
lacks "usage text leaves out its end marker" "(end of usage)" out.txt
# J-09 of the 2026-11-22 script review: --help is not an error.
expect "--help exits 0" 0 "$ver" --help
"$ver" --help >help.out 2>help.err
if [ -s help.out ] && [ ! -s help.err ]; then ok "--help prints on stdout, nothing on stderr"; else bad "--help: stdout/stderr"; fi
expect "-h does the same" 0 "$ver" -h
"$ver" >usage.out 2>usage.err; code=$?
if [ "$code" -eq 2 ] && [ ! -s usage.out ] && grep -q '^Usage:' usage.err; then ok "a usage error still exits 2, with the usage on stderr"; else bad "usage error: exit $code"; fi
"$ver" --help >out.txt 2>&1
has "--help prints the usage text, first line" "Usage:  scripts/ver.sh [--check] [--since REF] REQ.json [VER.md]" out.txt
has "--help prints the --check line on ambiguous anchors" "or if any anchor matches more than one line" out.txt
has "--help prints the usage text, last line" "the REQ path is printed as given." out.txt
expect "nonexistent REQ exits 2" 2 "$ver" docs/absent.json
lacks "usage errors are not shell errors" "unbound variable" out.txt

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
