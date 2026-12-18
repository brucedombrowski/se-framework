#!/usr/bin/env bash
# Tests for scripts/citation-check.py. Builds a synthetic repository in a temp
# directory (invented standards EX-STD-100 and EX-PAY-200, plus two real
# designations used only as text), then exercises extraction, the register and
# every failure the check reports. The online check runs against file:// URLs,
# so no network is used. The last test runs the check on this repository.
#
# Usage:  scripts/citation-check-test.sh        (exit 0 = all passed)
#
# Requires: bash 3.2+, python3 3.8+, shasum or sha256sum.

set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
check="$here/citation-check.py"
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
has()   { if grep -qF -- "$2" "$3"; then ok "$1"; else bad "$1 (missing: $2)"; cat "$3"; fi; }
lacks() { if grep -qF -- "$2" "$3"; then bad "$1 (unexpected: $2)"; else ok "$1"; fi; }
sha()   { if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1"; else sha256sum "$1"; fi | cut -d' ' -f1; }
run()   { "$check" --root "$work" "$@"; }

mkdir -p docs phases templates src
printf 'the text of EX-STD-100\n' >src/ex-std-100.txt
printf 'catalogue page\n' >src/ex-pay-200.html

# Sources: an open standard with a checksum, a paywalled one without, and the
# two real designations the control and revision rules need.
sources() {
  printf 'document\trevision\ttitle\taccess\turl\tsha256\tfetched\tmatch\theader\tnote\n'
  printf 'EX-STD-100\tRev. 2\tExample Standard\topen\tfile://%s/src/ex-std-100.txt\t%s\t2026-01-01\tEX-STD-100\tEX\t-\n' "$work" "$1"
  printf 'EX-PAY-200\t2020\tExample Paywalled\tpaywalled\tfile://%s/src/ex-pay-200.html\t-\t2026-01-01\tEX-PAY-200\t-\t-\n' "$work"
  printf 'NIST SP 800-53\tRev. 5\tControls\topen\tfile://%s/src/missing.pdf\t-\t2026-01-01\t(?:NIST )?(?:SP )?800-53(?!\\d)\t-\t-\n' "$work"
}
sources "$(sha src/ex-std-100.txt)" >docs/citation-sources.tsv

cat >README.md <<'F'
# Example

EX-STD-100 Rev. 2 §3.1 asks for a register, and
Appendix B gives the scale.

- Change control (NIST SP 800-53 CM-3).
- A second person approves (AC-5).

| Standard | Use | Access |
|---|---|---|
| EX-STD-100 | Register | Open: [here](https://example.org/) |
| EX-PAY-200 | Vocabulary | Paywalled; informative only |

| Stage | EX |
|---|---|
| Requirements | §4.2 |
| Design | §4.3, §4.4 |
F
cat >phases/req.md <<'F'
## Normative

| Standard | Used for |
|---|---|
| EX-STD-100 Rev. 2 | Register |
F
printf '{ "standard": "EX-STD-100", "section": "Section 5" }\n' >templates/example.json
mkdir -p docs/reviews && printf 'A record that quotes EX-STD-999 §9.\n' >docs/reviews/old.md
# scripts/ is scanned, shell files included. The check and its own test hold
# patterns and invented standards, so they are not.
mkdir -p scripts
printf '#!/bin/sh\n# Prints the register that EX-STD-100 §6.1 asks for.\necho "EX-STD-100, Example Standard"\n' >scripts/tool.sh
printf '# A pattern for EX-STD-999, not a citation.\n' >scripts/citation-check.py
printf '# A fixture that names EX-STD-999.\n' >scripts/citation-check-test.sh

echo "# extraction"
run --list >list.txt 2>&1
has "a section after the document is attributed to it" "$(printf 'README.md:3\tEX-STD-100\t§3.1')" list.txt
has "a wrapped paragraph is one claim" "$(printf 'README.md:3\tEX-STD-100\tAppendix B')" list.txt
has "a control id cites SP 800-53 on a line that names it" "$(printf 'README.md:6\tNIST SP 800-53\tCM-3')" list.txt
has "a control id cites SP 800-53 on a line that does not" "$(printf 'README.md:7\tNIST SP 800-53\tAC-5')" list.txt
has "a column whose header names a document cites it" "$(printf 'README.md:16\tEX-STD-100\t§4.2')" list.txt
has "a cell with two sections gives two claims" "$(printf 'README.md:17\tEX-STD-100\t§4.4')" list.txt
has "a mention with no section is a claim on the document" "$(printf 'README.md:12\tEX-PAY-200\t-')" list.txt
has "a non-Markdown file is read by line" "$(printf 'templates/example.json:1\tEX-STD-100\tSection 5')" list.txt
lacks "review records are not scanned" "old.md" list.txt
has "a comment in a shell script is a claim" "$(printf 'scripts/tool.sh:2\tEX-STD-100\t§6.1')" list.txt
has "and so is a string the script prints" "$(printf 'scripts/tool.sh:3\tEX-STD-100\t-')" list.txt
lacks "the check itself is not scanned" "scripts/citation-check.py" list.txt
lacks "and neither is its test" "scripts/citation-check-test.sh" list.txt

echo "# register"
expect "an empty register fails the check" 1 run
has "every citation is reported as NEW" "NEW        README.md cites EX-STD-100 §3.1" out.txt
expect "--update without a date leaves rows unverified" 1 run --update
has "unverified rows fail" "UNVERIFIED CIT-0001" out.txt
expect "--update --verified dates them and the check passes" 0 run --update --verified 2026-11-22
has "the register carries the source checksum" "$(sha src/ex-std-100.txt)" docs/citations.tsv
has "the register carries the access value" "paywalled" docs/citations.tsv
expect "a second run with nothing changed passes" 0 run
cp docs/citations.tsv before.tsv
expect "--update with nothing changed passes" 0 run --update
if cmp -s before.tsv docs/citations.tsv; then ok "and rewrites the register byte for byte"; else bad "register changed on a no-op update"; fi
expect "--verified without --update is a usage error" 2 run --verified 2026-11-22
expect "--verified takes a date" 2 run --update --verified today

echo "# ratchet"
cp README.md README.keep
sed 's/§3\.1 asks for a register/§3.1 asks for two registers/' README.keep >README.md
expect "an edited claim fails" 1 run
has "it is reported as CHANGED" "CHANGED" out.txt
has "with the file and the section" "the text citing EX-STD-100 §3.1 was edited" out.txt
lacks "a claim on another line is not disturbed" "CM-3" out.txt
id_before="$(grep -F "$(printf 'EX-STD-100\tRev. 2\t§3.1')" docs/citations.tsv | cut -f1)"
expect "--update resets the changed row to unverified" 1 run --update
has "the changed row is the unverified one" "UNVERIFIED $id_before" out.txt
has "an unchanged row keeps its date" "$(printf 'CM-3\tREADME.md')" docs/citations.tsv
cp README.keep README.md
run --update --verified 2026-11-22 >/dev/null 2>&1

printf '\nAlso see EX-STD-100 §7.\n' >>README.md
expect "a new citation fails" 1 run
has "it is reported as NEW" "NEW        README.md cites EX-STD-100 §7" out.txt
cp README.keep README.md

grep -v 'AC-5' README.keep >README.md
expect "a removed citation fails" 1 run
has "it is reported as GONE" "no longer cites NIST SP 800-53 AC-5" out.txt
expect "--update drops the row" 0 run --update --verified 2026-11-22
has "and says how many" "(1 dropped)" out.txt
cp README.keep README.md
run --update --verified 2026-11-22 >/dev/null 2>&1
has "a re-added citation gets a new id, not a reused one" "$(printf 'CIT-0014\tNIST SP 800-53\tRev. 5\tAC-5')" docs/citations.tsv
lacks "the dropped id stays retired" "CIT-0008" docs/citations.tsv

echo "# rules"
printf '\nAlso MIL-STD-999 applies.\n' >>README.md
expect "a standard with no sources row fails" 1 run
has "it is reported as UNKNOWN" "UNKNOWN    README.md:19 cites MIL-STD-999" out.txt
cp README.keep README.md

printf '\nSee NIST SP 800-53 Rev. 4 CM-3 too.\n' >>README.md
expect "a revision the sources file does not list fails" 1 run
has "it is reported as REVISION" "REVISION   README.md:19 names revision 4 of NIST SP 800-53" out.txt
cp README.keep README.md

sed 's/| EX-PAY-200 | Vocabulary | Paywalled; informative only |/| EX-PAY-200 | Vocabulary | Open: [x](https:\/\/example.org\/) |/' README.keep >README.md
expect "Open on a paywalled document fails" 1 run
has "it is reported as ACCESS" "ACCESS     README.md:12 says Open, and EX-PAY-200 is paywalled" out.txt
sed 's/| EX-STD-100 | Register | Open: .*/| EX-STD-100 | Register | Paywalled |/' README.keep >README.md
expect "Paywalled on an open document fails" 1 run
has "it is reported as ACCESS too" "ACCESS     README.md:11 says Paywalled, and EX-STD-100 is open" out.txt
cp README.keep README.md

printf '{ "standard": "EX-PAY-200" }\n' >templates/fixture.json
run --update --verified 2026-11-22 >out.txt 2>&1
has "a paywalled standard in a requirement's standard field fails" "NORMATIVE  templates/fixture.json:1 makes EX-PAY-200 normative" out.txt
printf '| EX-PAY-200 | Vocabulary |\n' >>phases/req.md
run --update --verified 2026-11-22 >out.txt 2>&1
has "a paywalled standard under a Normative heading fails" "NORMATIVE  phases/req.md:6 makes EX-PAY-200 normative" out.txt
awk -F'\t' 'BEGIN{OFS="\t"} $2=="EX-PAY-200" && ($5=="templates/fixture.json" || $5=="phases/req.md") {$11="waived: test"} {print}' docs/citations.tsv >t.tsv && mv t.tsv docs/citations.tsv
expect "a waiver in the note turns the rule off for that file" 0 run
awk -F'\t' 'BEGIN{OFS="\t"} $2=="EX-PAY-200" && $5=="README.md" {$10="unverifiable"} {print}' docs/citations.tsv >t.tsv && mv t.tsv docs/citations.tsv
expect "unverifiable is accepted in place of a date" 0 run
cp docs/citations.tsv good.tsv
awk -F'\t' 'BEGIN{OFS="\t"} $2=="EX-PAY-200" && $5=="README.md" {$10="soon"} {print}' good.tsv >docs/citations.tsv
expect "any other value is not" 1 run
cp good.tsv docs/citations.tsv

echo "# sources"
cp docs/citation-sources.tsv sources.keep
awk -F'\t' 'BEGIN{OFS="\t"} $1=="EX-STD-100" {$2="Rev. 2 (2026)"} {print}' sources.keep >docs/citation-sources.tsv
expect "a register that disagrees with the sources file fails" 1 run
has "it is reported as STALE" "STALE" out.txt
expect "--update brings it back in line and keeps the dates" 0 run --update
cp sources.keep docs/citation-sources.tsv
run --update >/dev/null 2>&1
printf 'EX-STD-100\tRev. 9\tTwice\topen\t-\t-\t-\tEX-STD-100\t-\t-\n' >>docs/citation-sources.tsv
expect "a document listed twice is an input error" 2 run
cp sources.keep docs/citation-sources.tsv
printf 'only\tthree\tcolumns\n' >>docs/citation-sources.tsv
expect "a short row is an input error" 2 run
cp sources.keep docs/citation-sources.tsv

echo "# online"
expect "matching checksums pass, and an unreachable source is skipped" 0 run --online
has "the matching source is reported" "same       EX-STD-100" out.txt
has "a source with no checksum is only reached" "reached    EX-PAY-200" out.txt
has "the unreachable source is skipped, not failed" "skipped    NIST SP 800-53" out.txt
printf 'a later edition\n' >>src/ex-std-100.txt
expect "a source whose bytes changed fails" 1 run --online
has "it is reported as CHECKSUM" "CHECKSUM   EX-STD-100" out.txt
expect "without --online nothing is fetched and the check passes" 0 run
lacks "and no source line is printed" "EX-STD-100:" out.txt
rm src/ex-std-100.txt src/ex-pay-200.html
expect "with no source reachable the online run is clean" 0 run --online
has "and says it was offline" "offline: no source could be reached" out.txt

echo "# this repository"
expect "the committed register matches the repository" 0 "$check"

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; fi
[ "$fails" -eq 0 ]
