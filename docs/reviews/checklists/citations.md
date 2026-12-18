# Checklist: citations

How to review the repository's standards citations. The next review starts
here and updates this file.

- **Last run:** 2026-11-22, [record](../2026-11-22-citations.md) (#118).
- **Check:** [`scripts/citation-check.py`](../../../scripts/citation-check.py), tested by [`scripts/citation-check-test.sh`](../../../scripts/citation-check-test.sh).
- **Data:** [`docs/citations.tsv`](../../citations.tsv) (claims) and [`docs/citation-sources.tsv`](../../citation-sources.tsv) (documents).

## What is checked

| # | Check | Automated? | How |
|---|---|---|---|
| 1 | Every citation is in the register | Yes | `NEW` and `GONE` |
| 2 | A citing sentence has not been edited since it was verified | Yes | `CHANGED`: the register holds a fingerprint of the text |
| 3 | Every register row has been verified, or says why it cannot be | Yes | `UNVERIFIED` |
| 4 | Every cited document has a source row: revision, title, access, address | Yes | `UNKNOWN` |
| 5 | A revision named in the text is one the sources file lists | Yes | `REVISION` |
| 6 | An Access cell does not say Open for a paywalled document, or Paywalled for an open one | Yes | `ACCESS` |
| 7 | No document that is not open is a requirement's `standard` or sits under a "Normative" heading | Yes | `NORMATIVE`, with waivers |
| 8 | The source still has the bytes that were read | Yes, online | `CHECKSUM`, with `--online` |
| 9 | The section number exists and has the title given | **No** | Read the source's table of contents |
| 10 | The source says what the repository says it says | **No** | Read the section |
| 11 | The revision cited is the current one, or the text says it is not | **No** | The publisher's page |
| 12 | The access value in the sources file is still true | **No** | Open the address without logging in |
| 13 | Whether a citation should be normative | **No** | The owner decides |
| 14 | Whether a control fits the practice it is cited for | **No** | The owner decides. Where the project reads more into a control than its text says, the sentence says "the project's reading" (SA-11 for evidence currency) |

## Procedure

1. **Run the check.** `scripts/citation-check.py`. It should pass on `main`.
   If it does not, someone merged a citation without verifying it: treat
   each line as a finding.
2. **Run it online.** `scripts/citation-check.py --online`. It fetches every
   source, about 80 MB, and takes a few minutes.
   - `CHECKSUM` means the publisher replaced the file. Read the document
     again and re-verify every row that cites it.
   - `skipped` means the address did not answer. Open it in a browser.
3. **Look for new editions** (item 11). For each row of
   `docs/citation-sources.tsv`, compare `revision` with the publisher's
   page. A new edition can renumber sections without changing the address.
4. **Read each claim against its source** (items 9 and 10). The list, with
   line numbers: `scripts/citation-check.py --list`. Fetch sources into an
   empty temporary directory, not into the repository.
5. **Fix or flag.** Fix a wrong section, title, revision or Access cell.
   Flag a question of fit or of normative status for the owner, in the
   record.
6. **Update the register.** `scripts/citation-check.py --update --verified YYYY-MM-DD`
   dates every row that is new or was edited. Run it only after reading
   those rows' sources. Then set `verified` to `unverifiable` by hand, with
   a `note`, on any row you could not check.
7. **Write the record** as `docs/reviews/YYYY-MM-DD-citations.md`, and update
   this file.

## When a pull request adds or edits a citation

The check fails with `NEW` or `CHANGED`. The author of the change:

1. Reads the source, and adds a row to `docs/citation-sources.tsv` if the
   document is new: address, SHA-256 of the file (`shasum -a 256`), fetch
   date, access, and a `match` pattern that recognises a mention.
2. Runs `scripts/citation-check.py --update --verified YYYY-MM-DD`.
3. Commits the register with the change.

## The two files

**`docs/citation-sources.tsv`**, one row per document, edited by hand:

| Column | Holds |
|---|---|
| `document` | The name the register uses |
| `revision` | The revision or edition that was read. Every "Rev. N" the text may cite has to appear here |
| `title` | As printed on the source |
| `access` | `open` (full text free at the publisher's address), `mirror` (free, third-party copy only), `registration`, or `paywalled` |
| `url` | Where it was read |
| `sha256` | Of the bytes at `url`, or `-` for a page that is generated on each request |
| `fetched` | The date |
| `match` | A regular expression that recognises a mention of the document |
| `header` | A regular expression for a table header cell whose column cites the document, or `-` |
| `note` | What was confirmed, and what was not |

**`docs/citations.tsv`**, one row per claim, written by `--update`. Edit
only `verified` and `note` by hand:

| Column | Holds |
|---|---|
| `id` | `CIT-NNNN`. Stable; a dropped id is not reused |
| `document`, `section`, `location` | What is cited, and the file that cites it. `-` is a mention with no section |
| `claim` | A fingerprint of the sentences, list items or table cells in that file that make the claim |
| `revision`, `source`, `sha256`, `access` | Copied from the sources file |
| `verified` | A date, `unverifiable`, or `-` (not yet verified, which fails the check) |
| `note` | Why a row is unverifiable. A note that starts `waived:` turns off `ACCESS` and `NORMATIVE` for that file and document |

## Limits of the check

- **It finds citations by pattern.** A standard cited by a name the patterns
  do not know ("the agency's software release policy") is not found. Section
  numbers are attached to the nearest document named before them, to a table
  column's header, or to the heading above, which is a heuristic.
- **It does not scan** `CHANGELOG.md`, `docs/reviews/`,
  `docs/usage-reviews/`, the generated corpus data, or itself and its test
  (`scripts/citation-check.py`, `scripts/citation-check-test.sh`), which
  hold patterns and invented standards. `scripts/` is scanned since #118,
  shell files included: a comment or a printed string that names a standard
  is a claim, and so is a `standard` value in a test fixture.
- **A fingerprint covers the whole sentence or cell.** Rewording a sentence
  that cites a standard marks its rows `CHANGED` even when the citation
  itself did not move. That is on purpose: the claim is the sentence.
- **A checksum can only be kept for a fixed file.** Publisher catalogue
  pages, wikis and EverySpec downloads differ on every request.

## Open items carried to the next review

- 12 rows are `unverifiable`: ISO/IEC 25010 (iso.org refuses scripted
  requests), and the paywalled ISO/IEC/IEEE 29148, IEEE 1028 and
  ISO/IEC/IEEE 15288. The owner has no access to the first three (#118), so
  they stay that way until someone who has reads them.
- DI-IPSC-81442: find its ASSIST record and settle whether 81442A is the
  current one.
- The FAA manual has no publisher copy.
- The governing standards register for the framework itself,
  `docs/standards.md`: proposed under #118 and waiting for the owner's
  approval. The other judgment calls of the 2026-11-22 record are applied
  (its section 10).
- IEEE/EIA 12207 is named only as what superseded MIL-STD-498. Its title,
  edition and status were not read at its publisher.
- The viewer example's REQ-1.3 cites AC-2 for a role-lookup cache. The fit
  is loose; the example is synthetic and the requirement is marked deleted.
