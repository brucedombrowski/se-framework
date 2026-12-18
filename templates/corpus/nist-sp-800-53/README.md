# NIST SP 800-53, Rev 4 to Rev 5

*Security and Privacy Controls for Information Systems and Organizations* (Rev 5; the Rev 4 title is *Security and Privacy Controls for Federal Information Systems and Organizations*). The control catalog this repo already cites (CM-3, CM-7), in two revisions that differ a great deal.

## Source and licence

| | Rev 4 | Rev 5 |
|---|---|---|
| Revision as read | 4, with updates to 2015-01-22 | 5.2.0 |
| File | `NIST_SP-800-53_rev4_catalog.json` | `NIST_SP-800-53_rev5_catalog.json` |
| Format | OSCAL catalog, JSON | OSCAL catalog, JSON |
| Published by | NIST, in [usnistgov/oscal-content](https://github.com/usnistgov/oscal-content) | same |
| Pinned at | commit `f0de6d8d8c059d374f15e0ae07508d82e370fc1d` (2026-10-22) | same |

URLs, SHA-256 checksums and sizes are in [`SOURCES.tsv`](SOURCES.tsv).

**Licence finding (checked 2026-11-21).** The repository's [`LICENSE.md`](https://github.com/usnistgov/oscal-content/blob/f0de6d8d8c059d374f15e0ae07508d82e370fc1d/LICENSE.md) at the pinned commit states that the project, as a work of the United States government, is in the public domain within the United States, and that copyright and related rights are waived worldwide under CC0 1.0. Titles, fingerprints and derived diffs may be committed, and so could the text. The text is left out anyway: the corpus exercises the pattern as it is used on controlled documents, where the text cannot be stored. CC0 asks that use not imply endorsement: NIST has not reviewed or endorsed anything here.

NIST describes these files as intended to faithfully represent the control content of the published documents. They are NIST's rendering of the publication, not the PDF itself.

"Rev 5" is not one revision. The catalog read here is release 5.2.0; 5.1.1 and the original Rev 5 came before it. The register rows say `5.2.0`, which is the template's point about `revision`: "the current one" is not a revision.

## Scope

The **CM (Configuration Management)** family in full: every control and control enhancement. One family is small enough to read line by line, and CM has every case: reworded controls, retitled controls, withdrawn controls incorporated elsewhere, one moved to a new number, and new controls. For the whole catalog only the counts are kept, in [`summary-rev4-rev5-all.txt`](summary-rev4-rev5-all.txt).

## Files

| File | Rows |
|---|---|
| [`register-rev4-cm.tsv`](register-rev4-cm.tsv) | 50 controls with a statement, Rev 4 |
| [`register-rev5-cm.tsv`](register-rev5-cm.tsv) | 56 controls with a statement, Rev 5.2.0 |
| [`withdrawn-rev4-cm.tsv`](withdrawn-rev4-cm.tsv) | 5 numbers already withdrawn in Rev 4 |
| [`withdrawn-rev5-cm.tsv`](withdrawn-rev5-cm.tsv) | 10 numbers withdrawn in Rev 5.2.0 |
| [`diff-rev4-rev5-cm.txt`](diff-rev4-rev5-cm.txt) | Status of every Rev 4 CM control in Rev 5, then the renumbering map |
| [`summary-rev4-rev5-all.txt`](summary-rev4-rev5-all.txt) | Whole-catalog counts, and the three numbers where the withdrawn convention has a gap |
| [`worked-example-rev4-register-against-rev5.txt`](worked-example-rev4-register-against-rev5.txt) | The five-row re-hash printed in the register template's worked example, so that block cannot drift from the data |

The register files use all of the template's columns. `label` is the control ID, because a public source needs no paraphrase and the ID is what NIST readers use; `scheme` is `sha256`; `key_id` and `title_hmac` are empty (they belong to keyed, marked sources). They are a fixture, not a project register: `requirements` is empty and no revision is "in force".

## What is fingerprinted

The control **statement**, and only that: not the discussion, the related controls or the assessment procedures. OSCAL holds a statement as nested items with parameter placeholders, so it is put back into text by a fixed rule (item labels kept, `[Assignment: organization-defined ...]` and `[Selection: ...]` written as the publication prints them), then fingerprinted exactly as the template defines. The rule is stated in full at the top of [`scripts/oscal-clause-hash.py`](../../../scripts/oscal-clause-hash.py).

To see the text behind any fingerprint and hash it yourself with the template's `clause_sha256`:

```bash
scripts/corpus-fetch.sh templates/corpus/nist-sp-800-53 /tmp/sp800-53
scripts/oscal-clause-hash.py --text 'CM-5(3)' /tmp/sp800-53/NIST_SP-800-53_rev4_catalog.json | clause_sha256
# d67101994c35704b888f5dfd1319fbdcd99a3c0bc57201a0e859ac8491816c49
```

A fingerprint taken from the PDF will match only if the text is assembled the same way. That is the general rule, seen on a real document: the extraction is format-specific, and a register has to say which extraction produced its fingerprints (`read_from`).

`level` is `-` on nearly every row. SP 800-53 states controls in the imperative and does not use shall / should / may to grade them.

## What the diff found

CM family, Rev 4 to Rev 5.2.0:

| | Count |
|---|---|
| Rev 4 controls with text | 50 |
| `same` | 0 |
| `CHANGED` (same number, different text) | 45, of which 18 also changed title |
| withdrawn in Rev 5 | 5: 1 moved (CM-5(3) to CM-14), 4 incorporated into another control |
| `absent` (number gone) | 0 |
| Numbers already withdrawn in Rev 4 | 5, all still listed as withdrawn; 2 now point at a more specific control |
| New in Rev 5 | 11 |

Whole catalog: 826 Rev 4 controls with text, 0 `same`, 739 `CHANGED`, 87 withdrawn (33 moved, 53 incorporated, 1 with no pointer), 0 `absent`; 274 new controls; 255 titles changed.

Three things worth taking from it:

1. **Nothing is `same`.** Rev 5 rewrote every control from "The organization develops ..." to the imperative "Develop ...", among other changes. A fingerprint reports that the text differs, never by how much, so across a rewrite like this the diff says "read all of it again", which is the correct answer for a major revision. Titles, the withdrawn pointers and the list of new controls are what make that reading tractable.
2. **No number went missing, and none was given to a different control.** Every withdrawn number is still listed, marked withdrawn, and in all but one case says where its content went: `moved to` when the control now lives under a new number, `incorporated into` when it was folded into another. A trace to Rev 4 CM-5(3) lands on a row that says "CM-14" instead of on an unrelated control. This is the opposite of the `EX-IRD-100` case in the template, where 4.2.6 was reused.
3. **The convention is good, not perfect.** SC-19 (Voice Over Internet Protocol) is withdrawn in Rev 5 with no machine-readable pointer; the publication explains it in prose. CP-10(3), already withdrawn in Rev 4, likewise has only prose. And SI-2(4) (Automated Patch Management Tools), withdrawn in Rev 4 as incorporated into SI-2, is active again in Rev 5 under the same title: a number brought back, not reused for something else, but a register that treated "withdrawn" as final would be wrong about it. A document's own renumbering map is evidence to check, not a substitute for the diff.

A move does not mean the text survived: CM-5(3) moved to CM-14 and the text changed with it.
