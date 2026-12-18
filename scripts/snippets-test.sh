#!/usr/bin/env bash
# Tests for two scripts that live only as snippets inside templates. Each is
# extracted from its document with review-lint.py snippets, so what runs
# here is the text a reader would copy.
#
#   templates/charter-enforcement.md       the `run:` block of the no-network
#                                          CI job (the charter source check)
#   templates/reproducible-sbom-and-dependency-policy.md
#                                          scripts/sbom.sh, its argument
#                                          handling only
#   templates/bug-reporter.md              the dedupe code: fingerprint, lookup,
#                                          comment or file, the race (#148)
#
# cargo is replaced by a stub: nothing here generates an SBOM, and a pass
# says nothing about cargo-cyclonedx. gh is replaced by a stub too: no issue
# is read or written, and a pass says nothing about GitHub itself. No
# network, no GitHub Actions.
#
# Usage:  scripts/snippets-test.sh        (exit 0 = all passed)

set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/.." && pwd)"
work="$(mktemp -d)"
trap 'chmod -R u+rwx "$work" 2>/dev/null; rm -rf "$work"' EXIT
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
lacks()  { if grep -qF -- "$2" "$work/out.txt"; then bad "$1 (unexpected: $2)"; else ok "$1"; fi; }
absent() { if [ -e "$2" ]; then bad "$1 (present: $2)"; else ok "$1"; fi; }

python3 "$here/review-lint.py" snippets "$work/snips" --root "$repo" >/dev/null || { echo "FAIL - snippets could not be extracted"; exit 1; }
# one <glob>: the single extracted file that matches, or nothing
one() { set -- "$work"/snips/$1; if [ $# -eq 1 ] && [ -f "$1" ]; then echo "$1"; fi; }

echo "# charter-enforcement.md: the source check of the no-network job"
job="$(one 'templates__charter-enforcement.md.L*.run.sh')"
if [ -n "$job" ]; then ok "the template has exactly one run: block"; else bad "expected one run: block in charter-enforcement.md"; fi
# Actions runs a run: step with bash -e -o pipefail.
check() { (cd "$1" && bash -e -o pipefail "$job"); }
mkdir -p clean/crates/app/src
echo 'fn main() { println!("hello"); }' >clean/crates/app/src/main.rs
expect "a clean tree passes" 0 check clean
has "and says so" "No match for the charter pattern in crates/."
mkdir -p dirty/crates/app/src
echo 'use std::net::TcpStream;' >dirty/crates/app/src/main.rs
expect "network code fails the job" 1 check dirty
has "the offending line is printed" "main.rs:1:use std::net::TcpStream;"
has "with the charter message" "Network code found in crates/"
mkdir empty
expect "no crates/ directory fails the job" 1 check empty
has "and says a search of nothing is not a pass" "not found"
# J-08 of the 2026-11-22 script review: grep exit 2 is not "no match".
mkdir stub
printf '#!/bin/sh\necho "grep: crates/app/src/main.rs: Permission denied" >&2\nexit 2\n' >stub/grep
chmod +x stub/grep
check_stubbed() { (cd "$1" && PATH="$work/stub:$PATH" bash -e -o pipefail "$job"); }
expect "a grep that exits 2 fails the job (J-08)" 1 check_stubbed clean
has "and says the search failed" "grep failed (exit 2) while searching crates/"
lacks "it is not reported as clean" "No match for the charter pattern"
printf '#!/bin/sh\nexit 1\n' >stub/grep
expect "a grep that exits 1 is still a pass" 0 check_stubbed clean
if [ "$(id -u)" -ne 0 ]; then
  # The real grep, on a file it cannot read. Root can read anything, so this
  # case is left to the stub when the suite runs as root (in a container).
  cp -R clean locked && chmod 000 locked/crates/app/src/main.rs
  expect "a source file grep cannot read fails the job, with the real grep" 1 check locked
  has "and says the search failed" "grep failed (exit 2)"
else
  ok "skipped as root: the unreadable-file case (the stub covers it)"
fi

echo "# reproducible-sbom-and-dependency-policy.md: scripts/sbom.sh arguments"
sbom="$(one 'templates__reproducible-sbom-and-dependency-policy.md.L*.bash')"
if [ -n "$sbom" ]; then ok "the template has exactly one bash script"; else bad "expected one bash block in the SBOM template"; fi
mkdir -p proj/scripts proj/crates/app tools
cp "$sbom" proj/scripts/sbom.sh
echo committed >proj/sbom.cdx.json
# The stub records every call and reports a generator version that is not
# the pinned one, so the script stops at its own version check.
printf '#!/bin/sh\necho "$*" >>"%s/cargo.log"\necho "cargo-cyclonedx 0.0.0"\n' "$work" >tools/cargo
chmod +x tools/cargo
sbom_run() { PATH="$work/tools:$PATH" bash proj/scripts/sbom.sh "$@"; }
expect "a mistyped --check is a usage error, exit 2 (J-07)" 2 sbom_run --chek
has "with the usage line" "usage: scripts/sbom.sh [--check]"
absent "cargo was not called" cargo.log
if [ "$(cat proj/sbom.cdx.json)" = committed ]; then ok "and the committed SBOM is untouched"; else bad "the SBOM was overwritten"; fi
expect "a second argument is a usage error" 2 sbom_run --check extra
absent "cargo was not called" cargo.log
expect "an empty argument is a usage error" 2 sbom_run ""
expect "--check gets past the argument check, to the generator-version check" 1 sbom_run --check
has "which refuses the stub's version" "cargo-cyclonedx 0.5.10 required (found '0.0.0')"
expect "so does no argument" 1 sbom_run
has "which refuses the stub's version" "cargo-cyclonedx 0.5.10 required"
if [ "$(cat proj/sbom.cdx.json)" = committed ]; then ok "nothing was written by any of these"; else bad "the SBOM was overwritten"; fi

echo "# bug-reporter.md: dedupe before filing (#148)"
dedupe=""
for f in "$work"/snips/templates__bug-reporter.md.L*.python; do
  if grep -q '^def post_or_comment' "$f" 2>/dev/null; then dedupe="$f"; fi
done
if [ -n "$dedupe" ]; then ok "the template has the dedupe code"; else bad "no python block with post_or_comment in bug-reporter.md"; fi
mkdir -p br/bin br/state
cp "$dedupe" br/dedupe.py
# A stub gh over a JSON file of issues: list, create, comment, close. With
# GH_STUB_RIVAL set, create first files a rival issue with the same body, as
# a second reporter that got there a moment earlier would. With GH_STUB_DOWN
# set, every call fails.
cat >br/bin/gh <<'STUB'
#!/usr/bin/env python3
import json, os, sys
store = os.path.join(os.environ["GH_STUB_STATE"], "issues.json")
issues = json.load(open(store)) if os.path.exists(store) else []
args = sys.argv[1:]
with open(os.path.join(os.environ["GH_STUB_STATE"], "calls.log"), "a") as log:
    log.write(" ".join(args[:3]) + "\n")
if os.environ.get("GH_STUB_DOWN"):
    sys.stderr.write("gh: not logged in\n"); sys.exit(4)
def opt(name):
    return args[args.index(name) + 1]
def new(body, label):
    issues.append({"number": 26 + len(issues), "state": "open", "label": label,
                   "title": opt("--title"), "body": body, "comments": []})
    return issues[-1]["number"]
def find(number):
    return [i for i in issues if i["number"] == int(number)][0]
if args[:2] == ["issue", "list"]:
    assert opt("--state") == "open"
    print(json.dumps([{"number": i["number"], "body": i["body"]} for i in issues
                      if i["state"] == "open" and i["label"] == opt("--label")]))
elif args[:2] == ["issue", "create"]:
    if os.environ.get("GH_STUB_RIVAL"):
        new(opt("--body"), opt("--label"))
    print("https://github.com/example/tool/issues/%d" % new(opt("--body"), opt("--label")))
elif args[:2] == ["issue", "comment"]:
    find(args[2])["comments"].append(opt("--body"))
elif args[:2] == ["issue", "close"]:
    find(args[2])["state"] = "closed"
    find(args[2])["comments"].append(opt("--comment"))
else:
    sys.exit(2)
json.dump(issues, open(store, "w"))
STUB
chmod +x br/bin/gh
# br.py <command>: fp TYPE WHERE MESSAGE | lines TYPE WHERE MESSAGE |
# post TYPE WHERE MESSAGE NOTE | show (number state comments, one per issue)
cat >br/br.py <<'DRIVER'
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dedupe
cmd, rest = sys.argv[1], sys.argv[2:]
if cmd == "fp":
    print(dedupe.fingerprint(*rest))
elif cmd == "lines":
    print(dedupe.dedupe_lines(*rest))
elif cmd == "post":
    fp = dedupe.fingerprint(*rest[:3])
    print("%s %s" % dedupe.post_or_comment(fp, "[diagnose] Tool", "report\n" + dedupe.dedupe_lines(*rest[:3]), rest[3]))
elif cmd == "show":
    store = os.path.join(os.environ["GH_STUB_STATE"], "issues.json")
    for i in (json.load(open(store)) if os.path.exists(store) else []):
        print("#%d %s comments=%d %s" % (i["number"], i["state"], len(i["comments"]), " / ".join(i["comments"])))
elif cmd == "where":
    def read_table():
        raise KeyError("ch7")
    try:
        read_table()
    except KeyError as exc:
        print(dedupe.location(exc, os.path.dirname(os.path.abspath(__file__))))
DRIVER
br() { PATH="$work/br/bin:$PATH" GH_STUB_STATE="$work/br/state" python3 br/br.py "$@"; }
reset() { rm -rf br/state; mkdir br/state; }
template="$repo/templates/bug-reporter.md"
# The two messages of the worked example, read as the template prints them.
msg_a="2026-05-28T14:03:07Z row 1842 of D:\\runs\\0042\\capture.csv: no column 'ch7' (session 7f3e2a10-9c4b-4d2e-8a61-0b5c6d7e8f90, buffer 0x7ffd3a2c)"
msg_b="2026-05-28T14:12:44Z row 96 of /srv/lab/run_0043/capture.csv: no column 'ch7' (session 1b9d4c22-5e6f-4a7b-9c8d-2e3f4a5b6c7d, buffer 0x55e0c1f4)"
for m in "$msg_a" "$msg_b"; do
  if grep -qF -- "$m" "$template"; then ok "the worked example has the message this test uses"; else bad "worked example message not in the template: $m"; fi
done
fp_a="$(br fp KeyError loader.py:read_table "$msg_a")"
fp_b="$(br fp KeyError loader.py:read_table "$msg_b")"
if [ -n "$fp_a" ] && [ "$fp_a" = "$fp_b" ]; then ok "run A and run B get one fingerprint"; else bad "run A ($fp_a) and run B ($fp_b) differ"; fi
if grep -qF -- "so both get the fingerprint \`$fp_a\`" "$template"; then ok "and it is the one the worked example prints"; else bad "the worked example does not print $fp_a"; fi
expect "the body lines of the example" 0 br lines KeyError loader.py:read_table "$msg_a"
while IFS= read -r line || [ -n "$line" ]; do
  if grep -qF -- "$line" "$template"; then ok "the template shows: ${line:0:44}"; else bad "the template does not show: $line"; fi
done <"$work/out.txt"
fp_loc="$(br fp KeyError exporter.py:write_table "$msg_a")"
fp_type="$(br fp ValueError loader.py:read_table "$msg_a")"
if [ "$fp_loc" != "$fp_a" ] && grep -qF -- "\`$fp_loc\`" "$template"; then ok "another location is another fingerprint, as printed"; else bad "location: $fp_loc"; fi
if [ "$fp_type" != "$fp_a" ] && grep -qF -- "\`$fp_type\`" "$template"; then ok "another exception type is another fingerprint, as printed"; else bad "type: $fp_type"; fi
if [ "$(br fp KeyError loader.py:read_table "no column 'ch7'")" != "$(br fp KeyError loader.py:read_table "no table 'ch7'")" ]; then ok "another message is another fingerprint"; else bad "two messages share a fingerprint"; fi
if [ "$(br fp E f "job 3f9c2a7be1 failed  at 14:03:07")" = "$(br fp E f "Job 00a1b2c3d4 failed at 09:15:59")" ]; then ok "hex ids, clock times, case and spacing do not change it"; else bad "hex id or time changed the fingerprint"; fi
expect "location() runs" 0 br where
has "and gives file:function, with no line number" "br.py:read_table"

reset
expect "first report" 0 br post KeyError loader.py:read_table "$msg_a" "Seen again: A"
has "is filed" "filed 26"
expect "the same failure from run B" 0 br post KeyError loader.py:read_table "$msg_b" "Seen again: B"
has "is a comment on the first issue" "commented 26"
for n in 1 2 3; do br post KeyError loader.py:read_table "$msg_a" "Seen again: burst $n" >/dev/null; done
expect "after five reports of one failure" 0 br show
has "there is one issue, with four comments" "#26 open comments=4"
lacks "and no second issue" "#27"
has "the occurrence note is the comment" "Seen again: B"
expect "a different failure" 0 br post ValueError loader.py:read_table "$msg_a" "Seen again"
has "gets its own issue" "filed 27"

reset
br post KeyError loader.py:read_table "$msg_a" "first" >/dev/null
PATH="$work/br/bin:$PATH" GH_STUB_STATE="$work/br/state" gh issue close 26 --comment fixed
expect "the failure comes back after its issue was closed" 0 br post KeyError loader.py:read_table "$msg_b" "again"
has "and a new issue is filed" "filed 27"

reset
rival() { GH_STUB_RIVAL=1 br "$@"; }
expect "two reporters file at the same moment" 0 rival post KeyError loader.py:read_table "$msg_a" "Seen again: the later one"
has "the later one folds into the older" "folded 26"
expect "afterwards" 0 br show
has "the older issue is open, with the occurrence" "#26 open comments=1 Seen again: the later one"
has "and the later is closed with a pointer" "#27 closed comments=1 Duplicate of #26"

reset
down() { GH_STUB_DOWN=1 br "$@"; }
expect "gh fails: the reporter does not raise" 0 down post KeyError loader.py:read_table "$msg_a" "x"
has "and reports that it skipped" "skipped None"
if grep -q "issue create" br/state/calls.log; then bad "it tried to file after a failed lookup"; else ok "and it did not try to file"; fi

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
