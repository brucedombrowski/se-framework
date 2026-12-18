#!/usr/bin/env bash
# Tests for scripts/loop-audit.py. Builds a small synthetic GitHub record
# (issues, comments, events, pull requests, as the API returns them) in a temp
# directory and audits it with --data, so nothing here touches the network.
# A clean record passes; then one defect of each class is seeded and the test
# checks that the audit reports it.
#
# Usage:  scripts/loop-audit-test.sh        (exit 0 = all passed)
#
# The `direct` and merge-commit cases need git and are skipped without it.

set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
audit="$here/loop-audit.py"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work" || exit 2
mkdir empty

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

# record VARIANT [SHA]: write the synthetic record to $work/rec. The base
# record follows the contract; VARIANT seeds one defect.
record() {
  rm -rf "$work/rec"; mkdir "$work/rec"
  python3 - "$work/rec" "$1" "${2:-}" <<'PY'
import json, sys
out, variant, sha = sys.argv[1], sys.argv[2], sys.argv[3]
DEV, PO = "\U0001F6E0 Dev Lead", "\U0001F399 Product Owner"
day = "2026-01-10T"
base = "https://api.github.example/repos/example-owner/example-repo/issues/"

def issue(number, at, body, labels=(), pull=False, state="closed"):
    row = {"number": number, "created_at": day + at, "body": body, "state": state, "title": "Synthetic issue %d" % number,
           "labels": [{"name": name} for name in labels]}
    if pull:
        row["pull_request"] = {}
    return row

def comment(number, at, body):
    return {"issue_url": base + str(number), "created_at": day + at, "body": body}

def event(number, at, kind, label=None, commit=None):
    row = {"issue": {"number": number}, "created_at": day + at, "event": kind, "commit_id": commit}
    if label:
        row["label"] = {"name": label}
    return row

issues = [
    issue(1, "09:00:00Z", PO + "\n\nBuild the thing. Done when it is merged."),
    issue(2, "09:20:00Z", "Refs #1", pull=True),
    issue(3, "09:00:00Z", PO + "\n\nA question for later. Done when it is answered.", state="open"),
    issue(4, "11:50:00Z", PO + "\n\nKnob: capacity.agents = 2", labels=("knob-change",)),
]
pulls = [{"number": 2, "created_at": day + "09:20:00Z", "merged_at": day + "09:40:00Z",
          "closed_at": day + "09:40:00Z", "state": "closed", "body": "Refs #1",
          "merge_commit_sha": sha or "0" * 40}]
comments = [
    comment(1, "09:05:05Z", DEV + " — dispatched (fable, new)"),
    comment(1, "09:21:00Z", DEV + " — built: draft PR #2."),
    comment(1, "09:30:00Z", PO + "\n\nThe owner approves PR #2."),
    comment(1, "09:41:00Z", DEV + " — merged #2. I recommend closing this issue."),
    comment(3, "10:00:10Z", DEV + " — one question: which option?"),
    comment(3, "10:30:00Z", PO + "\n\nOwner's answer: the first."),
    comment(3, "10:31:05Z", DEV + " — answer picked up, `needs-input` removed."),
    comment(4, "12:00:05Z", DEV + " — applied, diff below."),
]
events = [
    event(1, "09:05:00Z", "assigned"),
    event(3, "10:00:00Z", "labeled", "needs-input"),
    event(3, "10:31:00Z", "unlabeled", "needs-input"),
    event(1, "11:00:00Z", "closed"),
    event(4, "12:00:00Z", "closed"),
    event(2, "09:40:00Z", "merged"),
    event(2, "09:40:00Z", "closed"),
]

def drop(rows, text):
    kept = [r for r in rows if text not in r["body"]]
    assert len(kept) == len(rows) - 1, text
    return kept

if variant == "unsigned":
    comments.append(comment(1, "09:25:00Z", "Looks good to me."))
elif variant == "form":
    comments[0]["body"] = DEV + " — dispatched. A background agent is on it."
elif variant == "inbody":
    comments[0]["body"] = DEV + " — answer picked up. Dispatched (fable, new)."
elif variant == "noclaim":
    events = [e for e in events if e["event"] != "assigned"]
elif variant in ("capacity", "together"):
    for number, at in ((5, "09:06:00Z"), (6, "09:07:00Z")):
        issues.append(issue(number, "09:00:00Z", PO + "\n\nMore work."))
        events.append(event(number, "09:05:30Z", "assigned"))
        comments.append(comment(number, at, DEV + " — dispatched (fable, new)"))
    if variant == "together":
        comments[-1]["body"] += ", together with #5"
elif variant == "noapproval":
    comments = drop(comments, "approves PR #2")
elif variant == "unreported":
    comments = drop(drop(comments, "approves PR #2"), "merged #2")
elif variant == "wrongnumber":
    comments[2]["body"] = PO + "\n\nThe owner approves PR #7."
elif variant == "general":
    comments[2]["body"] = PO + "\n\nThe owner approves all of today's pull requests."
elif variant == "lateapproval":
    comments[2]["created_at"] = day + "09:50:00Z"
elif variant == "devapproval":
    comments[2]["body"] = DEV + " — the owner approved PR #2 in chat."
elif variant == "closes":
    pulls[0]["body"] = "Closes #1"
    events = [e for e in events if not (e["issue"]["number"] == 1 and e["event"] == "closed")]
    events.append(event(1, "09:40:02Z", "closed"))
elif variant == "closespull":
    pulls[0]["body"] = "Refs #1\n\nThe same fix #2 made."
elif variant == "bycommit":
    events = [e for e in events if not (e["issue"]["number"] == 1 and e["event"] == "closed")]
    events.append(event(1, "11:00:00Z", "closed", commit="f" * 40))
elif variant == "devclose":
    comments.append(comment(1, "11:00:30Z", DEV + " — closing as done."))
elif variant == "poclose":
    comments.append(comment(1, "11:00:20Z", PO + "\n\nClosed on the owner's word."))
    comments.append(comment(1, "11:00:30Z", DEV + " — noted."))
elif variant == "knobunsigned":
    issues[3]["body"] = "Knob: capacity.agents = 2"
elif variant == "noquestion":
    comments = drop(comments, "one question")
elif variant == "openedasquestion":
    comments = drop(comments, "one question")
    issues[2]["created_at"] = day + "09:59:00Z"
elif variant == "noanswer":
    comments = drop(comments, "Owner's answer")
elif variant == "nocriteria":
    issues[2]["body"] = PO + "\n\nA question for later."
elif variant == "unmerged":
    pulls[0]["merged_at"] = None
    comments = drop(drop(comments, "approves PR #2"), "merged #2")
elif variant == "nodispatch":
    comments = drop(comments, "dispatched (fable, new)")
elif variant != "clean":
    sys.exit("unknown variant: " + variant)

for name, rows in (("issues", issues), ("comments", comments), ("events", events), ("pulls", pulls)):
    with open("%s/%s.json" % (out, name), "w", encoding="utf-8") as handle:
        json.dump(rows, handle)
PY
}
run() { "$audit" --data "$work/rec" --since 2026-01-10 --until 2026-01-10 --capacity 2 --root "$work/empty" "$@"; }

echo "# a record that follows the contract"
record clean
expect "exits 0" 0 run
has "no violation" "0 violation(s), 1 to review"
has "counts the dispatch" "dispatches                                       1"
has "counts the approved merge" "merged with a 🎙 approval by number               1"
has "counts the knob-change closure as the exception" "issues closed under the knob-change exception    1"
has "the owner's closure is for a person to look at" "REVIEW     close        #1"
has "says the git history was not read" "not checked (no git history"
expect "--strict counts the REVIEW line" 1 run --strict
expect "a period with nothing in it exits 0" 0 "$audit" --data "$work/rec" --since 2026-01-11 --until 2026-01-12 --capacity 2 --root "$work/empty"
has "and reports nothing" "0 violation(s), 0 to review"

echo "# signatures (rule 1)"
record unsigned
expect "an unsigned comment is a REVIEW line, not a failure" 0 run
has "names it" "REVIEW     signature    #1        2026-01-10T09:25:00Z  comment has no signature"
record knobunsigned
expect "a knob-change issue not signed by the Product Owner fails" 1 run
has "says so" "VIOLATION  signature    #4"

echo "# dispatch and claim (step 6)"
record form
expect "a dispatched line in another form fails" 1 run
has "quotes the line" "VIOLATION  dispatch     #1        2026-01-10T09:05:05Z  dispatched line is not in the exact form"
record inbody
expect "a dispatch written after the first words is a REVIEW line" 0 run
has "says the usage review will miss it" "REVIEW     dispatch     #1"
record noclaim
expect "a dispatch with no assignee fails" 1 run
has "says so" "VIOLATION  claim        #1        2026-01-10T09:05:05Z  dispatched with no assignee"
record nodispatch
expect "a pull request with no earlier dispatched comment is a REVIEW line" 0 run
has "names the pull request and the issue" "REVIEW     claim        #2        2026-01-10T09:20:00Z  pull request for #1"

echo "# capacity (step 3)"
record capacity
expect "three dispatches in flight with a cap of 2 fails" 1 run
has "lists them" "3 dispatches in flight, cap 2 (estimated from comment times): #1, #5, #6"
expect "the same record under a cap of 3 passes" 0 "$audit" --data "$work/rec" --since 2026-01-10 --until 2026-01-10 --capacity 3 --root "$work/empty"
has "and reports the peak" "peak dispatches in flight                        3"
record together
expect "one agent dispatched for two issues counts once" 0 run

echo "# merges (rule 3)"
record noapproval
expect "a merge the Dev Lead reports, with no approval, fails" 1 run
has "says so" "VIOLATION  merge        #2        2026-01-10T09:40:00Z  merged with no earlier 🎙 comment"
record unreported
expect "a merge nobody reports, with no approval, is a REVIEW line" 0 run
has "it may be the owner's own" "REVIEW     merge        #2"
record wrongnumber
expect "an approval of another pull request does not count" 1 run
record general
expect "an approval of the work in general does not count" 1 run
record lateapproval
expect "an approval after the merge does not count" 1 run
record devapproval
expect "the Dev Lead's own comment does not count as approval" 1 run

echo "# closing (rule 4)"
record closes
expect "a pull request that says Closes fails" 1 run
has "quotes the keyword" "pull request body says \"Closes #1\""
has "and the issue it closed is reported" "VIOLATION  close        #1        2026-01-10T09:40:02Z  issue closed by a commit or a merge (#2"
record closespull
expect "a closing keyword that names a pull request, not an issue, passes" 0 run
record bycommit
expect "an issue closed by a commit fails" 1 run
record devclose
expect "an issue closed beside a 🛠 comment fails" 1 run
has "says who closes" "VIOLATION  close        #1        2026-01-10T11:00:00Z  issue closed within two minutes of a 🛠 comment"
lacks "the knob-change issue is still the exception" "close        #4"
record poclose
expect "an issue closed beside a 🎙 comment is a REVIEW line, even with a 🛠 comment as near" 0 run
has "says whose word" "REVIEW     close        #1        2026-01-10T11:00:00Z  issue closed within two minutes of a 🎙 comment"
record unmerged
expect "a pull request closed without a merge is a REVIEW line" 0 run
has "says so" "REVIEW     close        #2        2026-01-10T09:40:00Z  pull request closed without a merge"

echo "# needs-input (rule 2)"
record noquestion
expect "the label with no question beside it fails" 1 run
has "says so" "VIOLATION  needs-input  #3        2026-01-10T10:00:00Z"
record openedasquestion
expect "an issue opened as the question needs no comment" 0 run
record noanswer
expect "the label removed with no answer is a REVIEW line" 0 run
has "says so" "REVIEW     needs-input  #3        2026-01-10T10:31:00Z"

echo "# closure criteria"
record nocriteria
expect "an open issue with no closure criterion is a REVIEW line" 0 run
has "names the issue" "REVIEW     closure      #3"
has "counts the open issues" "open issues                                      1"

echo "# usage"
record clean
expect "a bad --since exits 2" 2 "$audit" --data "$work/rec" --since yesterday
expect "--since after --until exits 2" 2 "$audit" --data "$work/rec" --since 2026-01-12 --until 2026-01-10
expect "--data with --repo exits 2" 2 "$audit" --data "$work/rec" --repo example-owner/example-repo
expect "--data on a directory with no record exits 2" 2 "$audit" --data "$work/empty"
has "names the missing file" "cannot read"
echo "not json" >"$work/rec/pulls.json"
expect "a record that is not JSON exits 2, not 1" 2 run
echo '[{"unexpected": true}]' >"$work/rec/pulls.json"
expect "a record with the wrong shape exits 2, not 1" 2 run
has "and says so" "could not be read as GitHub API data"
expect "an unknown option exits 2" 2 "$audit" --nonsense
record clean
mkdir -p "$work/policy/docs"
printf '[pacing]\nagents = 9\n\n[capacity]\n# Allowed: integer 0-3.\nagents = 1\n' >"$work/policy/docs/loop-policy.toml"
expect "the cap defaults to capacity.agents in the policy file under --root" 0 "$audit" --data "$work/rec" --since 2026-01-10 --until 2026-01-10 --root "$work/policy"
has "and says which cap it used" "Agent cap compared against: 1"

echo "# git history: the two written exceptions, and the merge method"
if command -v git >/dev/null 2>&1; then
  repo="$work/repo"; mkdir -p "$repo/docs/usage-reviews"; cd "$repo" || exit 2
  commit() { GIT_AUTHOR_DATE="2026-01-10T$1Z" GIT_COMMITTER_DATE="2026-01-10T$1Z" \
    git -c user.name=Tester -c user.email=tester@example.com commit -q --no-gpg-sign "${@:2}"; }
  git init -q -b main . && echo one >README.md && git add README.md && commit 08:00:00 -m "start"
  git checkout -q -b work && echo two >>README.md && git add README.md && commit 09:10:00 -m "work"
  git checkout -q main
  GIT_AUTHOR_DATE="2026-01-10T09:40:00Z" GIT_COMMITTER_DATE="2026-01-10T09:40:00Z" \
    git -c user.name=Tester -c user.email=tester@example.com merge -q --no-ff --no-gpg-sign -m "Merge pull request #2" work
  merged="$(git rev-parse HEAD)"
  echo review >docs/usage-reviews/2026-01-10.md && git add docs && commit 12:10:00 -m "usage review"
  cd "$work" || exit 2
  record clean "$merged"
  rungit() { "$audit" --data "$work/rec" --since 2026-01-10T08:30:00Z --until 2026-01-10 --capacity 2 --root "$repo"; }
  expect "a merge commit where the contract says squash fails" 1 rungit
  has "says so" "VIOLATION  merge        #2        2026-01-10T09:40:00Z  merged with a merge commit"
  has "the usage review pushed to main is counted" "commits pushed straight to main                  1"
  lacks "and is within the exception" "  direct  "
  (cd "$repo" && echo three >>README.md && git add README.md && commit 12:20:00 -m "a quick fix")
  expect "a direct commit outside the exceptions is a REVIEW line" 1 rungit
  has "names the file" "REVIEW     direct       "
  has "and the subject" "touching README.md: \"a quick fix\""
  (cd "$repo" && echo four >>README.md && git add README.md \
    && commit 12:30:00 -m "another fix" -m "Co-Authored-By: Claude <noreply@anthropic.com>")
  expect "one that an agent co-authored is a VIOLATION" 1 rungit
  has "says so" "VIOLATION  direct       "
else
  echo "skip - git not installed"
fi

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
