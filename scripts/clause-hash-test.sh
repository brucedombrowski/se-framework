#!/usr/bin/env bash
# Tests for scripts/clause-hash.py. Builds synthetic .docx files in a temp
# directory and checks the fingerprints, the diff and the register re-hash.
#
# The fixture is EX-IRD-100, the invented document in the worked example of
# templates/requirements-source-register.md, so the expected fingerprints are
# the ones that template publishes: the script and the template's
# clause_sha256 shell function have to agree. Nothing here comes from a real
# document, and the HMAC test keys are generated at run time and never
# committed. The .docx files encode the shapes that break extraction (text
# split across runs, a body in a table cell, a tracked deletion, a body
# paragraph that begins with a clause number), not samples of anything.
#
# Each revision is built twice from the same body paragraphs: once with the
# clause numbers typed in the headings, once with Word's automatic numbering
# (word/styles.xml + word/numbering.xml, no number in any heading). The two
# have to list the same clauses with the same fingerprints.
#
# Usage:  scripts/clause-hash-test.sh        (exit 0 = all passed)

set -uo pipefail

tool="$(cd "$(dirname "$0")" && pwd)/clause-hash.py"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work" || exit 2

fails=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fails=$((fails + 1)); }
# expect <description> <expected exit> <command...>; output kept in out.txt
expect() {
  local desc="$1" want="$2" got; shift 2
  "$@" >out.txt 2>&1; got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc"; else bad "$desc (exit $got, wanted $want)"; cat out.txt; fi
}
has()   { if grep -qF -- "$2" out.txt; then ok "$1"; else bad "$1 (missing: $2)"; cat out.txt; fi; }
lacks() { if grep -qF -- "$2" out.txt; then bad "$1 (unexpected: $2)"; else ok "$1"; fi; }
# row <description> <clause> <title> <level> <sha256>: an exact listing line
row()   { has "$1" "$(printf '%s\t%s\t%s\t%s' "$2" "$3" "$4" "$5")"; }

# Fingerprints published in templates/requirements-source-register.md.
H_412=0d7d07be6305bfefc31e396a466c5c27dffe0c196b8134a1b08deaf4b38d120a
H_426C=8903e11d7d2e6b067c12543c8178d6143d1ba7a12f13c08820a0304298958c5b
H_428C=5780c4db77c43d90d96e8a621ba87fc2779db0239bce3ddf97d866d0520614fd
H_426D=a08e79c8113e93952b8af166da01eba9b53589268c841ad1dd58425754c4267c
H_4311D=4458d42612ce453756a0280c0b51d7c16d9cf04b4b1ccd3ed8f76e20823a0282

# --- fixtures ---------------------------------------------------------------
python3 - <<'PY' || exit 2
import zipfile

W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
MC = "http://schemas.openxmlformats.org/markup-compatibility/2006"
TYPES = ('<?xml version="1.0" encoding="UTF-8"?>'
         '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
         '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
         '<Default Extension="xml" ContentType="application/xml"/>'
         '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
         '</Types>')
RELS = ('<?xml version="1.0" encoding="UTF-8"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>')

def r(text):                       # one run
    return '<w:r><w:t xml:space="preserve">%s</w:t></w:r>' % text
def p(*runs, style=None, num=''):  # one paragraph from runs (or raw XML)
    ppr = ('<w:pStyle w:val="%s"/>' % style if style else '') + num
    return '<w:p>%s%s</w:p>' % ('<w:pPr>%s</w:pPr>' % ppr if ppr else '', ''.join(runs))
def h(level, text):                # heading with the number typed in the text
    return p(r(text), style='Heading%d' % level)
def cell(*paragraphs):
    return '<w:tbl><w:tr><w:tc>%s</w:tc></w:tr></w:tbl>' % ''.join(paragraphs)
def part(tag, *children):          # a whole XML part with root element w:<tag>
    return ('<?xml version="1.0" encoding="UTF-8"?><w:%s xmlns:w="%s" xmlns:mc="%s">%s</w:%s>'
            % (tag, W, MC, ''.join(children), tag))
def docx(name, *body, styles=None, numbering=None):
    with zipfile.ZipFile(name, 'w', zipfile.ZIP_DEFLATED) as z:
        z.writestr('[Content_Types].xml', TYPES)
        z.writestr('_rels/.rels', RELS)
        z.writestr('word/document.xml', part('document', '<w:body>%s</w:body>' % ''.join(body)))
        if styles:
            z.writestr('word/styles.xml', part('styles', *styles))
        if numbering:
            z.writestr('word/numbering.xml', part('numbering', *numbering))

# Automatic numbering: the pieces of word/styles.xml and word/numbering.xml.
def numpr(num_id=None, ilvl=None): # w:numPr, on a paragraph or in a style
    return '<w:numPr>%s%s</w:numPr>' % (
        '<w:ilvl w:val="%d"/>' % ilvl if ilvl is not None else '',
        '<w:numId w:val="%d"/>' % num_id if num_id is not None else '')
def style(style_id, num='', based=None):
    return '<w:style w:type="paragraph" w:styleId="%s">%s<w:pPr>%s</w:pPr></w:style>' % (
        style_id, '<w:basedOn w:val="%s"/>' % based if based else '', num)
def lvl(ilvl, text, fmt='decimal', start=1, link=None, extra=''):
    return ('<w:lvl w:ilvl="%d"><w:start w:val="%d"/><w:numFmt w:val="%s"/>%s%s<w:lvlText w:val="%s"/></w:lvl>'
            % (ilvl, start, fmt, '<w:pStyle w:val="%s"/>' % link if link else '', extra, text))
def abstract(abstract_id, *levels):
    return '<w:abstractNum w:abstractNumId="%d">%s</w:abstractNum>' % (abstract_id, ''.join(levels))
def num(num_id, abstract_id, *overrides):
    return '<w:num w:numId="%d"><w:abstractNumId w:val="%d"/>%s</w:num>' % (
        num_id, abstract_id, ''.join(overrides))
def start_override(ilvl, value):
    return '<w:lvlOverride w:ilvl="%d"><w:startOverride w:val="%d"/></w:lvlOverride>' % (ilvl, value)
def a(level, text, style=None, num=''):  # heading with no number in its text
    return p(r(text), style=style or 'Heading%d' % level, num=num)
DECIMAL = (lvl(0, '%1'), lvl(1, '%1.%2'), lvl(2, '%1.%2.%3'), lvl(3, '%1.%2.%3.%4'))
# Styles that carry the list and the level themselves; one style inherits both.
STYLES = [style('Heading%d' % (i + 1), numpr(1, i)) for i in range(4)]
STYLES.append(style('Heading3Tight', based='Heading3'))

DELETED = '<w:del w:id="1" w:author="Sample Author"><w:r><w:delText>not </w:delText></w:r></w:del>'
INSERTED = '<w:ins w:id="2" w:author="Sample Author">%s</w:ins>'
WINDOW = (p(r('Windows are assigned by the host before integration.')),
          # a body paragraph that begins with a clause number is not a heading
          p(r('4.2.2 windows are fixed for the mission.')))

# Clause bodies, shared by the typed and the automatic build of each revision.
# Rev C 4.1.2: one sentence split across runs, as Word does after any edit
C_412 = (p(r('The payload shall complete its power-on '), r('sequence within 30'),
           r(' seconds of bus power being applied.')),)
# Rev C 4.2.6: a tracked deletion ("should not limit") and two paragraphs
C_426 = (p(r('The payload should '), DELETED, r('limit relay link transmissions to its assigned window.')),
         p(r('See 4.2.2 for'), '<w:r><w:tab/></w:r>', r('window assignment.')))
# Rev C 4.2.8: the body sits in a table cell
C_428 = (cell(p(r('The payload shall terminate the legacy bus with a 120 ohm resistor.'))),)
C_HISTORY = (p(r('Rev C issued for the sample programme.')),)
# Rev D 4.1.2: same words as Rev C, wrapped differently: line break, doubled
# spaces, and a text box whose fallback rendering repeats the content
D_412 = (p(r('The payload shall complete its  power-on sequence'), '<w:r><w:br/></w:r>',
           r('within 30 seconds   of bus'),
           '<w:r><mc:AlternateContent><mc:Choice Requires="wps"><w:t xml:space="preserve"> power being</w:t></mc:Choice>'
           '<mc:Fallback><w:t> power being</w:t></mc:Fallback></mc:AlternateContent></w:r>',
           r(' applied. ')),)
D_426 = (p(r('The payload shall report thermal sensor readings at least once every 10 seconds.')),)
# Rev D 4.3.1.1: a tracked insertion is part of the text as it now reads
D_4311 = (p(r('The payload '), INSERTED % r('shall'), r(' limit relay link transmissions to its assigned window. '
            'See 4.3.1 for window assignment.')),)
D_443 = (p(r('The payload shall annunciate a detected fault within 2 seconds.')),)

docx('EX-IRD-100-C.docx',
     h(1, '4 Interface Requirements'),
     h(2, '4.1 Power'),
     h(3, '4.1.2 Power-On Sequence'), *C_412,
     h(2, '4.2 Communication'),
     h(3, '4.2.2 Window Assignment'), *WINDOW,
     h(3, '4.2.6 Relay Link Communication'), *C_426,
     h(3, '4.2.8 Legacy Bus Termination'), *C_428,
     # an unnumbered heading ends the clause before it
     h(1, 'Revision History'), *C_HISTORY)

docx('EX-IRD-100-D.docx',
     h(1, '4 Interface Requirements'),
     h(2, '4.1 Power'),
     h(3, '4.1.2 Power-On Sequence'), *D_412,
     h(2, '4.2 Communication'),
     h(3, '4.2.6 Thermal Sensor Polling'), *D_426,
     h(2, '4.3 Relay Link'),
     h(3, '4.3.1 Window Assignment'), *WINDOW,
     h(4, '4.3.1.1 Relay Link Communication'), *D_4311,
     h(2, '4.4 Faults'),
     h(3, '4.4.3 Fault Annunciation'), *D_443)

# --- the same two revisions, numbered by Word -------------------------------
# No heading holds its number. The headings a real document has between the
# cited clauses are there as "Reserved": they have no body, so they are not
# clauses, but each one moves the counter.
RESERVED = a(3, 'Reserved')

# Rev C: the heading styles carry list 1 and their level (STYLES). Chapters 1
# to 3 come first, so the chapter counts up to 4. The window paragraphs are a
# lettered list of their own: a list number is not part of the body text, and
# a list that is not the headings' list does not move their counters.
def rev_c_auto(*inserted):
    lettered = [p(r(text), num=numpr(2, 0)) for text in
                ('Windows are assigned by the host before integration.',
                 '4.2.2 windows are fixed for the mission.')]
    return (a(1, 'Scope'), a(1, 'Applicable Documents'), a(1, 'Definitions'),
            a(1, 'Interface Requirements'),
            a(2, 'Power'),
            RESERVED,
            # a style based on Heading 3 inherits its numbering
            a(3, 'Power-On Sequence', style='Heading3Tight'), *C_412,
            a(2, 'Communication'),
            RESERVED, *inserted,
            a(3, 'Window Assignment'), *lettered,
            RESERVED, RESERVED, RESERVED,
            a(3, 'Relay Link Communication'), *C_426,
            RESERVED,
            a(3, 'Legacy Bus Termination'), *C_428,
            # numId 0 on the paragraph switches the style's numbering off
            a(1, 'Revision History', num=numpr(0)), *C_HISTORY)
NUMBERING_C = (abstract(0, *DECIMAL),
               abstract(1, lvl(0, '%1)', fmt='lowerLetter')),
               num(1, 0), num(2, 1))
docx('EX-IRD-100-C-auto.docx', *rev_c_auto(), styles=STYLES, numbering=NUMBERING_C)
# Rev C with one clause inserted: every later clause of 4.2 moves down one.
docx('EX-IRD-100-C1-auto.docx',
     *rev_c_auto(a(3, 'Link Budget'), p(r('The payload shall hold 3 dB of link margin.'))),
     styles=STYLES, numbering=NUMBERING_C)

# Rev D: the shape Word itself writes. The styles name only the list; the list
# links each level to a style (w:pStyle). The labels end in a full stop, the
# chapter starts at 4 through a w:startOverride, and some headings carry their
# numbering on the paragraph instead of the style.
DIRECT = a(3, 'Reserved', num=numpr(5, 2))
docx('EX-IRD-100-D-auto.docx',
     a(1, 'Interface Requirements'),
     a(2, 'Power'),
     RESERVED,
     a(3, 'Power-On Sequence'), *D_412,
     a(2, 'Communication'),
     RESERVED, DIRECT, RESERVED, DIRECT, RESERVED,
     a(3, 'Thermal Sensor Polling'), *D_426,
     a(2, 'Relay Link'),
     a(3, 'Window Assignment'), *WINDOW,
     a(4, 'Relay Link Communication'), *D_4311,
     a(2, 'Faults'),
     DIRECT, RESERVED,
     a(3, 'Fault Annunciation'), *D_443,
     styles=[style('Heading%d' % i, numpr(5)) for i in (1, 2, 3, 4)],
     numbering=(abstract(3, *(lvl(i, '.'.join('%%%d' % (n + 1) for n in range(i + 1)) + '.',
                                  link='Heading%d' % (i + 1)) for i in range(4))),
                num(5, 3, start_override(0, 4))))

# Automatic and typed numbers in one document. A title may begin with a
# number; a second instance of the list restarts the chapter at 7 and the
# first instance then carries on from it; an annex heading with the numbering
# switched off has its number typed.
docx('auto-mixed.docx',
     a(1, 'Power'),
     a(2, '28 V Power Bus'), p(r('The payload shall accept 28 V.')),
     a(1, 'Restarted Chapter', num=numpr(3)),
     a(2, 'First'), p(r('The payload shall be first.')),
     a(1, 'Next Chapter'),
     a(2, 'Second'), p(r('The payload shall be second.')),
     a(2, 'A.1 Typed Annex Clause', num=numpr(0)), p(r('The payload may be typed.')),
     styles=STYLES, numbering=(abstract(0, *DECIMAL), num(1, 0), num(3, 0, start_override(0, 7))))

# Legal numbering (w:isLgl): level 2 prints the roman chapter as a decimal.
docx('auto-legal.docx',
     a(1, 'Article'), a(2, 'Legal Clause'), p(r('The payload shall comply.')),
     styles=STYLES,
     numbering=(abstract(0, lvl(0, '%1', fmt='upperRoman'), lvl(1, '%1.%2', extra='<w:isLgl/>')),
                num(1, 0)))

# Numbering the script must refuse rather than guess.
def refused(name, *levels, body=None, definition=None):
    docx(name, *(body or (a(1, 'Chapter'), a(2, 'Clause'), p(r('The payload shall comply.')))),
         styles=STYLES, numbering=(definition or abstract(0, *levels), num(1, 0)))
refused('auto-roman.docx', lvl(0, '%1.', fmt='upperRoman'), lvl(1, '%1.%2'))
refused('auto-letter.docx', lvl(0, '%1'), lvl(1, '%1.%2', fmt='upperLetter'))
refused('auto-prefix.docx', lvl(0, 'Section %1'), lvl(1, '%1.%2'))
refused('auto-restart.docx', lvl(0, '%1'), lvl(1, '%1.%2', extra='<w:lvlRestart w:val="0"/>'))
refused('auto-orphan.docx', *DECIMAL, body=(a(2, 'Clause'), p(r('The payload shall comply.'))))
refused('auto-linked.docx',
        definition='<w:abstractNum w:abstractNumId="0"><w:numStyleLink w:val="Outline"/></w:abstractNum>')

# Headings with no number at all: none typed, and no list to compute one from.
docx('auto-numbered.docx',
     h(1, 'Interface Requirements'), h(2, 'Power-On Sequence'),
     p(r('The payload shall complete its power-on sequence.')))

# No heading styles at all: every paragraph is body text to Word.
docx('unstyled.docx',
     p(r('4.1.2 Power-On Sequence')),
     p(r('The payload shall complete its power-on sequence within 30 seconds of bus power being applied.')))

# A tracked move: Word keeps the moved sentence at its old place (w:moveFrom)
# and at its new one (w:moveTo). Read as it now stands, this is Rev C 4.1.2.
MOVED_FROM = '<w:moveFrom w:id="3" w:author="Sample Author">%s</w:moveFrom>'
MOVED_TO = '<w:moveTo w:id="4" w:author="Sample Author">%s</w:moveTo>'
docx('moved.docx',
     h(1, '4.1.2 Power-On Sequence'),
     p(MOVED_FROM % r('sequence within 30 seconds of bus power being applied. '),
       r('The payload shall complete its power-on '),
       MOVED_TO % r('sequence within 30 seconds of bus power being applied.')))

# Characters Word stores as elements (J-02 of the 2026-11-22 script review).
# A non-breaking hyphen is part of the text; an optional hyphen is not; one
# inside a tracked deletion is gone with the deletion.
NBH, SOFT = '<w:r><w:noBreakHyphen/></w:r>', '<w:r><w:softHyphen/></w:r>'
SYM = '<w:r><w:sym w:font="Symbol" w:char="F0B0"/></w:r>'
GONE = '<w:del w:id="5" w:author="Sample Author"><w:r><w:delText>1</w:delText>%s</w:r></w:del>'
docx('hyphen.docx',
     h(1, '4.1.2 Loop Current'),
     p(r('The sensor shall output 4'), NBH, r('20 mA of loop cur'), SOFT, r('rent'),
       GONE % '<w:noBreakHyphen/>', r('.')))
# A symbol stored as w:sym: refused inside a clause or its heading, ignored
# in front matter and inside a tracked deletion.
docx('sym-body.docx',
     p(r('Front matter '), SYM),
     h(1, '4.1.2 Power-On Sequence'), p(r('The payload shall start.')),
     h(1, '4.1.3 Operating Range'), p(r('The payload shall operate up to 40 '), SYM, r('C.')))
docx('sym-heading.docx',
     h(1, '4.1.3 Operating Range '), p(r('The payload shall operate.')),
     p('<w:r><w:t>4.1.4 Limit </w:t><w:sym w:font="Symbol" w:char="F0B0"/></w:r>', style='Heading1'),
     p(r('The payload shall stop.')))
docx('sym-harmless.docx',
     p(r('Front matter '), SYM),
     h(1, '4.1.2 Power-On Sequence'),
     p(r('The payload shall start'), GONE % '<w:sym w:font="Symbol" w:char="F0B0"/>', r('.')))

# The same clause number twice.
docx('duplicate.docx',
     h(1, '4.1.2 Power-On Sequence'), p(r('The payload shall start.')),
     h(1, '4.1.2 Power-On Sequence'), p(r('The payload may start.')))
PY

# The register from the template's worked example, read against Rev C, with
# the fingerprints stored in full. 4.4.3 is known only from a screenshot.
{
  printf '# in force: EX-IRD-100 Rev C, confirmed 2026-01-15\n'
  printf 'document\trevision\tclause\ttitle\tlevel\ttext_sha256\tread_from\tmarking\trequirements\n'
  printf 'EX-IRD-100\tC\t4.1.2\tPower-On Sequence\tshall\t%s\tlibrary copy, .docx\tpublic\tREQ-1.1\n' "$H_412"
  printf 'EX-IRD-100\tC\t4.2.6\tRelay Link Communication\tshould\t%s\tlibrary copy, .docx\tpublic\tREQ-2.3\n' "$H_426C"
  printf 'EX-IRD-100\tC\t4.2.8\tLegacy Bus Termination\tshall\t%s\tlibrary copy, .docx\tpublic\tREQ-3.1\n' "$H_428C"
  printf 'EX-IRD-100\tD\t4.4.3\tFault Annunciation\tshall\t\t%s\tpublic\tREQ-4.2\n' "reviewer's screenshot"
  printf 'EX-OTHER-200\tA\t9.9.9\tUnrelated Clause\tshall\t%s\tlibrary copy, .docx\tpublic\tREQ-9.9\n' "$H_412"
} >register.tsv

# --- tests ------------------------------------------------------------------
echo "# fingerprints match the ones the template publishes"
expect "lists Rev C" 0 "$tool" EX-IRD-100-C.docx
row "4.1.2: text split across runs"            4.1.2 "Power-On Sequence"        shall  "$H_412"
row "4.2.6: tracked deletion left out, tab and paragraph break are whitespace" \
                                                4.2.6 "Relay Link Communication" should "$H_426C"
row "4.2.8: body in a table cell, ended by an unnumbered heading" \
                                                4.2.8 "Legacy Bus Termination"   shall  "$H_428C"
has "a body paragraph beginning with a number stays in its clause" "4.2.2	Window Assignment	-	"
if [ "$(wc -l <out.txt | tr -d ' ')" = 4 ]; then ok "headings with no body of their own are not clauses"
else bad "expected 4 clauses"; cat out.txt; fi
expect "lists Rev D" 0 "$tool" EX-IRD-100-D.docx
row "4.1.2: re-wrapped text has the same fingerprint, fallback content not doubled" \
                                                4.1.2 "Power-On Sequence"        shall  "$H_412"
row "4.2.6 in Rev D"                           4.2.6 "Thermal Sensor Polling"   shall  "$H_426D"
row "4.3.1.1: tracked insertion kept"          4.3.1.1 "Relay Link Communication" shall "$H_4311D"

expect "lists a document with a tracked move" 0 "$tool" moved.docx
row "moved text is hashed once, at its new place" 4.1.2 "Power-On Sequence" shall "$H_412"

echo "# agrees with the template's clause_sha256 shell function"
clause_sha256() {
  tr -s '[:space:]' ' ' | sed -e 's/^ //' -e 's/ $//' | tr -d '\n' \
    | shasum -a 256 | cut -d' ' -f1
}
if command -v shasum >/dev/null 2>&1; then
  got="$(printf 'The payload shall annunciate a detected\n  fault within 2 seconds.\n' | clause_sha256)"
  "$tool" EX-IRD-100-D.docx >out.txt 2>&1
  row "4.4.3 hashes the same both ways" 4.4.3 "Fault Annunciation" shall "$got"
else
  echo "skip - shasum not installed"
fi

echo "# automatic numbering: the same clauses and fingerprints as the typed documents"
# identical <description> <file>: out.txt is byte-for-byte that earlier output
identical() { if cmp -s "$2" out.txt; then ok "$1"; else bad "$1"; diff "$2" out.txt; fi; }
"$tool" EX-IRD-100-C.docx >typed-c.txt 2>&1
"$tool" EX-IRD-100-D.docx >typed-d.txt 2>&1
expect "lists auto-numbered Rev C" 0 "$tool" EX-IRD-100-C-auto.docx
row "4.1.2 counted from the styles, through a style based on Heading 3" \
                                                4.1.2 "Power-On Sequence"        shall  "$H_412"
row "4.2.6 after three headings with no body"  4.2.6 "Relay Link Communication" should "$H_426C"
row "4.2.8"                                    4.2.8 "Legacy Bus Termination"   shall  "$H_428C"
identical "Rev C lists exactly as the typed document does (a lettered list in a body changes nothing)" typed-c.txt
expect "lists auto-numbered Rev D" 0 "$tool" EX-IRD-100-D-auto.docx
row "4.3.1.1: four levels, start override, levels linked by the list" \
                                                4.3.1.1 "Relay Link Communication" shall "$H_4311D"
identical "Rev D lists exactly as the typed document does" typed-d.txt

echo "# automatic numbering: --diff and --register"
"$tool" --diff --old-label "Rev C" --new-label "Rev D" EX-IRD-100-C.docx EX-IRD-100-D.docx >typed-diff.txt 2>&1
expect "diffs auto-numbered Rev C against Rev D" 0 "$tool" --diff --old-label "Rev C" --new-label "Rev D" \
  EX-IRD-100-C-auto.docx EX-IRD-100-D-auto.docx
has "the renumbering map follows the computed numbers" \
  "Rev C 4.2.6 -> Rev D 4.3.1.1 (Relay Link Communication); text changed; level should -> shall"
identical "the diff is the typed documents' diff" typed-diff.txt
expect "typed Rev C against auto-numbered Rev C" 0 "$tool" --diff EX-IRD-100-C.docx EX-IRD-100-C-auto.docx
has "nothing moved between the two builds" "No clause moved"
expect "a clause inserted into an auto-numbered document" 0 "$tool" --diff --old-label "Rev C" \
  --new-label "Rev C1" EX-IRD-100-C-auto.docx EX-IRD-100-C1-auto.docx
cat out.txt
has "the clause before the insertion is same"  "4.1.2  Power-On Sequence         same"
has "its old number now holds the new clause"  "Rev C1 4.2.2 is a different clause (Link Budget)"
has "the next clause moved down one"           "Rev C 4.2.2 -> Rev C1 4.2.3 (Window Assignment); text same"
has "and so did every later one"               "Rev C 4.2.6 -> Rev C1 4.2.7 (Relay Link Communication); text same"
has "to the end of the subclause"              "Rev C 4.2.8 -> Rev C1 4.2.9 (Legacy Bus Termination); text same"
lacks "the inserted clause is not reported twice" "is new"
expect "register against auto-numbered Rev C exits 0" 0 \
  "$tool" --register register.tsv --document EX-IRD-100 EX-IRD-100-C-auto.docx
expect "register against auto-numbered Rev D exits 1" 1 \
  "$tool" --register register.tsv --document EX-IRD-100 EX-IRD-100-D-auto.docx
has "CHANGED, with where the title went" \
  "4.2.6  Relay Link Communication  CHANGED  now 4.3.1.1 (Relay Link Communication), text changed"

echo "# automatic numbering: mixed documents"
expect "lists a document with automatic and typed numbers" 0 "$tool" auto-mixed.docx
has "a title that begins with a number keeps it"  "1.1	28 V Power Bus	shall	"
has "a start override restarts the chapter"       "7.1	First	shall	"
has "the first list instance carries on from it"  "8.1	Second	shall	"
has "a heading with numbering switched off is read as typed" "A.1	Typed Annex Clause	may	"
expect "legal numbering prints a roman chapter as a decimal" 0 "$tool" --heading-style '^heading2' auto-legal.docx
has "1.1 under Article I" "1.1	Legal Clause	shall	"

echo "# whitespace is Unicode whitespace: the template's test vectors"
# The four vectors published in section 2 of the template, as clause bodies.
# Vector 2 is written here with a real CR LF; XML reads that as a line feed,
# which is whitespace either way.
V_NBSP=43a23a0df11b3161aa2d2b707e083054805e19260beeac9c515ad73c73466fce
V_MIX=2febd94b788aebb895def4a22dcedd1bcf4ffcb1a144af80e62a4ddde4ca7c6a
V_NEL=082da409b599248b4a778d269c7a05e180c344f73a72bc4fa6b9da27f5cbb512
V_ZWSP=d11762abf7cd037e3b177b5a5e4f395a8faf2ea5754dbe839c821e7784b60d5f
python3 - <<'PY' || exit 2
import zipfile
W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
VECTORS = (
    ("1.1 No-Break Space", "The payload shall draw no more than 5 W in standby.\n"),
    ("1.2 Mixed Whitespace", " The payload\tshall respond\r\n within  10 ms. \n"),
    ("1.3 Next Line", "The payload shall log each fault.\u0085It shall not log a fault twice.\n"),
    ("1.4 Zero-Width Space", "The payload shall respond within 10​ms.\n"),
    ("1.5 Ordinary Space", "The payload shall respond within 10 ms."),
)
body = "".join(
    '<w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>%s</w:t></w:r></w:p>'
    '<w:p><w:r><w:t xml:space="preserve">%s</w:t></w:r></w:p>' % pair for pair in VECTORS)
with zipfile.ZipFile("vectors.docx", "w") as z:
    z.writestr("word/document.xml",
               ('<?xml version="1.0" encoding="UTF-8"?><w:document xmlns:w="%s"><w:body>%s'
                '</w:body></w:document>' % (W, body)).encode("utf-8"))
PY
# LC_ALL=C: the fingerprint must not depend on the locale.
expect "lists the vectors under LC_ALL=C" 0 env LC_ALL=C "$tool" vectors.docx
row "vector 1: a no-break space is whitespace"       1.1 "No-Break Space"   shall "$V_NBSP"
row "vector 2: em space, tab, CRLF, narrow no-break space, trailing space" \
                                                      1.2 "Mixed Whitespace" shall "$V_MIX"
row "vector 3: U+0085 is whitespace"                 1.3 "Next Line"        shall "$V_NEL"
row "vector 4: a zero-width space is not whitespace" 1.4 "Zero-Width Space" shall "$V_ZWSP"
row "vector 2 equals the same clause with ordinary spaces" \
                                                      1.5 "Ordinary Space"   shall "$V_MIX"
# The pinned set is 29 code points and is what str.split() uses on this
# Python, so a script that still calls str.split() agrees while this holds.
cat >pinned.py <<'PY'
import importlib.machinery, importlib.util, sys
sys.dont_write_bytecode = True
loader = importlib.machinery.SourceFileLoader("clause_hash", sys.argv[1])
module = importlib.util.module_from_spec(importlib.util.spec_from_loader("clause_hash", loader))
loader.exec_module(module)
pinned = {c for c in range(0x110000) if module.WHITESPACE_RUN.fullmatch(chr(c))}
python = {c for c in range(0x110000) if chr(c).isspace()}
if len(pinned) != 29 or pinned != python:
    sys.exit("pinned %d, str.split() %d, differ on %s"
             % (len(pinned), len(python), " ".join("U+%04X" % c for c in sorted(pinned ^ python))))
PY
expect "the pinned set is 29 code points, the same as this Python's str.split()" 0 \
  python3 pinned.py "$tool"
# The OSCAL tool makes "the same fingerprint", so it holds the same pinned set
# and uses it (J-10 of the 2026-11-22 script review), not str.split().
cat >shared.py <<'PY'
import importlib.machinery, importlib.util, inspect, sys
sys.dont_write_bytecode = True
def load(name, path):
    loader = importlib.machinery.SourceFileLoader(name, path)
    module = importlib.util.module_from_spec(importlib.util.spec_from_loader(name, loader))
    loader.exec_module(module)
    return module
docx, oscal = load("clause_hash", sys.argv[1]), load("oscal_clause_hash", sys.argv[2])
if docx.WHITESPACE != oscal.WHITESPACE:
    sys.exit("the two WHITESPACE sets differ")
if "split()" in inspect.getsource(oscal.normalise):
    sys.exit("oscal-clause-hash.py normalise() still calls str.split()")
differ = [c for c in range(0x110000)
          if docx.normalise("a%sb %s" % (chr(c), chr(c))) != oscal.normalise("a%sb %s" % (chr(c), chr(c)))]
if differ:
    sys.exit("normalise() differs on %s" % " ".join("U+%04X" % c for c in differ[:10]))
PY
expect "oscal-clause-hash.py holds the same pinned set, and normalises every code point alike" 0 \
  python3 shared.py "$tool" "$(dirname "$tool")/oscal-clause-hash.py"
sed 's/u3000"/u3000\\u200b"/' "$(dirname "$tool")/oscal-clause-hash.py" >drifted.py
expect "a set that drifts in one tool is caught" 1 python3 shared.py "$tool" drifted.py
has "and named" "the two WHITESPACE sets differ"
# The shell function is a convenience. It has to agree on ASCII whitespace
# (checked above); on vector 1 it agrees or not by locale and by tr.
if command -v shasum >/dev/null 2>&1; then
  got="$(printf 'The payload shall draw no more than 5\302\240W in standby.\n' | clause_sha256 2>/dev/null)"
  if [ "$got" = "$V_NBSP" ]; then echo "note - clause_sha256 passes vector 1 with this tr and locale"
  else echo "note - clause_sha256 does not pass vector 1 with this tr and locale; use clause-hash.py"; fi
fi

echo "# --diff: statuses and the renumbering map"
expect "diffs Rev C against Rev D" 0 "$tool" --diff --old-label "Rev C" --new-label "Rev D" \
  EX-IRD-100-C.docx EX-IRD-100-D.docx
cat out.txt
has "unchanged clause is same"      "4.1.2  Power-On Sequence         same"
has "reused number is CHANGED"      "4.2.6  Relay Link Communication  CHANGED"
has "deleted clause is absent"      "4.2.8  Legacy Bus Termination    absent"
has "moved and reworded, with the level change" \
  "Rev C 4.2.6 -> Rev D 4.3.1.1 (Relay Link Communication); text changed; level should -> shall"
has "reused number is called out"   "Rev D 4.2.6 is a different clause (Thermal Sensor Polling)"
has "moved unchanged, found by fingerprint" "Rev C 4.2.2 -> Rev D 4.3.1 (Window Assignment); text same"
has "deletion"                      "Rev C 4.2.8 (Legacy Bus Termination) deleted in Rev D"
has "new clause"                    "Rev D 4.4.3 (Fault Annunciation) is new"
lacks "a move target is not reported as new" "Rev D 4.3.1.1 (Relay Link Communication) is new"
expect "labels default to the file names" 0 "$tool" --diff EX-IRD-100-C.docx EX-IRD-100-D.docx
has "file-name labels" "EX-IRD-100-C 4.2.6 -> EX-IRD-100-D 4.3.1.1"
expect "a document against itself" 0 "$tool" --diff EX-IRD-100-C.docx EX-IRD-100-C.docx
has "reports nothing moved" "No clause moved"

echo "# --register: the template's diff, and an exit code for the test suite"
expect "register against the revision it was read in exits 0" 0 \
  "$tool" --register register.tsv --document EX-IRD-100 EX-IRD-100-C.docx
lacks "nothing has drifted" "CHANGED"
expect "register against Rev D exits 1" 1 \
  "$tool" --register register.tsv --document EX-IRD-100 EX-IRD-100-D.docx
cat out.txt
has "same"    "4.1.2  Power-On Sequence         same"
has "CHANGED, with where the title went" \
  "4.2.6  Relay Link Communication  CHANGED  now 4.3.1.1 (Relay Link Communication), text changed"
has "absent"  "4.2.8  Legacy Bus Termination    absent"
has "pending" "4.4.3  Fault Annunciation        pending"
lacks "--document leaves other documents' rows out" "9.9.9"

echo "# nothing prints clause text"
"$tool" EX-IRD-100-C.docx >out.txt 2>&1
"$tool" --diff EX-IRD-100-C.docx EX-IRD-100-D.docx >>out.txt 2>&1
"$tool" --register register.tsv --document EX-IRD-100 EX-IRD-100-D.docx >>out.txt 2>&1
lacks "no body text in any output" "30 seconds"
lacks "no body text in any output" "120 ohm"
lacks "no deleted text either" "should not"
"$tool" EX-IRD-100-C-auto.docx >out.txt 2>&1
"$tool" --diff EX-IRD-100-C-auto.docx EX-IRD-100-C1-auto.docx >>out.txt 2>&1
lacks "none from an auto-numbered document" "30 seconds"
lacks "nor from an inserted clause" "3 dB"

echo "# characters Word stores as elements: non-breaking hyphen, optional hyphen, w:sym"
H_HYPHEN="$(printf 'The sensor shall output 4\342\200\22120 mA of loop current.' | "$tool" --text)"
H_DROPPED="$(printf 'The sensor shall output 420 mA of loop current.' | "$tool" --text)"
expect "a clause with a non-breaking hyphen is listed" 0 "$tool" hyphen.docx
row "the hyphen is hashed as U+2011, the optional hyphen and the deleted one are not" \
  4.1.2 "Loop Current" shall "$H_HYPHEN"
row "pinned: the fingerprint of '4(U+2011)20 mA'" \
  4.1.2 "Loop Current" shall 90e79b6c6271b70f5a02cff322bb3ee68f9adf9ccf6554ca9840e149a1348c1d
lacks "'4-20' is no longer read as '420'" "$H_DROPPED"
expect "a w:sym in a clause is refused" 2 "$tool" sym-body.docx
has "names the clause" "clause 4.1.3 holds a symbol stored as w:sym"
has "and the way out" "--text"
lacks "and lists nothing" "4.1.2	"
expect "a w:sym in a clause heading is refused" 2 "$tool" sym-heading.docx
has "names the heading's clause" "the heading of clause 4.1.4 holds a symbol stored as w:sym"
expect "a w:sym in front matter or in a tracked deletion is ignored" 0 "$tool" sym-harmless.docx
row "and the clause is the text as it reads" 4.1.2 "Power-On Sequence" shall \
  "$(printf 'The payload shall start.' | "$tool" --text)"

echo "# documents it cannot read say so"
expect "automatic numbering is refused" 2 "$tool" auto-numbered.docx
has "explains why" "automatic numbering is not stored in the text"
expect "roman numerals are refused" 2 "$tool" auto-roman.docx
has "names the heading and the format" "heading 'Chapter' is numbered automatically (list 1, level 1) and level 1 is numbered in the 'upperRoman' format"
lacks "and lists nothing" "Clause	"
expect "letters are refused" 2 "$tool" auto-letter.docx
has "names the format" "level 2 is numbered in the 'upperLetter' format"
expect "a label with a prefix is refused" 2 "$tool" auto-prefix.docx
has "shows the label" "its number 'Section 1' is not a decimal clause number"
expect "a level with its own restart rule is refused" 2 "$tool" auto-restart.docx
has "names the rule" "w:lvlRestart"
expect "a subclause before any chapter is refused" 2 "$tool" auto-orphan.docx
has "says which level is missing" "level 1 has not been used before it"
expect "a list defined through a numbering style is refused" 2 "$tool" auto-linked.docx
has "names the link" "w:numStyleLink"
expect "no heading styles is refused by default" 2 "$tool" unstyled.docx
has "points at --heading-style" "--heading-style"
expect "--heading-style '' goes by the clause number alone" 0 "$tool" --heading-style '' unstyled.docx
row "unstyled 4.1.2" 4.1.2 "Power-On Sequence" shall "$H_412"
expect "a repeated clause number is listed once" 0 "$tool" duplicate.docx
has "and warned about" "appears more than once"
printf 'clause\ttitle\ttext_sha256\n4.1.2\tS\351quence\t%s\n' "$H_412" >latin1.tsv
expect "a register that is not UTF-8 exits 2, not 1 as drift does" 2 "$tool" --register latin1.tsv EX-IRD-100-C.docx
has "and says so" "the register is not valid UTF-8"
lacks "without a traceback" "Traceback"
# A register exported from a spreadsheet starts with a byte order mark (J-14).
{ printf '\357\273\277'; cat register.tsv; } >bom.tsv
expect "a register that starts with a byte order mark is read" 0 \
  "$tool" --register bom.tsv --document EX-IRD-100 EX-IRD-100-C.docx
lacks "the first column is still found" "no 'clause' column"
{ printf '\357\273\277clause\ttitle\ttext_sha256\n4.1.2\tPower-On Sequence\t%s\n' "$H_412"; } >bom-first.tsv
expect "also when the first column is the one that is needed" 0 "$tool" --register bom-first.tsv EX-IRD-100-C.docx
has "and the row is checked" "same"
# The limit on a hostile .docx is stated where the other limits are (J-15).
sed -n '/^What it cannot do\./,/^"""/p' "$tool" >out.txt
has "the docstring states that a hostile .docx is not bounded" "It does not bound a"
has "and what to do about it" "documents from a library you control"
printf 'not a zip\n' >plain.docx
expect "a file that is not a .docx" 2 "$tool" plain.docx
expect "--diff needs two documents" 2 "$tool" --diff EX-IRD-100-C.docx

echo "# --text: one clause from standard input, the reference without a .docx"
# The template's vectors exactly as it prints them, bytes from printf, under
# LC_ALL=C: reading standard input must not depend on the locale either.
# text_is <description> <expected output> <printf format> [tool options...]
text_is() {
  local desc="$1" want="$2" bytes="$3" got; shift 3
  got="$(printf "$bytes" | env LC_ALL=C "$tool" "$@" 2>&1)"
  if [ "$got" = "$want" ]; then ok "$desc"; else bad "$desc (got: $got)"; fi
}
text_is "vector 1 from stdin" "$V_NBSP" 'The payload shall draw no more than 5\302\240W in standby.\n' --text
text_is "vector 2 from stdin, with its real CR LF" "$V_MIX" \
  '\342\200\203The payload\tshall respond\r\n within\302\240\302\24010\342\200\257ms. \n' --text
text_is "vector 3 from stdin" "$V_NEL" \
  'The payload shall log each fault.\302\205It shall not log a fault twice.\n' --text
text_is "vector 4 from stdin" "$V_ZWSP" 'The payload shall respond within 10\342\200\213ms.\n' --text
text_is "a clause from stdin has the fingerprint of the same clause in a .docx" "$H_412" \
  'The payload shall complete its power-on\n  sequence within 30 seconds of bus power being applied.\n' --text
printf 'The payload shall respond within 10\342\200\213ms.\n' >clause.txt
expect "--text prints the fingerprint" 0 "$tool" --text <clause.txt
if [ "$(cat out.txt)" = "$V_ZWSP" ]; then ok "one line, the digest alone"; else bad "--text output"; cat out.txt; fi
lacks "the clause is not echoed" "payload"
printf 'The payload shall respond within 10\377ms.\n' >latin1.txt
expect "invalid UTF-8 is refused" 2 "$tool" --text <latin1.txt
has "and says so" "not valid UTF-8"
lacks "without echoing the clause" "payload"
if grep -qE '[0-9a-f]{64}' out.txt; then bad "invalid UTF-8 still printed a fingerprint"; cat out.txt
else ok "no fingerprint for invalid UTF-8"; fi
printf 'within 10\342\200' >cut.txt
expect "a truncated UTF-8 sequence is refused" 2 "$tool" --text <cut.txt
expect "empty input is refused, not hashed" 2 "$tool" --text </dev/null
printf ' \302\240\n\t' >blank.txt
expect "so is input that is only whitespace" 2 "$tool" --text <blank.txt
printf '\357\273\277A clause.' >bom.txt
expect "a byte order mark is hashed, with a warning" 0 "$tool" --text <bom.txt
has "the warning names it" "byte order mark"
lacks "a BOM is not stripped" "$(printf 'A clause.' | "$tool" --text)"
expect "--text refuses a .docx argument" 2 "$tool" --text EX-IRD-100-C.docx <clause.txt
has "and says why" "takes no .docx"
expect "--text refuses --diff" 2 "$tool" --text --diff <clause.txt
expect "--text refuses --register" 2 "$tool" --text --register register.tsv <clause.txt
expect "--text refuses --title" 2 "$tool" --text --title <clause.txt
expect "--text refuses --document" 2 "$tool" --text --document EX-IRD-100 <clause.txt
expect "--text refuses --heading-style" 2 "$tool" --text --heading-style '' <clause.txt
expect "--title without a key is refused" 2 "$tool" --title <clause.txt
has "a title never gets a plain fingerprint" "needs --key-file"
expect "the listing still needs a .docx" 2 "$tool" <clause.txt

echo "# keyed fingerprints (HMAC-SHA-256) for marked sources"
# Test keys are generated here, in the temp directory, and deleted with it.
# No key is ever committed; the marking on these rows is as invented as the document.
umask 077
python3 -c 'import secrets; print(secrets.token_hex(32))' >key-a.hex
python3 -c 'import secrets; print(secrets.token_hex(32))' >key-b.hex
# These registers are the copy kept inside the boundary, where a marked row
# keeps its verbatim title: hence --boundary inside. The copy kept outside is
# tested further down.
expect "lists Rev C with a key" 0 "$tool" --boundary inside --key-file key-a.hex EX-IRD-100-C.docx
cp out.txt keyed-a.txt
KID_A="$(awk -F'\t' 'NR == 1 { print $6 }' keyed-a.txt)"
K_412="$(awk -F'\t' '$1 == "4.1.2" { print $4 }' keyed-a.txt)"
if [ "$(awk -F'\t' '$5 == "hmac-sha256" && NF == 7 && length($4) == 64 && length($6) == 8 && length($7) == 64' keyed-a.txt | wc -l | tr -d ' ')" = 4 ]
then ok "every line carries scheme hmac-sha256, an 8-digit key_id and a title_hmac"
else bad "keyed listing shape"; cat keyed-a.txt; fi
lacks "a keyed fingerprint differs from the plain one, which is not printed" "$H_412"
lacks "nor is any other plain fingerprint" "$H_426C"
"$tool" --boundary inside --key-file key-a.hex EX-IRD-100-C.docx >out.txt 2>&1
if cmp -s out.txt keyed-a.txt; then ok "the same key gives the same fingerprints"
else bad "keyed listing is not reproducible"; fi
"$tool" --key-file key-a.hex EX-IRD-100-D.docx >out.txt 2>&1
row_d="$(awk -F'\t' '$1 == "4.1.2" { print $4 }' out.txt)"
if [ -n "$K_412" ] && [ "$row_d" = "$K_412" ]; then ok "re-wrapped text has the same keyed fingerprint"
else bad "keyed 4.1.2 differs between Rev C and Rev D"; fi
# --text and --title with a key: the fingerprints the keyed listing prints.
K_TEXT="$(printf 'The payload shall complete its power-on sequence\nwithin 30 seconds of bus power being applied.\n' \
  | "$tool" --text --key-file key-a.hex 2>&1)"
if [ -n "$K_412" ] && [ "$K_TEXT" = "$(printf '%s\thmac-sha256\t%s' "$K_412" "$KID_A")" ]
then ok "--text --key-file: the listing's keyed fingerprint, then scheme and key_id"
else bad "--text --key-file (got: $K_TEXT)"; fi
T_412="$(awk -F'\t' '$1 == "4.1.2" { print $7 }' keyed-a.txt)"
K_TITLE="$(printf ' Power-On\302\240Sequence\n' | "$tool" --title --key-file key-a.hex 2>&1)"
if [ -n "$T_412" ] && [ "$K_TITLE" = "$(printf '%s\thmac-sha256\t%s' "$T_412" "$KID_A")" ]
then ok "--title --key-file: the listing's title_hmac, then scheme and key_id"
else bad "--title --key-file (got: $K_TITLE)"; fi
printf 'A clause.' >clause.txt
expect "--text with --key-id naming the key" 0 "$tool" --text --key-file key-a.hex --key-id "$KID_A" <clause.txt
lacks "keyed --text does not print the plain fingerprint" "$(printf 'A clause.' | "$tool" --text)"
expect "--text with the wrong key stops the run" 2 "$tool" --text --key-file key-b.hex --key-id "$KID_A" <clause.txt
expect "--text takes one key" 2 "$tool" --text --key-file key-a.hex --key-file key-b.hex <clause.txt

expect "lists Rev C with another key" 0 "$tool" --key-file key-b.hex EX-IRD-100-C.docx
KID_B="$(awk -F'\t' 'NR == 1 { print $6 }' out.txt)"
lacks "a different key gives a different fingerprint" "$K_412"
if [ -n "$KID_A" ] && [ "$KID_A" != "$KID_B" ]; then ok "and a different key_id"
else bad "key ids collide or are empty ($KID_A, $KID_B)"; fi

# The template's shell function. It puts the key on openssl's command line,
# which the template warns about; here the key is a throwaway.
clause_hmac_sha256() {
  tr -s '[:space:]' ' ' | sed -e 's/^ //' -e 's/ $//' | tr -d '\n' \
    | openssl dgst -sha256 -mac HMAC -macopt "hexkey:$(tr -d '[:space:]' <"$1")" \
    | sed 's/^.*= *//'
}
if command -v openssl >/dev/null 2>&1; then
  got="$(printf 'The payload shall complete its power-on\n sequence within 30 seconds of bus power being applied.\n' \
    | clause_hmac_sha256 key-a.hex)"
  if [ "$got" = "$K_412" ]; then ok "4.1.2 hashes the same with the template's clause_hmac_sha256"
  else bad "openssl and the script disagree on a keyed fingerprint"; fi
  got="$(printf 'clause-hash key id' | clause_hmac_sha256 key-a.hex | cut -c1-8)"
  if [ "$got" = "$KID_A" ]; then ok "key_id is reproducible with openssl"
  else bad "key_id: openssl gives $got, the script $KID_A"; fi
else
  echo "skip - openssl not installed"
fi

expect "--key-id naming the key passes" 0 "$tool" --key-file key-a.hex --key-id "$KID_A" EX-IRD-100-C.docx
expect "--key-id naming another key stops the run" 2 "$tool" --key-file key-b.hex --key-id "$KID_A" EX-IRD-100-C.docx
has "and says it is the wrong key" "wrong key file"

# A register with keyed rows from a marked source and one plain row from a
# public one, as a project with both kinds of source would hold.
{
  printf 'document\trevision\tclause\ttitle\tlevel\tscheme\tkey_id\ttext_sha256\tread_from\tmarking\trequirements\n'
  awk -F'\t' -v OFS='\t' '{ print "EX-IRD-100", "C", $1, $2, $3, $5, $6, $4, "controlled copy, .docx", "CUI", "REQ-" NR }' keyed-a.txt
  printf 'EX-IRD-100\tD\t4.4.3\tFault Annunciation\tshall\thmac-sha256\t%s\t\t%s\tCUI\tREQ-4.2\n' "$KID_A" "reviewer's screenshot"
  printf 'EX-PUB-300\tA\t4.1.2\tPower-On Sequence\tshall\tsha256\t\t%s\tpublished copy\tpublic\tREQ-9.1\n' "$H_412"
} >keyed.tsv
expect "keyed register against the revision it was read in exits 0" 0 \
  "$tool" --boundary inside --register keyed.tsv --key-file key-a.hex EX-IRD-100-C.docx
lacks "nothing has drifted" "CHANGED"
lacks "no warning: marked rows are keyed" "warning"
expect "keyed register against Rev D exits 1" 1 \
  "$tool" --boundary inside --register keyed.tsv --document EX-IRD-100 --key-file key-a.hex EX-IRD-100-D.docx
cat out.txt
has "keyed same"    "4.1.2  Power-On Sequence         same"
has "keyed CHANGED, with where the title went" \
  "4.2.6  Relay Link Communication  CHANGED  now 4.3.1.1 (Relay Link Communication), text changed"
has "keyed move found by fingerprint" "4.2.2  Window Assignment         absent   now 4.3.1 (Window Assignment), text same"
has "keyed pending" "4.4.3  Fault Annunciation        pending"

expect "the wrong key is an error, not drift" 2 "$tool" --boundary inside --register keyed.tsv --key-file key-b.hex EX-IRD-100-C.docx
has "rows are marked no-key" "no-key   needs key $KID_A"
has "the message names the key the rows need" "no key file for key_id $KID_A (given: $KID_B)"
lacks "a wrong key never reads as changed text" "CHANGED"
expect "no key at all for a keyed row is an error" 2 "$tool" --boundary inside --register keyed.tsv EX-IRD-100-C.docx
has "says which key is missing" "no key file for key_id $KID_A (given: none)"
has "the plain row in the same register is still checked" "4.1.2  Power-On Sequence         same"
expect "a plain row needs no key" 0 "$tool" --boundary inside --register keyed.tsv --document EX-PUB-300 EX-IRD-100-C.docx

# Rotation: some rows re-fingerprinted under key B, the rest still under key A.
"$tool" --boundary inside --key-file key-b.hex EX-IRD-100-C.docx >keyed-b.txt 2>&1
{
  printf 'clause\ttitle\tscheme\tkey_id\ttext_sha256\n'
  awk -F'\t' -v OFS='\t' 'NR <= 2 { print $1, $2, $5, $6, $4 }' keyed-a.txt
  awk -F'\t' -v OFS='\t' 'NR > 2 { print $1, $2, $5, $6, $4 }' keyed-b.txt
} >rotating.tsv
expect "mid-rotation, both keys verify every row" 0 \
  "$tool" --register rotating.tsv --key-file key-a.hex --key-file key-b.hex EX-IRD-100-C.docx
expect "mid-rotation, one key leaves the other rows unchecked" 2 \
  "$tool" --register rotating.tsv --key-file key-b.hex EX-IRD-100-C.docx
has "the old key's rows are no-key" "needs key $KID_A"

printf 'clause\ttitle\tscheme\tkey_id\ttext_sha256\n4.1.2\tPower-On Sequence\thmac-sha256\t\t%s\n' "$K_412" >bad.tsv
expect "a keyed row with no key_id is refused" 2 "$tool" --register bad.tsv --key-file key-a.hex EX-IRD-100-C.docx
has "and named" "an hmac-sha256 row has no key_id"
printf 'clause\ttitle\tscheme\tkey_id\ttext_sha256\n4.1.2\tPower-On Sequence\tmd5\t\t%s\n' "$H_412" >bad.tsv
expect "an unknown scheme is refused" 2 "$tool" --register bad.tsv EX-IRD-100-C.docx
printf 'clause\ttitle\tscheme\tkey_id\ttext_sha256\tmarking\n4.1.2\tPower-On Sequence\tsha256\t\t%s\tCUI\n' "$H_412" >bad.tsv
expect "a plain fingerprint on a marked row still verifies" 0 "$tool" --boundary inside --register bad.tsv EX-IRD-100-C.docx
has "but is warned about" "from a marked source carry a plain sha256"

cp key-a.hex loose.hex; chmod 644 loose.hex
expect "a key file others can read is refused" 2 "$tool" --key-file loose.hex EX-IRD-100-C.docx
has "with the fix" "chmod 600"
printf 'correct horse battery staple\n' >weak.hex
expect "a passphrase is not a key" 2 "$tool" --key-file weak.hex EX-IRD-100-C.docx
printf '00112233\n' >short.hex
expect "nor is a short key" 2 "$tool" --key-file short.hex EX-IRD-100-C.docx
expect "a missing key file" 2 "$tool" --key-file absent.hex EX-IRD-100-C.docx
expect "--diff takes one key at most" 2 "$tool" --diff --key-file key-a.hex --key-file key-b.hex \
  EX-IRD-100-C.docx EX-IRD-100-D.docx

echo "# titles of a marked source: label everywhere, title withheld, title_hmac in its place"
TITLES="Power-On Sequence|Window Assignment|Relay Link Communication|Legacy Bus Termination|Thermal Sensor Polling|Fault Annunciation"
# no_titles <description>: out.txt holds no heading of the fixture document
no_titles() { if grep -qE -- "$TITLES" out.txt; then bad "$1"; cat out.txt; else ok "$1"; fi; }
expect "keyed listing, outside the boundary by default" 0 "$tool" --key-file key-a.hex EX-IRD-100-C.docx
cp out.txt outside-a.txt
no_titles "prints no title"
if [ "$(awk -F'\t' 'NF == 7 && $2 == "" && length($7) == 64' outside-a.txt | wc -l | tr -d ' ')" = 4 ]
then ok "the title column is empty and title_hmac is filled"
else bad "outside listing shape"; cat outside-a.txt; fi
if [ "$(cut -f1,3- outside-a.txt)" = "$(cut -f1,3- keyed-a.txt)" ]; then ok "and is otherwise the inside listing"
else bad "inside and outside listings differ beyond the title"; fi
T_412="$(awk -F'\t' '$1 == "4.1.2" { print $7 }' outside-a.txt)"
Z64=0000000000000000000000000000000000000000000000000000000000000000
if command -v openssl >/dev/null 2>&1; then
  got="$(printf '  Power-On   Sequence\n' | clause_hmac_sha256 key-a.hex)"
  if [ "$got" = "$T_412" ]; then ok "title_hmac is the template's clause_hmac_sha256 of the title"
  else bad "openssl and the script disagree on a title fingerprint"; fi
else
  echo "skip - openssl not installed"
fi

# The register as kept outside the boundary: marked rows carry a label and a
# title_hmac and no title; the public row keeps its title.
HEAD='document\trevision\tclause\tlabel\ttitle\tlevel\ttext_sha256\tscheme\tkey_id\ttitle_hmac\tread_from\tmarking\trequirements\n'
{
  printf "$HEAD"
  awk -F'\t' -v OFS='\t' '{ print "EX-IRD-100", "C", $1, "lbl-" NR, $2, $3, $4, $5, $6, $7, "controlled copy, .docx", "CUI", "REQ-" NR }' outside-a.txt
  printf 'EX-PUB-300\tA\t4.1.2\tpower-on timing\tPower-On Sequence\tshall\t%s\tsha256\t\t\tpublished copy\tpublic\tREQ-9.1\n' "$H_412"
} >outside.tsv
expect "outside register against the revision it was read in exits 0" 0 \
  "$tool" --register outside.tsv --key-file key-a.hex EX-IRD-100-C.docx
lacks "no warning" "warning"
lacks "no title drift" "title differs"
expect "outside register against Rev D exits 1" 1 \
  "$tool" --register outside.tsv --document EX-IRD-100 --key-file key-a.hex EX-IRD-100-D.docx
cat out.txt
has "rows are shown by label" "4.1.2  lbl-1  same"
has "a moved, reworded clause is found by its keyed title; the reused number is called out" \
  "4.2.6  lbl-3  CHANGED  title differs; now 4.3.1.1, text changed"
has "a moved, unchanged clause is found by its keyed text" "4.2.2  lbl-2  absent   now 4.3.1, text same"
has "a deleted clause" "4.2.8  lbl-4  absent"
no_titles "and no title is printed, the document's included"
expect "a public row keeps its verbatim title outside the boundary" 0 \
  "$tool" --register outside.tsv --document EX-PUB-300 EX-IRD-100-C.docx
has "and is shown by its label" "4.1.2  power-on timing  same"

# The same rows with the titles left in: the leak the format rules out.
{
  printf "$HEAD"
  awk -F'\t' -v OFS='\t' '{ print "EX-IRD-100", "C", $1, "lbl-" NR, $2, $3, $4, $5, $6, $7, "controlled copy, .docx", "CUI", "REQ-" NR }' keyed-a.txt
} >inside.tsv
expect "a marked row with a verbatim title is refused outside the boundary" 2 \
  "$tool" --register inside.tsv --key-file key-a.hex EX-IRD-100-C.docx
has "the rows are named" "carry a verbatim title outside the boundary: 4.1.2, 4.2.2, 4.2.6, 4.2.8"
has "with the way out" "--boundary inside"
no_titles "and the refusal does not repeat the titles"
expect "the same register is accepted inside the boundary" 0 \
  "$tool" --boundary inside --register inside.tsv --key-file key-a.hex EX-IRD-100-C.docx
expect "inside, a move is found by the keyed title and the title is shown" 1 \
  "$tool" --boundary inside --register inside.tsv --key-file key-a.hex EX-IRD-100-D.docx
has "inside note" "4.2.6  lbl-3  CHANGED  title differs; now 4.3.1.1 (Relay Link Communication), text changed"

# edit <clause> <column number> <value> <file>: outside.tsv with one cell replaced
edit() { awk -F'\t' -v OFS='\t' -v c="$1" -v n="$2" -v v="$3" '$3 == c && $1 == "EX-IRD-100" { $n = v } { print }' outside.tsv >"$4"; }
edit 4.1.2 7 "$(awk -F'\t' '$1 == "4.1.2" { print $4 }' keyed-b.txt)" edited.tsv
expect "changed text under an unchanged heading" 1 "$tool" --register edited.tsv --document EX-IRD-100 --key-file key-a.hex EX-IRD-100-C.docx
has "reads as reworded in place" "4.1.2  lbl-1  CHANGED  title same"
edit 4.1.2 10 "$Z64" edited.tsv
expect "a title_hmac that no longer matches is drift" 1 "$tool" --register edited.tsv --document EX-IRD-100 --key-file key-a.hex EX-IRD-100-C.docx
has "on a row whose text is the same" "4.1.2  lbl-1  same  title differs"
edit 4.1.2 4 "" edited.tsv
expect "a row with no label is refused" 2 "$tool" --register edited.tsv --key-file key-a.hex EX-IRD-100-C.docx
has "and named" "clause 4.1.2: no label"
edit 4.1.2 10 "" edited.tsv
expect "a marked row with no title_hmac still verifies" 0 "$tool" --register edited.tsv --key-file key-a.hex EX-IRD-100-C.docx
has "but is warned about" "have no title_hmac"
edit 4.1.2 9 "" edited.tsv
expect "a keyed row with no key_id is still refused" 2 "$tool" --register edited.tsv --key-file key-a.hex EX-IRD-100-C.docx
expect "title_hmac rows need the key" 2 "$tool" --register outside.tsv --document EX-IRD-100 EX-IRD-100-C.docx
has "and say which" "4.1.2  lbl-1  no-key  needs key $KID_A"
awk -F'\t' -v OFS='\t' -v v="$Z64" '$3 == "4.1.2" { $10 = v } { print }' inside.tsv >edited.tsv
expect "inside, a title and a title_hmac that disagree are refused" 2 \
  "$tool" --boundary inside --register edited.tsv --key-file key-a.hex EX-IRD-100-C.docx
has "and named" "title_hmac is not the fingerprint of the title"
# A marked source still on plain sha256 can key its title: key_id names the title's key.
printf 'clause\tlabel\ttitle\tscheme\tkey_id\ttitle_hmac\ttext_sha256\tmarking\n4.1.2\tlbl-1\t\tsha256\t%s\t%s\t%s\tCUI\n' \
  "$KID_A" "$T_412" "$H_412" >edited.tsv
expect "a plain-text row can carry a keyed title" 0 "$tool" --register edited.tsv --key-file key-a.hex EX-IRD-100-C.docx
# A register with no label column is the earlier format: a row that has a title to show is read as before.
printf 'clause\ttitle\tscheme\tkey_id\ttext_sha256\tmarking\n4.1.2\t\thmac-sha256\t%s\t%s\tCUI\n' "$KID_A" "$K_412" >edited.tsv
expect "a row with neither label nor title is refused" 2 "$tool" --register edited.tsv --key-file key-a.hex EX-IRD-100-C.docx

expect "--diff with a key" 0 "$tool" --diff --key-file key-a.hex --old-label "Rev C" --new-label "Rev D" \
  EX-IRD-100-C.docx EX-IRD-100-D.docx
cat out.txt
has "moved and reworded, matched by keyed title" "Rev C 4.2.6 -> Rev D 4.3.1.1; text changed; level should -> shall"
has "reused number" "Rev D 4.2.6 is a different clause"
has "moved unchanged" "Rev C 4.2.2 -> Rev D 4.3.1; text same"
has "deletion" "Rev C 4.2.8 deleted in Rev D"
has "new clause" "Rev D 4.4.3 is new"
has "status table without titles" "4.2.6  CHANGED"
no_titles "the keyed diff prints no title"
expect "--diff with a key, inside the boundary" 0 "$tool" --diff --boundary inside --key-file key-a.hex \
  --old-label "Rev C" --new-label "Rev D" EX-IRD-100-C.docx EX-IRD-100-D.docx
has "keeps the titles" "Rev C 4.2.6 -> Rev D 4.3.1.1 (Relay Link Communication); text changed; level should -> shall"

# A refusal is output too (J-01 of the 2026-11-22 script review): with a key,
# outside the boundary, the heading is named by its position, not its title.
expect "a refusal with a key, outside the boundary" 2 "$tool" --key-file key-a.hex auto-letter.docx
has "names the heading by position" "heading 2 of the document is numbered automatically (list 1, level 2) and level 2 is numbered in the 'upperLetter' format"
lacks "and prints no title" "Clause"
lacks "nor the chapter's" "Chapter"
expect "the first heading is heading 1" 2 "$tool" --key-file key-a.hex auto-roman.docx
has "counted from 1" "heading 1 of the document is numbered automatically"
expect "a refusal with a key, inside the boundary" 2 "$tool" --boundary inside --key-file key-a.hex auto-letter.docx
has "keeps the title" "heading 'Clause' is numbered automatically"
expect "a refusal with no key keeps the title (a public source)" 2 "$tool" auto-letter.docx
has "as before" "heading 'Clause' is numbered automatically"

# Every kind of output, errors included, must be free of key material.
{
  "$tool" --key-file key-a.hex EX-IRD-100-C.docx
  "$tool" --boundary inside --register keyed.tsv --key-file key-a.hex EX-IRD-100-D.docx
  "$tool" --boundary inside --register keyed.tsv --key-file key-b.hex EX-IRD-100-C.docx
  "$tool" --key-file key-b.hex --key-id "$KID_A" EX-IRD-100-C.docx
  "$tool" --key-file loose.hex EX-IRD-100-C.docx
  printf 'within 30 seconds' | "$tool" --text --key-file key-a.hex
  printf 'within 30 seconds\377' | "$tool" --text --key-file key-a.hex
  printf 'Power-On Sequence' | "$tool" --title --key-file key-a.hex
} >out.txt 2>&1
lacks "the key is never printed" "$(cat key-a.hex)"
lacks "nor the other key" "$(cat key-b.hex)"
lacks "no body text in keyed output" "30 seconds"

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
