#!/usr/bin/env bash
# Tests for scripts/oscal-clause-hash.py and the public-standards corpus in
# templates/corpus/.
#
# Part 1 runs anywhere: it builds two small invented OSCAL catalogs in a temp
# directory and checks the text rule, the fingerprints, the diff and the
# register re-hash.
#
# Part 2 is the regression fixture. For every corpus directory it fetches the
# pinned public sources (scripts/corpus-fetch.sh, checksums verified), rebuilds
# the register rows, withdrawn lists and revision diff with the corpus's own
# build.sh, and compares them byte for byte with what is committed. Without a
# network and without a cached copy it skips, and says so.
#
# Usage:  scripts/corpus-test.sh             exit 0 = all passed (or skipped)
#         scripts/corpus-test.sh --update    rewrite the committed corpus files
#                                            from the pinned sources
#
# Sources are cached in $CORPUS_CACHE (default: ~/.cache/se-standards-corpus).

set -uo pipefail

scripts="$(cd "$(dirname "$0")" && pwd)"
tool="$scripts/oscal-clause-hash.py"
corpus="$(cd "$scripts/../templates/corpus" && pwd)"
cache="${CORPUS_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/se-standards-corpus}"
update=0
[ "${1:-}" = "--update" ] && update=1

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work" || exit 2

fails=0
skips=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fails=$((fails + 1)); }
expect() {
  local desc="$1" want="$2" got; shift 2
  "$@" >out.txt 2>&1; got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc"; else bad "$desc (exit $got, wanted $want)"; cat out.txt; fi
}
has()   { if grep -qF -- "$2" out.txt; then ok "$1"; else bad "$1 (missing: $2)"; cat out.txt; fi; }
lacks() { if grep -qF -- "$2" out.txt; then bad "$1 (unexpected: $2)"; else ok "$1"; fi; }

# The fingerprint as templates/requirements-source-register.md defines it.
clause_sha256() {
  tr -s '[:space:]' ' ' | sed -e 's/^ //' -e 's/ $//' | tr -d '\n' \
    | shasum -a 256 | cut -d' ' -f1
}

# --- part 1: invented catalogs ----------------------------------------------
python3 - <<'PY' || exit 2
import json

def label(value):
    return {"name": "label", "value": value}
def control(ident, number, title, prose=None, items=(), params=(), subs=(), withdrawn=None):
    out = {"id": ident, "title": title, "props": [label(number)]}
    if params:
        out["params"] = list(params)
    if withdrawn is not None:
        out["props"].append({"name": "status", "value": "withdrawn"})
        out["links"] = [{"rel": rel, "href": "#" + target} for rel, target in withdrawn]
    else:
        statement = {"id": ident + "_smt", "name": "statement"}
        if prose:
            statement["prose"] = prose
        if items:
            statement["parts"] = [{"id": "%s_smt.%d" % (ident, n), "name": "item",
                                   "props": [label(mark)], "prose": text}
                                  for n, (mark, text) in enumerate(items)]
        # guidance is not part of the fingerprint
        out["parts"] = [statement, {"name": "guidance", "prose": "Discussion text, not hashed."}]
    if subs:
        out["controls"] = list(subs)
    return out
def catalog(name, version, *controls):
    doc = {"catalog": {"metadata": {"title": "EX-CAT", "version": version},
                       "groups": [{"id": "ex", "title": "Example", "controls": list(controls)},
                                  {"id": "zz", "title": "Other", "controls": [
                                      control("zz-1", "ZZ-1", "Other Family", "The other family may exist.")]}]}}
    with open(name, "w", encoding="utf-8") as handle:
        json.dump(doc, handle)

POLICY = "The organisation shall keep\n  a sample policy."
catalog("old.json", "1",
    control("ex-1", "EX-1", "Sample Policy", POLICY),
    control("ex-2", "EX-2", "Sample Review",
            items=[("a.", "Review the sample {{ insert: param, ex-2_prm_1 }}; and"),
                   ("b.", "Record the result.")],
            params=[{"id": "ex-2_prm_1", "label": "organization-defined frequency"}],
            subs=[control("ex-2.1", "EX-2(1)", "Sample Alert / Selection",
                          "The system should alert by {{ insert: param, ex-2.1_prm_1 }}.",
                          params=[{"id": "ex-2.1_prm_1", "select": {
                                       "how-many": "one-or-more",
                                       "choice": ["email", "pager", " {{ insert: param, ex-2.1_prm_2 }} "]}},
                                  {"id": "ex-2.1_prm_2", "label": "organization-defined other means"}])]),
    control("ex-3", "EX-3", "Sample Records", "Keep sample records for one year."),
    control("ex-4", "EX-4", "Sample Alerts", "Raise an alert on a sample fault."),
    control("ex-5", "EX-5", "Sample Legacy", withdrawn=[("incorporated-into", "ex-1")]),
    control("ex-8", "EX-8", "Sample Dropped", "This control is dropped without a trace."),
    control("ex-9", "EX-9", "Sample Retired", withdrawn=[("incorporated-into", "ex-1")]))
catalog("new.json", "2",
    control("ex-1", "EX-1", "Sample Policy", POLICY.replace("\n  ", " ")),
    # same words; the parameter was renamed and its label lost its prefix
    control("ex-2", "EX-2", "Sample Review",
            items=[("a.", "Review the sample {{ insert: param, ex-02_odp }}; and"),
                   ("b.", "Record the result.")],
            params=[{"id": "ex-02_odp", "label": "frequency"}],
            subs=[control("ex-2.1", "EX-2(1)", "Sample Alert and Selection",
                          "The system shall alert by {{ insert: param, ex-02.01_odp }}.",
                          params=[{"id": "ex-02.01_odp", "select": {"choice": ["email", "pager"]}}])]),
    control("ex-3", "EX-3", "Sample Records", withdrawn=[("moved-to", "ex-6")]),
    control("ex-4", "EX-4", "Sample Alerts",
            withdrawn=[("incorporated-into", "ex-1"), ("incorporated-into", "ex-2.1")]),
    control("ex-5", "EX-5", "Sample Reuse", "A different control now holds this number."),
    control("ex-6", "EX-6", "Sample Records", "Keep sample records for one year."),
    control("ex-7", "EX-7", "Sample Addition", "Add a new sample control."),
    control("ex-9", "EX-9", "Sample Retired", withdrawn=[("incorporated-into", "ex-2")]))
with open("broken.json", "w", encoding="utf-8") as handle:
    handle.write("{}")
# The right outer shape, the wrong inner one.
with open("noid.json", "w", encoding="utf-8") as handle:
    json.dump({"catalog": {"groups": [{"id": "ex", "controls": [{"title": "No identifier"}]}]}}, handle)
with open("badgroup.json", "w", encoding="utf-8") as handle:
    json.dump({"catalog": {"groups": ["not an object"]}}, handle)
PY

echo "# the text rule and the fingerprint"
expect "prints the text of a control with items and an assignment" 0 "$tool" --text "EX-2" old.json
has "items carry their labels, the assignment reads as published" \
  "a. Review the sample [Assignment: organization-defined frequency]; and b. Record the result."
lacks "the discussion is not part of the text" "Discussion text"
expect "prints a selection with a nested assignment" 0 "$tool" --text "EX-2(1)" old.json
has "selection" \
  "The system should alert by [Selection (one or more): email; pager; [Assignment: organization-defined other means]]."
"$tool" --text "EX-2(1)" new.json >out.txt 2>&1
has "a selection of one" "The system shall alert by [Selection: email; pager]."
expect "a withdrawn control has no text" 2 "$tool" --text "EX-5" old.json
has "and says where it went" "incorporated into EX-1 (Sample Policy)"

if command -v shasum >/dev/null 2>&1; then
  want="$("$tool" --text "EX-2" old.json | clause_sha256)"
  "$tool" old.json >out.txt 2>&1
  has "the fingerprint is the template's clause_sha256 of that text" \
    "$(printf 'EX-2\tSample Review\t-\t%s' "$want")"
  want="$(printf 'The organisation shall keep a\n sample   policy.\n' | clause_sha256)"
  has "whitespace in the source does not change it" "$(printf 'EX-1\tSample Policy\tshall\t%s' "$want")"
else
  echo "skip - shasum not installed"; skips=$((skips + 1))
fi
"$tool" old.json >out.txt 2>&1
lacks "withdrawn controls are not listed with a fingerprint" "EX-5"
expect "--family limits the listing" 0 "$tool" --family zz old.json
has "the family asked for" "ZZ-1"
lacks "and no other" "EX-1"

echo "# --withdrawn"
expect "lists withdrawn controls" 0 "$tool" --withdrawn new.json
has "moved"        "$(printf 'EX-3\tSample Records\tmoved-to\tEX-6')"
has "incorporated" "$(printf 'EX-4\tSample Alerts\tincorporated-into\tEX-1, EX-2(1)')"

echo "# --diff"
expect "diffs the two revisions" 0 "$tool" --diff --old-label "Rev 1" --new-label "Rev 2" old.json new.json
cat out.txt
has "same text, re-wrapped"                  "EX-1     Sample Policy             same"
has "a renamed parameter is not a change"    "EX-2     Sample Review             same"
has "reworded is CHANGED"                    "EX-2(1)  Sample Alert / Selection  CHANGED"
has "with the new title and the level" \
  "Rev 1 EX-2(1) (Sample Alert / Selection) keeps its number in Rev 2; text changed; title -> Sample Alert and Selection; level should -> shall"
has "moved, text compared at the target" \
  "Rev 1 EX-3 (Sample Records) withdrawn in Rev 2: moved to EX-6 (Sample Records); text same"
has "incorporated into two controls" \
  "Rev 1 EX-4 (Sample Alerts) withdrawn in Rev 2: incorporated into EX-1 (Sample Policy), EX-2(1) (Sample Alert and Selection)"
has "a withdrawn number given to another control is called out" \
  "Rev 1 EX-5 (Sample Legacy) was withdrawn; Rev 2 REUSES the number for Sample Reuse"
has "a number that vanished"  "Rev 1 EX-8 (Sample Dropped) is not listed in Rev 2: look for it"
has "a pointer that changed"  "Rev 1 EX-9 (Sample Retired) stays withdrawn; pointer was: incorporated into EX-1 (Sample Policy); in Rev 2: incorporated into EX-2 (Sample Review)"
has "new control"             "Rev 2 EX-7 (Sample Addition) is new"
has "the move target is new too: the old number is the one withdrawn" "Rev 2 EX-6 (Sample Records) is new"
has "counts, controls with text" "Rev 1 controls with text: 3 same, 1 CHANGED, 2 withdrawn (1 moved, 1 incorporated), 1 absent"
has "counts, withdrawn numbers"  "Rev 1 numbers already withdrawn: 1 still listed as withdrawn (1 with a different pointer), 1 reused or reinstated, 0 dropped"
has "counts, new"                "Rev 2: 2 new controls, 0 numbers listed only as withdrawn; 1 titles changed"
lacks "no clause text in the diff" "one year"

echo "# --register"
{
  printf '# invented register\n'
  printf 'document\trevision\tclause\tlabel\ttitle\tlevel\ttext_sha256\tscheme\tkey_id\ttitle_hmac\tread_from\tmarking\trequirements\n'
  "$tool" --family ex old.json | awk -F'\t' -v OFS='\t' '{ print "EX-CAT", "1", $1, $1, $2, $3, $4, "sha256", "", "", "test", "public", "" }'
  printf 'EX-CAT\t2\tEX-7\tEX-7\tSample Addition\t-\t\tsha256\t\t\tscreenshot\tpublic\t\n'
} >register.tsv
expect "register against the revision it was read in exits 0" 0 \
  "$tool" --register register.tsv --revision 1 old.json
lacks "nothing has drifted" "CHANGED"
expect "register against the new revision exits 1" 1 "$tool" --register register.tsv new.json
cat out.txt
has "same"      "EX-1     Sample Policy             same"
has "CHANGED"   "EX-2(1)  Sample Alert / Selection  CHANGED    title now Sample Alert and Selection"
has "withdrawn, with the pointer" "EX-3     Sample Records            withdrawn  moved to EX-6 (Sample Records)"
has "absent"    "EX-8     Sample Dropped            absent"
has "pending"   "EX-7     Sample Addition           pending"

echo "# files it cannot read say so"
expect "not an OSCAL catalog" 2 "$tool" broken.json
expect "a control with no id exits 2, not 1 as drift does" 2 "$tool" noid.json
has "and says the catalog is unreadable" "not a readable OSCAL catalog"
lacks "without a traceback" "Traceback"
expect "a group that is not an object exits 2" 2 "$tool" badgroup.json
lacks "without a traceback" "Traceback"
printf 'clause\ttitle\ttext_sha256\nEX-1\tS\351quence\tabc\n' >latin1.tsv
expect "a register that is not UTF-8 exits 2" 2 "$tool" --register latin1.tsv old.json
has "and says so" "the register is not valid UTF-8"
# A register exported from a spreadsheet starts with a byte order mark (J-14).
{ printf '\357\273\277'; grep -v '^#' register.tsv; } >bom.tsv
expect "a register that starts with a byte order mark is read" 0 \
  "$tool" --register bom.tsv --document EX-CAT --revision 1 old.json
lacks "the first column, document, is still found" "no rows"
expect "--diff needs two catalogs" 2 "$tool" --diff old.json
expect "an unknown control" 2 "$tool" --text "EX-99" old.json

# --- corpus-fetch.sh: its exit codes, with curl replaced by a stub ----------
# The stub writes the bytes of $STUB_BODY, or fails when it is unset, and
# records that it was called. Nothing here touches the network.
echo "# corpus-fetch.sh"
fetch="$scripts/corpus-fetch.sh"
mkdir -p stub fc
cat >stub/curl <<'STUB'
#!/bin/sh
echo called >>"$STUB_LOG"
echo "$*" >>"$STUB_LOG.args"
out=""
while [ $# -gt 0 ]; do
  case "$1" in -o) out="$2"; shift ;; esac
  shift
done
[ -n "${STUB_BODY:-}" ] || exit 7
printf '%s' "$STUB_BODY" >"$out"
STUB
chmod +x stub/curl
export STUB_LOG="$work/stub.log"
stubbed() { PATH="$work/stub:$PATH" "$@"; }
sum_of() { printf '%s' "$1" | { sha256sum 2>/dev/null || shasum -a 256; } | cut -d' ' -f1; }
GOOD="$(sum_of 'pinned bytes')"
# sources <printf format> [args]: write fc/SOURCES.tsv under the usual header
sources() { { printf 'file\tdocument\trevision\turl\tsha256\n'; printf "$@"; } >fc/SOURCES.tsv; }

sources 'a.json\tEX\t1\thttps://example.invalid/a.json\t%s\n' "$GOOD"
rm -rf fd; : >"$STUB_LOG"
STUB_BODY='pinned bytes' expect "a missing file is downloaded and verified: exit 0" 0 stubbed "$fetch" fc fd
if [ "$(cat fd/a.json 2>/dev/null)" = 'pinned bytes' ]; then ok "the file is in DEST"; else bad "the file is not in DEST"; fi
: >"$STUB_LOG"
expect "a file already in DEST with the right checksum: exit 0" 0 stubbed "$fetch" fc fd
if [ -s "$STUB_LOG" ]; then bad "it was downloaded again"; else ok "and it is not downloaded again"; fi
rm -rf fd
STUB_BODY='other bytes' expect "a download with the wrong checksum: exit 1" 1 stubbed "$fetch" fc fd
has "the message gives both checksums" "SOURCES.tsv records $GOOD"
if [ -e fd/a.json ]; then bad "the mismatching file was kept"; else ok "the mismatching file is removed"; fi
rm -rf fd
expect "a download that fails: exit 3" 3 stubbed "$fetch" fc fd
has "the message names the file" "could not download a.json"
if [ -e fd/a.json ] || [ -e fd/a.json.part ]; then bad "a partial file was left"; else ok "no partial file is left"; fi
# J-12 of the 2026-11-22 script review: a stale file does not outlive a failed
# re-download, and redirects are held to https.
mkdir -p fd && printf 'stale bytes' >fd/a.json
expect "a wrong file in DEST and a download that fails: exit 3" 3 stubbed "$fetch" fc fd
has "the message says the stale copy was removed" "a.json: removed the copy in DEST"
if [ -e fd/a.json ] || [ -e fd/a.json.part ]; then bad "the stale file was left in DEST"; else ok "the stale file is removed"; fi
printf 'stale bytes' >fd/a.json
STUB_BODY='pinned bytes' expect "a wrong file in DEST and a download that works: exit 0" 0 stubbed "$fetch" fc fd
if [ "$(cat fd/a.json 2>/dev/null)" = 'pinned bytes' ]; then ok "the stale file is replaced"; else bad "the stale file was not replaced"; fi
if grep -q -- "--proto =https --proto-redir =https" "$STUB_LOG.args"; then ok "curl is told to follow redirects to https only"; else bad "curl was called without --proto-redir =https"; cat "$STUB_LOG.args"; fi
if grep -qv -- "--proto-redir =https" "$STUB_LOG.args"; then bad "a curl call lacks --proto-redir"; else ok "on every call"; fi
if command -v curl >/dev/null 2>&1; then
  expect "the installed curl accepts those options (no request is made)" 0 curl --proto '=https' --proto-redir '=https' --version
else
  ok "skipped: curl is not installed"
fi
sources 'a.json\tEX\t1\thttps://example.invalid/a.json\t%s' "$GOOD"
rm -rf fd
STUB_BODY='pinned bytes' expect "a last line with no newline is still fetched" 0 stubbed "$fetch" fc fd
if [ -f fd/a.json ]; then ok "the file it names is in DEST"; else bad "the last line was dropped"; fi
sources 'a.json\tEX\t1\thttps://example.invalid/a.json\t%s\r\n' "$GOOD"
expect "CRLF line ends are read" 0 stubbed "$fetch" fc fd
sources 'a.json\tEX\t1\thttps://example.invalid/a.json\t%s\n' "$(printf '%s' "$GOOD" | tr a-f A-F)"
: >"$STUB_LOG"
expect "a checksum in upper case matches" 0 stubbed "$fetch" fc fd
if [ -s "$STUB_LOG" ]; then bad "an upper-case checksum caused a download"; else ok "without a download"; fi
sources '../a.json\tEX\t1\thttps://example.invalid/a.json\t%s' "$GOOD"
expect "a file name with a path: exit 2, on a last line with no newline too" 2 stubbed "$fetch" fc fd
has "the message names it" "bad file name"
sources '%s\tEX\t1\thttps://example.invalid/a.json\t%s\n' "-o" "$GOOD"
expect "a file name that starts with -: exit 2" 2 stubbed "$fetch" fc fd
sources 'a.json\tEX\t1\thttp://example.invalid/a.json\t%s\n' "$GOOD"
expect "a URL that is not https: exit 2" 2 stubbed "$fetch" fc fd
sources 'a.json\tEX\t1\thttps://example.invalid/a.json\t%s\n' "abc"
expect "a row with no SHA-256: exit 2" 2 stubbed "$fetch" fc fd
sources 'a.json\tEX\t1\thttps://example.invalid/a.json\t%s\n' "$(printf '%064d' 0 | tr 0 z)"
expect "64 characters that are not hex: exit 2" 2 stubbed "$fetch" fc fd
expect "a directory with no SOURCES.tsv: exit 2" 2 stubbed "$fetch" stub fd
expect "no arguments: exit 2" 2 "$fetch"

# --- part 2: the committed corpus against its pinned public sources ---------
for dir in "$corpus"/*/; do
  dir="${dir%/}"
  name="$(basename "$dir")"
  [ -f "$dir/SOURCES.tsv" ] && [ -f "$dir/build.sh" ] || continue
  echo "# corpus: $name"
  "$scripts/corpus-fetch.sh" "$dir" "$cache/$name" >fetch.txt 2>&1
  case $? in
    0) ok "sources fetched and checksums match SOURCES.tsv" ;;
    3) echo "skip - $name: sources not cached in $cache and could not be downloaded (offline?)"
       skips=$((skips + 1)); continue ;;
    *) bad "$name: fetching the sources"; cat fetch.txt; continue ;;
  esac
  mkdir -p "rebuilt/$name"
  if ! bash "$dir/build.sh" "$tool" "$cache/$name" "$work/rebuilt/$name" >build.txt 2>&1; then
    bad "$name: build.sh"; cat build.txt; continue
  fi
  for built in "rebuilt/$name"/*; do
    file="$(basename "$built")"
    if [ "$update" -eq 1 ]; then
      cp "$built" "$dir/$file" && echo "updated $name/$file"
    elif diff -u "$dir/$file" "$built" >diff.txt 2>&1; then
      ok "$name/$file is what the pinned sources produce"
    else
      bad "$name/$file differs from the pinned sources"; head -40 diff.txt
    fi
  done
  # every committed derived file is still produced
  for kept in "$dir"/*.tsv "$dir"/*.txt; do
    file="$(basename "$kept")"
    [ "$file" = SOURCES.tsv ] || [ -f "rebuilt/$name/$file" ] || bad "$name/$file is committed but no longer built"
  done
done

echo
if [ "$fails" -ne 0 ]; then echo "$fails failed"; exit 1; fi
if [ "$skips" -ne 0 ]; then echo "all passed, $skips skipped"; else echo "all passed"; fi
