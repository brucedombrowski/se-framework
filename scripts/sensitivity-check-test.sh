#!/usr/bin/env bash
# Tests for scripts/sensitivity-check.py. Each test builds a small synthetic
# tree in a temp directory, seeds one defect of a class the check is meant to
# find, and expects the check to fail and name the rule without printing the
# matched text. The last test runs the check on this repository, so this file
# is also the regression check: it fails when sensitive content comes back.
#
# Every seeded value is invented, and each is assembled from two pieces so
# that this file does not itself hold a string the check reports.
#
# Usage:  scripts/sensitivity-check-test.sh        (exit 0 = all passed)
#
# Exit:   0 all passed, 1 a test failed.
#
# Requires: bash 3.2+, python3 3.8+. Every case runs with HOME set to a temp
# directory, so the real private pattern file is never read; the run on this
# repository uses the generic rules alone (scripts/review-checks.sh sensitivity
# runs the private patterns).
# Nothing is fetched and nothing outside the temp directory is written.

set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
check="$here/sensitivity-check.py"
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
has()   { if grep -qF -- "$2" "$work/out.txt"; then ok "$1"; else bad "$1 (missing: $2)"; cat "$work/out.txt"; fi; }
lacks() { if grep -qF -- "$2" "$work/out.txt"; then bad "$1 (unexpected: $2)"; cat "$work/out.txt"; else ok "$1"; fi; }

# The seeded values, in two pieces each.
USERS="/Us""ers"
WIN='C:\Us''ers'
AT="@"
SECRET="Acme""Rocketry"
OWNER="example""-owner"

n=0
# fresh: a clean synthetic tree; sets $t. No pattern file and no git remote.
fresh() {
  n=$((n + 1)); t="$work/case$n"
  mkdir -p "$t/docs" "$t/site" "$t/templates"
  printf '# Sample\n\nA clean file. Mail author%sexample.com. Path %s/you/project.\nLoopback 127.0.0.1, documentation range 192.0.2.7, version 10.0.26100.\n' "$AT" "$USERS" >"$t/README.md"
  printf '<p>Public page.</p>\n' >"$t/site/index.html"
  printf '# comment\nsite/index.html index.html\n' >"$t/site/include.txt"
  printf 'employer\t%s\nteam-acronym\t(?-i:\\bZQX\\b)\n' "$SECRET" >"$work/patterns"
}
# run: the check on the copy, with no pattern file and no owner from outside
mkdir -p "$work/hdir"
run()  { env -u SENSITIVITY_PATTERNS -u SENSITIVITY_OWNER HOME="$work/hdir" python3 "$check" --root "$t" "$@"; }
runp() { run --patterns "$work/patterns" "$@"; }
# pdf <file> <author>: a minimal PDF with an Info dictionary
pdf() {
  printf '%%PDF-1.4\n1 0 obj\n<< /Author(%s)/Title(Sample)/Creator(LaTeX with hyperref) >>\nendobj\n\000\001\002trailer\n<< /Info 1 0 R >>\n%%%%EOF\n' "$2" >"$1"
}

echo "# a clean tree"
fresh
expect "generic rules pass, placeholders and example domains are not findings" 0 run
has "says that the private patterns did not run" "no private pattern file"
has "and that the account rule did not run" "account-handle rule did not run"
expect "--require-patterns turns the missing pattern file into exit 3" 3 run --require-patterns
expect "with a pattern file and an owner, still clean" 0 runp --owner "$OWNER" --require-patterns
lacks "and no note" "note:"

echo "# generic rules"
fresh; printf 'Built in %s/jsmith/work.\n' "$USERS" >>"$t/README.md"
expect "a macOS home path fails" 1 run
has "names the file, line and rule" "README.md:5: [home-path]"
lacks "does not print the user name" "jsmith"
expect "--show prints it, for local use" 1 run --show
has "the matched text" "jsmith"
fresh; printf 'Open %s\\jsmith\\Desktop.\n' "$WIN" >>"$t/README.md"
expect "a Windows home path fails" 1 run
has "is reported" "[home-path]"
fresh; printf 'Memory in projects/-Us%s-jsmith/memory.\n' "ers" >>"$t/README.md"
expect "a dashed project-directory path fails" 1 run
fresh; printf 'Write to j.smith%scorp-mail.com.\n' "$AT" >>"$t/README.md"
expect "an email address fails" 1 run
has "is reported" "README.md:5: [email]"
fresh; printf 'See https://github.com/%s/secret-repo and repo=%s/x.\n' "$OWNER" "$OWNER" >>"$t/README.md"
expect "the owning account's name fails, when the owner is known" 1 run --owner "$OWNER"
has "is reported once per line" "README.md:5: [account-handle]"
expect "and is not looked for when it is not" 0 run
fresh; printf 'Log: https://claude%s/code/session_%s\n' ".ai" "01AbCd" >>"$t/README.md"
expect "an agent session link fails" 1 run
has "is reported" "[session-url]"
fresh; printf 'Wiki: http://wiki.team%s/page\n' ".corp" >>"$t/README.md"
expect "an internal host name fails" 1 run
has "is reported" "[internal-url]"
fresh; printf 'Server at 10.20%s.\n' ".30.40" >>"$t/README.md"
expect "a private address fails" 1 run
has "is reported" "[private-ip]"

echo "# binaries"
fresh; pdf "$t/docs/a.pdf" "Jane Q Public"
expect "a PDF whose Author is a person fails" 1 run
has "is reported" "docs/a.pdf:0: [pdf-author]"
lacks "without the name" "Jane"
fresh; pdf "$t/docs/a.pdf" "Repository owner"
expect "a role as Author passes" 0 run
fresh; pdf "$t/docs/a.pdf" ""
expect "an empty Author passes" 0 run
fresh; pdf "$t/docs/a.pdf" '\376\377\000J\000a\000n\000e'
expect "a UTF-16 Author is decoded" 1 run
has "is reported" "[pdf-author]"
fresh; pdf "$t/docs/a.pdf" "Repository owner"; printf '/Producer (%s/jsmith/texlive)\n' "$USERS" >>"$t/docs/a.pdf"
expect "a home path inside a PDF fails" 1 run
has "is reported" "docs/a.pdf:0: [home-path]"
fresh; printf 'PK\003\004\000\000 %s inside\000\000' "$SECRET" >"$t/docs/blob.bin"
expect "a private pattern inside a binary fails" 1 runp
has "is reported" "docs/blob.bin:0: [employer]"

echo "# private patterns"
fresh; printf 'Work done for %s last year.\n' "$SECRET" >>"$t/README.md"
expect "without the pattern file it is not seen" 0 run
expect "with the pattern file it fails" 1 runp
has "names the label" "README.md:5: [employer] a private pattern of this category"
lacks "and never the text" "$SECRET"
fresh; printf 'Work done for %s last year.\n' "$(printf '%s' "$SECRET" | tr '[:upper:]' '[:lower:]')" >>"$t/README.md"
expect "matching ignores case" 1 runp
fresh; printf 'The ZQX team and the zqx file.\nOnly zqx here.\n' >>"$t/README.md"
expect "a (?-i:...) pattern is case-sensitive" 1 runp
has "the upper-case line" "README.md:5: [team-acronym]"
lacks "not the lower-case one" "README.md:6:"
fresh; cp "$work/patterns" "$t/.sensitive-patterns"
expect "ROOT/.sensitive-patterns is found and is not itself scanned" 0 run --require-patterns
fresh; printf 'Work for %s.\n' "$SECRET" >>"$t/README.md"
expect "\$SENSITIVITY_PATTERNS names the file" 1 env HOME="$work/hdir" SENSITIVITY_PATTERNS="$work/patterns" python3 "$check" --root "$t"
has "is used" "[employer]"
dflt="$work/hdir/.config/systems-engineering"; mkdir -p "$dflt"
fresh; printf 'Work for %s.\n' "$SECRET" >>"$t/README.md"; cp "$work/patterns" "$dflt/sensitive-patterns.tsv"
expect "the default path under HOME is read with no flag or variable" 1 run --require-patterns
has "and used" "[employer]"
printf 'employer\tNeverMatchesAnything[0-9]{9}\n' >"$work/other"
expect "--patterns overrides the default path" 0 run --patterns "$work/other"
expect "SENSITIVITY_PATTERNS overrides the default path" 0 env HOME="$work/hdir" SENSITIVITY_PATTERNS="$work/other" python3 "$check" --root "$t"
printf 'employer\tNeverMatchesAnything[0-9]{9}\n' >"$t/.sensitive-patterns"
expect "the default path wins over ROOT/.sensitive-patterns" 1 run
rm -f "$dflt/sensitive-patterns.tsv"
expect "with no default file, ROOT/.sensitive-patterns is used" 0 run --require-patterns
fresh; printf 'bad line with no tab %s\n' "$SECRET" >"$work/badpatterns"
expect "a malformed pattern line exits 2" 2 run --patterns "$work/badpatterns"
has "names the line number" "pattern file line 1"
lacks "and does not echo the line" "$SECRET"
expect "a named pattern file that is missing exits 2" 2 run --patterns "$work/absent"

echo "# exceptions"
fresh; printf 'For %s.\nAgain %s.\n' "$SECRET" "$SECRET" >>"$t/README.md"
printf 'rule\tpath\tscope\tcount\treason\nemployer\tREADME.md\ttree\t2\tHistory, flagged for the owner\n' >"$t/docs/sensitivity-allow.tsv"
expect "an exception with the exact count passes" 0 runp
printf 'One more %s.\n' "$SECRET" >>"$t/README.md"
expect "one more line than allowed fails" 1 runp
has "says how many" "3 line(s) found, 2 allowed"
fresh; printf 'For %s.\n' "$SECRET" >>"$t/README.md"
printf 'employer\tREADME.md\ttree\t2\tHistory\n' >"$t/docs/sensitivity-allow.tsv"
expect "fewer lines than allowed fails too" 1 runp
fresh; printf 'employer\tREADME.md\ttree\t1\tHistory\n' >"$t/docs/sensitivity-allow.tsv"
expect "an exception with no hit is stale" 1 runp
has "is reported" "this exception is stale"
expect "but is not evaluated when its rule did not run" 0 run
fresh; printf 'employer\tREADME.md\ttree\n' >"$t/docs/sensitivity-allow.tsv"
expect "a malformed exception row fails" 1 run
has "is reported" "expected 5 tab-separated fields"

echo "# the Pages include list"
fresh; printf '<p>By %s.</p>\n' "$SECRET" >>"$t/site/index.html"
expect "a hit in a published file fails" 1 runp
has "and says the file is published" "site/index.html:2: [employer] a private pattern of this category; PUBLISHED by site/include.txt"
printf 'employer\tsite/index.html\ttree\t1\tAccepted\n' >"$t/docs/sensitivity-allow.tsv"
expect "a tree-scope exception does not cover a published file" 1 runp
has "says why" "needs scope \`site\`"
printf 'employer\tsite/index.html\tsite\t1\tAccepted by the owner\n' >"$t/docs/sensitivity-allow.tsv"
expect "a site-scope exception does" 0 runp
fresh; printf 'For %s.\n' "$SECRET" >>"$t/README.md"
expect "--site reports only the published files" 0 runp --site
fresh; printf 'templates/gone.html gone.html\n' >>"$t/site/include.txt"
expect "an included file that is not in the tree fails" 1 run
has "is reported" "templates/gone.html is on the include list and is not in the tree"
fresh; rm "$t/site/include.txt"
expect "--site with no include list exits 2" 2 run --site

echo "# usage"
fresh
expect "--help exits 0 with the usage (J-09 of the script review)" 0 run --help
has "usage" "scripts/sensitivity-check.py [--root DIR]"
expect "an unknown option exits 2" 2 run --nonsense
expect "--root that does not exist exits 2" 2 python3 "$check" --root "$work/absent"

echo "# this repository"
expect "the tree holds nothing the generic rules report (the real pattern file is never read here; review-checks.sh sensitivity runs it)" 0 env -u SENSITIVITY_PATTERNS HOME="$work/hdir" "$check"
grep -F "note:" "$work/out.txt" || true

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; fi
[ "$fails" -eq 0 ]
