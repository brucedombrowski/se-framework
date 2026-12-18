#!/usr/bin/env python3
"""Fingerprint the controls of an OSCAL catalog and diff them between revisions.

The OSCAL front end for templates/requirements-source-register.md, beside
clause-hash.py, which reads .docx. It exists so the pattern can be exercised
on a real, openly published standard that anyone can fetch: NIST SP 800-53,
which NIST publishes as OSCAL JSON (see templates/corpus/).

  oscal-clause-hash.py CATALOG.json
      One line per control that has a statement: clause, title, level,
      text_sha256 (tab-separated, the columns clause-hash.py prints).

  oscal-clause-hash.py --withdrawn CATALOG.json
      One line per withdrawn control: clause, title, disposition
      (moved-to / incorporated-into / none), and where the content went.

  oscal-clause-hash.py --diff OLD.json NEW.json
      Status of every OLD control against NEW (same / CHANGED / withdrawn /
      absent), then the renumbering map and the counts.

  oscal-clause-hash.py --register REGISTER.tsv CATALOG.json
      Re-hash every register row against the catalog (same / CHANGED /
      withdrawn / absent / pending). Exit 1 on anything but same or pending.

  oscal-clause-hash.py --text CLAUSE CATALOG.json
      Print the text that is fingerprinted for one control, so it can be read
      against the published document or piped through the template's
      clause_sha256. This is the only mode that prints clause text. Use it on
      public sources only.

--family cm (repeatable) limits any mode to those control families.

The fingerprint is the one the template defines: heading excluded, every run
of whitespace collapsed to one space, leading and trailing space removed,
UTF-8, no trailing newline, SHA-256. Whitespace is the same 29 code points
clause-hash.py pins (WHITESPACE below), not whatever the running Python calls
whitespace.

What the clause text is. OSCAL holds a control as structured data, not as a
paragraph, so the text has to be put back together, and the rule for that is
part of the fingerprint:

  - A clause is a control or a control enhancement. Its number is the
    control's label as published ("CM-7(4)"), its title is the control title.
  - The text is the control's `statement` part only (not the discussion,
    related controls or assessment procedures): the statement's prose, then
    each item depth-first in document order as "<label> <prose>", joined by
    single spaces.
  - A parameter insertion is replaced by what the publication prints:
    "[Assignment: organization-defined <label>]" for an assignment
    ("organization-defined" is not doubled when the label already carries
    it), "[Selection: a; b]" or "[Selection (one or more): a; b]" for a
    selection, choices expanded the same way.
  - A control marked withdrawn has no text and no fingerprint, even where
    the catalog still carries a statement for it.

`level` is the strongest of shall / should / may the text uses, as in
clause-hash.py. SP 800-53 states its controls in the imperative, so it is
"-" for most of them.

Exit codes. 0: done, and with --register every row is same or pending.
1: --register found a row that is CHANGED, withdrawn or absent. 2: usage, or
an input that cannot be read. An error is never exit 1.

Only the standard library is used.
"""

import argparse
import hashlib
import json
import re
import sys

LEVELS = ("shall", "should", "may")
INSERT = re.compile(r"\{\{\s*insert:\s*param\s*,\s*([^\s}]+)\s*\}\}")
DISPOSITIONS = ("moved-to", "incorporated-into")


# The whitespace normalise() collapses: the 29 code points clause-hash.py
# pins, copied here so that the two tools cannot drift apart with the Unicode
# tables of the Python that runs them (str.split() follows those tables).
# clause-hash-test.sh fails if this is not the set in clause-hash.py.
WHITESPACE = (
    r"\u0009-\u000d"  # tab, line feed, vertical tab, form feed, carriage return
    r"\u001c-\u001f"  # file, group, record and unit separators
    r"\u0020"         # space
    r"\u0085"         # next line (NEL)
    r"\u00a0"         # no-break space
    r"\u1680"         # Ogham space mark
    r"\u2000-\u200a"  # en quad to hair space
    r"\u2028\u2029"   # line separator, paragraph separator
    r"\u202f"         # narrow no-break space
    r"\u205f"         # medium mathematical space
    r"\u3000"         # ideographic space
)
WHITESPACE_RUN = re.compile("[%s]+" % WHITESPACE)


def normalise(text):
    """Every run of whitespace to one space, no leading or trailing space.

    Whitespace is the WHITESPACE set above. No other character is changed.
    """
    return WHITESPACE_RUN.sub(" ", text).strip(" ")


def fail(message):
    sys.stderr.write("oscal-clause-hash: %s\n" % message)
    sys.exit(2)


class Control:
    def __init__(self, ident, family, number, title):
        self.ident = ident
        self.family = family
        self.number = number
        self.title = title
        self.withdrawn = False
        self.went_to = []  # [(disposition, control id)]
        self.level = "-"
        self.sha256 = ""
        self.text = ""


class Catalog:
    def __init__(self, path):
        self.path = path
        try:
            with open(path, encoding="utf-8") as handle:
                catalog = json.load(handle)["catalog"]
            groups = catalog["groups"]
        except (OSError, ValueError, KeyError, TypeError) as error:
            fail("%s: not a readable OSCAL catalog (%s)" % (path, error))
        self.version = catalog.get("metadata", {}).get("version", "")
        self.params = {}
        self.controls = []  # document order
        self.by_id = {}
        self.by_number = {}
        raw = []
        try:
            for group in groups:
                for control in group.get("controls", []):
                    self._walk(control, group.get("id", ""), raw)
            for control, source in raw:
                self._finish(control, source)
        except (KeyError, TypeError, AttributeError) as error:
            # A catalog of the wrong shape is exit 2, not a traceback that
            # exits 1 as drift does.
            fail("%s: not a readable OSCAL catalog (%s: %s)"
                 % (path, type(error).__name__, error))
        if not self.controls:
            fail("%s: no controls found" % path)

    def _walk(self, source, family, raw):
        for param in source.get("params", []):
            self.params[param["id"]] = param
        props = source.get("props", [])
        labels = [p["value"] for p in props if p.get("name") == "label" and "class" not in p]
        control = Control(source["id"], family,
                          labels[0] if labels else source["id"].upper(),
                          normalise(source.get("title", "")))
        control.withdrawn = any(
            p.get("name") == "status" and p.get("value", "").casefold() == "withdrawn"
            for p in props)
        if control.number in self.by_number:
            fail("%s: control %s appears more than once" % (self.path, control.number))
        self.controls.append(control)
        self.by_id[control.ident] = control
        self.by_number[control.number] = control
        raw.append((control, source))
        for child in source.get("controls", []):
            self._walk(child, family, raw)

    def _finish(self, control, source):
        if control.withdrawn:
            for link in source.get("links", []):
                if link.get("rel") in DISPOSITIONS:
                    control.went_to.append((link["rel"], link.get("href", "").lstrip("#")))
            return
        pieces = []
        for part in source.get("parts", []):
            if part.get("name") == "statement":
                self._flatten(part, pieces, top=True)
        text = normalise(" ".join(pieces))
        if not text:
            return
        for word in LEVELS:
            if re.search(r"\b%s\b" % word, text, re.IGNORECASE):
                control.level = word
                break
        control.text = text
        control.sha256 = hashlib.sha256(text.encode("utf-8")).hexdigest()

    def _flatten(self, part, pieces, top=False):
        prose = self._expand(part.get("prose", ""), ())
        if not top:
            labels = [p["value"] for p in part.get("props", [])
                      if p.get("name") == "label" and "class" not in p]
            prose = "%s %s" % (labels[0] if labels else "", prose)
        pieces.append(prose)
        for child in part.get("parts", []):
            self._flatten(child, pieces)

    def _expand(self, prose, stack):
        def render(match):
            ident = match.group(1)
            param = self.params.get(ident)
            if param is None or ident in stack:
                fail("%s: parameter %s is undefined or refers to itself" % (self.path, ident))
            if "select" in param:
                select = param["select"]
                choices = [normalise(self._expand(choice, stack + (ident,)))
                           for choice in select.get("choice", [])]
                many = " (one or more)" if select.get("how-many") == "one-or-more" else ""
                return "[Selection%s: %s]" % (many, "; ".join(choices))
            label = normalise(param.get("label", ident))
            if not label.casefold().startswith("organization-defined"):
                label = "organization-defined " + label
            return "[Assignment: %s]" % label
        return INSERT.sub(render, prose)

    def name_of(self, ident):
        """'CM-14 (Signed Components)' for a control id, or the bare id."""
        control = self.by_id.get(ident)
        if control is None:
            return ident
        return "%s (%s)" % (control.number, control.title)

    def went_to_text(self, control):
        """'moved to CM-14 (Signed Components)', or a statement that nothing says."""
        if not control.went_to:
            return "no pointer given"
        out = []
        for rel in DISPOSITIONS:
            names = [self.name_of(ident) for kind, ident in control.went_to if kind == rel]
            if names:
                out.append("%s %s" % (rel.replace("-", " "), ", ".join(names)))
        return "; ".join(out)

    def selected(self, families):
        if not families:
            return self.controls
        return [c for c in self.controls if c.family in families]


def same_title(a, b):
    return normalise(a).casefold() == normalise(b).casefold()


def level_note(old, new):
    return "; level %s -> %s" % (old.level, new.level) if old.level != new.level else ""


def table(rows):
    if not rows:
        return
    widths = [max(len(row[i]) for row in rows) for i in range(len(rows[0]))]
    for row in rows:
        print("  ".join(cell.ljust(width) for cell, width in zip(row, widths)).rstrip())


def cmd_list(args, families):
    for control in Catalog(args.catalog[0]).selected(families):
        if control.sha256:
            print("\t".join((control.number, control.title, control.level, control.sha256)))
    return 0


def cmd_withdrawn(args, families):
    catalog = Catalog(args.catalog[0])
    for control in catalog.selected(families):
        if control.withdrawn:
            kinds = sorted({kind for kind, _ in control.went_to}) or ["none"]
            targets = [catalog.by_id[i].number if i in catalog.by_id else i
                       for _, i in control.went_to]
            print("\t".join((control.number, control.title, "+".join(kinds), ", ".join(targets))))
    return 0


def cmd_text(args, families):
    catalog = Catalog(args.catalog[0])
    control = catalog.by_number.get(args.text)
    if control is None:
        fail("%s: no control %s" % (args.catalog[0], args.text))
    if not control.text:
        fail("%s: %s has no text (%s)" % (
            args.catalog[0], control.number,
            "withdrawn: " + catalog.went_to_text(control) if control.withdrawn
            else "no statement"))
    print(control.text)
    return 0


def cmd_diff(args, families):
    old, new = Catalog(args.catalog[0]), Catalog(args.catalog[1])
    old_label = args.old_label or "OLD"
    new_label = args.new_label or "NEW"
    rows, lines = [], []
    counts = dict.fromkeys(
        ("same", "CHANGED", "withdrawn", "absent", "new", "retitled", "moved", "incorporated",
         "carried", "repointed", "reused", "dropped", "new-withdrawn"), 0)

    for control in old.selected(families):
        there = new.by_number.get(control.number)
        if control.withdrawn:
            # Withdrawn before OLD was issued. The question is whether NEW
            # still honours the number.
            if there is None:
                counts["dropped"] += 1
                lines.append("%s %s (%s), already withdrawn, is no longer listed in %s"
                             % (old_label, control.number, control.title, new_label))
            elif not there.withdrawn:
                counts["reused"] += 1
                lines.append(
                    "%s %s (%s) was withdrawn; %s %s"
                    % (old_label, control.number, control.title, new_label,
                       "REINSTATES it under the same title"
                       if same_title(control.title, there.title)
                       else "REUSES the number for %s" % there.title))
            else:
                counts["carried"] += 1
                was, now = old.went_to_text(control), new.went_to_text(there)
                if [old.by_id[i].number if i in old.by_id else i for _, i in control.went_to] != \
                   [new.by_id[i].number if i in new.by_id else i for _, i in there.went_to]:
                    counts["repointed"] += 1
                    lines.append("%s %s (%s) stays withdrawn; pointer was: %s; in %s: %s"
                                 % (old_label, control.number, control.title, was, new_label, now))
            continue
        if not control.sha256:
            continue
        if there is None:
            counts["absent"] += 1
            rows.append((control.number, control.title, "absent"))
            lines.append("%s %s (%s) is not listed in %s: look for it"
                         % (old_label, control.number, control.title, new_label))
        elif there.withdrawn:
            counts["withdrawn"] += 1
            rows.append((control.number, control.title, "withdrawn"))
            kinds = {kind for kind, _ in there.went_to}
            note = ""
            if kinds == {"moved-to"}:
                counts["moved"] += 1
                targets = [new.by_id.get(i) for _, i in there.went_to]
                if len(targets) == 1 and targets[0] is not None and targets[0].sha256:
                    note = "; text %s%s" % (
                        "same" if targets[0].sha256 == control.sha256 else "changed",
                        level_note(control, targets[0]))
            elif kinds:
                counts["incorporated"] += 1
            lines.append("%s %s (%s) withdrawn in %s: %s%s"
                         % (old_label, control.number, control.title, new_label,
                            new.went_to_text(there), note))
        elif there.sha256 == control.sha256:
            counts["same"] += 1
            rows.append((control.number, control.title, "same"))
            if not same_title(control.title, there.title):
                counts["retitled"] += 1
                lines.append("%s %s keeps its number and text in %s; title %s -> %s"
                             % (old_label, control.number, new_label, control.title, there.title))
        else:
            counts["CHANGED"] += 1
            rows.append((control.number, control.title, "CHANGED"))
            title = ""
            if not same_title(control.title, there.title):
                counts["retitled"] += 1
                title = "; title -> %s" % there.title
            lines.append("%s %s (%s) keeps its number in %s; text changed%s%s"
                         % (old_label, control.number, control.title, new_label, title,
                            level_note(control, there)))

    for control in new.selected(families):
        if control.number in old.by_number:
            continue
        if control.withdrawn:
            counts["new-withdrawn"] += 1
            lines.append("%s %s (%s) is listed only as withdrawn: %s"
                         % (new_label, control.number, control.title, new.went_to_text(control)))
        elif control.sha256:
            counts["new"] += 1
            lines.append("%s %s (%s) is new" % (new_label, control.number, control.title))

    table(rows)
    print()
    for line in lines:
        print(line)
    print()
    print("%s controls with text: %d same, %d CHANGED, %d withdrawn (%d moved, %d incorporated), "
          "%d absent" % (old_label, counts["same"], counts["CHANGED"], counts["withdrawn"],
                         counts["moved"], counts["incorporated"], counts["absent"]))
    print("%s numbers already withdrawn: %d still listed as withdrawn (%d with a different "
          "pointer), %d reused or reinstated, %d dropped" % (old_label, counts["carried"], counts["repointed"],
                                               counts["reused"], counts["dropped"]))
    print("%s: %d new controls, %d numbers listed only as withdrawn; %d titles changed"
          % (new_label, counts["new"], counts["new-withdrawn"], counts["retitled"]))
    return 0


def read_register(path, document, revision):
    try:
        # utf-8-sig: a spreadsheet export often starts with a byte order
        # mark, which would otherwise become part of the first column name.
        with open(path, encoding="utf-8-sig") as handle:
            lines = [line.rstrip("\r\n") for line in handle]
    except OSError as error:
        fail("%s: %s" % (path, error))
    except UnicodeDecodeError as error:  # exit 2, not a traceback that exits 1 like drift
        fail("%s: the register is not valid UTF-8 (at byte %d)" % (path, error.start))
    lines = [line for line in lines if line.strip() and not line.startswith("#")]
    if not lines:
        fail("%s: no header row" % path)
    header = [name.strip() for name in lines[0].split("\t")]
    for column in ("clause", "title", "text_sha256"):
        if column not in header:
            fail("%s: no '%s' column (the register is tab-separated)" % (path, column))
    rows = []
    for line in lines[1:]:
        cells = [cell.strip() for cell in line.split("\t")]
        row = dict(zip(header, cells + [""] * (len(header) - len(cells))))
        if document is not None and row.get("document") != document:
            continue
        if revision is not None and row.get("revision") != revision:
            continue
        rows.append(row)
    if not rows:
        fail("%s: no rows match" % path)
    return rows


def cmd_register(args, families):
    catalog = Catalog(args.catalog[0])
    out, drift = [], False
    for row in read_register(args.register, args.document, args.revision):
        number, title, want = row["clause"], row["title"], row["text_sha256"].lower()
        control = catalog.by_number.get(number)
        if families and control is not None and control.family not in families:
            continue
        note = ""
        if not want:
            status = "pending"
        elif control is None:
            status = "absent"
        elif control.withdrawn:
            status, note = "withdrawn", catalog.went_to_text(control)
        elif control.sha256 == want:
            status = "same"
            if not same_title(title, control.title):
                note = "title now %s" % control.title
        else:
            status = "CHANGED"
            if not same_title(title, control.title):
                note = "title now %s" % control.title
        drift = drift or status not in ("same", "pending")
        out.append((number, title, status, note))
    table(out)
    return 1 if drift else 0


def main():
    parser = argparse.ArgumentParser(
        description="Fingerprint the controls of an OSCAL catalog and diff them between revisions.",
        epilog="See templates/requirements-source-register.md and templates/corpus/.",
    )
    parser.add_argument("catalog", nargs="+", help="one OSCAL catalog (JSON), or OLD NEW with --diff")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--diff", action="store_true",
                      help="compare OLD with NEW and print the renumbering map")
    mode.add_argument("--withdrawn", action="store_true",
                      help="list withdrawn controls and where their content went")
    mode.add_argument("--register", metavar="TSV",
                      help="re-hash the rows of a register against the catalog")
    mode.add_argument("--text", metavar="CLAUSE",
                      help="print the fingerprinted text of one control (public sources only)")
    parser.add_argument("--family", metavar="ID", action="append", default=[],
                        help="only this control family, e.g. cm (repeatable)")
    parser.add_argument("--document", metavar="ID",
                        help="with --register: only rows whose document column is ID")
    parser.add_argument("--revision", metavar="REV",
                        help="with --register: only rows whose revision column is REV")
    parser.add_argument("--old-label", help="with --diff: name for OLD, e.g. 'Rev 4'")
    parser.add_argument("--new-label", help="with --diff: name for NEW, e.g. 'Rev 5'")
    args = parser.parse_args()

    if len(args.catalog) != (2 if args.diff else 1):
        parser.error("--diff takes OLD NEW; the other modes take one catalog")
    families = {family.lower() for family in args.family}

    if args.diff:
        return cmd_diff(args, families)
    if args.withdrawn:
        return cmd_withdrawn(args, families)
    if args.register:
        return cmd_register(args, families)
    if args.text:
        return cmd_text(args, families)
    return cmd_list(args, families)


if __name__ == "__main__":
    sys.exit(main())
