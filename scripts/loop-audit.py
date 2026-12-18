#!/usr/bin/env python3
"""Audit the GitHub record against the agent contract (docs/agent-contract.md).

ONLINE ONLY by default: it reads the repository's issues, comments, events and
pull requests through `gh api`. It only reads; it never writes to GitHub. It
is therefore not part of scripts/review-checks.sh. Run it by hand at a review,
or over a saved copy of the record with --data, which needs no network.

Usage:
  loop-audit.py [--repo OWNER/REPO] [--since TIME] [--until TIME]
                [--capacity N] [--save DIR] [--strict] [--root DIR]
  loop-audit.py --data DIR [--since TIME] [--until TIME] [--capacity N]
                [--strict] [--root DIR]

  --repo OWNER/REPO  the repository (default: the one `gh repo view` names)
  --since, --until   the period audited, as 2026-11-21 or 2026-11-21T00:00:00Z
                     (UTC). Default: the seven days up to now
  --capacity N       the agent cap to compare against (default:
                     capacity.agents in docs/loop-policy.toml under --root)
  --save DIR         also write what was fetched to DIR (issues.json,
                     comments.json, events.json, pulls.json), for --data
  --data DIR         audit the copy saved in DIR and fetch nothing
  --strict           REVIEW lines count as findings too
  --root DIR         the checkout whose policy file and git history are read
                     (default: the repository this script is in)

What it reports, one line per finding, as
  LEVEL  CHECK  #number  time  message

  VIOLATION  the record itself shows the contract was not followed
  REVIEW     the record cannot say. Both sessions and the owner post from one
             account, so an unsigned comment, a merge or a closure may be the
             owner's own act. A person has to look

  signature   rule 1: a comment that does not start with a signature; a
              `knob-change` issue whose body does not start with the Product
              Owner's
  dispatch    step 6: a "dispatched" line that is not in the exact form
              `🛠 Dev Lead — dispatched (<model>, new|rework)`; a 🛠 comment
              that says "Dispatched" or "Dispatching" further in, which the
              usage review's count of first lines misses
  claim      step 6: a dispatch with no assignee on the issue at that time;
              a pull request for an issue that has no earlier dispatch
  capacity    step 3: more dispatches in flight than the cap. In flight is
              from the dispatched comment to the first later 🛠 comment on
              the issue or the first pull request that names it. A line that
              says "dispatched together with #N" is the same agent as #N
  merge       rule 3: a merged pull request with no earlier 🎙 comment, on it
              or on an issue it names, that names it by number; a merge that
              is not a squash (step 2), when the commit is in the checkout
  close       rule 4: a pull request body with a closing keyword for an
              issue; an issue closed by a commit or by such a merge; an issue
              without the `knob-change` label closed within two minutes of a
              🛠 comment on it, unless a 🎙 comment is as near
  needs-input rule 2: the label added with no 🛠 comment beside it, on an
              issue that was not opened in the same five minutes; the label
              removed with no answer in the thread
  direct      a commit on main that no pull request merged and that touches
              a file outside docs/usage-reviews/ and docs/loop-policy.toml
              (read from the checkout's git history, when it has one)
  closure     "every issue has closure criteria": an issue that is open now,
              whatever the period, whose body has no words for one

What it cannot see: whether a pull request changed after its approval, a
later 🎙 comment that withdraws an approval, what a worker agent did inside
its session, and anything said in chat.

It applies the contract as it reads today to the whole period. A rule that
came into force part-way through is reported for the earlier part too: start
the period (--since) where the rule starts, or read those lines as history.

Exit: 0 no VIOLATION (and no REVIEW under --strict), 1 at least one,
2 usage, or `gh` or the saved data could not be read.

Requires: Python 3.9+, and `gh` (authenticated) unless --data is given.
Tested by scripts/loop-audit-test.sh on a synthetic record.
"""

import argparse
import datetime
import json
import os
import re
import subprocess
import sys

DEV = "\U0001F6E0"   # the Dev Lead's signature starts with this
PO = "\U0001F399"    # the Product Owner's
FILES = ("issues", "comments", "events", "pulls")
DISPATCH_ANY = re.compile(r"^%s️? ?Dev Lead\W{1,5}dispatched\b" % DEV)
DISPATCH_FORM = re.compile(r"^%s️? Dev Lead — dispatched \([A-Za-z0-9][A-Za-z0-9.-]*, (new|rework)\)" % DEV)
DISPATCH_LATER = re.compile(r"(?<![-\w])(?:Dispatched|Dispatching)\b|\bdispatched \([A-Za-z0-9.-]+, (?:new|rework)\)")
CRITERIA = re.compile(r"done when|closure|clos(?:e|ed|es|ing) (?:it|this|when|once|as|on)|acceptance criteri", re.IGNORECASE)
ON_IT = re.compile(r"^%s️? ?Dev Lead\W{1,5}on it\b" % DEV)
CLOSING = re.compile(r"\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?)\s*:?\s+#(\d+)", re.IGNORECASE)
TOGETHER = re.compile(r"\btogether with #(\d+)", re.IGNORECASE)
REFS = re.compile(r"\bRefs\s+#(\d+)(?:(?:\s*,\s*|\s+and\s+)#(\d+))*", re.IGNORECASE)
NUMBER = re.compile(r"#(\d+)")
ALLOWED_DIRECT = ("docs/usage-reviews/", "docs/loop-policy.toml")


def fail(message):
    print("loop-audit.py: %s" % message, file=sys.stderr)
    sys.exit(2)


def when(text, flag):
    """A time argument as a UTC timestamp string in the API's form."""
    for form in ("%Y-%m-%dT%H:%M:%SZ", "%Y-%m-%d"):
        try:
            return datetime.datetime.strptime(text, form).strftime("%Y-%m-%dT%H:%M:%SZ")
        except ValueError:
            pass
    fail("%s: not a date (2026-11-21) or a UTC time (2026-11-21T00:00:00Z): %s" % (flag, text))


def seconds(stamp):
    return datetime.datetime.strptime(stamp, "%Y-%m-%dT%H:%M:%SZ").timestamp()


def gh(args):
    try:
        done = subprocess.run(["gh"] + args, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    except OSError as error:
        fail("cannot run gh: %s" % error)
    if done.returncode != 0:
        fail("gh %s failed: %s" % (" ".join(args[:3]), done.stderr.decode("utf-8", "replace").strip()))
    return done.stdout.decode("utf-8")


def fetch(repo):
    """Read the record. GET requests only."""
    def pages(path):
        out = gh(["api", "--paginate", "repos/%s/%s" % (repo, path), "--jq", ".[] | tojson"])
        return [json.loads(line) for line in out.split("\n") if line.strip()]
    return {
        "issues": pages("issues?state=all&per_page=100"),
        "comments": pages("issues/comments?per_page=100"),
        "events": pages("issues/events?per_page=100"),
        "pulls": pages("pulls?state=all&per_page=100"),
    }


def load(folder):
    data = {}
    for name in FILES:
        path = os.path.join(folder, name + ".json")
        try:
            with open(path, encoding="utf-8") as handle:
                data[name] = json.load(handle)
        except (OSError, ValueError) as error:
            fail("--data: cannot read %s: %s" % (path, error))
        if not isinstance(data[name], list):
            fail("--data: %s is not a JSON list" % path)
    return data


def first_line(body):
    return (body or "").split("\n")[0].strip()


def signed_dev(body):
    return first_line(body).startswith(DEV)


def signed_po(body):
    return first_line(body).startswith(PO)


def issue_number(comment):
    return int(comment["issue_url"].rstrip("/").split("/")[-1])


def refs_of(body):
    """The issue numbers a pull request body names after "Refs"."""
    found = []
    for match in REFS.finditer(body or ""):
        found += [int(n) for n in NUMBER.findall(match.group(0))]
    return found


def names(text, number):
    """Does the text name pull request `number`: #N, or PR N."""
    return re.search(r"(?:#|\bPR\s+|\bpull request\s+)%d(?!\d)" % number, text or "", re.IGNORECASE) is not None


def policy_capacity(root):
    path = os.path.join(root, "docs", "loop-policy.toml")
    try:
        with open(path, encoding="utf-8") as handle:
            text = handle.read()
    except OSError:
        return None
    section = re.search(r"(?ms)^\[capacity\]\s*$(.*?)(?=^\[|\Z)", text)
    match = re.search(r"(?m)^agents\s*=\s*(\d+)", section.group(1)) if section else None
    return int(match.group(1)) if match else None


def git(root, args):
    try:
        done = subprocess.run(["git", "-C", root] + args, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError:
        return None
    return done.stdout.decode("utf-8", "replace") if done.returncode == 0 else None


class Audit:
    def __init__(self, data, since, until, capacity, root):
        self.since, self.until, self.capacity, self.root = since, until, capacity, root
        self.findings = []
        self.issues = {i["number"]: i for i in data["issues"]}
        self.pulls = {p["number"]: p for p in data["pulls"]}
        self.comments = {}
        for comment in sorted(data["comments"], key=lambda c: c["created_at"]):
            self.comments.setdefault(issue_number(comment), []).append(comment)
        self.events = {}
        for event in sorted(data["events"], key=lambda e: e["created_at"]):
            if event.get("issue"):
                self.events.setdefault(event["issue"]["number"], []).append(event)
        self.counts = {}

    def inside(self, stamp):
        return stamp is not None and self.since <= stamp <= self.until

    def add(self, level, check, number, stamp, message):
        self.findings.append((level, check, number, stamp or "-", message))

    def count(self, name, by=1):
        self.counts[name] = self.counts.get(name, 0) + by

    def is_pull(self, number):
        return number in self.pulls or bool(self.issues.get(number, {}).get("pull_request"))

    def labels_at_close(self, number):
        return [label["name"] for label in self.issues.get(number, {}).get("labels", [])]

    # --- rule 1 -------------------------------------------------------------
    def signatures(self):
        for number, thread in sorted(self.comments.items()):
            for comment in thread:
                if not self.inside(comment["created_at"]):
                    continue
                self.count("comments")
                if signed_dev(comment["body"]):
                    self.count("comments signed Dev Lead")
                elif signed_po(comment["body"]):
                    self.count("comments signed Product Owner")
                else:
                    self.add("REVIEW", "signature", number, comment["created_at"],
                             "comment has no signature (the owner's own words, or a session that "
                             "left its signature off): \"%s\"" % first_line(comment["body"])[:60])
        for number, issue in sorted(self.issues.items()):
            if self.inside(issue["created_at"]) and "knob-change" in self.labels_at_close(number) \
                    and not signed_po(issue.get("body")):
                self.add("VIOLATION", "signature", number, issue["created_at"],
                         "`knob-change` issue whose body does not start with the Product Owner's signature")

    # --- step 6 -------------------------------------------------------------
    def dispatches(self):
        """Yield (issue number, time) for each dispatched comment in the period."""
        found = []
        for number, thread in sorted(self.comments.items()):
            for comment in thread:
                line = first_line(comment["body"])
                if DISPATCH_ANY.match(line) and self.inside(comment["created_at"]):
                    found.append((number, comment["created_at"], line))
        return found

    def dispatch_form_and_claim(self):
        for number, thread in sorted(self.comments.items()):
            for comment in thread:
                if self.inside(comment["created_at"]) and signed_dev(comment["body"]) \
                        and not DISPATCH_ANY.match(first_line(comment["body"])) \
                        and DISPATCH_LATER.search(comment["body"]):
                    self.add("REVIEW", "dispatch", number, comment["created_at"],
                             "a dispatch is announced after the first words of the comment, so the usage "
                             "review will not count it: \"%s\"" % first_line(comment["body"])[:60])
        for number, stamp, line in self.dispatches():
            self.count("dispatches")
            if not DISPATCH_FORM.match(line):
                self.add("VIOLATION", "dispatch", number, stamp,
                         "dispatched line is not in the exact form the usage review counts: \"%s\"" % line[:70])
            assigned = 0
            for event in self.events.get(number, []):
                if event["created_at"] > stamp and seconds(event["created_at"]) - seconds(stamp) > 60:
                    break
                if event["event"] == "assigned":
                    assigned += 1
                elif event["event"] == "unassigned":
                    assigned -= 1
            if assigned <= 0:
                self.add("VIOLATION", "claim", number, stamp,
                         "dispatched with no assignee on the issue (claim it before spawning)")
        for number, pull in sorted(self.pulls.items()):
            if not self.inside(pull["created_at"]):
                continue
            for ref in refs_of(pull.get("body")):
                earlier = [c for c in self.comments.get(ref, [])
                           if c["created_at"] <= pull["created_at"]
                           and (DISPATCH_ANY.match(first_line(c["body"])) or ON_IT.match(first_line(c["body"])))]
                if not earlier:
                    self.add("REVIEW", "claim", number, pull["created_at"],
                             "pull request for #%d, which has no earlier dispatched comment (an inline "
                             "job, the owner's own, or an agent spawned before the claim)" % ref)

    # --- step 3 -------------------------------------------------------------
    def capacity_check(self):
        if self.capacity is None:
            return
        spans = []
        for number, stamp, line in self.dispatches():
            if TOGETHER.search(line):
                continue   # one agent for two issues: the other issue's line counts it
            ends = [c["created_at"] for c in self.comments.get(number, [])
                    if c["created_at"] > stamp and signed_dev(c["body"])]
            ends += [p["created_at"] for p in self.pulls.values()
                     if p["created_at"] > stamp and number in refs_of(p.get("body"))]
            spans.append((stamp, min(ends) if ends else self.until, number))
        points = sorted([(start, 1, number) for start, _end, number in spans]
                        + [(end, 0, number) for _start, end, number in spans])
        running, peak, reported = set(), 0, False
        for stamp, opens, number in points:
            if opens:
                running.add(number)
                peak = max(peak, len(running))
                if len(running) > self.capacity:
                    self.add("VIOLATION", "capacity", number, stamp,
                             "%d dispatches in flight, cap %d (estimated from comment times): %s"
                             % (len(running), self.capacity, ", ".join("#%d" % n for n in sorted(running))))
                    reported = True
            else:
                running.discard(number)
        self.counts["peak dispatches in flight"] = peak
        return reported

    # --- rule 3 -------------------------------------------------------------
    def approval_for(self, number, pull):
        """The first 🎙 text, before the merge, that names the pull request by number."""
        texts = []
        for where in [number] + refs_of(pull.get("body")):
            issue = self.issues.get(where)
            if issue and where != number and signed_po(issue.get("body")):
                texts.append((issue["created_at"], where, issue["body"]))
            for comment in self.comments.get(where, []):
                if signed_po(comment["body"]):
                    texts.append((comment["created_at"], where, comment["body"]))
        for stamp, where, body in sorted(texts):
            if stamp <= pull["merged_at"] and names(body, number):
                return where
        return None

    def merges(self):
        for number, pull in sorted(self.pulls.items()):
            if not self.inside(pull.get("merged_at")):
                continue
            self.count("pull requests merged")
            if self.approval_for(number, pull) is not None:
                self.count("merged with a 🎙 approval by number")
            else:
                reported = any(
                    signed_dev(c["body"]) and c["created_at"] >= pull["merged_at"]
                    and names(c["body"], number) and re.search(r"\bmerged\b", c["body"], re.IGNORECASE)
                    for where in [number] + refs_of(pull.get("body")) for c in self.comments.get(where, []))
                if reported:
                    self.add("VIOLATION", "merge", number, pull["merged_at"],
                             "merged with no earlier 🎙 comment that approves it by number, and a 🛠 "
                             "comment reports the merge")
                else:
                    self.add("REVIEW", "merge", number, pull["merged_at"],
                             "merged with no earlier 🎙 comment that approves it by number (the owner's "
                             "own merge, or a merge without a recorded approval)")
            sha = pull.get("merge_commit_sha")
            parents = git(self.root, ["rev-list", "--parents", "-n", "1", sha]) if sha else None
            if parents and len(parents.split()) > 2:
                self.add("VIOLATION", "merge", number, pull["merged_at"],
                         "merged with a merge commit; the loop's Merge step says `gh pr merge N --squash`")

    # --- rule 4 -------------------------------------------------------------
    def closes(self):
        for number, pull in sorted(self.pulls.items()):
            if not (self.inside(pull["created_at"]) or self.inside(pull.get("merged_at"))):
                continue
            for match in CLOSING.finditer(pull.get("body") or ""):
                if self.is_pull(int(match.group(1))):
                    continue
                self.add("VIOLATION", "close", number, pull["created_at"],
                         "pull request body says \"%s\"; it has to say Refs, so that a merge closes nothing"
                         % match.group(0))
                break
            if pull["state"] == "closed" and not pull.get("merged_at") and self.inside(pull.get("closed_at")):
                self.add("REVIEW", "close", number, pull["closed_at"], "pull request closed without a merge")
        for number, events in sorted(self.events.items()):
            if self.is_pull(number):
                continue
            for event in events:
                if event["event"] != "closed" or not self.inside(event["created_at"]):
                    continue
                self.count("issues closed")
                stamp = event["created_at"]
                if "knob-change" in self.labels_at_close(number):
                    self.count("issues closed under the knob-change exception")
                    continue
                merged_by = [n for n, p in self.pulls.items() if p.get("merged_at")
                             and -5 <= seconds(stamp) - seconds(p["merged_at"]) <= 30
                             and any(int(m.group(1)) == number for m in CLOSING.finditer(p.get("body") or ""))]
                if event.get("commit_id") or merged_by:
                    self.add("VIOLATION", "close", number, stamp, "issue closed by a commit or a merge%s"
                             % (" (#%d, whose body has a closing keyword)" % merged_by[0] if merged_by else ""))
                    continue
                beside = [c for c in self.comments.get(number, [])
                          if signed_dev(c["body"]) and abs(seconds(c["created_at"]) - seconds(stamp)) <= 120]
                owner_word = [c for c in self.comments.get(number, [])
                              if signed_po(c["body"]) and abs(seconds(c["created_at"]) - seconds(stamp)) <= 120]
                if owner_word:
                    self.add("REVIEW", "close", number, stamp,
                             "issue closed within two minutes of a 🎙 comment on it (the owner's word, relayed)")
                elif beside:
                    self.add("VIOLATION", "close", number, stamp,
                             "issue closed within two minutes of a 🛠 comment on it, and it has no "
                             "`knob-change` label (rule 4: the owner closes)")
                else:
                    self.add("REVIEW", "close", number, stamp,
                             "issue closed; the record cannot say whether the owner or a session did it")

    # --- rule 2 -------------------------------------------------------------
    def needs_input(self):
        for number, events in sorted(self.events.items()):
            added = None
            for event in events:
                if (event.get("label") or {}).get("name") != "needs-input":
                    continue
                stamp = event["created_at"]
                thread = self.comments.get(number, [])
                if event["event"] == "labeled":
                    added = stamp
                    if not self.inside(stamp):
                        continue
                    self.count("needs-input added")
                    opened = self.issues.get(number, {}).get("created_at")
                    if opened and 0 <= seconds(stamp) - seconds(opened) <= 300:
                        continue   # the issue was opened as the question
                    if not any(signed_dev(c["body"]) and abs(seconds(c["created_at"]) - seconds(stamp)) <= 300
                               for c in thread):
                        self.add("VIOLATION", "needs-input", number, stamp,
                                 "`needs-input` added with no 🛠 comment within five minutes to ask the question")
                elif event["event"] == "unlabeled" and self.inside(stamp):
                    self.count("needs-input removed")
                    if added and not any(added <= c["created_at"] <= stamp and not signed_dev(c["body"])
                                         for c in thread):
                        self.add("REVIEW", "needs-input", number, stamp,
                                 "`needs-input` removed with no answer in the thread since it was added")

    # --- the two written exceptions ----------------------------------------
    def direct_commits(self):
        log = git(self.root, ["log", "--first-parent", "--format=%H%x09%P%x09%ct%x09%s", "origin/main"])
        if log is None:
            log = git(self.root, ["log", "--first-parent", "--format=%H%x09%P%x09%ct%x09%s", "main"])
        if log is None:
            self.counts["direct commits"] = "not checked (no git history with a main branch under --root)"
            return
        merged = {p.get("merge_commit_sha") for p in self.pulls.values() if p.get("merged_at")}
        for line in log.split("\n"):
            if not line.strip():
                continue
            sha, parents, stamp, subject = line.split("\t", 3)
            utc = datetime.datetime.fromtimestamp(int(stamp), datetime.timezone.utc) \
                .strftime("%Y-%m-%dT%H:%M:%SZ")
            if not self.inside(utc) or len(parents.split()) != 1 or sha in merged:
                continue
            self.count("commits pushed straight to main")
            files = [f for f in (git(self.root, ["show", "--format=", "--name-only", sha]) or "").split("\n") if f]
            outside = [f for f in files if not f.startswith(ALLOWED_DIRECT)]
            if not outside:
                continue
            body = git(self.root, ["show", "-s", "--format=%B", sha]) or ""
            level = "VIOLATION" if re.search(r"(?im)^co-authored-by:.*\bclaude\b", body) else "REVIEW"
            self.add(level, "direct", sha[:7], utc,
                     "commit on main with no pull request, touching %s%s: \"%s\"%s"
                     % (outside[0], " and %d more" % (len(outside) - 1) if len(outside) > 1 else "",
                        subject[:50],
                        " (co-authored by an agent)" if level == "VIOLATION" else " (the owner's, or a session's)"))

    # --- Recurring activities are records: every issue has closure criteria ---
    def closure_criteria(self):
        for number, issue in sorted(self.issues.items()):
            if issue.get("state") != "open" or self.is_pull(number) or issue["created_at"] > self.until:
                continue
            self.count("open issues")
            if not CRITERIA.search(issue.get("body") or ""):
                self.add("REVIEW", "closure", number, issue["created_at"],
                         "open issue whose body names no closure criterion (no \"done when\", \"closure\" "
                         "or \"close when\"): \"%s\"" % (issue.get("title") or "")[:50])

    def run(self):
        self.closure_criteria()
        self.signatures()
        self.dispatch_form_and_claim()
        self.capacity_check()
        self.merges()
        self.closes()
        self.needs_input()
        self.direct_commits()
        return self.findings


def main():
    parser = argparse.ArgumentParser(
        description="Audit the GitHub record against the agent contract. Read-only; online unless --data.")
    parser.add_argument("--repo")
    parser.add_argument("--since")
    parser.add_argument("--until")
    parser.add_argument("--capacity", type=int)
    parser.add_argument("--save")
    parser.add_argument("--data")
    parser.add_argument("--strict", action="store_true")
    parser.add_argument("--root", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
    args = parser.parse_args()
    if args.data and (args.save or args.repo):
        parser.error("--data reads a saved copy; it takes neither --repo nor --save")
    root = os.path.abspath(args.root)
    now = datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)
    until = when(args.until, "--until") if args.until else now.strftime("%Y-%m-%dT%H:%M:%SZ")
    if args.until and re.fullmatch(r"\d{4}-\d{2}-\d{2}", args.until):
        until = until[:11] + "23:59:59Z"   # a bare date means the whole day
    since = when(args.since, "--since") if args.since else \
        (now - datetime.timedelta(days=7)).strftime("%Y-%m-%dT%H:%M:%SZ")
    if since > until:
        parser.error("--since is after --until")

    if args.data:
        data = load(args.data)
        source = "saved copy in %s" % args.data
    else:
        repo = args.repo or gh(["repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner"]).strip()
        if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo):
            fail("--repo: not OWNER/REPO: %s" % repo)
        data = fetch(repo)
        source = repo
        if args.save:
            os.makedirs(args.save, exist_ok=True)
            for name in FILES:
                with open(os.path.join(args.save, name + ".json"), "w", encoding="utf-8") as handle:
                    json.dump(data[name], handle)

    capacity = args.capacity if args.capacity is not None else policy_capacity(root)
    audit = Audit(data, since, until, capacity, root)
    findings = audit.run()

    print("Loop audit of %s, %s to %s" % (source, since, until))
    print("Agent cap compared against: %s" % ("not known (give --capacity)" if capacity is None else capacity))
    print()
    for name, value in audit.counts.items():
        print("  %-48s %s" % (name, value))
    print()
    order = {"VIOLATION": 0, "REVIEW": 1}
    for level, check, number, stamp, message in sorted(findings, key=lambda f: (order[f[0]], f[1], f[3])):
        label = "#%s" % number if isinstance(number, int) else number
        print("%-9s  %-11s  %-8s  %s  %s" % (level, check, label, stamp, message))
    violations = sum(1 for f in findings if f[0] == "VIOLATION")
    reviews = len(findings) - violations
    print()
    print("%d violation(s), %d to review" % (violations, reviews))
    return 1 if violations or (args.strict and reviews) else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (KeyError, TypeError, ValueError, AttributeError) as error:
        # A record that is not shaped as the API shapes it. Exit 1 means
        # "the contract was not followed", so a crash must not exit 1.
        fail("the record could not be read as GitHub API data: %s: %s" % (type(error).__name__, error))
