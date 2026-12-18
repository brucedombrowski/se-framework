# Pattern: Requirements source register — tracing to the clause at a revision

## Problem

The Requirements stage says every requirement cites a specific standard and section. That is not enough to keep a trace true, because neither the section number nor the text under it is stable across revisions of the governing document.

Two failures, the second sharper than the first:

1. **The number moves.** A revision restructures a chapter. A clause the project traces to gets a new number under a new heading, and its old number is reused for an unrelated clause. A trace keyed on the number alone now points, silently and plausibly, at the wrong requirement. A reviewer quoting an older copy and an author reading the in-force copy cite the same number and talk past each other.
2. **The text under the number changes.** The owner of the document issues a working version: the last release plus approved change notices. The clause keeps its number and its title, and the words change. A guideline becomes a requirement, a cross-reference moves, a note reverses its meaning. Verification evidence written against the released text is rejected by a reviewer holding the working version: "that is the old text".

So the clause **number** is not the unit of traceability, and neither is the number plus title. The unit is **the clause at a revision**, with a way to show which text was read.

The second constraint is what makes this a pattern rather than a habit. The documents in question are often export-controlled or CUI, so the obvious fix (copy the clause text into the trace) is not available.

Extracted from a private project, 2026-11, where both failures occurred within weeks of each other. Document names, clause numbers, and clause text below are synthetic.

## Solution

Keep one register of what was read. Everything else in the project (the REQ artifact, the VER matrix, decision memoranda) points at it.

### 1. One row per (document, revision, clause)

| Column | Holds | Why |
|---|---|---|
| `document` | Document identifier | |
| `revision` | The revision the clause was read in, including any change notices applied: `D`, `D + CN-014` | "The current one" is not a revision. A working version is a different revision from the release it is built on. |
| `clause` | Clause number in that revision | |
| `label` | The project's own short name for the clause. Required on every row | This is what people read, in the register and in everything that cites it. It is the project's words, so it is safe to store wherever the register lives. |
| `title` | Clause heading, verbatim. Filled only for a public or unmarked source, or in the copy of the register kept inside the controlled boundary; empty otherwise | A title usually survives renumbering; a number does not. But a heading is source text, so for a marked source it stays with the document. |
| `level` | `shall` / `should` / `may` as the clause reads | A change of level is the change that most often invalidates evidence, and it is one word. |
| `text_sha256` | Fingerprint of the clause text as read, under the row's `scheme`; empty if the text has not been read from a file | Shows which text was read without storing it. |
| `scheme` | `sha256` for a public source, `hmac-sha256` for a marked or controlled one | A plain hash of a short clause can be guessed. A keyed one cannot, without the key. |
| `key_id` | Identifier of the key the row's keyed values (`text_sha256` under `hmac-sha256`, and `title_hmac`) were made with; empty for a row that has neither | Says which key re-verifies the row, so keys can be rotated. It is not the key. |
| `title_hmac` | Keyed fingerprint of the heading, for a row from a marked source; empty for a public one | Stands in for the title where the title may not be stored: a clause that moved and was reworded is still found, because its heading's fingerprint turns up under another number. |
| `read_from` | Where the clause was read: which copy, in what form | "Controlled library copy, .docx" and "reviewer's screenshot" are different grades of evidence. In a public repo, name the kind of source, never an internal URL or path. |
| `marking` | The source's marking: `CUI`, `EAR`, `public`, ... | Tells the next reader what they may and may not copy out of it. |
| `requirements` | Project requirement ids that trace to this row | The back-link that makes a changed row actionable. |

Store it as a TSV so it diffs line by line and a script can read it. State once, at the top of the file, **which revision of each document is in force** for the project and the date that was last confirmed.

### 2. Fingerprint the text; never copy it

The fingerprint is the SHA-256 of the clause body: heading excluded, every run of whitespace collapsed to one space, leading and trailing space removed, UTF-8, no trailing newline. Normalising whitespace matters because the same clause extracted from a `.docx` and from a PDF wraps differently, and that must not read as a change.

**Whitespace means Unicode whitespace, pinned by code point**, so a fingerprint is the same in every locale, on every platform and in every language. Word documents routinely hold no-break spaces and similar characters, and invisible formatting must not read as a change either. The set is these 29 code points and no others:

| Code points | Characters |
|---|---|
| U+0009 to U+000D | tab, line feed, vertical tab, form feed, carriage return |
| U+001C to U+001F | file, group, record and unit separators |
| U+0020 | space |
| U+0085 | next line (NEL) |
| U+00A0 | no-break space |
| U+1680 | Ogham space mark |
| U+2000 to U+200A | en quad, em quad, en space, em space, three-per-em, four-per-em, six-per-em, figure, punctuation, thin and hair spaces |
| U+2028, U+2029 | line separator, paragraph separator |
| U+202F | narrow no-break space |
| U+205F | medium mathematical space |
| U+3000 | ideographic space |

That is the Unicode `White_Space` property (25 code points, unchanged since Unicode 6.3) plus the four separators U+001C to U+001F, which is what Python's `str.split()` splits on. XML 1.0 cannot carry those four, so for a `.docx` an implementation that uses `White_Space` alone gives the same fingerprints. Zero-width characters (U+200B, U+200C, U+200D, U+2060, U+FEFF), U+180E and the soft hyphen U+00AD are not whitespace. Nothing but whitespace is altered: no Unicode normalisation (NFC or any other) and no case folding, so a precomposed and a decomposed "é" hash differently.

**Characters a `.docx` stores as elements.** Word stores a non-breaking hyphen as an element (`w:noBreakHyphen`), not as text. The reference implementation hashes it as U+2011, so "4‑20 mA" written with one is not read as "420 mA". An optional hyphen (`w:softHyphen`) is a line-break hint and is left out. A symbol stored as `w:sym` is a font and a code inside that font, not a character, so a clause or clause heading that holds one is refused (exit 2, naming the clause): fingerprint that clause from its text with `--text`. Text copied from a PDF may carry an ordinary hyphen (U+002D) where the `.docx` has a non-breaking one; those are two different characters and two different fingerprints, so record in `read_from` which form was read.

[`scripts/clause-hash.py`](../scripts/clause-hash.py) is the **reference implementation**. Any other implementation, in any language, is correct when it reproduces these test vectors. Each line prints the clause bytes (`\302\240` is U+00A0 in UTF-8); the comment is the fingerprint to expect:

```bash
# 1. A no-break space between a number and its unit. Same as with an ordinary space.
printf 'The payload shall draw no more than 5\302\240W in standby.\n'
#    43a23a0df11b3161aa2d2b707e083054805e19260beeac9c515ad73c73466fce
# 2. Leading em space, tab, CRLF, two no-break spaces, narrow no-break space, trailing space.
#    Same as 'The payload shall respond within 10 ms.'
printf '\342\200\203The payload\tshall respond\r\n within\302\240\302\24010\342\200\257ms. \n'
#    2febd94b788aebb895def4a22dcedd1bcf4ffcb1a144af80e62a4ddde4ca7c6a
# 3. U+0085 (NEL) between two sentences. Same as with an ordinary space.
printf 'The payload shall log each fault.\302\205It shall not log a fault twice.\n'
#    082da409b599248b4a778d269c7a05e180c344f73a72bc4fa6b9da27f5cbb512
# 4. A zero-width space (U+200B) is not whitespace: it is kept, and hashed.
#    Not 2febd94b... (vector 2), and not 228d43eb... ('...within 10ms.').
printf 'The payload shall respond within 10\342\200\213ms.\n'
#    d11762abf7cd037e3b177b5a5e4f395a8faf2ea5754dbe839c821e7784b60d5f
```

The shell function below is a **convenience, not the reference**. It matches the reference on every machine for text whose only whitespace is ASCII (space, tab, line feed, vertical tab, form feed, carriage return). For anything else it depends on the locale and on which `tr` is installed: macOS `tr` in a UTF-8 locale passes vectors 1 and 2 but not 3 (it does not treat U+0085 as a space); under `LC_ALL=C`, and with GNU `tr` in any locale (it works on bytes, not characters), vectors 1 to 3 all fail. Run the vectors through it before relying on it, and use the reference where they fail. A result of `e3b0c442...` is the hash of nothing: a stage of the pipeline rejected the input, which is what macOS `tr` does in a UTF-8 locale with text that is not UTF-8.

```bash
clause_sha256() {
  tr -s '[:space:]' ' ' | sed -e 's/^ //' -e 's/ $//' | tr -d '\n' \
    | shasum -a 256 | cut -d' ' -f1
}
```

For a clause copied from a PDF or a plain-text source, `scripts/clause-hash.py --text` is the **reference-exact alternative** to that function: it reads one clause from standard input and prints its fingerprint, normalised by the same code as a `.docx` clause, in any locale. Every `printf` line above piped into it prints the fingerprint in its comment. Paste the body without its heading. The input must be UTF-8 and is refused if it is not, and the text is never printed. With `--key-file KEYFILE` it prints the keyed fingerprint, the scheme and the `key_id` instead, and `--title --key-file KEYFILE` gives the `title_hmac` of a heading the same way.

Requirement text from a controlled document is never copied into the register, the REQ artifact, an issue, or a commit message. Number, label, level, the fingerprints of text and title, and the project's own applicability reading are enough for anyone holding the document to re-verify.

#### A marked source gets a keyed fingerprint

A plain fingerprint lets anyone who holds the register confirm a guess at the text: hash candidate wordings until one matches. For a long clause that is no disclosure. For a short one (a single number, a yes/no, one choice from a short list, a sentence that differs from a public standard by one value) the fingerprint gives away the content it was meant to avoid storing.

A salt stored next to the hash, as with passwords, does not fix this. Whoever reads the register reads the salt and includes it in every guess. The value mixed in has to be secret. So the scheme follows the source's marking:

| Source | `scheme` | Fingerprint | Who can verify a row |
|---|---|---|---|
| Public | `sha256` | SHA-256 of the normalised text | Anyone with the published text |
| Marked or controlled (any `marking` other than `public`) | `hmac-sha256` | HMAC-SHA-256 of the same normalised text, under a secret key | Only someone holding the key, which means only someone authorised to hold the document |

**The tradeoff, accepted on purpose.** A keyed row cannot be verified by an outsider, a public CI run, or a reviewer who has not been given the key. To them it is an opaque value that changes when the text changes. That is the point: the people who can check the row are the people who may read the clause. A public source keeps the plain hash so that anyone can check it.

**Key handling.**

1. **One key per controlled source, or per handling boundary.** Generate it from the system's random source, 32 bytes as hex: `umask 077; openssl rand -hex 32 > KEYFILE`. A passphrase is not a key: a guessable key puts the short clauses back within reach.
2. **The key lives with the controlled copy of the document, under the same handling.** Same storage, same access list, same marking. Anyone authorised to hold the document can hold the key; nobody else can.
3. **The key never enters the repository.** Not in a commit, a commit message, an issue, a fixture, or an ignored file that a later `git add` could pick up. It is not a CI secret either, unless the CI system is itself inside the boundary that holds the document.
4. **The key stays out of logs and process listings.** Pass tools the path of the key file, never the key. An argument is visible in `ps` to every user of the machine and is kept in shell history.
5. **`key_id` identifies the key without disclosing it.** It is the first 8 hex digits of the HMAC-SHA-256 of the fixed string `clause-hash key id` under the key. Because it is computed from the key, a row names the key it needs, and a wrong key is reported as a wrong key instead of as changed text on every row.
6. **Rotate when** someone who held the key loses access to the document, the key may have been exposed (it appeared in a log, a shared terminal, a repository), or the document's handling changes. To rotate: verify every keyed row with the old key against the controlled copy, fingerprint again with the new key, and commit the new fingerprints and `key_id`s as one change. Verify first, so a rotation cannot hide drift. Keep the old key with the controlled copy for as long as old revisions of the register need to be checked, then destroy it the way the document would be destroyed.
7. **An exposed key is an incident, not just a rotation.** Every fingerprint made with it, including those in the repository's history, is from then on a plain fingerprint. Rotation protects new rows. It does not take the old ones back.

`scripts/clause-hash.py --key-file KEYFILE` follows these rules: it reads the key from a file, refuses a file that group or others can read, refuses a key shorter than 32 bytes, and prints the `key_id` but never the key. With `--register` it checks each row under that row's own scheme. A keyed row whose key was not supplied is reported as `no-key` and the run exits 2: an unchecked row is an error, not a pass and not drift.

The same computation in shell, as a cross-check:

```bash
clause_hmac_sha256() {   # usage: clause_hmac_sha256 KEYFILE < clause-text
  tr -s '[:space:]' ' ' | sed -e 's/^ //' -e 's/ $//' | tr -d '\n' \
    | openssl dgst -sha256 -mac HMAC -macopt "hexkey:$(tr -d '[:space:]' <"$1")" \
    | sed 's/^.*= *//'
}
printf 'clause-hash key id' | clause_hmac_sha256 KEYFILE | cut -c1-8   # the key_id
```

`openssl` takes an HMAC key only as an argument, so this function breaks rule 4 for as long as the command runs. Use it on a single-user machine inside the boundary. Anywhere else, use the script, which never puts the key on a command line.

**Short clauses.** With a keyed fingerprint, a short clause can no longer be confirmed by guessing, so the fingerprint alone no longer carries the source's marking. Two cases remain where it does, and the row's fingerprint is then left out of any register kept outside the boundary (the row stays, as `pending` there, and is fingerprinted in the copy kept with the document):

- A marked source that is still on plain `sha256`, for any clause short enough to enumerate. Pick a threshold and write it at the top of the register; 40 characters of normalised text is a reasonable start. Length is a stand-in for guessability, so a longer clause whose only unknown is one number counts as short.
- A project that wants defence in depth against a key exposure it has not yet noticed, for the same short clauses.

#### A marked source's title is withheld, and fingerprinted

A heading is the document's own words. Storing it verbatim copies source text into the register, one clause at a time, and a list of a controlled document's headings is an outline of it. So the title is handled by the format, not by a reminder:

| Row | `label` | `title` | `title_hmac` |
|---|---|---|---|
| Public or unmarked source | required | the heading, verbatim | empty |
| Marked source, register kept **outside** the boundary | required | **empty** | required |
| Marked source, copy of the register kept **inside** the boundary | required | the heading, verbatim | required |

- **`label` is the project's own name for the clause** and is what every reader sees. Write it from the project's side: what the project uses the clause for, in the vocabulary of its own requirements ("relay window", "power-on timing"). Do not make it by shortening or rewording the heading, which only copies the heading less exactly. If no label can be written without leaning on the heading, use the requirement area and a sequence number.
- **`title_hmac` is the clause fingerprint applied to the heading**: HMAC-SHA-256 of the heading without its clause number, normalised exactly as clause text is, under the row's key (the one `key_id` names). Same scheme, same key, same key handling as above. `printf '%s' "$heading" | clause_hmac_sha256 KEYFILE` computes it, and `clause-hash.py --key-file KEYFILE` prints it for every clause. A plain hash is never used for a title: headings are short and built from a small vocabulary, which is the case a plain fingerprint gives away.
- **The inside copy is the outside copy plus the titles.** Both carry the same `label` and `title_hmac`, so the outside register is made by emptying one column, and the two report the same moves. Inside, the script checks that each `title_hmac` is the fingerprint of the `title` beside it.
- **Renumbering detection still works.** When a registered number comes back `CHANGED` or `absent`, the diff looks first for the row's text fingerprint under another number (the clause moved unchanged), then for its `title_hmac` under exactly one other number (the clause moved and was reworded). It answers by number: `now 4.3.1.1, text changed`. For a number that is still there, the reader cannot compare titles, so the diff says what the titles would have: `title same` (reworded in place) or `title differs` (the number now holds another clause). All of this needs the key and the document, so it runs inside the boundary; the output names no heading and can be recorded outside it.
- **Matching is exact.** Verbatim titles are compared ignoring case, because a human can see that a recapitalised heading is the same heading. A fingerprint cannot be compared loosely: whitespace is normalised and nothing else is, so a heading whose capitalisation or wording changed reads as `title differs` and the move is found only if the text is unchanged. That errs toward asking a human to look.
- **The check is enforced.** `clause-hash.py --register` assumes the register lives outside the boundary. There it refuses, with exit 2, a row whose `marking` is anything other than `public` or empty and whose `title` is filled, and it prints no title of a marked source: rows are shown by `label`. `--boundary inside` is for the copy kept with the document. A row with no `label` is refused in either place.

#### What a keyed fingerprint does not cover

The key protects the fingerprints. It does nothing for the rest of the row, and it does not settle what may be published.

- **`label` is only as safe as the project makes it.** The format keeps the heading out; it cannot tell that a label is a paraphrase of one. See the rule for writing labels above.
- **`clause` and `level` are derived from the source.** A clause number and one keyword say little, but they are still facts about a controlled document.
- **Equal texts give equal fingerprints under one key.** This is what lets the diff find a clause that moved, and it also shows that two clauses read the same. The same holds for titles: two clauses with the same heading have the same `title_hmac`. Use one key per source so the comparison stops at the document's edge.
- **Whether any of this may sit in an unmarked repository is a determination, not a calculation.** A value derived from controlled information carries that information's marking until the authority for the document says otherwise. The keyed fingerprint is the technical argument that the value discloses nothing. It does not make the decision. Get the decision for the register as a whole (numbers, labels, levels, keyed fingerprints of text and title) before the first row from a marked source is committed, and record who made it.

### 3. A row without a fingerprint is provisional

A clause known only from an image, a quotation in an email, or a reviewer's recollection gets a row, because the project does need to trace to it. The row has an empty `text_sha256` and reads as `pending` until the file is available. Requirements that trace only to pending rows are provisional, and so is any verification evidence written against them.

This makes the gap visible instead of hiding it inside a confident-looking citation.

### 4. On a new revision, diff clause by clause

When a new revision or working version arrives, do not re-point the register at it. Re-hash every registered clause against the new document and read the result:

| Status | Meaning | Action |
|---|---|---|
| `same` | Same number, same fingerprint | Update `revision`; evidence stands. |
| `CHANGED` | Same number, different fingerprint | Read the clause again. Either the words changed or the number now holds a different clause; the title tells you which. Where the title is withheld, the diff reports `title same` or `title differs` from its fingerprint. |
| `absent` | Number no longer exists | Find where the clause went, or confirm it was deleted. |
| `pending` | Row has no fingerprint | Fingerprint it now if the file allows. |

Only `same` is safe to carry forward without a human reading the clause.

### 5. Carry a renumbering map while two revisions are in play

Whenever the diff reports a move, or a reviewer is working from a different revision than the one in force, record the mapping next to the register:

```
Rev C 4.2.6 -> Rev D 4.3.1.1 (Relay Link Communication); text changed
Rev D 4.2.6 is a different clause (Thermal Sensor Polling)
Rev C 4.2.8 (Legacy Bus Termination) deleted in Rev D
```

Cite the in-force number. When someone quotes the other revision, map first, then answer. For a marked source the map kept outside the boundary carries the project's label in place of the title: `Rev C 4.2.6 -> Rev D 4.3.1.1 (relay window); text changed`.

### 6. The register is the source; machine formats are generated

The register is the file a human edits. The Requirements REQ JSON takes the clause as `section` and the document with its revision as `standard`, generated from the register rather than maintained beside it. A revision change is then one edit and a regeneration, not a hunt through every artifact that mentions a clause number.

## Worked example (synthetic)

`EX-IRD-100`, an invented interface requirements document. The project read Rev C; Rev D has just been issued. The clause texts are printed here only because they are invented. For the same reason the example treats the document as public, so every row is plain `sha256`, keeps its verbatim title, and can be reproduced by a reader. A row from a marked source is shown at the end.

| Rev | Clause | Title | Text |
|---|---|---|---|
| C, D | 4.1.2 | Power-On Sequence | The payload shall complete its power-on sequence within 30 seconds of bus power being applied. |
| C | 4.2.6 | Relay Link Communication | The payload should limit relay link transmissions to its assigned window. See 4.2.2 for window assignment. |
| C | 4.2.8 | Legacy Bus Termination | The payload shall terminate the legacy bus with a 120 ohm resistor. |
| D | 4.2.6 | Thermal Sensor Polling | The payload shall report thermal sensor readings at least once every 10 seconds. |
| D | 4.3.1.1 | Relay Link Communication | The payload shall limit relay link transmissions to its assigned window. See 4.3.1 for window assignment. |

Register before, read against Rev C (tab-separated; fingerprints shortened here to twelve characters for width, stored in full):

```
# in force: EX-IRD-100 Rev C, confirmed 2026-01-15
document    revision  clause  label             title                      level   text_sha256   scheme  key_id  title_hmac  read_from                marking  requirements
EX-IRD-100  C         4.1.2   power-on timing   Power-On Sequence          shall   0d7d07be6305  sha256                      library copy, .docx      public   REQ-1.1
EX-IRD-100  C         4.2.6   relay window      Relay Link Communication   should  8903e11d7d2e  sha256                      library copy, .docx      public   REQ-2.3
EX-IRD-100  C         4.2.8   bus termination   Legacy Bus Termination     shall   5780c4db77c4  sha256                      library copy, .docx      public   REQ-3.1
EX-IRD-100  D         4.4.3   fault reporting   Fault Annunciation         shall                 sha256                      reviewer's screenshot    public   REQ-4.2
```

Diff against Rev D (rows are shown by label):

```
4.1.2  power-on timing  same
4.2.6  relay window     CHANGED
4.2.8  bus termination  absent
4.4.3  fault reporting  pending
```

What each line turned out to mean:

- **4.1.2 `same`.** Bump the revision; REQ-1.1 and its evidence stand.
- **4.2.6 `CHANGED`.** Rev D's 4.2.6 is titled Thermal Sensor Polling. The number was reused; the clause the project cares about moved to 4.3.1.1. There, the fingerprint is `4458d42612ce`, not `8903e11d7d2e`: "should" became "shall" and the cross-reference moved. REQ-2.3 goes from recommended to mandatory, and its evidence has to be re-examined. A trace keyed on the number would have kept pointing at 4.2.6 and reported nothing.
- **4.2.8 `absent`.** Deleted in Rev D. REQ-3.1 loses its source and needs a decision: retire it, or keep it as a project-derived requirement with its own rationale.
- **4.4.3 `pending`.** Still known only from a screenshot. REQ-4.2 stays provisional.

Register after:

```
# in force: EX-IRD-100 Rev D, confirmed 2026-03-02
document    revision  clause   label             title                      level  text_sha256   scheme  key_id  title_hmac  read_from                marking  requirements
EX-IRD-100  D         4.1.2    power-on timing   Power-On Sequence          shall  0d7d07be6305  sha256                      library copy, .docx      public   REQ-1.1
EX-IRD-100  D         4.3.1.1  relay window      Relay Link Communication   shall  4458d42612ce  sha256                      library copy, .docx      public   REQ-2.3
EX-IRD-100  D         4.4.3    fault reporting   Fault Annunciation         shall                sha256                      reviewer's screenshot    public   REQ-4.2
```

The full fingerprints, reproducible from the texts above with `clause_sha256`:

```
4.1.2    C, D  0d7d07be6305bfefc31e396a466c5c27dffe0c196b8134a1b08deaf4b38d120a
4.2.6    C     8903e11d7d2e6b067c12543c8178d6143d1ba7a12f13c08820a0304298958c5b
4.2.8    C     5780c4db77c43d90d96e8a621ba87fc2779db0239bce3ddf97d866d0520614fd
4.2.6    D     a08e79c8113e93952b8af166da01eba9b53589268c841ad1dd58425754c4267c
4.3.1.1  D     4458d42612ce453756a0280c0b51d7c16d9cf04b4b1ccd3ed8f76e20823a0282
```

A row from a marked source looks like this in the register kept outside the boundary. `EX-ICD-200` and its marking are as invented as the rest:

```
document    revision  clause  label        title  level  text_sha256   scheme       key_id    title_hmac    read_from               marking  requirements
EX-ICD-200  B         5.2.1   RF safing           shall  29a6c8055235  hmac-sha256  e3ef47ed  85f8e2867d7d  controlled copy, .docx  CUI      REQ-5.1
```

The `title` cell is empty. The copy kept with the document is the same row with the heading filled in, which this template can print only because the heading is invented:

```
document    revision  clause  label        title                level  text_sha256   scheme       key_id    title_hmac    read_from               marking  requirements
EX-ICD-200  B         5.2.1   RF safing    Transmitter Inhibit  shall  29a6c8055235  hmac-sha256  e3ef47ed  85f8e2867d7d  controlled copy, .docx  CUI      REQ-5.1
```

Suppose Rev C of `EX-ICD-200` moves the clause to 5.4.2, rewords it, and reuses 5.2.1 for something else. Run inside the boundary against the outside register, the diff reads:

```
5.2.1  RF safing  CHANGED  title differs; now 5.4.2, text changed
```

The number now holds a different clause, and the registered one is at 5.4.2. No heading was stored, and none is printed.

There is nothing here to reproduce. The key that made these fingerprints was generated for the example and discarded, and no key is published in this template or its tests. A reader without the key can see that the row exists and would see it change. That is the tradeoff of section 2, at the size of one row.

## Worked example (real): NIST SP 800-53, Rev 4 to Rev 5

The example above is invented so its text can be printed. This one is a real, openly published standard that changed a great deal between revisions, so anyone can fetch the same files and check every fingerprint. The source is NIST's own OSCAL catalog of SP 800-53, public domain in the United States and CC0 worldwide. Provenance, checksums, the licence finding and the full Configuration Management family are in [`corpus/nist-sp-800-53/`](corpus/nist-sp-800-53/).

The document rows below are real. The project and its `REQ` ids are invented. The project read Rev 4 (with updates to 2015-01-22); Rev 5.2.0 is now the one in force. Fingerprints are shortened to twelve characters for width; the full values are in [`register-rev4-cm.tsv`](corpus/nist-sp-800-53/register-rev4-cm.tsv).

```
# in force: NIST SP 800-53 Rev 4 (updates to 2015-01-22)
document        revision  clause   label    title                                  level  text_sha256   scheme  key_id  title_hmac  read_from           marking  requirements
NIST SP 800-53  4         CM-2(1)  CM-2(1)  Reviews and Updates                    -      84f3c28e6915  sha256                      NIST OSCAL catalog  public   REQ-5.1
NIST SP 800-53  4         CM-3     CM-3     Configuration Change Control           -      0ce4817f460c  sha256                      NIST OSCAL catalog  public   REQ-5.2
NIST SP 800-53  4         CM-5(3)  CM-5(3)  Signed Components                      -      d67101994c35  sha256                      NIST OSCAL catalog  public   REQ-5.3
NIST SP 800-53  4         CM-7(4)  CM-7(4)  Unauthorized Software / Blacklisting   -      0262a8563855  sha256                      NIST OSCAL catalog  public   REQ-5.4
NIST SP 800-53  4         CM-8(5)  CM-8(5)  No Duplicate Accounting of Components  -      a2b38ca58026  sha256                      NIST OSCAL catalog  public   REQ-5.5
```

Re-hashed against Rev 5.2.0 (`scripts/oscal-clause-hash.py --register`):

```
CM-2(1)  Reviews and Updates                    withdrawn  incorporated into CM-2 (Baseline Configuration)
CM-3     Configuration Change Control           CHANGED
CM-5(3)  Signed Components                      withdrawn  moved to CM-14 (Signed Components)
CM-7(4)  Unauthorized Software / Blacklisting   CHANGED    title now Unauthorized Software — Deny-by-exception
CM-8(5)  No Duplicate Accounting of Components  withdrawn  incorporated into CM-8 (System Component Inventory)
```

What each line means:

- **CM-3 `CHANGED`.** Same number, same title, fingerprint `19dce3944ed9` instead of `0ce4817f460c`. Read it again: among other edits, impact analyses now cover privacy as well as security. REQ-5.2 and its evidence need a second look.
- **CM-7(4) `CHANGED`, retitled.** The title changed and the number did not. The title difference alone does not show a reused number; here the subject is the same and the terminology moved on. A human decides which, by reading.
- **CM-5(3) `withdrawn`, moved.** The number is still listed in Rev 5, marked withdrawn, with a pointer to CM-14. The register row is re-pointed to CM-14 and re-fingerprinted (`e2509e0a069c`): the control moved and its text changed too.
- **CM-2(1) and CM-8(5) `withdrawn`, incorporated.** The enhancement no longer exists on its own; its content was folded into the base control. REQ-5.1 and REQ-5.5 now trace to CM-2 and CM-8, each a larger clause than the one that was read.

### Withdrawn, not reused

`withdrawn` is the `absent` row of the status table with the answer supplied by the document. Between these two revisions SP 800-53 removed no control number and handed none to a different control. A retired control stays in the catalog under its number, marked withdrawn, with a pointer: **moved to** when it now lives under a new number, **incorporated into** when it was folded into another control.

Set that beside `EX-IRD-100`, where Rev D gave 4.2.6 to an unrelated clause:

| | Number reused (`EX-IRD-100` 4.2.6) | Number withdrawn (SP 800-53 CM-5(3)) |
|---|---|---|
| A trace keyed on the old number | Points at a different requirement, and looks valid | Points at a row that says "withdrawn, see CM-14" |
| Finding where the clause went | Search the new revision by title, and hope the title survived | Read the pointer |
| What the diff reports | `CHANGED`, and only a human reading the title can tell why | `withdrawn`, with the destination |
| Renumbering map | The project has to build and keep it | The document carries it |

When a project owns a requirements document, this is the convention to follow: **retire a number, never recycle it, and say where the content went.** When it only consumes one, it cannot count on that, which is why the register fingerprints the text rather than trusting the number.

Three things the real document showed that the invented one could not:

1. **Across the whole catalog nothing is `same`.** Of 826 Rev 4 controls with text, 739 are `CHANGED` and 87 withdrawn. Rev 5 rewrote every control in the imperative ("The organization develops ..." became "Develop ..."). A fingerprint says the text differs, never by how much. After a rewrite on that scale the diff's answer is "read all of it", which is right, and the titles, the pointers and the list of 274 new controls are what make the reading tractable.
2. **A document's own map still has to be checked.** One withdrawn control (SC-19) has no pointer, only a reason in prose. One number withdrawn in Rev 4 (SI-2(4)) is active again in Rev 5 under the same title: brought back, not reused, but a register that treated "withdrawn" as final would be wrong about it.
3. **The extraction is part of the fingerprint.** OSCAL stores a control as nested items and parameter placeholders, not as a paragraph, so the tool has to state how it assembles the text before the hash means anything. The same holds for a PDF or a `.docx`: `read_from` is not decoration.

To reproduce:

```bash
scripts/corpus-fetch.sh templates/corpus/nist-sp-800-53 /tmp/sp800-53    # pinned files, checksums verified
scripts/oscal-clause-hash.py --family cm /tmp/sp800-53/NIST_SP-800-53_rev4_catalog.json
scripts/oscal-clause-hash.py --diff --family cm --old-label 'Rev 4' --new-label 'Rev 5' \
  /tmp/sp800-53/NIST_SP-800-53_rev4_catalog.json /tmp/sp800-53/NIST_SP-800-53_rev5_catalog.json
scripts/oscal-clause-hash.py --text 'CM-5(3)' /tmp/sp800-53/NIST_SP-800-53_rev4_catalog.json | clause_sha256
```

The last line prints the full `d67101994c35...` fingerprint from the text itself, using the shell function in section 2. `--text` here prints the clause, which is acceptable because this source is public. `clause-hash.py` is meant for documents that are not and has no mode that prints text: its own `--text` goes the other way, reading a clause from standard input and printing only the fingerprint, so `| scripts/clause-hash.py --text` in place of `| clause_sha256` gives the same result from the reference.

## Rules to hold the line

1. **No bare clause numbers.** Every citation, in any artifact, is document + revision + number + title (the project's label, for a marked source), or a pointer to a register row that has them.
2. **No fingerprint, no baseline.** A requirement that traces only to pending rows is provisional and is labelled so wherever it appears.
3. **Diff before you verify.** No verification evidence is written against a newer revision until the diff has been run and every row that is not `same` has been read by a human.
4. **A marked source is never fingerprinted without a key, and the key is never in the repository.** A plain hash of a short controlled clause is a copy of it for anyone willing to guess.
5. **Never copy controlled text to make the trace easier to read.** That includes headings: outside the boundary a marked row has a `label` and a `title_hmac`, and no `title`. If the trace is hard to follow without the words, improve the label and the project's applicability reading, which are the project's own text.
6. **Re-hash in the test suite when the source is present.** The document cannot be committed, and neither can its key, so the check skips where they are absent and fails on drift where they are not. A register that is only checked by hand is checked once.

## What goes wrong if you don't have this

- A trace that passes every structural check (no orphans, every requirement cited) while pointing at a clause about something else.
- Evidence rejected at review for answering text the reviewer is no longer holding, discovered at the review rather than before it.
- A guideline that became a requirement in a working version, noticed only when someone reads the clause for an unrelated reason.
- Clause text pasted into a trace table "for convenience", which is the leak the [synthetic fixtures](synthetic-fixtures-for-cui-projects.md) pattern exists to stop.

## Files in this template

- `requirements-source-register.md` (this doc)
- [`scripts/clause-hash.py`](../scripts/clause-hash.py): reference extraction for `.docx`, standard library only. `clause-hash.py DOC.docx` lists clause, title, level and fingerprint; `--diff OLD.docx NEW.docx` prints the statuses and the renumbering map; `--register REGISTER.tsv DOC.docx` re-hashes a register and exits 1 on drift. With `--key-file` the listing adds `title_hmac` and leaves the title out, and `--diff` and `--register` name no heading of a marked source, unless `--boundary inside` says the output stays with the document. It never prints clause text. It reads clause numbers typed in heading text, and computes the ones Word numbers automatically from `word/numbering.xml` and the heading styles. Limits: only decimal multi-level numbers (`4.3.1.1`) are computed. A heading numbered with letters, roman numerals, a prefix such as "Annex", or a restart rule it does not model stops the run with a message instead of a guessed number, and numbers that come from fields are not read at all. The computed numbers follow the file format's rules, not Word itself, so compare the listing with the document as Word shows it.
- [`scripts/clause-hash-test.sh`](../scripts/clause-hash-test.sh): its tests, on synthetic `.docx` files built from the synthetic worked example above, each revision once with typed clause numbers and once with automatic numbering
- [`scripts/oscal-clause-hash.py`](../scripts/oscal-clause-hash.py): the same fingerprint, diff and register re-hash for an OSCAL catalog (JSON), standard library only. It adds a `withdrawn` status with the document's own pointer, and `--text` to print the fingerprinted text of one control from a public source.
- [`corpus/`](corpus/): public standards run through this pattern, with pinned sources, register rows, fingerprints and revision diffs. First entry: NIST SP 800-53 Rev 4 to Rev 5, the real worked example above.
- [`scripts/corpus-fetch.sh`](../scripts/corpus-fetch.sh) and [`scripts/corpus-test.sh`](../scripts/corpus-test.sh): fetch the pinned sources and verify their checksums; rebuild the corpus from them and fail on any difference (skips when offline)

When adopting in a new project:
1. List the governing documents and state, for each, the revision in force and where that was confirmed.
2. For each marked or controlled document, get the determination that its register rows may be kept where the register will live, then generate a key and store it with the controlled copy.
3. Create the register with one row per clause the project traces to, each with a label in the project's own words. Fingerprint every clause available as a file, keyed for a marked source and plain for a public one; leave the rest pending. For a marked source, store `title_hmac` and leave `title` empty outside the boundary.
4. Point existing requirements at register rows and remove bare clause numbers from other artifacts.
5. Script the extraction for the format the documents arrive in, so the fingerprint and the diff are one command each. The extraction is format-specific; the normalisation rule and the four statuses are not. For `.docx`, start from `scripts/clause-hash.py` and check its listing against the document before trusting it.
6. Add the re-hash check to the test suite, skipping when the source document is absent.
7. On every new revision or working version: diff, read what is not `same`, update the renumbering map, then regenerate the REQ artifact.

## Maps to Requirements and Verification

The Requirements stage gains a stable answer to "which text does this requirement come from", and a rule for when a requirement is not yet baselined. Verification gains a precondition: the diff runs before evidence is written against a newer revision. Pairs with [synthetic fixtures](synthetic-fixtures-for-cui-projects.md): that one keeps controlled *data* out of the repo while keeping tests, this one keeps controlled *text* out of the repo while keeping the trace.
