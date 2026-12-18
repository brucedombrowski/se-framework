#!/usr/bin/env python3
"""Citation check: every standards citation is in a register, and stays verified.

    scripts/citation-check.py                 check the repo against the register
    scripts/citation-check.py --list          print every citation found, with file:line
    scripts/citation-check.py --update        rewrite the register from the files
    scripts/citation-check.py --update --verified 2026-11-22
                                              same, and date the new or changed rows
    scripts/citation-check.py --online        also fetch each source and compare SHA-256

Scanned: README.md, phases/, templates/, docs/, case-studies/ and scripts/.
Not scanned: docs/reviews/, docs/usage-reviews/, generated corpus data,
CHANGELOG.md, and this check and its test.

Two files, both tab-separated (docs/reviews/checklists/citations.md has the
procedure):

  docs/citation-sources.tsv   one row per cited document: revision, title,
                              access, where it was read, the SHA-256 of what was
                              read, and the pattern that recognises a mention.
  docs/citations.tsv          one row per claim: a document and a section cited
                              in one file, with a fingerprint of the text that
                              makes the claim and the date it was checked
                              against the source.

The check exits 1 when any of these holds, and 0 otherwise:

  NEW         a citation in the files has no register row
  CHANGED     the text that makes a registered claim was edited since it was verified
  GONE        a register row matches nothing in the files
  UNVERIFIED  a register row has no verified date (`-`)
  UNKNOWN     a standard is cited that has no row in the sources file
  REVISION    the text names a revision the sources file does not list
  ACCESS      a table row says Paywalled for an open document, or Open for a paywalled one
  NORMATIVE   a document that is not open is a requirement's `standard`, or sits
              under a "Normative" heading, with no waiver (open-standards default)
  STALE       a register row's revision, source, checksum or access differs from the sources file
  CHECKSUM    --online only: a fetched source no longer has the recorded SHA-256

A row's `verified` is a date, `unverifiable` (the note says why), or `-`.
A `note` that starts with `waived:` turns off ACCESS and NORMATIVE for that
file and document. --update keeps id, verified and note for every row whose
claim is unchanged, resets `verified` to `-` on a changed claim, and drops
rows that are gone.

Offline by default: no network without --online. With --online, a source that
cannot be reached is reported as skipped and does not fail the check, so the
run is clean with no network at all. Exit 2 is a usage or input error.

Standard library only. Python 3.8+. --online uses curl when it is installed.
"""
import argparse
import csv
import hashlib
import os
import re
import shutil
import subprocess
import sys
import urllib.request

SCAN = ["README.md", "phases", "templates", "docs", "case-studies", "scripts"]
EXTENSIONS = {".md", ".tex", ".json", ".toml", ".html", ".py", ".ps1", ".yml", ".yaml", ".sh"}
# Records of past reviews quote citations, including wrong ones; generated
# corpus data is covered by scripts/corpus-test.sh. This check and its test
# hold patterns and made-up standards, not citations.
EXCLUDE = re.compile(r"^docs/(reviews|usage-reviews)/|^templates/corpus/[^/]+/(?!README\.md$)"
                     r"|^scripts/citation-check(-test\.sh|\.py)$")

SOURCE_COLS = ["document", "revision", "title", "access", "url", "sha256", "fetched", "match", "header", "note"]
REGISTER_COLS = ["id", "document", "revision", "section", "location", "claim", "source", "sha256", "access", "verified", "note"]

# Anything shaped like a standard's designation. A hit that no sources row
# claims is UNKNOWN: the document needs a row before it can be cited.
FAMILIES = re.compile(
    r"(?:NIST )?SP ?800-\d+[A-Z]?|NIST 800-\d+|FIPS(?: PUB)? ?\d+(?:-\d+)?|RFC ?\d+|BCP ?\d+"
    r"|(?:MIL|DOD)-(?:STD|HDBK)-\d+[A-Z]?|DI-[A-Z]{4}-\d{5}[A-Z]?"
    r"|ISO/IEC/IEEE \d+|ISO/IEC \d+|ISO \d+|IEEE(?:/EIA)? \d+|ECMA-\d+|ECSS-[A-Z]-[A-Z]{2}-\d+[A-Z]?"
    r"|NASA/SP-\d+-\d+|NPR \d+(?:\.\d+)?|SSP \d+|Executive Order \d+|EO \d{5}")

CONTROL = re.compile(r"(?<![A-Za-z0-9-])(?:AC|AT|AU|CA|CM|CP|IA|IR|MA|MP|PE|PL|PM|PS|PT|RA|SA|SC|SI|SR)"
                     r"-\d{1,2}(?:\(\d{1,2}\))?(?![\w-])")
CONTROL_DOC = "NIST SP 800-53"
SSDF = re.compile(r"\b(?:PO|PS|PW|RV)\.\d+\.\d+\b")
SSDF_DOC = "NIST SP 800-218"
LOCATOR = re.compile(r"§ ?\d+(?:\.\d+)*|\bSections? \d+(?:\.\d+)*|\bAppendi(?:x|ces) [A-Z]\b|\bTask \d+-\d+"
                     r"|\bChapter \d+|\bFigure \d+(?:[.-]\d+)*|\bpp?\. ?\d+(?:[–-]\d+)?")
PARAGRAPHS = re.compile(r"[\s:,(]*((?:\d+\.\d+(?:\.\d+)*)(?:,? (?:and )?\d+\.\d+(?:\.\d+)*)*)")
REVISION = re.compile(r"\bRev(?:ision|\.)? ?(\d+)")
AGENT = "Mozilla/5.0 (citation-check)"
STANDARD_FIELD = re.compile(r'"standard"\s*:\s*"([^"]*)"')


def die(message):
    print("citation-check: " + message, file=sys.stderr)
    sys.exit(2)


def read_tsv(path, columns):
    if not os.path.exists(path):
        return []
    with open(path, encoding="utf-8", newline="") as handle:
        rows = [r for r in csv.reader(handle, delimiter="\t", quoting=csv.QUOTE_NONE)
                if r and not r[0].startswith("#")]
    if not rows:
        return []
    if rows[0] != columns:
        die("%s: header must be: %s" % (path, " ".join(columns)))
    out = []
    for number, row in enumerate(rows[1:], 2):
        if len(row) != len(columns):
            die("%s: data row %d has %d fields, wanted %d" % (path, number, len(row), len(columns)))
        out.append(dict(zip(columns, row)))
    return out


def write_tsv(path, columns, rows, comment):
    with open(path, "w", encoding="utf-8", newline="") as handle:
        for line in comment:
            handle.write("# " + line + "\n")
        handle.write("\t".join(columns) + "\n")
        for row in rows:
            handle.write("\t".join(row[c] for c in columns) + "\n")


def load_sources(path):
    sources = read_tsv(path, SOURCE_COLS)
    if not sources:
        die("no sources in %s" % path)
    seen = set()
    for s in sources:
        if s["document"] in seen:
            die("%s: document listed twice: %s" % (path, s["document"]))
        seen.add(s["document"])
        try:
            s["_match"] = re.compile(s["match"])
            s["_header"] = None if s["header"] == "-" else re.compile(s["header"])
        except re.error as error:
            die("%s: bad pattern for %s: %s" % (path, s["document"], error))
        s["_revs"] = set(REVISION.findall(s["revision"]))
    return sources


def files_to_scan(root):
    found = []
    for entry in SCAN:
        top = os.path.join(root, entry)
        if os.path.isfile(top):
            found.append(entry)
        for folder, _dirs, names in os.walk(top):
            for name in names:
                rel = os.path.relpath(os.path.join(folder, name), root).replace(os.sep, "/")
                if os.path.splitext(name)[1] in EXTENSIONS and not EXCLUDE.search(rel):
                    found.append(rel)
    return sorted(set(found))


def units(text, markdown):
    """Yield (line number, kind, text). A unit is the smallest piece that
    makes one claim: a table row, a list item, a heading, a paragraph, or, in
    a file that is not Markdown, a line."""
    lines = text.split("\n")
    if not markdown:
        for number, line in enumerate(lines, 1):
            if line.strip():
                yield number, "line", line
        return
    start, buffer, fenced = 0, [], False

    def flush():
        if buffer:
            yield start, "text", " ".join(buffer)
        buffer.clear()

    for number, line in enumerate(lines, 1):
        stripped = line.strip()
        if stripped.startswith("```"):
            yield from flush()
            fenced = not fenced
            continue
        if not stripped:
            yield from flush()
        elif re.match(r"#{1,6} ", stripped):
            yield from flush()
            yield number, "heading", stripped
        elif stripped.startswith("|") and not fenced:
            yield from flush()
            yield number, "row", stripped
        elif re.match(r"(?:[-*+]|\d+[.)]) ", stripped):
            yield from flush()
            start = number
            buffer.append(stripped)
        else:
            if not buffer:
                start = number
            buffer.append(stripped)
    yield from flush()


def cells(row):
    return [c.strip() for c in row.replace("\\|", "\0").strip("|").split("|")]


def scan_file(rel, text, sources, by_doc):
    """Return (claims, problems). claims: {(doc, section): [(line, text)]}."""
    claims, problems = {}, []
    heading_doc, normative, columns, last_row = None, False, {}, 0

    def claim(doc, section, line, body):
        claims.setdefault((doc, section), []).append((line, " ".join(body.split())))

    for line, kind, body in units(text, rel.endswith(".md")):
        mentions = sorted((m.start(), m.end(), s["document"]) for s in sources for m in s["_match"].finditer(body))
        docs = [d for _s, _e, d in mentions]
        covered = [(s, e) for s, e, _d in mentions]
        for m in FAMILIES.finditer(body):
            if not any(s < m.end() and m.start() < e for s, e in covered):
                problems.append(("UNKNOWN", "%s:%d cites %s, which has no row in the sources file"
                                 % (rel, line, m.group(0))))

        def nearest(position):
            before = [d for s, _e, d in mentions if s <= position]
            return before[-1] if before else None

        if kind == "heading":
            heading_doc = docs[0] if len(set(docs)) == 1 else None
            normative = bool(re.match(r"#+ Normative\b", body))
        # Column headers that name a document: every cell below cites it.
        if kind == "row":
            row = cells(body)
            if line != last_row + 1:
                columns = {i: s["document"] for i, c in enumerate(row) for s in sources
                           if s["_header"] is not None and s["_header"].fullmatch(c)}
            elif not re.fullmatch(r"[\s|:-]+", body):
                for index, doc in columns.items():
                    if index < len(row) and row[index]:
                        cell = row[index]
                        found = [m.group(0) for m in LOCATOR.finditer(cell)]
                        if not found:
                            lead = re.match(r"\d+(?:\.\d+)*\b", cell)
                            found = [lead.group(0) if lead else cell.strip('"')[:60]]
                        for section in found:
                            claim(doc, section.replace("§ ", "§"), line, row[0] + " | " + cell)
            last_row = line
        else:
            last_row, columns = 0, {}

        located = set()
        for m in CONTROL.finditer(body):
            if CONTROL_DOC in by_doc:
                claim(CONTROL_DOC, m.group(0), line, body)
                located.add(CONTROL_DOC)
        for m in SSDF.finditer(body):
            if SSDF_DOC in by_doc:
                claim(SSDF_DOC, m.group(0), line, body)
                located.add(SSDF_DOC)
        if not columns:
            for m in LOCATOR.finditer(body):
                doc = nearest(m.start()) or heading_doc
                if doc:
                    claim(doc, m.group(0).replace("§ ", "§"), line, body)
                    located.add(doc)
        for _start, end, doc in mentions:
            if doc.startswith(("MIL-", "DOD-", "DI-")):
                m = PARAGRAPHS.match(body, end)
                if m:
                    for section in re.findall(r"\d+(?:\.\d+)+", m.group(1)):
                        claim(doc, section, line, body)
                        located.add(doc)
        for doc in set(docs) - located:
            claim(doc, "-", line, body)

        for m in REVISION.finditer(body):
            doc = nearest(m.start())
            if doc and m.group(1) not in by_doc[doc]["_revs"]:
                problems.append(("REVISION", "%s:%d names revision %s of %s; the sources file lists: %s"
                                 % (rel, line, m.group(1), doc, by_doc[doc]["revision"])))
        if kind == "row" and docs:
            access = [by_doc[d]["access"] for d in docs]
            if re.search(r"\bPaywalled\b", body) and all(a == "open" for a in access):
                problems.append(("ACCESS", "%s:%d says Paywalled, and %s is open" % (rel, line, docs[0]), docs[0]))
            if re.search(r"(?<![\w-])Open[:,]", body) and access[0] == "paywalled":
                problems.append(("ACCESS", "%s:%d says Open, and %s is paywalled" % (rel, line, docs[0]), docs[0]))
        closed = set()
        for m in STANDARD_FIELD.finditer(body):
            closed |= {s["document"] for s in sources if s["_match"].search(m.group(1)) and s["access"] != "open"}
        if normative and kind == "row":
            closed |= {d for d in docs if by_doc[d]["access"] != "open"}
        for doc in sorted(closed):
            problems.append(("NORMATIVE", "%s:%d makes %s normative, and its access is %s"
                             % (rel, line, doc, by_doc[doc]["access"]), doc))
    return claims, problems


def scan(root, sources):
    by_doc = {s["document"]: s for s in sources}
    found, problems = {}, []
    for rel in files_to_scan(root):
        with open(os.path.join(root, rel), encoding="utf-8", errors="replace") as handle:
            claims, bad = scan_file(rel, handle.read(), sources, by_doc)
        for p in bad:
            problems.append(p + ((rel,) if len(p) == 3 else ()))
        for (doc, section), texts in claims.items():
            digest = hashlib.sha256("\n".join(sorted({t for _l, t in texts})).encode("utf-8")).hexdigest()[:12]
            found[(rel, doc, section)] = (digest, sorted({l for l, _t in texts}))
    return found, problems, by_doc


def key_of(row):
    return (row["location"], row["document"], row["section"])


def joined(source):
    return {"revision": source["revision"], "source": source["url"], "sha256": source["sha256"],
            "access": source["access"]}


def update(found, by_doc, register, path, verified):
    old = {key_of(r): r for r in register}
    number = max([int(r["id"].split("-")[1]) for r in register] or [0])
    rows = []
    for key in sorted(found):
        rel, doc, section = key
        digest = found[key][0]
        row = dict(old.get(key, {}))
        if not row:
            number += 1
            row = {"id": "CIT-%04d" % number, "verified": verified, "note": "-"}
        elif row["claim"] != digest:
            row["verified"] = verified
        elif row["verified"] == "-":
            row["verified"] = verified
        row.update({"document": doc, "section": section, "location": rel, "claim": digest})
        row.update(joined(by_doc[doc]))
        rows.append(row)
    write_tsv(path, REGISTER_COLS, rows, [
        "Citation register. Written by scripts/citation-check.py --update; edit only `verified` and `note` by hand.",
        "Procedure: docs/reviews/checklists/citations.md. Source documents: docs/citation-sources.tsv."])
    print("citation-check: wrote %d rows to %s (%d dropped)" % (len(rows), path, len(set(old) - set(found))))


def check(found, problems, by_doc, register):
    old = {key_of(r): r for r in register}
    waived = {(r["location"], r["document"]) for r in register if r["note"].startswith("waived:")}
    out = []
    for key in sorted(set(found) - set(old)):
        out.append("NEW        %s cites %s %s (line %s)" % (key[0], key[1], key[2], found[key][1][0]))
    for key in sorted(set(old) - set(found)):
        out.append("GONE       %s: %s no longer cites %s %s" % (old[key]["id"], key[0], key[1], key[2]))
    for key in sorted(set(old) & set(found)):
        row = old[key]
        if row["claim"] != found[key][0]:
            out.append("CHANGED    %s: %s:%s, the text citing %s %s was edited; verify it again"
                       % (row["id"], key[0], found[key][1][0], key[1], key[2]))
        elif row["verified"] == "-":
            out.append("UNVERIFIED %s: %s cites %s %s" % (row["id"], key[0], key[1], key[2]))
        elif row["verified"] != "unverifiable" and not re.fullmatch(r"\d{4}-\d{2}-\d{2}", row["verified"]):
            out.append("UNVERIFIED %s: `verified` is not a date, `unverifiable` or `-`" % row["id"])
        if key[1] in by_doc and any(row[c] != v for c, v in joined(by_doc[key[1]]).items()):
            out.append("STALE      %s: differs from the sources file for %s; run --update" % (row["id"], key[1]))
    for problem in problems:
        if len(problem) == 4 and (problem[3], problem[2]) in waived:
            continue
        out.append("%-10s %s" % (problem[0], problem[1]))
    return out


def fetch_digest(url):
    """SHA-256 of the bytes at url, or "!reason" when it cannot be fetched.
    curl when it is installed, because it uses the system's certificate
    store; a python.org build of Python on macOS often has none."""
    digest = hashlib.sha256()
    if shutil.which("curl"):
        command = ["curl", "-sSL", "--fail", "--max-time", "180", "-A", AGENT, url]
        with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE) as process:
            for block in iter(lambda: process.stdout.read(1 << 16), b""):
                digest.update(block)
            error = process.stderr.read().decode("utf-8", "replace").strip()
        if process.returncode:
            return "!" + (error or "curl exit %d" % process.returncode)[:80]
        return digest.hexdigest()
    try:
        request = urllib.request.Request(url, headers={"User-Agent": AGENT})
        with urllib.request.urlopen(request, timeout=180) as response:
            for block in iter(lambda: response.read(1 << 16), b""):
                digest.update(block)
    except Exception as error:
        return "!" + str(error)[:80]
    return digest.hexdigest()


def online(sources):
    """Fetch every source. Return (failures, lines)."""
    failures, lines, reached = 0, [], 0
    for s in sources:
        if s["url"] == "-":
            continue
        digest = fetch_digest(s["url"])
        if digest.startswith("!"):  # no network, a refusal, a timeout: not a verdict on the source
            lines.append("skipped    %s: not reached (%s)" % (s["document"], digest[1:]))
            continue
        reached += 1
        if s["sha256"] == "-":
            lines.append("reached    %s (no checksum recorded to compare)" % s["document"])
        elif digest == s["sha256"]:
            lines.append("same       %s" % s["document"])
        else:
            failures += 1
            lines.append("CHECKSUM   %s: %s now has SHA-256 %s, recorded %s; read it again"
                         % (s["document"], s["url"], digest, s["sha256"]))
    if not reached:
        lines.append("offline: no source could be reached, checksums not compared")
    return failures, lines


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    parser = argparse.ArgumentParser(description="Check standards citations against the register.",
                                     epilog="See the header of this file for the checks and the exit codes.")
    parser.add_argument("--root", default=os.path.dirname(here), help="repository root (default: this script's)")
    parser.add_argument("--register", help="default: ROOT/docs/citations.tsv")
    parser.add_argument("--sources", help="default: ROOT/docs/citation-sources.tsv")
    parser.add_argument("--list", action="store_true", help="print the citations found and stop")
    parser.add_argument("--update", action="store_true", help="rewrite the register from the files")
    parser.add_argument("--verified", metavar="DATE", default="-",
                        help="with --update: date for new and changed rows (YYYY-MM-DD)")
    parser.add_argument("--online", action="store_true", help="fetch each source and compare SHA-256")
    args = parser.parse_args()
    if args.verified != "-" and not (args.update and re.fullmatch(r"\d{4}-\d{2}-\d{2}", args.verified)):
        parser.error("--verified takes YYYY-MM-DD and needs --update")
    register_path = args.register or os.path.join(args.root, "docs", "citations.tsv")
    sources = load_sources(args.sources or os.path.join(args.root, "docs", "citation-sources.tsv"))
    found, problems, by_doc = scan(args.root, sources)
    register = read_tsv(register_path, REGISTER_COLS)

    if args.list:
        for (rel, doc, section), (digest, lines) in sorted(found.items()):
            print("\t".join([rel + ":" + ",".join(map(str, lines)), doc, section, digest]))
        return 0
    if args.update:
        update(found, by_doc, register, register_path, args.verified)
        register = read_tsv(register_path, REGISTER_COLS)
    failures = check(found, problems, by_doc, register)
    for line in failures:
        print(line)
    bad = len(failures)
    if args.online:
        mismatches, lines = online(sources)
        print("\n".join(lines))
        bad += mismatches
    print("citation-check: %d citations in %d files, %d documents, %d problem%s"
          % (len(found), len({k[0] for k in found}), len({k[1] for k in found}), bad, "" if bad == 1 else "s"))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
