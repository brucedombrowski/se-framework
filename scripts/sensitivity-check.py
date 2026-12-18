#!/usr/bin/env python3
"""Check the tree for content that must not be published.

Kept from the sensitivity review of 2026-11-22 (docs/reviews/, issue #121).
It reads every tracked file, text and binary, and fetches nothing. Only the
standard library is used; pdftotext is used when it is installed.

Two kinds of rule:

  Generic rules, always on. They hold no sensitive text, so they are in
  this file:
    home-path       a home directory with a real-looking user name, in the
                    macOS, Linux or Windows form, or in the dashed form
                    that agent tools use for project directories
    email           an email address outside the reserved example domains
    account-handle  the account that owns this repository, anywhere in a
                    file. The name is not written here: it is read from
                    --owner, from $SENSITIVITY_OWNER, or from the `origin`
                    remote. With none of the three the rule is skipped
    session-url     a link to an agent session
    internal-url    a URL whose host ends in .corp, .internal, .intranet,
                    .lan or .local
    private-ip      an RFC 1918 address
    pdf-author      a PDF whose Author field is not empty and not a role
                    ("Repository owner"); a home path anywhere in a PDF is
                    reported under home-path

  Private patterns, on when a pattern file exists. The employer, team,
  project and personal identifiers are sensitive themselves, so they are
  NOT in the repository. They are read from, in this order:
    --patterns FILE, $SENSITIVITY_PATTERNS (both are overrides),
    ~/.config/systems-engineering/sensitive-patterns.tsv (the default, outside
    the repository, so no shell profile needs editing), ROOT/.sensitive-patterns
    (git-ignored). The first one found is used. One pattern per line, tab-separated:
    label<TAB>regular expression
  The label is a category name (lowercase letters, digits, hyphens), and it
  is all that this check prints. Matching ignores case; wrap a part in
  (?-i:...) to make it case-sensitive. Blank lines and lines starting with
  # are ignored. scripts/sensitive-patterns.example is a template with
  placeholder entries. With no pattern file, only the generic rules run and
  the check says so.

The Pages include list (site/include.txt) is checked in the same run: every
file it publishes must be clean, and an exception for a published file must
say so (scope `site`, below).

Usage:  scripts/sensitivity-check.py [--root DIR] [--patterns FILE]
                                     [--owner NAME] [--allow FILE]
                                     [--site] [--require-patterns] [--show]
          --root DIR          check the tree at DIR (default: this script's
                              repository)
          --patterns FILE     the private pattern file (overrides the default path)
          --owner NAME        the account name for the account-handle rule
          --allow FILE        the exceptions file (default:
                              ROOT/docs/sensitivity-allow.tsv)
          --site              report only on the files in site/include.txt
          --require-patterns  exit 3 when there is no private pattern file
          --show              also print the matched text. Local use only:
                              never paste that output into an issue, a PR
                              or a commit message

Exceptions live in docs/sensitivity-allow.tsv, one per line, tab-separated:
rule (a generic rule or a private label), path, scope (`tree`, or `site` for
a file on the Pages include list), count (the number of lines allowed to
match), reason. The count is exact: more lines than allowed is a finding,
and fewer is a stale row, also a finding, so the file cannot hide a new hit
or keep a dead exception. A row whose rule did not run (a private label
with no pattern file, account-handle with no owner) is not evaluated.

Exit:   0 nothing found, 1 findings (one per line, as file:line: [rule]
        message; the matched text is not printed), 2 usage or a file that
        cannot be read, 3 nothing found but --require-patterns was given and
        there is no private pattern file.
"""

import argparse
import os
import re
import shutil
import subprocess
import sys

PLACEHOLDER_USERS = {
    "you", "me", "user", "users", "username", "name", "yourname", "example",
    "shared", "public", "default", "runner", "runneradmin", "admin",
    "administrator", "ubuntu", "root", "home", "jsmith-example",
}
EMAIL_OK = re.compile(
    r"(?:^|\.)(?:example\.(?:com|org|net)|example|invalid|test|localhost)$"
    r"|^users\.noreply\.github\.com$|^github\.com$", re.IGNORECASE)
EMAIL_LOCAL_OK = {"noreply", "git"}
ROLE_AUTHORS = {"", "repository owner", "the owner", "owner", "maintainer",
                "the maintainers", "project team", "author", "anonymous"}

HOME = [
    re.compile(r"/(?:Users|home)/([A-Za-z0-9._-]+)(?=[/\s\"'`)]|$)"),
    re.compile(r"\b[A-Za-z]:\\{1,2}Users\\{1,2}([A-Za-z0-9._-]+)"),
    re.compile(r"-(?:Users|home)-([A-Za-z0-9._]+)"),
]
EMAIL = re.compile(r"\b([A-Za-z0-9._%+-]+)@([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,})\b")
SESSION = re.compile(r"claude\.ai/code/session_[A-Za-z0-9]")
INTERNAL = re.compile(r"https?://[A-Za-z0-9.-]+\.(?:corp|internal|intranet|lan|local)\b", re.IGNORECASE)
PRIVATE_IP = re.compile(
    r"(?<![\d.])(?:10\.\d{1,3}|192\.168|172\.(?:1[6-9]|2\d|3[01]))\.\d{1,3}\.\d{1,3}(?!\d|\.\d)")
GENERIC = ("home-path", "email", "account-handle", "session-url", "internal-url",
           "private-ip", "pdf-author")
MESSAGES = {
    "home-path": "a home-directory path with a user name",
    "email": "an email address outside the example domains",
    "account-handle": "the name of the account that owns this repository",
    "session-url": "a link to an agent session",
    "internal-url": "a URL on an internal host name",
    "private-ip": "a private (RFC 1918) address",
    "pdf-author": "a PDF Author field that is not a role",
}


def die(message):
    sys.stderr.write("sensitivity-check.py: %s\n" % message)
    sys.exit(2)


def tracked(root, skip):
    """The files to read: what git tracks, or every file when ROOT is not the
    top of a checkout. The private pattern file is never one of them."""
    names = None
    try:
        run = lambda *a: subprocess.run(["git", "-C", root] + list(a), check=True,
                                        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout
        if not run("rev-parse", "--show-prefix").strip():
            names = [n for n in run("ls-files", "-z").decode("utf-8", "replace").split("\0") if n]
    except (OSError, subprocess.CalledProcessError):
        names = None
    if names is None:
        names = []
        for folder, dirs, found in os.walk(root):
            dirs[:] = [d for d in dirs if d not in (".git", "_site")]
            names += [os.path.relpath(os.path.join(folder, f), root).replace(os.sep, "/") for f in found]
    return sorted(n for n in names
                  if os.path.isfile(os.path.join(root, n)) and os.path.abspath(os.path.join(root, n)) not in skip)


def find_owner(root, given):
    if given:
        return given
    if os.environ.get("SENSITIVITY_OWNER"):
        return os.environ["SENSITIVITY_OWNER"]
    try:
        url = subprocess.run(["git", "-C", root, "remote", "get-url", "origin"], check=True,
                             stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout.decode().strip()
    except (OSError, subprocess.CalledProcessError):
        return None
    match = re.search(r"[:/]([A-Za-z0-9][A-Za-z0-9-]*)/[^/]+?(?:\.git)?$", url)
    return match.group(1) if match else None


def load_patterns(path):
    patterns = []
    with open(path, encoding="utf-8") as handle:
        for number, line in enumerate(handle.read().split("\n"), 1):
            if not line.strip() or line.startswith("#"):
                continue
            parts = line.split("\t")
            if len(parts) != 2 or not re.match(r"^[a-z0-9-]+$", parts[0]) or parts[0] in GENERIC:
                # The line is not echoed: it may hold a sensitive pattern.
                die("pattern file line %d: expected `label<TAB>regex`, with a label of "
                    "lowercase letters, digits and hyphens that is not a generic rule name" % number)
            try:
                patterns.append((parts[0], re.compile(parts[1], re.IGNORECASE)))
            except re.error as error:
                die("pattern file line %d: not a regular expression (%s)" % (number, error.msg))
    return patterns


def scan_line(line, owner_re, patterns):
    """Yield (rule, matched text) for one line of text."""
    for regex in HOME:
        for match in regex.finditer(line):
            if match.group(1).lower() not in PLACEHOLDER_USERS:
                yield "home-path", match.group(0)
    for match in EMAIL.finditer(line):
        if match.group(1).lower() in EMAIL_LOCAL_OK or EMAIL_OK.search(match.group(2)):
            continue
        yield "email", match.group(0)
    if owner_re:
        match = owner_re.search(line)
        if match:
            yield "account-handle", match.group(0)
    for rule, regex in (("session-url", SESSION), ("internal-url", INTERNAL), ("private-ip", PRIVATE_IP)):
        match = regex.search(line)
        if match:
            yield rule, match.group(0)
    for label, regex in patterns:
        match = regex.search(line)
        if match:
            yield label, match.group(0)


def pdf_string(raw):
    """Decode a PDF literal or hex string to text."""
    if raw.startswith(b"<"):
        try:
            data = bytes.fromhex(raw.strip(b"<>").decode("ascii", "ignore") or "")
        except ValueError:
            data = b""
    else:
        body = raw[1:-1]
        body = re.sub(rb"\\([0-7]{1,3})", lambda m: bytes([int(m.group(1), 8) & 255]), body)
        data = re.sub(rb"\\(.)", lambda m: {b"n": b"\n", b"r": b"\r", b"t": b"\t"}.get(m.group(1), m.group(1)),
                      body, flags=re.DOTALL)
    if data.startswith(b"\xfe\xff"):
        return data[2:].decode("utf-16-be", "replace")
    return data.decode("latin-1")


def pdf_fields(data):
    """The Info and XMP fields of a PDF that name a person or a tool."""
    fields = {}
    for key in (b"Author", b"Title", b"Subject", b"Keywords", b"Creator", b"Producer"):
        for match in re.finditer(rb"/" + key + rb"\s*(\((?:\\.|[^\\()])*\)|<[0-9A-Fa-f\s]*>)", data):
            fields.setdefault(key.decode(), []).append(pdf_string(match.group(1)).strip())
    for match in re.finditer(rb"<dc:creator>(.*?)</dc:creator>", data, re.DOTALL):
        text = re.sub(rb"<[^>]+>", b" ", match.group(1)).decode("utf-8", "replace").strip()
        fields.setdefault("Author", []).append(text)
    return fields


def binary_text(path, data):
    """Lines of text recovered from a binary file: its printable runs in
    Latin-1 and UTF-16, PDF fields, and the page text when pdftotext is here."""
    lines = [run.decode("latin-1") for run in re.findall(rb"[\x20-\x7e]{4,}", data)]
    lines += [run.decode("utf-16-le") for run in re.findall(rb"(?:[\x20-\x7e]\x00){4,}", data)]
    lines += [run.decode("utf-16-be") for run in re.findall(rb"(?:\x00[\x20-\x7e]){4,}", data)]
    if data.startswith(b"%PDF"):
        for values in pdf_fields(data).values():
            lines += values
        if shutil.which("pdftotext"):
            try:
                out = subprocess.run(["pdftotext", path, "-"], stdout=subprocess.PIPE,
                                     stderr=subprocess.DEVNULL, timeout=60).stdout
                lines += out.decode("utf-8", "replace").split("\n")
            except (OSError, subprocess.SubprocessError):
                pass
    return lines


def scan_file(root, name, owner_re, patterns):
    """Return [(line number or 0, rule, text)] for one file. One entry per
    line and rule; a binary file reports line 0 once per rule."""
    path = os.path.join(root, name)
    try:
        with open(path, "rb") as handle:
            data = handle.read()
    except OSError as error:
        die("cannot read %s: %s" % (name, error.strerror))
    found = []
    try:
        if b"\0" in data:
            raise UnicodeDecodeError("utf-8", b"", 0, 1, "binary")
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        seen = {}
        for line in binary_text(path, data):
            for rule, hit in scan_line(line, owner_re, patterns):
                seen.setdefault(rule, hit)
        if data.startswith(b"%PDF"):
            for author in pdf_fields(data).get("Author", []):
                if author.lower() not in ROLE_AUTHORS:
                    seen.setdefault("pdf-author", author)
        return [(0, rule, hit) for rule, hit in sorted(seen.items())]
    for number, line in enumerate(text.split("\n"), 1):
        seen = set()
        for rule, hit in scan_line(line, owner_re, patterns):
            if rule not in seen:
                seen.add(rule)
                found.append((number, rule, hit))
    return found


def load_allow(path):
    """Return ({(rule, path): (scope, count, row number)}, [problems])."""
    rows, problems = {}, []
    if not os.path.isfile(path):
        return rows, problems
    with open(path, encoding="utf-8") as handle:
        for number, line in enumerate(handle.read().split("\n"), 1):
            if not line.strip() or line.startswith("#") or line.startswith("rule\t"):
                continue
            parts = line.split("\t")
            if len(parts) != 5 or parts[2] not in ("tree", "site") or not parts[3].isdigit() \
                    or int(parts[3]) < 1 or not parts[4].strip():
                problems.append((number, "expected 5 tab-separated fields: rule, path, scope "
                                         "(tree or site), count, reason"))
                continue
            if (parts[0], parts[1]) in rows:
                problems.append((number, "a second row for the same rule and path"))
                continue
            rows[(parts[0], parts[1])] = (parts[2], int(parts[3]), number)
    return rows, problems


def site_files(root):
    path = os.path.join(root, "site", "include.txt")
    if not os.path.isfile(path):
        return None
    sources = []
    with open(path, encoding="utf-8") as handle:
        for line in handle.read().split("\n"):
            line = line.strip()
            if line and not line.startswith("#"):
                sources.append(line.split()[0])
    return sources


def main():
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument("--root")
    parser.add_argument("--patterns")
    parser.add_argument("--owner")
    parser.add_argument("--allow")
    parser.add_argument("--site", action="store_true")
    parser.add_argument("--require-patterns", action="store_true")
    parser.add_argument("--show", action="store_true")
    parser.add_argument("-h", "--help", action="store_true")
    try:
        args = parser.parse_args()
    except SystemExit:
        sys.exit(2)
    if args.help:
        print(__doc__.split("Usage:", 1)[1].split("Exceptions live", 1)[0].rstrip().join(["Usage:", ""]))
        sys.exit(0)  # --help is not an error (J-09, #117); a usage error exits 2
    root = os.path.abspath(args.root or os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
    if not os.path.isdir(root):
        die("--root: not a directory: %s" % root)

    default_path = os.path.join(os.path.expanduser("~"), ".config", "systems-engineering",
                                "sensitive-patterns.tsv")
    local_path = os.path.join(root, ".sensitive-patterns")
    pattern_path = args.patterns or os.environ.get("SENSITIVITY_PATTERNS")
    if pattern_path and not os.path.isfile(pattern_path):
        die("the private pattern file was named but is not there")
    if not pattern_path:
        pattern_path = default_path if os.path.isfile(default_path) else local_path
    patterns = load_patterns(pattern_path) if os.path.isfile(pattern_path) else None
    owner = find_owner(root, args.owner)
    owner_re = re.compile(r"(?<![A-Za-z0-9-])%s(?![A-Za-z0-9-])" % re.escape(owner), re.IGNORECASE) if owner else None
    ran = set(GENERIC) - (set() if owner else {"account-handle"})
    ran |= {label for label, _ in patterns or []}

    names = tracked(root, {os.path.abspath(pattern_path)})
    published = site_files(root)
    allow_path = args.allow or os.path.join(root, "docs", "sensitivity-allow.tsv")
    allow, problems = load_allow(allow_path)
    allow_name = os.path.relpath(allow_path, root).replace(os.sep, "/")

    out = ["%s:%d: [allow] %s" % (allow_name, number, text) for number, text in problems]
    hits = {}
    for name in names:
        for number, rule, text in scan_file(root, name, owner_re, patterns or []):
            hits.setdefault((rule, name), []).append((number, text))

    def report(name, number, rule, text, note):
        message = MESSAGES.get(rule, "a private pattern of this category")
        shown = " <%s>" % text if args.show else ""
        out.append("%s:%d: [%s] %s%s%s" % (name, number, rule, message, note, shown))

    for (rule, name), found in sorted(hits.items(), key=lambda item: (item[0][1], item[0][0])):
        on_site = published is not None and name in published
        row = allow.get((rule, name))
        note = ""
        if row and on_site and row[0] != "site":
            note = "; this file is on the Pages include list, so its exception needs scope `site`"
        elif row and len(found) == row[1]:
            continue
        elif row:
            note = "; %d line(s) found, %d allowed (%s:%d)" % (len(found), row[1], allow_name, row[2])
        if on_site:
            note += "; PUBLISHED by site/include.txt"
        for number, text in found:
            report(name, number, rule, text, note)
    for (rule, name), (scope, count, number) in sorted(allow.items(), key=lambda item: item[1][2]):
        if rule in ran and (rule, name) not in hits:
            out.append("%s:%d: [allow] this exception is stale: %s has no [%s] hit; remove the row"
                       % (allow_name, number, name, rule))
    if published is not None:
        for name in published:
            if not os.path.isfile(os.path.join(root, name)):
                out.append("site/include.txt:1: [site] %s is on the include list and is not in the tree" % name)
        if args.site:
            keep = set(published)
            out = [line for line in out if line.split(":", 1)[0] in keep or line.startswith("site/include.txt:")]
    elif args.site:
        die("--site: no site/include.txt under %s" % root)

    for line in out:
        print(line)
    if patterns is None:
        print("note: no private pattern file, so only the generic rules ran. Copy "
              "scripts/sensitive-patterns.example to "
              "~/.config/systems-engineering/sensitive-patterns.tsv and fill it from the "
              "private list (or use --patterns or SENSITIVITY_PATTERNS).")
    if owner is None:
        print("note: no --owner, SENSITIVITY_OWNER or origin remote, so the account-handle rule did not run.")
    if out:
        sys.exit(1)
    if patterns is None and args.require_patterns:
        sys.exit(3)
    sys.exit(0)


if __name__ == "__main__":
    main()
