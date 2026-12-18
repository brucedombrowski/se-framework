#!/usr/bin/env python3
"""Static checks kept from the deep reviews (docs/reviews/), one per finding class.

Each subcommand checks one class of finding that a review once had to find by
reading. scripts/review-checks.sh runs them all, with the test suites and the
external linters; this file holds the checks that need no tool but Python.

  review-lint.py links [--root DIR]
      Every relative link in a tracked .md file points at a file that exists,
      and every #anchor at a heading (or an id= / name= attribute) of its
      target. External links (a scheme, or //host) are not fetched.

  review-lint.py shell [--root DIR]
      Shell scripts, for three mistakes a linter does not report:
      - a `while read` loop fed from a file with no `|| [ -n "$var" ]`, which
        silently drops a last line that has no newline;
      - usage text cut out of the script by line number (sed -n '13,19p' "$0"),
        which goes wrong when a line is added above it;
      - a script under scripts/ whose header does not say how it is run
        ("Usage") and what its exit codes mean ("Exit" or "exit 0"), or that
        no scripts/*-test.sh mentions.

  review-lint.py pins [--root DIR]
      Every `uses: owner/action@ref` in a workflow or in a fenced block of a
      .md file names the same ref as every other use of that action.

  review-lint.py snippets OUT_DIR [--root DIR]
      Write every fenced code block of the tracked .md files to OUT_DIR, one
      file per block, named <file>.L<line>.<language>, and every `run:` step
      of a fenced or committed workflow as <file>.L<line>.run.sh, so that a
      linter or a parser can be pointed at them. Prints one path per line.

  review-lint.py keywords [--root DIR]
      BCP 14 keyword casing, the repository's own rule
      (phases/lifecycle/requirements.md: keywords are normative only in ALL
      CAPS). In the normative text, every .md file under phases/: a "shall"
      or "must" that is not in ALL CAPS, outside code and quotations. In
      every requirements document (a .json file with categories[].requirements[]):
      no keyword_convention that names BCP 14; a live requirement whose text
      has no ALL CAPS keyword, has a lowercase "shall" or "must", or whose
      priority (mandatory, recommended, optional) disagrees with its keyword.

  review-lint.py records [--root DIR]
      The records the framework tells a project to keep, as this repository
      keeps them under docs/:
      - a decision memorandum (DM-*.md) whose heading does not start with its
        own id, that lacks one of the four sections (Purpose, Options
        Considered, Decision, Rationale), or that lists fewer than two options;
      - a risk register (RISK-*.json) that cites a docs/DM-*.md file that is
        not there; an accepted risk with no such file; a memorandum cited by
        an accepted risk that does not name the risk's id back;
      - a requirement id or risk id that an earlier committed revision of the
        file had and the current one has lost (ids are never reused or
        removed; needs git history, skipped without it);
      - a usage review (docs/usage-reviews/*.md) whose name is not a date,
        whose first heading is not "# Usage review: <that date>", or whose
        table lacks Written (UTC, as 2026-11-22T14:34:28Z), Author, Period or
        Trigger.

  review-lint.py policy [--root DIR]
      docs/loop-policy.toml against its own comments and the agent contract:
      a value outside the "Allowed:" line above it, a knob with no "Allowed:"
      line, and a `section.key` named in docs/agent-contract.md that the file
      does not have.

  review-lint.py fixtures [--root DIR]
      Example values are reserved values
      (templates/synthetic-fixtures-for-cui-projects.md, rule 2): an IPv4
      address outside the documentation ranges of RFC 5737, loopback and
      0.0.0.0 (four single digits, as in 4.3.1.1, are a clause number); an
      e-mail address outside example.com/.org/.net, the reserved
      top-level domains and GitHub's and Anthropic's no-reply addresses; a
      MAC address outside the RFC 9542 documentation range.

Exit: 0 nothing found, 1 findings (one per line, as file:line: message),
2 usage. The files checked are those git tracks under --root (default: the
repository this script is in); outside a git repository, every file below it.

Only the standard library is used.
"""

import argparse
import json
import os
import re
import subprocess
import sys
import urllib.parse

FENCE = re.compile(r"^(\s*)(`{3,}|~{3,})\s*([A-Za-z0-9_+-]*)")
LINK = re.compile(r"!?\[(?:[^\]\[]|\[[^\]]*\])*\]\(\s*(<[^>]*>|[^)\s]+)(?:\s+\"[^\"]*\")?\s*\)")
HEADING = re.compile(r"^ {0,3}(#{1,6})\s+(.*?)\s*#*\s*$")
ANCHOR_ATTR = re.compile(r"<[a-zA-Z][^>]*\b(?:id|name)\s*=\s*[\"']([^\"']+)[\"']")
SCHEME = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*:")
USES = re.compile(r"^\s*(?:-\s*)?uses:\s*([A-Za-z0-9_.-]+/[A-Za-z0-9_./-]+)@(\S+)")
READ_LOOP = re.compile(r"^\s*while\b.*\bread\b")
DONE_FROM_FILE = re.compile(r"^\s*done\s*<\s*(?![<(])")
USAGE_BY_LINE = re.compile(r"sed\s+-n\s+['\"]?\d+,\d+p['\"]?\s+\"?\$0")


def tracked(root):
    """Paths below root, relative to it: what git tracks, or every file."""
    try:
        out = subprocess.run(["git", "-C", root, "ls-files", "-z"], check=True,
                             stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout
        inside = subprocess.run(["git", "-C", root, "rev-parse", "--show-prefix"], check=True,
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout
        if inside.strip() == b"":  # root is the top of a work tree
            return sorted(p for p in out.decode("utf-8", "surrogateescape").split("\0")
                          if p and os.path.isfile(os.path.join(root, p)))
    except (OSError, subprocess.CalledProcessError):
        pass
    found = []
    for folder, dirs, files in os.walk(root):
        dirs[:] = [d for d in dirs if d != ".git"]
        for name in files:
            found.append(os.path.relpath(os.path.join(folder, name), root))
    return sorted(found)


def read(root, path):
    with open(os.path.join(root, path), encoding="utf-8", errors="replace") as handle:
        return handle.read().split("\n")


def blocks(lines):
    """Yield (first line number, language, [lines]) for each fenced block, and
    mark which lines are inside one: returns (list of blocks, set of line numbers)."""
    found, inside, fence, start, lang, body = [], set(), None, 0, "", []
    for number, line in enumerate(lines, 1):
        match = FENCE.match(line)
        if fence is None:
            if match:
                fence, start, lang, body = match.group(2), number, match.group(3).lower(), []
                indent = len(match.group(1))
                inside.add(number)
        else:
            inside.add(number)
            if match and match.group(2)[0] == fence[0] and len(match.group(2)) >= len(fence) \
                    and not line.strip().strip(fence[0]):
                found.append((start + 1, lang, body))
                fence = None
            else:
                body.append(line[indent:] if line[:indent].strip() == "" else line)
    return found, inside


def slug(text):
    """The anchor GitHub gives a heading."""
    text = re.sub(r"!?\[((?:[^\]\[]|\[[^\]]*\])*)\]\([^)]*\)", r"\1", text)  # link text only
    text = re.sub(r"<[^>]+>", "", text)
    text = text.replace("`", "").replace("*", "").strip().lower()
    text = "".join(c for c in text if c.isalnum() or c in " -_")
    return text.replace(" ", "-")


def anchors(lines):
    found, seen = set(), {}
    _, inside = blocks(lines)
    for number, line in enumerate(lines, 1):
        if number in inside:
            continue
        for match in ANCHOR_ATTR.finditer(line):
            found.add(match.group(1))
        match = HEADING.match(line)
        if match:
            base = slug(match.group(2))
            count = seen.get(base, 0)
            seen[base] = count + 1
            found.add(base if count == 0 else "%s-%d" % (base, count))
    return found


def cmd_links(root, _args):
    files = tracked(root)
    known = set(files)
    cache, findings = {}, []

    def anchors_of(path):
        if path not in cache:
            cache[path] = anchors(read(root, path))
        return cache[path]

    for path in files:
        if not path.lower().endswith(".md"):
            continue
        lines = read(root, path)
        _, inside = blocks(lines)
        for number, line in enumerate(lines, 1):
            if number in inside:
                continue
            line = re.sub(r"(`+)(?:(?!\1).)*\1", "", line)  # inline code is not a link
            for match in LINK.finditer(line):
                target = match.group(1).strip("<>")
                if SCHEME.match(target) or target.startswith("//"):
                    continue
                target, _, fragment = target.partition("#")
                target = urllib.parse.unquote(target.split("?", 1)[0])
                fragment = urllib.parse.unquote(fragment)
                if target == "":
                    dest = path
                elif target.startswith("/"):
                    dest = os.path.normpath(target.lstrip("/"))
                else:
                    dest = os.path.normpath(os.path.join(os.path.dirname(path), target))
                where = "%s:%d" % (path, number)
                if dest.startswith(".."):
                    findings.append("%s: link leaves the repository: %s" % (where, match.group(1)))
                elif dest in known:
                    if fragment and dest.lower().endswith(".md") \
                            and fragment.lower() not in anchors_of(dest):
                        findings.append("%s: no heading for #%s in %s" % (where, fragment, dest))
                elif not os.path.isdir(os.path.join(root, dest)) or \
                        not any(f.startswith(dest.rstrip("/") + "/") for f in files):
                    findings.append("%s: link target does not exist: %s" % (where, match.group(1)))
    return findings


def shell_scripts(root):
    for path in tracked(root):
        if path.endswith(".sh"):
            yield path
            continue
        try:
            with open(os.path.join(root, path), "rb") as handle:
                first = handle.readline(80)
        except OSError:
            continue
        if first.startswith(b"#!") and (b"bash" in first or first.rstrip().endswith(b"/sh")):
            yield path


def header(lines):
    """The comment block at the top of a shell script, or a Python module's docstring."""
    quote = '"' * 3
    if any(quote in line for line in lines[:3]):
        body = "\n".join(lines)
        start = body.index(quote)
        end = body.find(quote, start + 3)
        return body[start:end if end != -1 else len(body)]
    head = []
    for line in lines:
        if not line.startswith("#"):
            break
        head.append(line)
    return "\n".join(head)


def cmd_shell(root, _args):
    findings = []
    scripts = list(shell_scripts(root))
    tests = {p: "\n".join(read(root, p)) for p in tracked(root)
             if p.startswith("scripts/") and p.endswith("-test.sh")}
    for path in scripts:
        lines = read(root, path)
        loops = []
        for number, line in enumerate(lines, 1):
            if line.lstrip().startswith("#"):
                continue
            if READ_LOOP.match(line):
                loops.append((number, line))
            elif re.match(r"^\s*(for|until|while)\b", line):
                loops.append((number, None))
            elif re.match(r"^\s*done\b", line) and loops:
                start, opener = loops.pop()
                if opener is not None and DONE_FROM_FILE.match(line) and "||" not in opener:
                    findings.append(
                        "%s:%d: `while read` loop fed from a file drops a last line that has no "
                        "newline; add `|| [ -n \"$var\" ]` to the condition" % (path, start))
            if USAGE_BY_LINE.search(line):
                findings.append(
                    "%s:%d: usage text is cut out by line number; cut it between two marker "
                    "comments instead" % (path, number))
    for path in tracked(root):
        folder, name = os.path.split(path)
        if folder != "scripts" or name.endswith("-test.sh") or not name.endswith((".sh", ".py")):
            continue
        text = header(read(root, path))
        if not re.search(r"\busage\b", text, re.IGNORECASE) and name not in text:
            findings.append("%s:1: the header does not say how the script is run (Usage)" % path)
        if not re.search(r"\bexit(s|:)?\b", text, re.IGNORECASE):
            findings.append("%s:1: the header does not say what the exit codes mean (Exit)" % path)
        if not any(name in body for body in tests.values()):
            findings.append("%s:1: no scripts/*-test.sh mentions this script" % path)
    return findings


def uses_in(root):
    """Yield (path, line number, action, ref) for every `uses:` line."""
    for path in tracked(root):
        lower = path.lower()
        if lower.endswith((".yml", ".yaml")):
            for number, line in enumerate(read(root, path), 1):
                match = USES.match(line)
                if match:
                    yield path, number, match.group(1), match.group(2)
        elif lower.endswith(".md"):
            for start, lang, body in blocks(read(root, path))[0]:
                if lang in ("yaml", "yml"):
                    for offset, line in enumerate(body):
                        match = USES.match(line)
                        if match:
                            yield path, start + offset, match.group(1), match.group(2)


def cmd_pins(root, _args):
    by_action = {}
    for path, number, action, ref in uses_in(root):
        by_action.setdefault(action, {}).setdefault(ref, []).append("%s:%d" % (path, number))
    findings = []
    for action, refs in sorted(by_action.items()):
        if len(refs) > 1:
            most = max(refs, key=lambda r: (len(refs[r]), r))
            for ref, places in sorted(refs.items()):
                if ref != most:
                    for place in places:
                        findings.append("%s: %s@%s, where %d other use(s) say @%s"
                                        % (place, action, ref, len(refs[most]), most))
    return findings


RUN_STEP = re.compile(r"^(\s*)(?:-\s+)?run:\s*(.*)$")


def run_steps(lines, first):
    """Yield (line number, script) for each `run:` step of a workflow."""
    index = 0
    while index < len(lines):
        match = RUN_STEP.match(lines[index])
        index += 1
        if not match:
            continue
        indent, rest = len(match.group(1)), match.group(2).strip()
        if rest in ("|", "|-", "|+", ">", ">-"):
            body, start = [], index
            while index < len(lines) and (not lines[index].strip()
                                          or len(lines[index]) - len(lines[index].lstrip()) > indent):
                body.append(lines[index])
                index += 1
            width = min((len(b) - len(b.lstrip()) for b in body if b.strip()), default=0)
            yield first + start, "\n".join(b[width:] for b in body)
        elif rest:
            yield first + index - 1, rest


def cmd_snippets(root, args):
    os.makedirs(args.out, exist_ok=True)
    written = []

    def write(path, number, kind, text):
        name = "%s.L%d.%s" % (path.replace("/", "__"), number, kind)
        with open(os.path.join(args.out, name), "w", encoding="utf-8") as handle:
            handle.write(text if text.endswith("\n") else text + "\n")
        written.append(os.path.join(args.out, name))

    for path in tracked(root):
        lower = path.lower()
        if lower.endswith(".md"):
            for start, lang, body in blocks(read(root, path))[0]:
                if not lang:
                    continue
                write(path, start, lang, "\n".join(body))
                if lang in ("yaml", "yml"):
                    for number, script in run_steps(body, start):
                        write(path, number, "run.sh", "#!/usr/bin/env bash\n" + script)
        elif lower.endswith((".yml", ".yaml")) and "/workflows/" in "/" + lower:
            for number, script in run_steps(read(root, path), 1):
                write(path, number, "run.sh", "#!/usr/bin/env bash\n" + script)
    for name in written:
        print(name)
    return []


# --- Dogfood checks (2026-11-22 review, #120): does the repository follow its
# --- own rules. Kept apart from the checks above; they share only tracked(),
# --- read(), blocks() and HEADING.

KEYWORD_CAPS = re.compile(r"\b(MUST NOT|SHALL NOT|SHOULD NOT|NOT RECOMMENDED|MUST|SHALL|SHOULD|"
                          r"REQUIRED|RECOMMENDED|MAY|OPTIONAL)\b")
KEYWORD_LOWER = re.compile(r"\b(shall|must)\b", re.IGNORECASE)
PRIORITY_KEYWORDS = {
    "mandatory": ("MUST", "MUST NOT", "SHALL", "SHALL NOT", "REQUIRED"),
    "recommended": ("SHOULD", "SHOULD NOT", "RECOMMENDED", "NOT RECOMMENDED"),
    "optional": ("MAY", "OPTIONAL"),
}


def lower_keywords(text):
    """The "shall" and "must" in text that are not in ALL CAPS."""
    return [m.group(0) for m in KEYWORD_LOWER.finditer(text) if m.group(0) != m.group(0).upper()]


def requirement_documents(root):
    """Yield (path, document) for every tracked .json file that is a requirements document."""
    for path in tracked(root):
        if not path.lower().endswith(".json"):
            continue
        try:
            with open(os.path.join(root, path), encoding="utf-8") as handle:
                document = json.load(handle)
        except (OSError, ValueError):
            continue  # the json check reports a file that does not parse
        if isinstance(document, dict) and isinstance(document.get("categories"), list) and any(
                isinstance(c, dict) and isinstance(c.get("requirements"), list) for c in document["categories"]):
            yield path, document


def line_of(lines, needle):
    """The first line that holds needle as a JSON string; 1 if none does."""
    for quoted in (json.dumps(needle, ensure_ascii=False), json.dumps(needle)):
        for number, line in enumerate(lines, 1):
            if quoted in line:
                return number
    return 1


def cmd_keywords(root, _args):
    findings = []
    for path in tracked(root):
        if not (path.startswith("phases/") and path.lower().endswith(".md")):
            continue
        lines = read(root, path)
        _, inside = blocks(lines)
        for number, line in enumerate(lines, 1):
            if number in inside:
                continue
            prose = re.sub(r"(`+)(?:(?!\1).)*\1", "", line)               # inline code
            prose = re.sub(r"\"[^\"]*\"|“[^”]*”", "", prose)  # a quotation
            for word in lower_keywords(prose):
                findings.append(
                    "%s:%d: \"%s\" in normative text is not in ALL CAPS, so by BCP 14 it binds nothing; "
                    "write %s, or reword without the keyword" % (path, number, word, word.upper()))
    for path, document in requirement_documents(root):
        lines = read(root, path)
        if "BCP 14" not in str(document.get("keyword_convention", "")):
            findings.append("%s:1: no keyword_convention that names BCP 14" % path)
        for category in document["categories"]:
            for requirement in category.get("requirements", []) if isinstance(category, dict) else []:
                if not isinstance(requirement, dict) or not isinstance(requirement.get("text"), str):
                    continue
                name, text = requirement.get("id", "?"), requirement["text"]
                where = "%s:%d: %s" % (path, line_of(lines, text), name)
                for word in lower_keywords(text):
                    findings.append("%s: \"%s\" in the requirement text is not in ALL CAPS" % (where, word))
                found = set(KEYWORD_CAPS.findall(text))
                if not found:
                    findings.append("%s: the requirement text has no BCP 14 keyword in ALL CAPS" % where)
                    continue
                wanted = PRIORITY_KEYWORDS.get(requirement.get("priority"))
                if wanted and not found.intersection(wanted):
                    findings.append("%s: priority \"%s\" but the text says %s"
                                    % (where, requirement["priority"], ", ".join(sorted(found))))
    return findings


DM_SECTIONS = ("Purpose", "Options Considered", "Decision", "Rationale")
DM_PATH = re.compile(r"(?:^|/)(DM-\d{4}-\d{3})\.md$")
WRITTEN = re.compile(r"^\|\s*\*\*Written\*\*\s*\|\s*(.*?)\s*\|")
UTC = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")


def history(root, path):
    """Earlier committed revisions of a file, newest first: [(short hash, text)]. Empty without git."""
    try:
        log = subprocess.run(["git", "-C", root, "log", "--format=%H", "--", path], check=True,
                             stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout.decode().split()
    except (OSError, subprocess.CalledProcessError):
        return []
    found = []
    for commit in log:
        try:
            text = subprocess.run(["git", "-C", root, "show", "%s:%s" % (commit, path)], check=True,
                                  stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout.decode("utf-8", "replace")
        except (OSError, subprocess.CalledProcessError):
            continue  # the commit that removed the file
        found.append((commit[:7], text))
    return found


def ids_of(document):
    """The requirement ids and risk ids of a parsed REQ or RISK document."""
    if not isinstance(document, dict):
        return set()
    found = set()
    for category in document.get("categories") or []:
        for requirement in (category.get("requirements") or []) if isinstance(category, dict) else []:
            if isinstance(requirement, dict) and requirement.get("id"):
                found.add(str(requirement["id"]))
    for risk in document.get("risks") or []:
        if isinstance(risk, dict) and risk.get("id"):
            found.add(str(risk["id"]))
    return found


def cmd_records(root, _args):
    findings = []
    files = tracked(root)
    known = set(files)

    for path in files:  # decision memoranda
        match = DM_PATH.search(path)
        if not match or not path.startswith("docs/"):
            continue
        lines = read(root, path)
        _, inside = blocks(lines)
        heads = [(n, HEADING.match(l)) for n, l in enumerate(lines, 1) if n not in inside and HEADING.match(l)]
        titles = [m.group(2) for _, m in heads if len(m.group(1)) == 1]
        if not titles or not titles[0].startswith(match.group(1)):
            findings.append("%s:1: the first heading does not start with %s" % (path, match.group(1)))
        seconds = [(n, m.group(2).strip()) for n, m in heads if len(m.group(1)) == 2]
        for section in DM_SECTIONS:
            if section.lower() not in [t.lower() for _, t in seconds]:
                findings.append("%s:1: no \"## %s\" section (a decision memorandum has Purpose, Options "
                                "Considered, Decision and Rationale)" % (path, section))
        for index, (number, title) in enumerate(seconds):
            if title.lower() != "options considered":
                continue
            end = seconds[index + 1][0] if index + 1 < len(seconds) else len(lines) + 1
            options = [l for l in lines[number:end - 1] if re.match(r"^(\d+[.)]|[-*])\s+\S", l)]
            if len(options) < 2:
                findings.append("%s:%d: fewer than two options considered" % (path, number))

    for path in files:  # risk registers, and ids that were lost
        name = os.path.basename(path)
        if not (path.startswith("docs/") and name.endswith(".json") and name.startswith(("RISK-", "REQ-"))):
            continue
        try:
            with open(os.path.join(root, path), encoding="utf-8") as handle:
                document = json.load(handle)
        except (OSError, ValueError):
            continue  # the json check reports it
        lines = read(root, path)
        current = ids_of(document)
        for commit, text in history(root, path):
            try:
                earlier = ids_of(json.loads(text))
            except ValueError:
                continue
            for lost in sorted(earlier - current):
                findings.append("%s:1: %s was in this file at commit %s and is gone; an id is never removed "
                                "or reused (mark it deleted or closed instead)" % (path, lost, commit))
            current = current | earlier  # report each lost id once
        risks = document.get("risks") if isinstance(document, dict) else None
        for risk in risks if isinstance(risks, list) else []:
            if not isinstance(risk, dict):
                continue
            where = "%s:%d: %s" % (path, line_of(lines, risk.get("id", "")), risk.get("id", "?"))
            references = risk.get("references") if isinstance(risk.get("references"), list) else []
            cited = [r for r in references if isinstance(r, str) and DM_PATH.search(r)]
            for reference in cited:
                if os.path.normpath(reference) not in known:
                    findings.append("%s: cites %s, which is not in the repository" % (where, reference))
                elif risk.get("response") == "accept" and risk.get("id") and not re.search(
                        r"\b%s\b" % re.escape(str(risk["id"])), "\n".join(read(root, os.path.normpath(reference)))):
                    findings.append("%s: accepted under %s, which does not name %s back"
                                    % (where, reference, risk["id"]))
            if risk.get("response") == "accept" and not cited:
                findings.append("%s: accepted, but cites no decision memorandum file (docs/DM-YYYY-NNN.md)" % where)

    for path in files:  # usage reviews
        folder, name = os.path.split(path)
        if folder != "docs/usage-reviews" or not name.endswith(".md"):
            continue
        date = name[:-3]
        if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", date):
            findings.append("%s:1: a usage review is named YYYY-MM-DD.md, by the UTC date it is written" % path)
            continue
        lines = read(root, path)
        if not lines or lines[0].strip() != "# Usage review: %s" % date:
            findings.append("%s:1: the first line is not \"# Usage review: %s\"" % (path, date))
        reviews = [n for n, l in enumerate(lines, 1) if re.match(r"^# Usage review: ", l)]
        for index, start in enumerate(reviews):
            end = reviews[index + 1] - 1 if index + 1 < len(reviews) else len(lines)
            body = lines[start:end]
            for row in ("Written", "Author", "Period", "Trigger"):
                if not any(re.match(r"^\|\s*\*\*%s\*\*\s*\|\s*\S" % row, l) for l in body):
                    findings.append("%s:%d: the review's table has no **%s** row" % (path, start, row))
            for offset, line in enumerate(body):
                match = WRITTEN.match(line)
                if not match:
                    continue
                if not UTC.match(match.group(1)):
                    findings.append("%s:%d: Written is not a UTC time in the form 2026-11-22T14:34:28Z"
                                    % (path, start + 1 + offset))
                elif not match.group(1).startswith(date):
                    findings.append("%s:%d: Written is %s, but the file is named for %s"
                                    % (path, start + 1 + offset, match.group(1)[:10], date))
    return findings


POLICY = "docs/loop-policy.toml"
CONTRACT = "docs/agent-contract.md"
ASSIGN = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+?)\s*(?:#.*)?$")


def cmd_policy(root, _args):
    files = set(tracked(root))
    if POLICY not in files:
        return []
    findings, values, order = [], {}, []
    section, allowed, comment = "", None, []
    for number, line in enumerate(read(root, POLICY), 1):
        text = line.strip()
        if text.startswith("#"):
            comment.append(text.lstrip("# "))
            continue
        if comment:
            block = " ".join(comment)
            if "Allowed:" in block:
                allowed = block.split("Allowed:", 1)[1]
            comment = []
        match = re.match(r"^\[([A-Za-z0-9_.]+)\]$", text)
        if match:
            section = match.group(1)
            continue
        match = ASSIGN.match(text)
        if not match:
            if text:
                findings.append("%s:%d: not a comment, a [section] or a key = value line" % (POLICY, number))
            continue
        raw = match.group(2)
        value = raw[1:-1] if raw[:1] == raw[-1:] == '"' and len(raw) > 1 else raw
        values["%s.%s" % (section, match.group(1))] = value
        order.append((number, section, match.group(1), raw, value, allowed))
    for number, section, key, raw, value, allowed in order:
        where = "%s:%d: %s.%s = %s" % (POLICY, number, section, key, raw)
        if allowed is None:
            findings.append("%s: no \"Allowed:\" comment above it" % where)
            continue
        choices = re.findall(r'"([^"]*)"', allowed)
        span = re.search(r"integer\s+(\d+)\s*-\s*(\d+)", allowed)
        from_key = re.search(r"integer from ([a-z_]+) to (\d+)", allowed)
        if choices and not span and not from_key:
            if raw[:1] != '"' or value not in choices:
                findings.append("%s: not one of %s" % (where, " | ".join('"%s"' % c for c in choices)))
            continue
        if not re.fullmatch(r"-?\d+", raw):
            findings.append("%s: not an integer" % where)
            continue
        low = high = None
        if span:
            low, high = int(span.group(1)), int(span.group(2))
        elif from_key:
            other = values.get("%s.%s" % (section, from_key.group(1)), "")
            low, high = (int(other) if re.fullmatch(r"\d+", other) else None), int(from_key.group(2))
        if (low is not None and int(raw) < low) or (high is not None and int(raw) > high):
            findings.append("%s: outside the allowed range %s to %s" % (where, low, high))
        above = re.search(r"never above `([a-z_]+)`", allowed)
        if above:
            other = values.get("%s.%s" % (section, above.group(1)), "")
            if re.fullmatch(r"\d+", other) and int(raw) > int(other):
                findings.append("%s: above %s.%s = %s" % (where, section, above.group(1), other))
    if CONTRACT in files:
        sections = {key.rsplit(".", 1)[0] for key in values}
        tops = {s.split(".")[0] for s in sections}
        for number, line in enumerate(read(root, CONTRACT), 1):
            for name in re.findall(r"`([a-z_]+(?:\.[a-z_*]+)+)`", line):
                if name.split(".")[0] not in tops or name.endswith(".*"):
                    continue  # not a knob (a file name, a command), or a whole section
                if name not in values and name not in sections:
                    findings.append("%s:%d: names the knob %s, which %s does not have"
                                    % (CONTRACT, number, name, POLICY))
    return findings


IPV4 = re.compile(r"(?<![\w.])(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})(?![\w]|\.\d)")
EMAIL = re.compile(r"(?<![\w.+-])[A-Za-z0-9._%+-]+@([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+)")
MAC = re.compile(r"(?<![\w:])((?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2})(?![\w:])")
DOC_NETS = ("192.0.2.", "198.51.100.", "203.0.113.", "127.")
SAFE_DOMAINS = ("example.com", "example.org", "example.net", "users.noreply.github.com", "anthropic.com")
SAFE_TLDS = (".invalid", ".test", ".example", ".localhost")


def cmd_fixtures(root, _args):
    findings = []
    for path in tracked(root):
        try:
            with open(os.path.join(root, path), "rb") as handle:
                raw = handle.read()
        except OSError:
            continue
        if b"\0" in raw[:8000]:
            continue  # a binary file
        for number, line in enumerate(raw.decode("utf-8", "replace").split("\n"), 1):
            for match in IPV4.finditer(line):
                address = match.group(0)
                parts = [int(part) for part in match.groups()]
                if max(parts) < 10:
                    continue  # 4.3.1.1 is a clause number
                if max(parts) <= 255 and address != "0.0.0.0" and not address.startswith(DOC_NETS):
                    findings.append("%s:%d: %s is not a documentation address (RFC 5737: 192.0.2.0/24, "
                                    "198.51.100.0/24, 203.0.113.0/24)" % (path, number, address))
            for match in EMAIL.finditer(line):
                domain = match.group(1).lower().rstrip(".")
                if match.group(0).lower().startswith("git@"):
                    continue  # an ssh remote, not a mailbox
                if not (domain in SAFE_DOMAINS or domain.endswith(tuple("." + d for d in SAFE_DOMAINS))
                        or domain.endswith(SAFE_TLDS)):
                    findings.append("%s:%d: e-mail address at %s; use example.com, example.org or a reserved "
                                    "top-level domain (RFC 2606)" % (path, number, domain))
            for match in MAC.finditer(line):
                if not match.group(1).upper().replace("-", ":").startswith("00:00:5E:00:53:"):
                    findings.append("%s:%d: %s is not in the documentation MAC range 00:00:5E:00:53:00 to FF "
                                    "(RFC 9542)" % (path, number, match.group(1)))
    return findings


DOGFOOD = {"keywords": cmd_keywords, "records": cmd_records, "policy": cmd_policy, "fixtures": cmd_fixtures}


def main():
    parser = argparse.ArgumentParser(description="Static checks kept from the deep reviews.")
    parser.add_argument("check", choices=("links", "shell", "pins", "snippets") + tuple(sorted(DOGFOOD)))
    parser.add_argument("out", nargs="?", help="with snippets: the directory to write to")
    parser.add_argument("--root", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."),
                        help="the tree to check (default: the repository this script is in)")
    args = parser.parse_args()
    if (args.check == "snippets") != (args.out is not None):
        parser.error("snippets takes OUT_DIR; the other checks take no argument")
    root = os.path.abspath(args.root)
    if not os.path.isdir(root):
        parser.error("--root: not a directory: %s" % args.root)
    commands = {"links": cmd_links, "shell": cmd_shell, "pins": cmd_pins, "snippets": cmd_snippets}
    commands.update(DOGFOOD)
    findings = commands[args.check](root, args)
    for finding in findings:
        print(finding)
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
