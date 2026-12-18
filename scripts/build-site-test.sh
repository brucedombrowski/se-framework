#!/usr/bin/env bash
# Tests for scripts/build-site.sh. Copies the script into a synthetic
# repository in a temp directory (invented files, nothing from this one),
# because the script finds its repository from its own location.
#
# Usage:  scripts/build-site-test.sh        (exit 0 = all passed)

set -uo pipefail

src_script="$(cd "$(dirname "$0")" && pwd)/build-site.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
work="$(cd "$work" && pwd -P)"
cd "$work" || exit 2

fails=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fails=$((fails + 1)); }
# expect <description> <expected exit> <command...>; output kept in out.txt
expect() {
  local desc="$1" want="$2" got; shift 2
  "$@" >"$work/out.txt" 2>&1; got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc"; else bad "$desc (exit $got, wanted $want)"; cat "$work/out.txt"; fi
}
has()    { if grep -qF -- "$2" "$work/out.txt"; then ok "$1"; else bad "$1 (missing: $2)"; cat "$work/out.txt"; fi; }
exists() { if [ -e "$2" ]; then ok "$1"; else bad "$1 (missing: $2)"; fi; }
absent() { if [ -e "$2" ]; then bad "$1 (present: $2)"; else ok "$1"; fi; }

# new_repo <dir>: a synthetic repository with the script, two pages and a
# file that is not on the include list.
new_repo() {
  mkdir -p "$1/scripts" "$1/site" "$1/pages/sub"
  cp "$src_script" "$1/scripts/build-site.sh"
  echo "<p>home</p>" >"$1/site/index.html"
  echo "<p>sub</p>" >"$1/pages/sub/page.html"
  echo "not for publication" >"$1/private.txt"
}
# list <dir> <printf format>: write the include list
list() { printf "$2" >"$1/site/include.txt"; }

new_repo repo
build="$work/repo/scripts/build-site.sh"

echo "# builds exactly what the include list names"
list repo '# comment\n\nsite/index.html index.html\npages/sub/page.html   docs/page.html\n'
expect "builds with exit 0" 0 "$build"
exists "default output is _site/ in the repository" repo/_site/index.html
exists "a destination in a subdirectory is created" repo/_site/docs/page.html
absent "a file that is not listed is not published" repo/_site/private.txt
has "the report counts the files" "Published files (2):"
expect "an explicit output directory" 0 "$build" "$work/out dir"
exists "is honoured, spaces and all" "$work/out dir/index.html"
echo stale >"$work/out dir/stale.html"
expect "a second run" 0 "$build" "$work/out dir"
absent "removes what an earlier run left" "$work/out dir/stale.html"

echo "# every line of the list counts"
list repo 'site/index.html index.html\npages/sub/page.html page.html'
expect "a last line with no newline" 0 "$build"
exists "is still published" repo/_site/page.html
list repo 'site/index.html index.html\r\npages/sub/page.html page.html\r\n'
expect "CRLF line ends" 0 "$build"
exists "do not end up in the file name" repo/_site/page.html
case "$(printf '%s\n' repo/_site/*)" in
  *$'\r'*) bad "a carriage return is in a published name" ;;
  *) ok "no carriage return in any published name" ;;
esac

echo "# the output directory is deleted, so some are refused"
new_repo guarded
list guarded 'site/index.html index.html\n'
expect "the repository itself as output exits 1" 1 "$work/guarded/scripts/build-site.sh" "$work/guarded"
has "and says why" "it is or holds the repository"
exists "and the repository is still there" guarded/private.txt
mkdir -p parent && new_repo parent/inner && list parent/inner 'site/index.html index.html\n'
echo keep >parent/precious.txt
expect "a directory that holds the repository exits 1" 1 "$work/parent/inner/scripts/build-site.sh" "$work/parent"
exists "and nothing in it was deleted" parent/precious.txt
exists "nor the repository" parent/inner/site/include.txt
cd guarded || exit 2
expect "the repository as a relative path (.) exits 1" 1 scripts/build-site.sh .
cd "$work" || exit 2
exists "and the repository is still there" guarded/site/include.txt
ln -s "$work/guarded" "$work/alias"
expect "the repository reached through a symlink exits 1" 1 "$work/guarded/scripts/build-site.sh" "$work/alias"
exists "and the repository is still there" guarded/scripts/build-site.sh
expect "an output directory that starts with - exits 1" 1 "$work/guarded/scripts/build-site.sh" -rf
# Inside the repository, only _site (J-03 of the 2026-11-22 script review).
mkdir -p guarded/docs && echo keep >guarded/docs/record.md
cd guarded || exit 2
expect "an existing directory inside the repository exits 1" 1 scripts/build-site.sh docs
has "and says which one is allowed" "inside the repository the only output directory is _site"
exists "and it was not deleted" docs/record.md
expect "a new directory inside the repository exits 1" 1 scripts/build-site.sh _out
absent "and is not created" _out
expect "the same by absolute path" 1 scripts/build-site.sh "$work/guarded/docs"
exists "and it was not deleted" docs/record.md
ln -s "$work/guarded/docs" "$work/docs-alias"
expect "and through a symlink from outside" 1 scripts/build-site.sh "$work/docs-alias"
exists "and it was not deleted" docs/record.md
expect "a directory under _site exits 1" 1 scripts/build-site.sh _site/sub
expect "_site by relative path is built" 0 scripts/build-site.sh _site
exists "with its page" _site/index.html
expect "_site by absolute path is built" 0 scripts/build-site.sh "$work/guarded/_site"
cd "$work" || exit 2

echo "# the include list is the whole control"
list repo 'site/index.html\n'
expect "a line with no destination exits 1" 1 "$build"
list repo 'site/index.html index.html extra\n'
expect "a line with a third field exits 1" 1 "$build"
list repo '/etc/hosts hosts\n'
expect "an absolute source exits 1" 1 "$build"
list repo '../private.txt private.txt\n'
expect "a source with .. exits 1" 1 "$build"
list repo 'site/index.html ../escaped.html\n'
expect "a destination with .. exits 1" 1 "$build"
absent "and nothing is written outside the output directory" repo/escaped.html
list repo 'site/absent.html absent.html\n'
expect "a source that does not exist exits 1" 1 "$build"
list repo 'pages index\n'
expect "a directory as source exits 1" 1 "$build"
ln -s "$work/repo/private.txt" repo/site/link.html
list repo 'site/link.html link.html\n'
expect "a symlink as source exits 1" 1 "$build"
mkdir -p outside && echo "outside the repository" >outside/secret.html
ln -s "$work/outside" repo/pages/out
list repo 'pages/out/secret.html secret.html\n'
expect "a source reached through a symlinked directory exits 1" 1 "$build"
has "and says why" "symlink"
absent "and is not published" repo/_site/secret.html
ln -s "$work/repo/site" repo/pages/in
list repo 'pages/in/index.html index.html\n'
expect "even when the symlink stays inside the repository" 1 "$build"
list repo 'site/index.html a.html\npages/sub/page.html a.html\n'
expect "one destination listed twice exits 1" 1 "$build"
list repo '# nothing\n\n'
expect "an empty include list exits 1" 1 "$build"
has "and says so" "include list is empty"
rm repo/site/include.txt
expect "a missing include list exits 1" 1 "$build"
has "and says so" "include list not found"

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
