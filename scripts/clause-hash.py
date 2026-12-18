#!/usr/bin/env python3
"""Fingerprint the clauses of a .docx and diff them between revisions.

Reference tool for templates/requirements-source-register.md. That pattern
traces a requirement to a clause *at a revision* and proves which text was read
with a SHA-256 of the clause body instead of a copy of it, because the
governing documents are often export-controlled or CUI. This script is the
"one command each" for the fingerprint and the diff.

  clause-hash.py DOC.docx
      One line per clause: clause, title, level, text_sha256 (tab-separated,
      ready to paste into a register).

  clause-hash.py --diff OLD.docx NEW.docx
      Status of every OLD clause against NEW (same / CHANGED / absent), then
      the renumbering map: where each moved clause went, which numbers were
      reused for a different clause, what was deleted, what is new.

  clause-hash.py --register REGISTER.tsv DOC.docx
      Re-hash every register row against DOC (same / CHANGED / absent /
      pending). Exit 1 if any row is CHANGED or absent, so it can sit in a
      test suite and fail on drift.

  clause-hash.py --key-file KEY DOC.docx
      The same listing with keyed fingerprints (HMAC-SHA-256), plus the
      columns that say so: scheme, key_id, and title_hmac, the keyed
      fingerprint of the title. For marked or controlled sources.
      --key-file also lets --register check keyed rows, and makes --diff
      match titles by their keyed fingerprint.

  clause-hash.py --text [--key-file KEY] < CLAUSE.txt
      Fingerprint one clause read from standard input, for text copied from a
      PDF or a plain-text source. The same normalisation and the same
      fingerprint as a .docx clause: paste the body without its heading.
      Prints the SHA-256, or with --key-file the HMAC-SHA-256, the scheme and
      the key_id (tab-separated). The input is the clause and nothing else;
      it is never printed.

  clause-hash.py --title --key-file KEY < HEADING.txt
      The title_hmac of one heading read from standard input, without its
      clause number. Always keyed: a title never gets a plain fingerprint.

It never prints clause text: only numbers, titles, levels and fingerprints.
A plain SHA-256 lets anyone holding the register confirm a guess at a short
clause, so a marked or controlled source is fingerprinted with a key, and the
plain form is for public sources that anyone should be able to verify.

Keys. A key file holds at least 32 random bytes as hex: `openssl rand -hex 32`.
It lives with the controlled copy of the document, under the same handling,
and never in the repository, a CI secret outside that boundary, or a log. The
key is read from a file and never taken as an argument, because arguments show
in `ps`; the file must not be readable by group or others. The key_id is the
first 8 hex digits of the HMAC-SHA-256 of the fixed string "clause-hash key
id" under the key, so it is computed, not chosen: a row names the key it
needs, and a wrong key is reported as a wrong key and not as changed text.
Without the key a keyed row cannot be checked, by design.

Titles. A heading is source text, so a marked source's title is not stored
outside the controlled boundary. The register row carries the project's own
label, and title_hmac: the HMAC-SHA-256 of the normalised title under the
row's key. A --key-file says the source is marked, and --boundary says where
the output is going. With --boundary outside (the default) a keyed listing
leaves the title column empty, --diff and --register print no title of a
marked source, and --register refuses a marked row that carries a verbatim
title. An error message follows the same rule: a heading whose automatic
number cannot be computed is named by its position ("heading 7 of the
document", counting every heading from 1), not by its title. With --boundary inside the titles are printed and accepted, for the
copy of the register kept with the document. Either way a moved and reworded
clause is found by its title fingerprint when a key is in play, so the two
copies of a register report the same moves.

The fingerprint is the one the template defines: heading excluded, every run
of whitespace collapsed to one space, leading and trailing space removed,
UTF-8, no trailing newline, SHA-256. This script is the reference
implementation of that rule. Whitespace is Unicode whitespace, pinned by code
point in WHITESPACE below so the result does not depend on the locale, the
platform or the Python version. Nothing else is altered: no Unicode
normalisation (NFC or any other) and no case folding.

Characters Word stores as elements. A non-breaking hyphen (w:noBreakHyphen)
is hashed as U+2011, so "4-20 mA" written with one is not read as "420 mA".
An optional hyphen (w:softHyphen) is a line-break hint and is left out. A
symbol stored as w:sym is a font and a code inside that font, not a
character: a clause or a clause heading that holds one stops the run with a
message naming the clause number, and that clause is fingerprinted from its
text with --text instead. A w:sym outside every clause is ignored. Clause
text copied from a PDF may carry an ordinary hyphen (U+002D) where the .docx
has a non-breaking one; the two then differ, as any other two characters do.

How clauses are found. A clause starts at a paragraph that has a heading style
and a clause number. The number is either typed at the start of the heading
text ("4.3.1.1 Relay Link Communication") or computed by Word (automatic
heading numbering), in which case it is worked out here from the file: see
below. Its body is every paragraph up to the next heading-styled paragraph,
table cells included. Deleted tracked-change text is left out; inserted text
is kept, so a working version hashes as it reads. A heading with no body of
its own (a chapter that only holds subclauses) is not a clause.

Automatic numbering. Word does not store an automatic heading number in the
paragraph text. It stores which list the paragraph belongs to (w:numPr on the
paragraph, or on its style in word/styles.xml, inherited through w:basedOn)
and the list's definition in word/numbering.xml. The script replays the
counters over every numbered paragraph in document order: w:start, a
w:startOverride the first time a list instance is used, a deeper level reset
whenever a higher one advances, lists that share a definition sharing their
counters. A heading's number is its level's w:lvlText ("%1.%2.%3") with the
counters filled in, and the whole heading text is the title. Only decimal
multi-level numbers are computed. A numbered heading whose label would need
anything else (letters, roman numerals, a prefix such as "Annex", w:lvlRestart,
a list defined through a numbering style, a level used before its parent) stops
the run with a message naming the heading: a wrong clause number is worse than
none. The number of a numbered *body* paragraph ("a)", "1.") is never part of
the fingerprint, exactly as before: it is not in the paragraph text either.

Tracked moves. Word records a move as the text at its old place (w:moveFrom)
and again at its new place (w:moveTo). The old place is left out, as a
deletion is, and the new place is kept, so moved text is hashed once.

Standard input. --text and --title read bytes and decode them as UTF-8,
whatever the locale says, and stop on a byte sequence that is not UTF-8: text
in another encoding is converted first (iconv), never guessed at. Input that
is empty once normalised is refused, so the hash of nothing is never printed.
A byte order mark (U+FEFF) is not whitespace and is hashed as it stands, as
every other character is; the script warns when the input starts with one.

Registers. A register is read as UTF-8. A byte order mark at its start, which
a spreadsheet export often writes, is skipped: it is not part of the first
column name.

Exit codes. 0: done, and with --register nothing has drifted. 1: --register
found a row that is CHANGED or absent, or whose title differs. 2: usage, an
input that cannot be read, a key problem, or a marked row that carries a
verbatim title outside the boundary. An error is never exit 1, so a test
suite can tell drift from a broken run.

What it cannot do. Clause numbers produced any other way (SEQ or LISTNUM
fields, non-decimal formats) are not computed. The computed numbers follow
the file format's rules, not Word's layout engine, and documents vary: check
the listing against the document before trusting it. It does not bound a
hostile .docx: word/document.xml is read whole and parsed in memory, so a
crafted archive (a very large part, or entity expansion on an old expat) can
exhaust memory; run it only on documents from a library you control. Only the
standard library is used, so it runs on an air-gapped machine.
"""

import argparse
import hashlib
import hmac
import os
import re
import sys
import zipfile
import xml.etree.ElementTree as ET

W = "{http://schemas.openxmlformats.org/wordprocessingml/2006/main}"
MC = "{http://schemas.openxmlformats.org/markup-compatibility/2006}"
MC_FALLBACK = MC + "Fallback"

# "4", "4.2.6", "4.2.6." and annex-style "A.1.2", followed by the title.
HEADING = re.compile(r"^((?:\d+|[A-Z])(?:\.\d+)+|\d+)\.?\s+(\S.*)$")
LEVELS = ("shall", "should", "may")
# What an automatic number has to look like once its trailing "." is dropped.
DECIMAL = re.compile(r"^\d+(?:\.\d+)*$")
# What a w:noBreakHyphen element is hashed as: U+2011 NON-BREAKING HYPHEN.
NO_BREAK_HYPHEN = "\u2011"
# Stands for a w:sym element until read_clauses() decides whether it matters.
# U+FFFF is not a character and XML 1.0 cannot carry it, so no text holds it.
SYMBOL = "\uffff"


class Clause:
    def __init__(self, number, title):
        self.number = number
        self.title = title
        self.parts = []
        self.level = "-"
        self.sha256 = ""
        self.keyed = {}  # key_id -> HMAC-SHA-256 of the same text
        # What titles are compared by: the folded title, or (set by the
        # caller, when titles are keyed) the title's keyed fingerprint.
        self.tkey = normalise(title).casefold()

    def finish(self):
        text = normalise(" ".join(self.parts))
        self.parts = []  # the text is not kept once it has been fingerprinted
        if not text:
            return False
        for word in LEVELS:  # strongest keyword the clause uses
            if re.search(r"\b%s\b" % word, text, re.IGNORECASE):
                self.level = word
                break
        self.sha256 = hashlib.sha256(text.encode("utf-8")).hexdigest()
        self.keyed = {key_id: keyed_digest(key, text) for key_id, key in KEYS.items()}
        return True


# The whitespace normalise() collapses: 29 code points, listed so that another
# language can reproduce the fingerprint. It is the Unicode White_Space
# property (25 code points, unchanged since Unicode 6.3) plus the four
# information separators U+001C..U+001F, which is exactly what Python's
# str.split() treats as whitespace. It is spelled out instead of calling
# str.split() so that it cannot move with the Unicode tables of the Python
# that runs it. Zero-width characters (U+200B, U+200C, U+200D, U+2060,
# U+FEFF), U+180E and the soft hyphen U+00AD are not whitespace and are hashed
# as they stand. The template publishes test vectors; clause-hash-test.sh
# checks them.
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
    sys.stderr.write("clause-hash: %s\n" % message)
    sys.exit(2)


def child_val(element, name):
    """The w:val of a child element, or None."""
    child = element.find(W + name) if element is not None else None
    return child.get(W + "val") if child is not None else None


def child_int(element, name):
    value = child_val(element, name)
    try:
        return int(value) if value is not None else None
    except ValueError:
        return None


class Numbering:
    """Clause numbers that Word computes instead of storing.

    Built from word/styles.xml and word/numbering.xml. advance() is called for
    every paragraph in document order and keeps the counters; label() turns
    the counters into the number of a heading, or refuses.
    """

    def __init__(self, path, archive):
        self.path = path
        self.styles = {}     # style id -> (basedOn, numId, ilvl)
        self.abstracts = {}  # abstractNumId -> {ilvl: w:lvl element}
        self.linked = set()  # abstractNumIds defined through a numbering style
        self.nums = {}       # numId -> (abstractNumId, {ilvl: w:lvl}, {ilvl: start})
        self.counters = {}   # abstractNumId -> {ilvl: current value}
        self.restarted = set()  # (numId, ilvl) whose w:startOverride has been applied
        numbering = self.part(archive, "word/numbering.xml")
        if numbering is None:
            return
        for abstract in numbering.findall(W + "abstractNum"):
            key = abstract.get(W + "abstractNumId")
            self.abstracts[key] = {
                self.ilvl(lvl): lvl for lvl in abstract.findall(W + "lvl")
            }
            if abstract.find(W + "numStyleLink") is not None:
                self.linked.add(key)
        for num in numbering.findall(W + "num"):
            levels, starts = {}, {}
            for override in num.findall(W + "lvlOverride"):
                ilvl = self.ilvl(override)
                if override.find(W + "lvl") is not None:
                    levels[ilvl] = override.find(W + "lvl")
                start = child_int(override, "startOverride")
                if start is not None:
                    starts[ilvl] = start
            self.nums[num.get(W + "numId")] = (child_val(num, "abstractNumId"), levels, starts)
        styles = self.part(archive, "word/styles.xml")
        for style in styles.findall(W + "style") if styles is not None else ():
            numpr = style.find("%spPr/%snumPr" % (W, W))
            self.styles[style.get(W + "styleId", "")] = (
                child_val(style, "basedOn"), child_val(numpr, "numId"), child_int(numpr, "ilvl")
            )

    def part(self, archive, name):
        try:
            return ET.fromstring(archive.read(name))
        except KeyError:  # the part is optional
            return None
        except ET.ParseError as error:
            fail("%s: %s is not readable (%s)" % (self.path, name, error))

    def ilvl(self, element):
        try:
            return int(element.get(W + "ilvl", "0"))
        except ValueError:
            fail("%s: word/numbering.xml has a level that is not a number" % self.path)

    def level(self, num_id, ilvl):
        """The w:lvl element that defines a level of a list instance, or None."""
        abstract, overrides, _ = self.nums[num_id]
        if ilvl in overrides:
            return overrides[ilvl]
        return self.abstracts.get(abstract, {}).get(ilvl)

    def resolve(self, style, direct):
        """(numId, ilvl) of a paragraph, or None if it is not numbered."""
        num_id, ilvl = direct if direct is not None else (None, None)
        if num_id is None:  # the list comes from the style, or one it is based on
            chain, seen = [], set()
            while style is not None and style in self.styles and style not in seen:
                seen.add(style)
                chain.append(style)
                style = self.styles[style][0]
            for name in chain:
                if self.styles[name][1] is not None:
                    num_id = self.styles[name][1]
                    break
            if num_id not in self.nums:
                return None
            if ilvl is None:  # the level is the one the list links to the style
                abstract, overrides, _ = self.nums[num_id]
                levels = dict(self.abstracts.get(abstract, {}))
                levels.update(overrides)
                for name in chain:
                    linked = [i for i, lvl in sorted(levels.items())
                              if child_val(lvl, "pStyle") == name]
                    if linked:
                        ilvl = linked[0]
                        break
            if ilvl is None:
                ilvl = next((self.styles[name][2] for name in chain
                             if self.styles[name][2] is not None), None)
        if num_id not in self.nums:  # includes numId 0: numbering switched off
            return None
        return num_id, ilvl or 0

    def advance(self, style, direct):
        """Count one paragraph. Returns a token for label(), or None."""
        token = self.resolve(style, direct)
        if token is None:
            return None
        num_id, ilvl = token
        abstract, _, starts = self.nums[num_id]
        if abstract in self.linked:
            return token  # no levels to count; label() refuses if it is a heading
        lvl = self.level(num_id, ilvl)
        if lvl is None:
            return None
        counters = self.counters.setdefault(abstract, {})
        if ilvl in starts and (num_id, ilvl) not in self.restarted:
            self.restarted.add((num_id, ilvl))
            counters[ilvl] = starts[ilvl]
        elif ilvl in counters:
            counters[ilvl] += 1
        else:
            start = child_int(lvl, "start")
            counters[ilvl] = start if start is not None else 0
        for deeper in [i for i in counters if i > ilvl]:
            del counters[deeper]
        return token

    def label(self, token, title, ordinal):
        """The clause number of a numbered heading; '' if its level prints none.

        ordinal is the heading's position among the document's headings, from
        1. A refusal names the heading by its title, or by that position when
        the title of a marked source may not be printed (WITHHOLD_TITLES).
        """
        num_id, ilvl = token
        abstract = self.nums[num_id][0]

        def refuse(why):
            named = "heading %d of the document" % ordinal if WITHHOLD_TITLES \
                else "heading '%s'" % title
            fail(
                "%s: %s is numbered automatically (list %s, level %d) and %s. "
                "Only decimal multi-level numbering is computed; this document needs "
                "a different extraction." % (self.path, named, num_id, ilvl + 1, why)
            )

        if abstract in self.linked:
            refuse("its list is defined through a numbering style (w:numStyleLink)")
        own = self.level(num_id, ilvl)
        text = child_val(own, "lvlText") or ""
        legal = own.find(W + "isLgl") is not None
        counters = self.counters.get(abstract, {})

        def fill(match):
            ref = int(match.group(1)) - 1
            lvl = self.level(num_id, ref)
            if ref > ilvl or lvl is None:
                refuse("its number refers to level %d, which is not above it" % (ref + 1))
            if lvl.find(MC + "AlternateContent") is not None:
                refuse("level %d uses a custom number format" % (ref + 1))
            fmt = child_val(lvl, "numFmt") or "decimal"
            if fmt != "decimal" and not (legal and fmt != "none"):
                refuse("level %d is numbered in the '%s' format" % (ref + 1, fmt))
            if lvl.find(W + "lvlRestart") is not None:
                refuse("level %d sets its own restart rule (w:lvlRestart)" % (ref + 1))
            if ref not in counters:
                refuse("level %d has not been used before it" % (ref + 1))
            return str(counters[ref])

        label = normalise(re.sub(r"%(\d)", fill, text))
        label = label[:-1] if label.endswith(".") else label
        if label and not DECIMAL.match(label):
            refuse("its number '%s' is not a decimal clause number" % label)
        return label


def paragraphs(element):
    """Yield (style id, direct numbering, text) for each paragraph, in order.

    Direct numbering is None, or the paragraph's own (numId, ilvl) with either
    one None when the paragraph leaves it to its style.
    """
    for child in element:
        if child.tag == MC_FALLBACK:  # duplicate rendering of the same content
            continue
        if child.tag == W + "p":
            ppr = child.find(W + "pPr")
            numpr = ppr.find(W + "numPr") if ppr is not None else None
            direct = None if numpr is None else (child_val(numpr, "numId"), child_int(numpr, "ilvl"))
            pieces, nested = [], []
            collect(child, pieces, nested)
            yield (child_val(ppr, "pStyle") or "", direct, "".join(pieces))
            for inner in nested:  # text boxes anchored in this paragraph
                yield from paragraphs(inner)
        else:
            yield from paragraphs(child)


def collect(element, pieces, nested, deleted=False):
    for child in element:
        if child.tag == W + "t":
            pieces.append(child.text or "")
        elif child.tag in (W + "tab", W + "br", W + "cr"):
            pieces.append(" ")
        elif child.tag == W + "noBreakHyphen":
            # Word stores a non-breaking hyphen as an element, not as text.
            # It is a character of the clause: "4-20 mA" is not "420 mA".
            if not deleted:
                pieces.append(NO_BREAK_HYPHEN)
        elif child.tag == W + "softHyphen":
            continue  # an optional line-break point, not a character of the text
        elif child.tag == W + "sym":
            # A character named by a font and a code inside that font. Which
            # character it reads as is not in the file, so it cannot be hashed.
            if not deleted:
                pieces.append(SYMBOL)
        elif child.tag == W + "txbxContent":
            nested.append(child)
        elif child.tag in (MC_FALLBACK, W + "moveFrom"):
            # Duplicate rendering, or the old place of a tracked move, whose
            # text is w:t (not w:delText) and is kept at w:moveTo.
            continue
        else:  # w:delText is not w:t, so deletions drop out
            collect(child, pieces, nested, deleted or child.tag == W + "del")


def read_clauses(path, heading_style):
    try:
        with zipfile.ZipFile(path) as archive:
            root = ET.fromstring(archive.read("word/document.xml"))
            numbering = Numbering(path, archive)
    except (OSError, KeyError, zipfile.BadZipFile, ET.ParseError) as error:
        fail("%s: not a readable .docx (%s)" % (path, error))
    body = root.find(W + "body")
    if body is None:
        fail("%s: no document body" % path)

    clauses, current, styled, seen = [], None, 0, set()

    def close(clause):
        if clause is None or not clause.finish():
            return
        if clause.number in seen:
            sys.stderr.write(
                "clause-hash: %s: clause %s appears more than once; keeping the first\n"
                % (path, clause.number)
            )
            return
        seen.add(clause.number)
        clauses.append(clause)

    def no_symbol(where):
        fail(
            "%s: %s holds a symbol stored as w:sym (a font and a character code, "
            "not text), which cannot be fingerprinted: the same clause read from "
            "another copy would not match. Fingerprint this clause from its text "
            "with --text." % (path, where)
        )

    for style, direct, text in paragraphs(body):
        symbol = SYMBOL in text
        text = normalise(text.replace(SYMBOL, ""))
        token = numbering.advance(style, direct)  # every numbered paragraph counts
        # With --heading-style '' there are no styles to go by, and a leading
        # clause number alone makes a paragraph a heading.
        if HEADING.match(text) if heading_style.pattern == "" else heading_style.search(style):
            styled += 1
            close(current)
            # A number Word computes wins over one that only looks typed: the
            # automatic clause 4.2 may be titled "28 V Power Bus".
            auto = numbering.label(token, text, styled) if token and heading_style.pattern else ""
            match = HEADING.match(text)
            if auto:
                current = Clause(auto, text) if text else None
            else:
                current = Clause(match.group(1), match.group(2)) if match else None
            if symbol and current is not None:
                no_symbol("the heading of clause %s" % current.number)
        elif current is not None and (text or symbol):
            if symbol:
                no_symbol("clause %s" % current.number)
            current.parts.append(text)
    close(current)

    if not clauses:
        if styled:
            fail(
                "%s: found headings but none begins with a clause number, and none "
                "is numbered through word/numbering.xml. Word's automatic numbering "
                "is not stored in the text; if the numbers come from fields or "
                "another mechanism, this document needs a different extraction." % path
            )
        fail(
            "%s: no paragraph matches heading style /%s/. Pass --heading-style "
            "with the document's style ids, or '' to treat any paragraph that "
            "begins with a clause number as a heading." % (path, heading_style.pattern)
        )
    return clauses


def label_for(path):
    return os.path.splitext(os.path.basename(path))[0]


def find_moved(clause, others):
    """Where a clause went: (clause, 'same'|'changed') or None.

    The fingerprint finds a clause that moved unchanged. Failing that, a title
    held by exactly one other clause finds one that moved and was reworded.
    """
    for other in others:
        if other.number != clause.number and other.sha256 == clause.sha256:
            return other, "same"
    if clause.tkey is None:  # a row with neither a title nor its fingerprint
        return None
    titled = [o for o in others if o.number != clause.number and o.tkey == clause.tkey]
    if len(titled) == 1:
        return titled[0], "changed"
    return None


def level_note(old, new):
    return "; level %s -> %s" % (old.level, new.level) if old.level != new.level else ""


def table(rows):
    if not rows:
        return
    widths = [max(len(row[i]) for row in rows) for i in range(len(rows[0]))]
    for row in rows:
        print("  ".join(cell.ljust(width) for cell, width in zip(row, widths)).rstrip())


SCHEMES = ("sha256", "hmac-sha256")
KEY_ID_MESSAGE = b"clause-hash key id"
KEYS = {}  # key_id -> key bytes, loaded from --key-file before any document is read
# True when a key is given and the output goes outside the boundary: no message,
# an error included, may then print a heading of the document. Set in main().
WITHHOLD_TITLES = False


def keyed_digest(key, text):
    return hmac.new(key, text.encode("utf-8"), hashlib.sha256).hexdigest()


def title_digest(key_id, title):
    """Keyed fingerprint of a title: the clause scheme, applied to the heading."""
    return keyed_digest(KEYS[key_id], normalise(title))


def load_key(path):
    """Read a key file and return (key_id, key bytes). Never prints the key."""
    try:
        if os.name == "posix" and os.stat(path).st_mode & 0o077:
            fail("%s: key file is readable by group or others; chmod 600 it" % path)
        with open(path, "rb") as handle:
            raw = handle.read(4096)
    except OSError as error:
        fail("%s: %s" % (path, error.strerror or "cannot read key file"))
    try:
        key = bytes.fromhex(raw.decode("ascii").strip())
    except ValueError:
        key = b""
    if len(key) < 32:
        fail(
            "%s: not a key file. It must hold at least 32 random bytes as hex "
            "(openssl rand -hex 32)." % path
        )
    return hmac.new(key, KEY_ID_MESSAGE, hashlib.sha256).hexdigest()[:8], key


def cmd_stdin(args):
    """--text and --title: fingerprint what standard input holds, never print it."""
    mode = "--title" if args.title else "--text"
    try:
        text = sys.stdin.buffer.read().decode("utf-8")  # strict, whatever the locale
    except UnicodeDecodeError as error:
        fail("%s: standard input is not valid UTF-8 (at byte %d). Convert the text "
             "to UTF-8 first; the encoding is not guessed." % (mode, error.start))
    if text.startswith("\ufeff"):
        sys.stderr.write(
            "clause-hash: warning: the input starts with a byte order mark (U+FEFF), "
            "which is not whitespace and is part of this fingerprint. Remove it "
            "unless the source has it.\n"
        )
    text = normalise(text)
    if not text:
        fail("%s: no text on standard input" % mode)
    for key_id, key in KEYS.items():  # at most one
        print("\t".join((keyed_digest(key, text), "hmac-sha256", key_id)))
        return 0
    print(hashlib.sha256(text.encode("utf-8")).hexdigest())
    return 0


def cmd_list(args, style):
    if len(KEYS) > 1:
        fail("listing takes one --key-file; --register can take several")
    for clause in read_clauses(args.docx[0], style):
        cells = [clause.number, clause.title, clause.level, clause.sha256]
        for key_id in KEYS:  # keyed: the plain fingerprint is not printed at all
            cells[3:] = [clause.keyed[key_id], "hmac-sha256", key_id,
                         title_digest(key_id, clause.title)]
            if args.boundary == "outside":  # the title column stays, empty
                cells[1] = ""
        print("\t".join(cells))
    return 0


def cmd_diff(args, style):
    old_path, new_path = args.docx
    old_label = args.old_label or label_for(old_path)
    new_label = args.new_label or label_for(new_path)
    old = read_clauses(old_path, style)
    new = read_clauses(new_path, style)
    # A key says the source is marked: titles are matched by their keyed
    # fingerprint, as --register matches them from a register that holds no
    # titles, and outside the boundary none is printed.
    key_id = next(iter(KEYS), None)
    withhold = key_id is not None and args.boundary == "outside"
    if key_id is not None:
        for clause in old + new:
            clause.tkey = title_digest(key_id, clause.title)

    def named(clause):
        return "" if withhold else " (%s)" % clause.title

    def status_row(clause, status):
        return (clause.number, status) if withhold else (clause.number, clause.title, status)

    new_by_number = {clause.number: clause for clause in new}
    old_numbers = {clause.number for clause in old}

    rows, lines, targets = [], [], set()
    for clause in old:
        there = new_by_number.get(clause.number)
        if there is not None and there.sha256 == clause.sha256:
            rows.append(status_row(clause, "same"))
            continue
        rows.append(status_row(clause, "CHANGED" if there else "absent"))
        if there is not None and there.tkey == clause.tkey:
            lines.append(
                "%s %s%s keeps its number in %s; text changed%s"
                % (old_label, clause.number, named(clause), new_label, level_note(clause, there))
            )
            continue
        moved = find_moved(clause, new)
        if moved:
            target, text = moved
            targets.add(target.number)
            lines.append(
                "%s %s -> %s %s%s; text %s%s"
                % (old_label, clause.number, new_label, target.number, named(target),
                   text, level_note(clause, target))
            )
        else:
            lines.append(
                "%s %s%s deleted in %s, or reworded and retitled: look for it"
                % (old_label, clause.number, named(clause), new_label)
            )
        if there is not None:
            lines.append(
                "%s %s is a different clause%s" % (new_label, there.number, named(there))
            )
    for clause in new:
        if clause.number not in old_numbers and clause.number not in targets:
            lines.append("%s %s%s is new" % (new_label, clause.number, named(clause)))

    table(rows)
    print()
    for line in lines:
        print(line)
    if not lines:
        print("No clause moved, changed, or was added or deleted.")
    return 0


def read_register(path, document):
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
    for column in ("clause", "text_sha256"):
        if column not in header:
            fail("%s: no '%s' column (the register is tab-separated)" % (path, column))
    rows = []
    for line in lines[1:]:
        cells = [cell.strip() for cell in line.split("\t")]
        row = dict(zip(header, cells + [""] * (len(header) - len(cells))))
        if document is None or row.get("document") == document:
            rows.append(row)
    if not rows:
        fail("%s: no rows%s" % (path, " for document %s" % document if document else ""))
    return rows


def cmd_register(args, style):
    rows = read_register(args.register, args.document)
    clauses = read_clauses(args.docx[0], style)
    outside = args.boundary == "outside"
    views = {}  # (text key_id, title key_id), '' = plain -> clauses compared that way

    def view(text_key, title_key):
        if (text_key, title_key) not in views:
            twins = views[(text_key, title_key)] = []
            for clause in clauses:
                twin = Clause(clause.number, clause.title)
                twin.sha256 = clause.keyed[text_key] if text_key else clause.sha256
                if title_key:
                    twin.tkey = title_digest(title_key, clause.title)
                twins.append(twin)
        return views[(text_key, title_key)]

    def bad_row(number, message):
        fail("%s: clause %s: %s" % (args.register, number, message))

    out, drift, missing, unkeyed, leaked, untitled = [], False, [], [], [], []
    for row in rows:
        number, want = row["clause"], row["text_sha256"].lower()
        title, label = row.get("title", ""), row.get("label", "")
        title_hmac = row.get("title_hmac", "").lower()
        # A register written before the scheme column existed is all plain.
        scheme = row.get("scheme", "").lower() or "sha256"
        key_id = row.get("key_id", "").lower()
        marked = row.get("marking", "").lower() not in ("", "public")
        withheld = marked and outside  # this row's title may not be stored or printed
        notes = []
        if scheme not in SCHEMES:
            bad_row(number, "unknown scheme '%s' (use %s)" % (scheme, " or ".join(SCHEMES)))
        if scheme == "sha256" and key_id and not title_hmac:
            bad_row(number, "a sha256 row has a key_id")
        if scheme == "hmac-sha256" and not key_id:
            bad_row(number, "an hmac-sha256 row has no key_id")
        if title_hmac and not key_id:
            bad_row(number, "a title_hmac has no key_id")
        # A register written before the label column existed is accepted for
        # rows that may still show a title; a row with nothing to read is not.
        if not label and ("label" in row or not title):
            bad_row(number, "no label; every row carries the project's own label")
        if withheld and title:
            leaked.append(number)
        if withheld and not title and not title_hmac:
            untitled.append(number)
        if title and title_hmac and key_id in KEYS and title_digest(key_id, title) != title_hmac:
            bad_row(number, "title_hmac is not the fingerprint of the title in the same row")
        name = label or ("-" if withheld else title)
        if not want:
            out.append((number, name, "pending", ""))
            continue
        if (scheme == "hmac-sha256" or title_hmac) and key_id not in KEYS:
            missing.append(key_id)
            out.append((number, name, "no-key", "needs key %s" % key_id))
            continue
        if scheme == "sha256" and marked:
            unkeyed.append(number)
        compared = view(key_id if scheme == "hmac-sha256" else "", key_id if title_hmac else "")
        here = {clause.number: clause for clause in compared}.get(number)
        was = Clause(number, title)
        was.sha256 = want
        if title_hmac:
            was.tkey = title_hmac
        elif not title:
            was.tkey = None
        if here is not None and here.sha256 == want:
            status = "same"
        else:
            status = "CHANGED" if here is not None else "absent"
            drift = True
            moved = find_moved(was, compared)
            if moved:
                shown = "" if withheld else " (%s)" % moved[0].title
                notes.append("now %s%s, text %s" % (moved[0].number, shown, moved[1]))
        # With no title to read, say what the title would have told a reader:
        # whether this number still holds the clause that was registered.
        if title_hmac and here is not None:
            if here.tkey != title_hmac:
                drift = True
                notes.insert(0, "title differs")
            elif status == "CHANGED":
                notes.insert(0, "title same")
        out.append((number, name, status, "; ".join(notes)))
    table(out)
    if unkeyed:
        sys.stderr.write(
            "clause-hash: warning: %d row(s) from a marked source carry a plain sha256 "
            "fingerprint, which can confirm a guess at a short clause: %s. "
            "Re-fingerprint them with --key-file.\n" % (len(unkeyed), ", ".join(unkeyed))
        )
    if untitled:
        sys.stderr.write(
            "clause-hash: warning: %d row(s) from a marked source have no title_hmac, "
            "so a clause that moved and was reworded cannot be found: %s. "
            "--key-file prints the title_hmac.\n" % (len(untitled), ", ".join(untitled))
        )
    if leaked:
        sys.stderr.write(
            "clause-hash: %d row(s) from a marked source carry a verbatim title outside "
            "the boundary: %s. A heading is source text. Empty the title and keep the "
            "label and title_hmac, or pass --boundary inside if this copy of the "
            "register is kept with the document.\n" % (len(leaked), ", ".join(leaked))
        )
    if missing:
        have = ", ".join(sorted(KEYS)) or "none"
        sys.stderr.write(
            "clause-hash: %d keyed row(s) not checked: no key file for key_id %s "
            "(given: %s). Pass --key-file with the key held alongside the "
            "controlled copy; a wrong key is not changed text.\n"
            % (len(missing), ", ".join(sorted(set(missing))), have)
        )
    if missing or leaked:
        return 2
    return 1 if drift else 0


def main():
    parser = argparse.ArgumentParser(
        description="Fingerprint the clauses of a .docx and diff them between revisions.",
        epilog="See templates/requirements-source-register.md for the pattern.",
    )
    parser.add_argument("docx", nargs="*",
                        help="one .docx, or OLD NEW with --diff; none with --text or --title")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--diff", action="store_true",
                      help="compare OLD.docx with NEW.docx and print the renumbering map")
    mode.add_argument("--register", metavar="TSV",
                      help="re-hash the rows of a register against the document")
    mode.add_argument("--text", action="store_true",
                      help="fingerprint one clause read from standard input (UTF-8), "
                           "normalised exactly as a .docx clause is; with --key-file, "
                           "the keyed fingerprint, scheme and key_id")
    mode.add_argument("--title", action="store_true",
                      help="with one --key-file: the title_hmac of one heading read "
                           "from standard input")
    parser.add_argument("--document", metavar="ID",
                        help="with --register: only rows whose document column is ID")
    parser.add_argument("--old-label", help="with --diff: name for OLD, e.g. 'Rev C'")
    parser.add_argument("--new-label", help="with --diff: name for NEW, e.g. 'Rev D'")
    parser.add_argument("--heading-style", metavar="REGEX", default="^heading",
                        help="paragraph style ids that mark a heading, case-insensitive "
                             "(default: %(default)s; '' = any paragraph that begins "
                             "with a clause number)")
    parser.add_argument("--key-file", metavar="PATH", action="append", default=[],
                        help="fingerprint with HMAC-SHA-256 under the key in PATH (hex, "
                             "from 'openssl rand -hex 32'); repeat with --register when "
                             "rows use different keys; with --diff, match titles by "
                             "their keyed fingerprint. A key is never taken as an argument")
    parser.add_argument("--boundary", choices=("inside", "outside"), default="outside",
                        help="where the output and the register live: outside the "
                             "controlled boundary (default) no title of a marked source "
                             "is printed or accepted; inside, titles are kept")
    parser.add_argument("--key-id", metavar="ID",
                        help="with one --key-file: the key_id that key must have, so "
                             "the wrong key stops the run")
    args = parser.parse_args()

    stdin_mode = "--text" if args.text else "--title" if args.title else None
    if stdin_mode:
        if args.docx:
            parser.error("%s reads one clause from standard input and takes no .docx"
                         % stdin_mode)
        for option, given in (
            ("--document", args.document),
            ("--old-label", args.old_label),
            ("--new-label", args.new_label),
            ("--heading-style", args.heading_style != parser.get_default("heading_style")),
        ):
            if given:
                parser.error("%s does not go with %s" % (option, stdin_mode))
        if len(args.key_file) > 1:
            parser.error("%s takes one --key-file" % stdin_mode)
        if args.title and not args.key_file:
            parser.error("--title needs --key-file: a title never gets a plain fingerprint")
    elif len(args.docx) != (2 if args.diff else 1):
        parser.error("--diff takes OLD.docx NEW.docx; the other modes take one .docx")
    try:
        style = re.compile(args.heading_style, re.IGNORECASE)
    except re.error as error:
        parser.error("--heading-style: %s" % error)

    if args.diff and len(args.key_file) > 1:
        parser.error("--diff takes one --key-file: both revisions are one source")
    if args.key_id and len(args.key_file) != 1:
        parser.error("--key-id goes with exactly one --key-file")
    for path in args.key_file:
        key_id, key = load_key(path)
        KEYS[key_id] = key
    if args.key_id and args.key_id.lower() not in KEYS:
        fail("%s has key_id %s, not %s: wrong key file"
             % (args.key_file[0], next(iter(KEYS)), args.key_id))

    global WITHHOLD_TITLES
    WITHHOLD_TITLES = bool(KEYS) and args.boundary == "outside"

    if stdin_mode:
        return cmd_stdin(args)
    if args.diff:
        return cmd_diff(args, style)
    if args.register:
        return cmd_register(args, style)
    return cmd_list(args, style)


if __name__ == "__main__":
    sys.exit(main())
