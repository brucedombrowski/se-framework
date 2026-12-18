#!/usr/bin/env bash
# Tests for scripts/svd.sh. Builds a synthetic repository in a temp directory
# (invented project, reserved example.com identities, fixed dates), tags five
# releases on it, then generates SVDs against different baselines, including
# baselines looked up by site in a deployments.toml of invented sites.
#
# Usage:  scripts/svd-test.sh        (exit 0 = all passed)

set -uo pipefail

svd="$(cd "$(dirname "$0")" && pwd)/svd.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work" || exit 2

fails=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fails=$((fails + 1)); }
# expect <description> <expected exit> <command...>; output kept in $work/out.txt
expect() {
  local desc="$1" want="$2" got; shift 2
  "$@" >"$work/out.txt" 2>&1; got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc"; else bad "$desc (exit $got, wanted $want)"; cat "$work/out.txt"; fi
}
has()    { if grep -qF -- "$2" "$3"; then ok "$1"; else bad "$1 (missing: $2)"; fi; }
lacks()  { if grep -qF -- "$2" "$3"; then bad "$1 (unexpected: $2)"; else ok "$1"; fi; }
same()   { if cmp -s "$2" "$3"; then ok "$1"; else bad "$1"; fi; }
absent() { if [ -e "$2" ]; then bad "$1"; else ok "$1"; fi; }
# section <n.n> <file>: the body of one numbered section
section() { awk -v s="### $1 " 'index($0, s) == 1 {on = 1; next} /^##/ {on = 0} on' "$2"; }
# n <args>: svd.sh with the synthetic name; in_dir <dir> <args>: the same, run there
n() { "$svd" --name "Sample Widget" "$@"; }
in_dir() { (cd "$1" && shift && "$svd" --name "Sample Widget" "$@"); }

# Isolate from the caller's git configuration; fix identity and dates so the
# synthetic history has the same commit ids on every run.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME="Sample Author" GIT_AUTHOR_EMAIL="author@example.com"
export GIT_COMMITTER_NAME="Sample Author" GIT_COMMITTER_EMAIL="author@example.com"
day=0
commit() {  # commit <subject>: commit the index, one day after the last
  day=$((day + 1))
  GIT_AUTHOR_DATE="2026-01-$(printf '%02d' "$day")T12:00:00+0000" \
  GIT_COMMITTER_DATE="2026-01-$(printf '%02d' "$day")T12:00:00+0000" \
    git commit -q -m "$1"
}

mkdir widget && cd widget || exit 2
git init -q .
git symbolic-ref HEAD refs/heads/main

echo "# first release: no baseline exists"
printf 'print("widget")\n' >widget.py
git add widget.py
commit "Initial widget"
expect "generates with exit 0" 0 n first.md
has "names the software" "**Sample Widget**" first.md
has "says there is no baseline" "none: first release" first.md
has "development build is labelled" "development build, not a tagged release" first.md
has "missing fragment is reported, not claimed as None" \
  'Not recorded: `docs/svd/adaptation.md` does not exist at the build commit.' first.md
has "no SBOM is reported" "the build commit has no SBOM" first.md
want="$(git cat-file blob HEAD:widget.py | { sha256sum 2>/dev/null || shasum -a 256; } | cut -d' ' -f1)"
has "file inventory carries the SHA-256 of the committed content" "| \`widget.py\` | \`$want\` |" first.md
git tag v1.0.0

echo "# history: five releases, one side branch, fragments, an SBOM"
git checkout -q -b side
echo side >side.txt; git add side.txt; commit "Side experiment, never merged"
git tag v1.0.1-side
git checkout -q main

echo 1.1 >VERSION; git add VERSION; commit "Add version file"
git tag v1.1.0
echo 1.2 >VERSION; git add VERSION; commit "Parse a|b separators"
git tag v1.2.0
mkdir -p docs/svd
echo "None. The software has no site-specific configuration." >docs/svd/adaptation.md
echo "Sample Widget is a synthetic project used to test the SVD generator." >docs/svd/overview.md
cat >sbom.cdx.json <<'F'
{"bomFormat": "CycloneDX", "specVersion": "1.6", "components": [
  {"name": "libsample", "version": "2.0.1", "licenses": [{"license": {"id": "MIT"}}]},
  {"name": "libother", "version": "0.3.0", "licenses": [{"expression": "MIT OR Apache-2.0"}]},
  {"name": "libbare", "version": "1.0.0"}
]}
F
git add docs sbom.cdx.json; commit "Record adaptation data and the SBOM"
git tag -a v1.3.0 -m "annotated release"
echo 1.4 >VERSION; git add VERSION; commit "Release candidate fix"
git tag v1.4.0

echo "# default baseline: our previous tag"
expect "generates with exit 0" 0 n
def="build/svd/SVD-v1.4.0-$(git rev-parse --short=12 HEAD).md"
has "default output path is build/svd/, named by version and commit" "/widget/$def" "$work/out.txt"
has "identifies the tagged release" "**Sample Widget**, version v1.4.0" "$def"
has "identifies the full commit" "$(git rev-parse HEAD)" "$def"
has "baseline is the previous tag" "| Baseline for section 3.3 | v1.3.0 (our previous release) |" "$def"
section 3.3 "$def" >s33.txt
has "lists the one change since v1.3.0" "Release candidate fix" s33.txt
lacks "omits changes already in v1.3.0" "Record adaptation data" s33.txt
lacks "lists no skipped releases" "Skipped release" s33.txt
has "committed fragment is used verbatim" "None. The software has no site-specific configuration." "$def"
has "overview fragment fills 1.2" "synthetic project used to test" "$def"

echo "# --from: the version the recipient has installed"
expect "generates with exit 0" 0 n --from v1.0.0 from.md
has "baseline is the recipient's version" "| Baseline for section 3.3 | v1.0.0 (installed at the recipient) |" from.md
section 3.3 from.md >s33.txt
has "skipped release v1.1.0 is listed with its date" "| v1.1.0 | 2026-01-03 |" s33.txt
has "skipped release v1.2.0 is listed" "| v1.2.0 | 2026-01-04 |" s33.txt
has "skipped annotated tag v1.3.0 is listed" "| v1.3.0 | 2026-01-05 |" s33.txt
lacks "the release being delivered is not 'skipped'" "| v1.4.0 |" s33.txt
lacks "the installed release is not 'skipped'" "| v1.0.0 |" s33.txt
lacks "a tag on an unmerged branch is not 'skipped'" "v1.0.1-side" s33.txt
has "includes a change from a skipped release" "Add version file" s33.txt
has "includes the newest change" "Release candidate fix" s33.txt
lacks "omits what the recipient already has" "Initial widget" s33.txt
lacks "omits unmerged work" "Side experiment" s33.txt
has "a | in a commit subject is escaped" 'Parse a\|b separators' s33.txt
expect "default --from output path" 0 n --from v1.0.0
has "path is SVD-<from>-to-<version>-<commit>.md" "build/svd/SVD-v1.0.0-to-v1.4.0-" "$work/out.txt"
expect "--from accepts a commit id" 0 n --from "$(git rev-parse v1.2.0)" bysha.md
has "commit-id baseline still finds the skipped release" "| v1.3.0 | 2026-01-05 |" bysha.md
expect "--from the build commit itself" 0 n --from v1.4.0 none.md
has "reports no changes" "None: the baseline is the build commit." none.md

echo "# --from is validated"
expect "a mistyped baseline exits 2" 2 n --from v1.0.O bad.md
has "says the ref is unknown" "is not a known tag or commit" "$work/out.txt"
expect "a baseline that is not an ancestor exits 2" 2 n --from v1.0.1-side bad.md
has "says it is not an ancestor" "is not an ancestor of HEAD" "$work/out.txt"
absent "no document is written on a bad baseline" bad.md
expect "--from without a value exits 2" 2 n --from

echo "# a ref that starts with '-' never reaches git as an option"
for ref in -x --output=foo --all --help -- --end-of-options -1; do
  expect "--from '$ref' exits 2" 2 n --from "$ref" bad.md
  has "--from '$ref' is refused by name" "--from: '$ref' starts with '-'" "$work/out.txt"
done
absent "no document is written on a '-' baseline" bad.md
absent "git did not take --output=foo as an option" foo
expect "--from=-x (unsupported = form) exits 2" 2 n --from=-x bad.md
has "says the option is unknown" "unknown option: --from=-x" "$work/out.txt"
expect "an unknown option exits 2" 2 n --frm v1.0.0
# J-09 of the 2026-11-22 script review: --help is not an error.
expect "--help exits 0" 0 "$svd" --help
has "with the usage" "Usage:" "$work/out.txt"
"$svd" --help >"$work/help.out" 2>"$work/help.err"
if [ -s "$work/help.out" ] && [ ! -s "$work/help.err" ]; then ok "--help prints on stdout, nothing on stderr"; else bad "--help: stdout/stderr"; fi
expect "-h does the same" 0 "$svd" -h
"$svd" one.md two.md >"$work/usage.out" 2>"$work/usage.err"; code=$?
if [ "$code" -eq 2 ] && [ ! -s "$work/usage.out" ] && grep -q '^Usage:' "$work/usage.err"; then ok "a usage error still exits 2, with the usage on stderr"; else bad "usage error: exit $code"; fi
absent "and writes nothing" one.md

echo "# SBOM"
if command -v jq >/dev/null 2>&1; then
  has "component with a licence id" "| libsample | 2.0.1 | MIT |" "$def"
  has "component with a licence expression" "| libother | 0.3.0 | MIT OR Apache-2.0 |" "$def"
  has "component with no licence points at the SBOM" "| libbare | 1.0.0 | see SBOM |" "$def"
  has "SBOM is listed as released material" "Software Bill of Materials, 3 components" "$def"
  expect "--sbom naming a file not in the commit exits 2" 2 n --sbom missing.json bad.md
  expect "--sbom naming a non-SBOM file exits 2" 2 n --sbom VERSION bad.md
  absent "no document is written on a bad SBOM" bad.md
else
  echo "skip - SBOM tests (jq not installed)"
fi

echo "# reproducible from the commit alone"
expect "second run exits 0" 0 n again.md
same "same commit and arguments give the same bytes" "$def" again.md
echo "edited, not committed" >VERSION
expect "runs with a dirty working tree" 0 n dirty.md
has "warns that the working tree is not described" "uncommitted changes are present" "$work/out.txt"
same "uncommitted changes do not alter the document" "$def" dirty.md
git checkout -q VERSION
git clone -q "$work/widget" "$work/clone"
expect "runs in a fresh clone" 0 in_dir "$work/clone" "$work/clone.md"
same "a fresh clone gives the same bytes" "$def" "$work/clone.md"
expect "runs from a subdirectory" 0 in_dir docs "$work/sub.md"
same "a subdirectory gives the same bytes" "$def" "$work/sub.md"

echo "# untagged commit after a release"
echo 1.5 >VERSION; git add VERSION; commit "Work after the release"
expect "generates with exit 0" 0 n dev.md
has "version comes from git describe" "v1.4.0-1-g" dev.md
has "labelled as a development build" "development build, not a tagged release" dev.md
has "baseline is the last release" "| Baseline for section 3.3 | v1.4.0 (our previous release) |" dev.md
expect "--from v1.3.0 on a development build" 0 n --from v1.3.0 dev-from.md
has "v1.4.0 is now a skipped release" "| v1.4.0 | 2026-01-06 |" dev-from.md

echo "# --site: the installed version looked up in deployments.toml"
expect "--site before the file exists exits 2" 2 n --site north-depot bad.md
has "says the file is not in the commit" "'deployments.toml' is not in the commit" "$work/out.txt"
# Synthetic sites. The file exercises the whole supported subset: comments,
# blank lines, spacing around =, a trailing comment, a CRLF line end, a commit
# id as the version, and tables other than [sites], which are skipped.
cat >deployments.toml <<F
# Which version each site has installed (synthetic sites).
title = "Sample Widget deployments"

[sites]
north-depot = "v1.0.0"
east-annex="v1.3.0"   # upgraded 2026-01-05
  west_lab_2   =   "$(git rev-parse v1.2.0)"
F
printf 'crlf-site = "v1.1.0"\r\n' >>deployments.toml
cat >>deployments.toml <<'F'
typo-site = "v1.0.O"
side-site = "v1.0.1-side"

[contacts]
north-depot = "v9.9.9"
F
expect "--site with the file uncommitted exits 2" 2 n --site north-depot bad.md
has "says the file is not committed" "exists but is not committed" "$work/out.txt"
mkdir -p fixtures
printf '[sites]\nnorth-depot = "v1.0.0"\nnorth-depot = "v1.1.0"\n' >fixtures/twice.toml
printf '[sites.north-depot]\ninstalled = "v1.0.0"\n' >fixtures/subtable.toml
printf "[sites]\nnorth-depot = 'v1.0.0'\n" >fixtures/literal.toml
printf '[sites]\nnorth-depot = ""\n' >fixtures/empty.toml
printf '[sites]\n' >fixtures/nosites.toml
printf '[contacts]\nnorth-depot = "v1.0.0"\n' >fixtures/notable.toml
printf '[sites]\nother-site = "v1.0.0"\n' >fixtures/other.toml
printf '[sites]\nnorth-depot = "--output=foo"\neast-annex = "-x"\n' >fixtures/dash.toml
cp "$(dirname "$svd")/../templates/deployments.example.toml" fixtures/example.toml
git add deployments.toml fixtures; commit "Record what each site has installed"
expect "generates with exit 0" 0 n --site north-depot site.md
has "baseline names the version and the site" \
  '| Baseline for section 3.3 | v1.0.0 (installed at site north-depot, per `deployments.toml`) |' site.md
section 3.3 site.md >s33.txt
has "skipped releases are listed for the site" "| v1.1.0 | 2026-01-03 |" s33.txt
has "v1.4.0 is skipped too on this development build" "| v1.4.0 | 2026-01-06 |" s33.txt
lacks "omits what the site already has" "Initial widget" s33.txt
expect "the same baseline by hand" 0 n --from v1.0.0 site-from.md
section 3.3 site.md | sed 1,2d >a.txt; section 3.3 site-from.md | sed 1,2d >b.txt
same "--site lists the same changes as --from with that version" a.txt b.txt
expect "default --site output path" 0 n --site north-depot
has "path is SVD-<site>-<from>-to-<version>-<commit>.md" "build/svd/SVD-north-depot-v1.0.0-to-v1.4.0-2-g" "$work/out.txt"
expect "no spaces around =, trailing comment" 0 n --site east-annex site2.md
has "reads the quoted value, not the comment" "| Baseline for section 3.3 | v1.3.0 (installed at site east-annex" site2.md
expect "indented key, a commit id as the version" 0 n --site west_lab_2 site3.md
has "commit-id baseline finds the skipped release" "| v1.3.0 | 2026-01-05 |" site3.md
expect "a CRLF line end" 0 n --site crlf-site site4.md
has "the carriage return is not part of the version" "| Baseline for section 3.3 | v1.1.0 (installed at site crlf-site" site4.md
expect "--deployments names another committed file" 0 n --site other-site --deployments fixtures/other.toml site5.md
has "the document cites that file" 'per `fixtures/other.toml`' site5.md
expect "the example in templates/ parses" 0 n --site east-annex --deployments fixtures/example.toml site6.md
has "and gives the version it records" "| Baseline for section 3.3 | v1.3.0 (installed at site east-annex" site6.md
expect "runs from a subdirectory" 0 in_dir docs --site north-depot "$work/site-sub.md"
same "a subdirectory gives the same bytes" site.md "$work/site-sub.md"

echo "# --site is validated"
expect "an unknown site exits 2" 2 n --site south-depot bad.md
has "says the site is unknown" "no site 'south-depot' in deployments.toml" "$work/out.txt"
has "lists the sites it does know" "it lists: north-depot east-annex west_lab_2 crlf-site" "$work/out.txt"
lacks "a key in another table is not a site" "v9.9.9" site.md
expect "--site with --from exits 2" 2 n --site north-depot --from v1.0.0 bad.md
has "says to pass one of them" "--site and --from both set the baseline" "$work/out.txt"
expect "--from with --site, in the other order, exits 2" 2 n --from v1.0.0 --site north-depot bad.md
expect "an installed version git does not know exits 2" 2 n --site typo-site bad.md
has "names the site and the ref" "--site typo-site: installed version: 'v1.0.O' is not a known tag or commit" "$work/out.txt"
expect "an installed version that is not an ancestor exits 2" 2 n --site side-site bad.md
has "says it is not an ancestor" "'v1.0.1-side' is not an ancestor of HEAD" "$work/out.txt"
expect "an installed version that starts with '-' exits 2" 2 n --site north-depot --deployments fixtures/dash.toml bad.md
has "names the site and refuses the ref by name" "--site north-depot: installed version: '--output=foo' starts with '-'" "$work/out.txt"
absent "git did not take the installed version as an option" foo
expect "a one-letter '-' installed version exits 2" 2 n --site east-annex --deployments fixtures/dash.toml bad.md
has "names that site too" "--site east-annex: installed version: '-x' starts with '-'" "$work/out.txt"
expect "a missing --deployments file exits 2" 2 n --site north-depot --deployments fixtures/missing.toml bad.md
has "says the file is not in the commit" "'fixtures/missing.toml' is not in the commit" "$work/out.txt"
expect "a site listed twice exits 2" 2 n --site north-depot --deployments fixtures/twice.toml bad.md
has "names the line" "fixtures/twice.toml: line 3: site north-depot is listed twice" "$work/out.txt"
expect "a [sites.x] subtable exits 2" 2 n --site north-depot --deployments fixtures/subtable.toml bad.md
has "says only a plain [sites] table is supported" "only a plain [sites] table is supported" "$work/out.txt"
expect "a 'literal' string exits 2" 2 n --site north-depot --deployments fixtures/literal.toml bad.md
has "says what a line must look like" 'line 2: expected  name = "ref"' "$work/out.txt"
expect "an empty installed version exits 2" 2 n --site north-depot --deployments fixtures/empty.toml bad.md
expect "an empty [sites] table exits 2" 2 n --site north-depot --deployments fixtures/nosites.toml bad.md
has "says the table is empty" "its [sites] table is empty" "$work/out.txt"
expect "a file with no [sites] table exits 2" 2 n --site north-depot --deployments fixtures/notable.toml bad.md
has "says there is no [sites] table" "has no [sites] table" "$work/out.txt"
expect "a site name that is not a bare key exits 2" 2 n --site "north depot" bad.md
expect "--deployments without --site exits 2" 2 n --deployments deployments.toml bad.md
expect "--site without a value exits 2" 2 n --site
absent "no document is written on a bad --site" bad.md

echo "# names that would break a table or a path"
git tag release/2.0
expect "a tag that holds a slash" 0 n
has "gives a default output file directly in build/svd/" "build/svd/SVD-release-2.0-" "$work/out.txt"
git tag -d release/2.0 >/dev/null
printf 'x\n' >"$(printf 'two\nlines.txt')"
printf 'x\n' >'a b|c.txt'
printf 'x\n' >'tick`mark.txt'
git add . && commit "Add files with awkward names"
expect "file names with a newline, a space and a pipe" 0 "$svd" --name 'Sample|Widget' awkward.md
has "the newline does not break the row" '| `two lines.txt` |' awkward.md
has "the pipe is escaped" '| `a b\|c.txt` |' awkward.md
# J-17 of the 2026-11-22 script review: a backtick would end the code span.
has "a backtick in a file name gets a double-backtick span" '| `` tick`mark.txt `` | `' awkward.md
lacks "and not a single-backtick span that it would end early" '| `tick`mark.txt` |' awkward.md
has "a pipe in --name is escaped in the table" '| Software | Sample\|Widget |' awkward.md

echo "# refuses what would give a plausible but wrong document"
git clone -q --depth 1 "file://$work/widget" "$work/shallow"
expect "a shallow checkout exits 2" 2 in_dir "$work/shallow" "$work/shallow.md"
has "says why" "shallow checkout" "$work/out.txt"
absent "no document from a shallow checkout" "$work/shallow.md"
expect "outside a repository exits 2" 2 in_dir "$work" "$work/norepo.md"

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
