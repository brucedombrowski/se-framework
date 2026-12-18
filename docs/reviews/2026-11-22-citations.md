# Citations review, 2026-11-22

Review record for issue #118 (deep review 2 of 6): every standards citation
in the repository checked against the text of its source.

- **Baseline:** `main` at `3816328`. Line numbers below are as of that commit.
- **Result:** 24 findings, none high. 10 are fixed in this PR (3 medium,
  7 low). 14 are flagged for the owner (5 medium, 9 low), grouped into the 10
  questions in section 8.
- **Citations checked:** 270 claims in 29 files, citing 35 documents. 257 are
  verified against the source, and 13 are marked unverifiable (section 6).
- **Sources fetched:** 27 documents as fixed files with a SHA-256 each,
  and about 50 catalogue, index and wiki pages (section 5).
- **Reviewer:** AI agent (Dev Lead worker). Not yet reviewed by the human.
- **Owner's answers:** given on #118, "all as recommended", and applied on
  2026-11-22. Section 10 says what changed. The status column of 4.2 is
  updated; the findings, counts and line numbers are left as they were written.
- **Prior record:** [2026-11-21 documentation review](2026-11-21-documentation-review.md) (#84).
  Its citation findings were re-checked (section 4).

## 1. What this review adds

The owner asked that every review leave reusable artifacts. This one adds:

| Artifact | What it is |
|---|---|
| [`scripts/citation-check.py`](../../scripts/citation-check.py) | Finds every standards citation in the repository and fails when one is new, edited, unverified or gone, or when it breaks one of the rules in section 2 |
| [`scripts/citation-check-test.sh`](../../scripts/citation-check-test.sh) | 65 tests on a synthetic repository, and one that runs the check on this repository |
| [`docs/citations.tsv`](../citations.tsv) | The citation register: 270 rows, one per document and section cited in one file, with a fingerprint of the citing text and the date it was verified |
| [`docs/citation-sources.tsv`](../citation-sources.tsv) | 35 source documents: revision, title, access, address, SHA-256 and fetch date |
| [`checklists/citations.md`](checklists/citations.md) | What was checked, how, what is automated and what still needs a reader |
| [`README.md`](README.md) | How to run every review check |

**The ratchet.** `scripts/citation-check-test.sh` ends by running the check
on the repository, so the loop over `scripts/*-test.sh` that every PR already
runs now fails when a citation is added or edited without being verified.

**Still manual:** reading the source. The check knows that a citing sentence
changed. It cannot know whether the sentence is true.

## 2. Scope and method

**In scope:** `README.md`, `phases/`, `templates/`, `docs/` and
`case-studies/`, in every text file type. `docs/reviews/` and
`docs/usage-reviews/` are records and were not scanned. The generated corpus
data under `templates/corpus/nist-sp-800-53/` is covered by
`scripts/corpus-test.sh`. `CHANGELOG.md` history was not rewritten.

**Also read, report only:** the citations in `scripts/` (four files). #117
reviews the scripts in parallel, so findings there are flagged and not fixed.

**Steps:**

1. Wrote the extractor, ran it, and compared its list with greps for each
   standard family, until nothing in the greps was missing from the list.
2. Fetched each source into an empty temporary directory and recorded its
   address and SHA-256.
3. For each claim, opened the source text (`pdftotext`, or the NIST OSCAL
   catalog for control titles and statements) and compared four things:
   - section number, revision and title;
   - what the source says against what the repository says it says;
   - the Access cell: is the full text free at the address given;
   - the open-standards default (#39, #103): is a standard that is not
     openly published made normative anywhere.
4. Fixed what was mechanical. Listed the rest for the owner.
5. Ran the check with `--online` to confirm each recorded checksum from a
   second fetch.

**Paywalled standards** were checked only on the publisher's public
catalogue page: designation, title, status. Their text was not read.

**Not counted as citations:** bare family names ("NIST, FIPS, IEEE") and the
domain examples in `README.md:166-168` (DO-178C, IEC 61508, HIPAA, SOX). They
name fields of use and claim nothing about a text.

**Status values:** *fixed here*; *flagged* (a judgment call, with its
question in section 8). After the owner answered: *applied (#118 answer N)*.

## 3. Environment

Local only (contract rule 6). Nothing was run on a hosted runner.

| Item | Value |
|---|---|
| Machine | Apple Silicon Mac (arm64), macOS 26.6.2 (25G83) |
| Shell | GNU bash 3.2.57 |
| Python | 3.14.0 (python.org build; it has no certificate store, which is why `--online` fetches with curl) |
| curl | 8.7.1 |
| pdftotext | 26.09.0 (Poppler) |
| pdfTeX | 1.40.29 (TeX Live 2026), to rebuild `docs/DI-SE-001-process-overview.pdf` |
| jq | 1.7.1 |
| Network | Used on 2026-11-22 to fetch the sources. About 105 MB in 77 files, in a temporary directory outside the repository, deleted after the review |
| Link check | 310 relative links in 44 Markdown files, 0 broken, anchors included. Run with a throwaway script, not committed: links are not this review's topic |
| Tests | All six `scripts/*-test.sh` pass. `scripts/citation-check.py --online`: 23 checksums the same, 11 addresses reached that have no checksum to compare, 1 skipped (iso.org, HTTP 403) |

## 4. Findings

### 4.1 Fixed here

| ID | Severity | File:line | Evidence | Fix | Status |
|---|---|---|---|---|---|
| R2-01 | medium | `phases/README.md:145` | "§2.2 itself calls it 'the left side of the SE engine'." The phrase is in §2.3, Example of Using the SE Engine: "Phase C again uses the left side of the SE engine". §2.2 does not contain it. This is finding P-33 of the prior record, reported against the restructure proposal; the same sentence reached the index with #62 | §2.3 | fixed here |
| R2-02 | medium | `README.md:123` | AU-3 is titled "Audit Logging". In SP 800-53 Rev. 5, AU-3 is "Content of Audit Records". Prior finding F-02, never applied | Real title | fixed here |
| R2-03 | low | `README.md:120` | SA-11 is titled "Developer Testing". It is "Developer Testing and Evaluation". Prior finding F-03, never applied | Real title | fixed here |
| R2-04 | low | `README.md:107`; `phases/lifecycle/requirements.md:291,407`; `phases/lifecycle/verification.md:156`; `docs/DI-SE-001-process-overview.tex:153`; `templates/requirements-viewer-example.json:10` | "IEEE 29148". The publisher lists it as IEEE/ISO/IEC 29148-2018, and `requirements.md:335` already writes ISO/IEC/IEEE 29148. Prior finding F-05, applied in one place only | ISO/IEC/IEEE 29148 everywhere. The two Standards lists also say "paywalled; informative only" | fixed here |
| R2-05 | medium | `templates/reproducible-sbom-and-dependency-policy.md:281` | "ECMA-424" with no edition, for CycloneDX 1.6. The current ECMA-424 is the 2nd edition (December 2025), which is CycloneDX 1.7. The 1st edition (June 2024) is 1.6. Prior finding P-10, not applied when #31 merged | Cites the 1st edition and names the 2nd | fixed here |
| R2-06 | low | `templates/reproducible-sbom-and-dependency-policy.md:279` | PS.3.2 quoted as "Collect, maintain and share provenance data for each release's components". The task reads "Collect, safeguard, maintain, and share provenance data for all components of each software release". No version given; it is SSDF v1.1 | Wording restored; version added | fixed here |
| R2-07 | low | `templates/corpus/nist-sp-800-53/README.md:3` | One title for both revisions. The Rev 4 title is "Security and Privacy Controls for Federal Information Systems and Organizations". Prior finding P-25 | Both titles | fixed here |
| R2-08 | low | `phases/cross-cutting/configuration-management.md:27` | The Keep a Changelog category list omits "Deprecated". Prior finding F-14 | Added, in the source's order | fixed here |
| R2-09 | low | `docs/DI-SE-001-process-overview.tex:158-163` | "NIST 800-53", "NIST 800-171", "NIST 800-30". The series is "SP 800-", and SP 800-30 is cited everywhere else as Rev. 1 | Designations corrected. PDF rebuilt with the same pdfTeX version; still one page | fixed here |
| R2-10 | low | `phases/README.md:127-128`; `phases/lifecycle/verification.md:154` | Two notes that said a citation had not been read: NASA's section numbers "were not re-read", and MIL-STD-498 5.5 and 5.9.3 "per the 2026-11-21 review". Both were read in the source for this review and are right, apart from R2-01 | Notes say so | fixed here |

### 4.2 Flagged for the owner

| ID | Severity | File:line | Evidence | Flag | Status |
|---|---|---|---|---|---|
| R2-11 | medium | `README.md:108`; `phases/cross-cutting/decisions.md:37,79`; `phases/lifecycle/verification.md:141,154`; `phases/lifecycle/transition.md:23`; `templates/software-version-description.md:5`; `scripts/svd.sh:286` | MIL-STD-498 is cited as a current standard. The publisher's record (ASSIST) says: Canceled, 27 May 1998, superseded by IEEE/EIA 12207. Prior finding F-06; the date is now confirmed at the publisher. The Access cell is right: the text is open | Question 1 | applied (#118 answer 1) |
| R2-12 | medium | `README.md:106`; `phases/lifecycle/requirements.md:336`; `docs/DI-SE-001-process-overview.tex:154` | IEEE 1028 is cited with no year. The only edition IEEE lists, 1028-2008, has the status "Inactive-Reserved Standard" | Question 2 | applied (#118 answer 2) |
| R2-13 | medium | `templates/requirements-viewer-smoke-test.py:17,19`; `scripts/ver-test.sh:82` | `README.md:101` says no requirement cites a paywalled standard as its `standard`. Two test fixtures do: `"standard": "IEEE 29148"`. They are fixtures, not requirements of the project, so the check carries a waiver for the template file | Question 3 | applied (#118 answer 3) |
| R2-14 | medium | `templates/requirements-viewer-example.json:8-12` | `governing_standards` lists ISO/IEC/IEEE 29148 beside SP 800-53 and BCP 14 with nothing to mark it context only. `requirements.md:301-311` requires that split | Question 3 | applied (#118 answer 3) |
| R2-15 | medium | `README.md:99-124` | The framework prescribes a governing standards register, `docs/standards.md`, and does not keep one. The README table has an Access column and no Normative column, so it does not say which open rows bind the framework. `docs/REQ-2026-001.json` cites none of them: its `standard` is "Project-derived" | Question 4 | proposed in a separate pull request, held for approval (#118 answer 4) |
| R2-16 | low | `phases/cross-cutting/configuration-management.md:77` | CM-8 is "System Component Inventory". A version-numbering scheme is not an inventory. Prior finding F-04, still open | Question 5 | applied (#118 answer 5) |
| R2-17 | low | `README.md:86`; `phases/cross-cutting/technical-data-management.md:60` | AU-3 cited for "GitHub issues as audit log". AU-3 states what each record contains. Deciding what is logged is AU-2, and generating the records is AU-12 | Question 5 | applied (#118 answer 5) |
| R2-18 | low | `phases/lifecycle/verification.md:142`; `templates/ver-check-ci-workflow.md:115`; `scripts/ver.sh:6` | SA-11 cited for "file paths and line numbers are current, not stale". SA-11 requires the developer to test, and to "produce evidence of the execution of the assessment plan". Currency of evidence is the project's reading | Question 5 | applied (#118 answer 5) |
| R2-19 | low | `phases/lifecycle/transition.md:23`; `templates/software-version-description.md:5` | "MIL-STD-498 asks for a Software Version Description with every delivery." The standard asks for one per user site (5.12.2) and one for the support site (5.13.3). No paragraph is cited | Question 6 | applied (#118 answer 6) |
| R2-20 | low | `phases/cross-cutting/decisions.md:79` | Cites the whole standard for decision records. The paragraph is 4.2.6, Recording rationale: "The developer shall record rationale that will be useful to the support agency for key decisions" | Question 6 | applied (#118 answer 6) |
| R2-21 | low | `phases/README.md:100,112-117` | The FAA manual is still available only from a third-party mirror. The index says that makes it context only, and keeps its column in the cross-reference tables beside the open handbooks | Question 7 | applied (#118 answer 7): kept, with its flag |
| R2-22 | low | `README.md:116`; `phases/lifecycle/requirements.md:356` | "Rev. 5" links to the PDF with updates to 2020-12-10. The corpus pins OSCAL release 5.2.0. Every control title cited is the same in both. The register skeleton asks for "title with revision" and does not say whether a release counts | Question 8 | applied (#118 answer 8) |
| R2-23 | low | `templates/requirements-viewer-example.json:24-36` | The example's `standard` values are "NIST SP 800-53" with no revision; the other examples say "Rev. 5". REQ-1.3 cites AC-2 (Account Management) for a role-lookup cache. The data is synthetic, and the smoke test reads this file | Question 8 | applied (#118 answer 8) |
| R2-24 | low | `case-studies/windows-laptop-dev-stack/README.md:21` | "General public standards are cited by their real titles (NIST, MIL-STD, and public ISS program documents)." The case study cites one: SSP 57000. It cites no NIST or MIL-STD document | Question 9 | applied (#118 answer 9) |

### 4.3 Counts

| Severity | Fixed here | Flagged | Total |
|---|---|---|---|
| High | 0 | 0 | 0 |
| Medium | 3 | 5 | 8 |
| Low | 7 | 9 | 16 |
| **Total** | **10** | **14** | **24** |

### 4.4 Prior citation findings, re-checked

| Prior ID | State on `main` | This review |
|---|---|---|
| F-01 MIL-STD-498 "A.5.19" | Fixed: cites 5.5 and 5.9.3 | Confirmed in the standard: 5.5 and 5.9.3 both require traceability; Appendix A is the acronym list; 5.19 is "Other activities" |
| F-02, F-03 control titles in `README.md` | Not fixed | R2-02, R2-03 |
| F-04 CM-8 for versioning | Open | R2-16 |
| F-05 "IEEE 29148" | Fixed in one place | R2-04 |
| F-06 MIL-STD-498 cancelled | Open | R2-11, date confirmed |
| F-14 Keep a Changelog categories | Not fixed | R2-08 |
| F-17 RFC 9542 | Fixed | Confirmed: it obsoletes RFC 7042, and the range is 00-00-5E-00-53-00 to -FF |
| P-10 ECMA-424 edition | Not fixed | R2-05 |
| P-25 Rev 4 title | Not fixed | R2-07 |
| P-33 NASA §2.2 | Reported against the proposal (#74); the same sentence is in the index | R2-01 |
| SP 800-39 §3.3 (#61, #72) | Correct | Confirmed again: §3.3 p. 41, Task 3-1 pp. 42-43, §3.4 Monitoring Risk, Appendix H |

From the prior record's "not verified" table, now verified: IEEE 1028 title,
the 29148 designation, the MIL-STD-498 cancellation date, SP 800-132 §5.1,
the SP 800-171, SP 800-128 and FIPS 140-3 titles, RFC 5737, 3849 and 2606,
the DI-IPSC-81442 paragraph titles, and the SP 800-30 appendix letters.
Still not verified: ISO/IEC 25010.

### 4.5 Checked and correct

Listed so the next review knows what was read, not only what was wrong.

| Citation | Checked against the source |
|---|---|
| SP 800-53 controls | 23 control and enhancement titles, and the statements behind every claim made about them: AC-2, AC-5, AC-6, AU-3, AU-9, CA-5, CM-2, CM-2(1), CM-3, CM-5(3), CM-7, CM-7(4), CM-8, CM-8(5), CM-9, CM-14, CP-10(3), RA-3, SA-10, SA-11, SC-19, SI-2, SI-2(4). The withdrawn, moved and incorporated statements in the corpus example are right in both revisions |
| SP 800-30 Rev. 1 | Appendix G is likelihood, Appendix H is impact, and both use Very Low to Very High |
| SP 800-39 | See 4.4. "Risk Sharing or Transfer" is one heading; transfer shifts the entire responsibility, sharing a portion; Appendix H names five responses |
| BCP 14 | It is RFC 2119 and RFC 8174. RFC 2119: "These words are often capitalized". RFC 8174: the meanings apply "only when they are in all capitals" |
| RFC 5737, 3849, 2606, 9542 | Every address range and domain in the synthetic-fixtures table |
| NTIA minimum elements | The seven data fields, as listed in the SBOM template |
| DI-IPSC-81442 | All eleven section numbers and titles in the SVD template's table |
| NASA handbook | All 17 process sections (§4.1 to §6.8), §2.1, §2.4, Figure 2.1-1, and six quotations, one of them placed in the wrong section (R2-01). "V" appears only in a bibliography title, as the index says |
| DoD guidebook, September 2026 | §1.4 and all 16 process sections, §6.1.1 to §6.1.8 and §6.2.1 to §6.2.8. No "V model" or "Vee" in the text |
| FAA manual v1.0.1 | 17 section numbers and Figure 49 |
| FHWA guide | 13 section numbers and Figure 7 |
| MITRE guide | The ten topic and article names, the ISBN and the release statement |
| SEBoK v. 2.14 | 18 article titles exist; "Interface Management" returns 404, as the index says |
| SSP 57000 Rev. R | NTRS record 20190001390: the title, "Revision R", October 2015, public distribution |
| Access cells | Every address marked Open serves the full text free. IEEE 1028 and ISO/IEC/IEEE 29148, marked Paywalled, are sold by IEEE. ISO/IEC 25010 could not be reached (section 6) |

## 5. Sources fetched

Fixed files, with the SHA-256 of the bytes fetched on 2026-11-22. The full
addresses are in [`docs/citation-sources.tsv`](../citation-sources.tsv).

| Document | Address | SHA-256 |
|---|---|---|
| NIST SP 800-53 Rev. 5 (PDF) | `doi.org/10.6028/NIST.SP.800-53r5` | `fc63bcd61715d0181dd8e85998b1e6201ae3515fc6626102101cab1841e11ec6` |
| NIST SP 800-53 Rev. 5.2.0 (OSCAL catalog) | pinned in `templates/corpus/nist-sp-800-53/SOURCES.tsv` | `64ca6b4161de51ab6af098a7d101d326f14c95e1abf721396cd8a049e8115eeb` |
| NIST SP 800-53 Rev. 4 (PDF) | `nvlpubs.nist.gov/nistpubs/SpecialPublications/NIST.SP.800-53r4.pdf` | `e6f8a1aae41168f4ec9edc5b34aee0a21f2c888c78bf1de33e6ec63a0209db4e` |
| NIST SP 800-30 Rev. 1 | `doi.org/10.6028/NIST.SP.800-30r1` | `f214087f0bdb35932a28c16eb93932a33c67a6edfb5e6f1638866bd201c98e04` |
| NIST SP 800-39 | `nvlpubs.nist.gov/nistpubs/Legacy/SP/nistspecialpublication800-39.pdf` | `cf680760d171fc590396c1d98eef184af96efa971ef9880830cd2912ea1a54a8` |
| NIST SP 800-171 Rev. 3 | `doi.org/10.6028/NIST.SP.800-171r3` | `3e4631df8b5d61f40a6e542b52779ef30ddbbfff31e09214fa94ad6e6f5e6d08` |
| NIST SP 800-128 | `doi.org/10.6028/NIST.SP.800-128` | `ee97c5be0a5a1c70165bf960c67042c5ed1bcb186aeb592eada60e512ab35a70` |
| NIST SP 800-218 | `doi.org/10.6028/NIST.SP.800-218` | `617746e553a9e2da49bfbd4eef0dfc3094758a39b869314e4173ac36605cde22` |
| NIST SP 800-132 | `nvlpubs.nist.gov/nistpubs/Legacy/SP/nistspecialpublication800-132.pdf` | `ddeb9007f37f952744f3ce177f1c8cd09f6ad7600786c1713d2bbfc0f2ed6a89` |
| FIPS 140-3 | `doi.org/10.6028/NIST.FIPS.140-3` | `942a4f929dfbd2b4af2e4e03df7f6e6377054346afd9bee346ed0ebac5db384b` |
| RFC 2119 | `rfc-editor.org/rfc/rfc2119.txt` | `3c2ceb7bfc84cd34720f4a5271338ab9d8280d34bdd1eb250c64306202f2ed8b` |
| RFC 8174 | `rfc-editor.org/rfc/rfc8174.txt` | `5ca0e2f90be0bc5928ee465f76518fee316dfa775aed885658a29a419cc293b7` |
| RFC 5737 | `rfc-editor.org/rfc/rfc5737.txt` | `9d16217614a74a9b064eff900e5cd07a525793cf8227dca1267100e880f0c410` |
| RFC 3849 | `rfc-editor.org/rfc/rfc3849.txt` | `b0741fc609be565b356c62d2f9b9ef30469f3fe7bde386c2690e173751bb1941` |
| RFC 2606 | `rfc-editor.org/rfc/rfc2606.txt` | `b6869c8984701701bc2e6973b6ffc750d497f845cc1a65a106e9301590a13ab0` |
| RFC 9542 | `rfc-editor.org/rfc/rfc9542.txt` | `5c52f6cb6aacb1dea947a206bc8775ec8aaed52d74b92c600f1b1166d5c3c0f1` |
| RFC 7042 | `rfc-editor.org/rfc/rfc7042.txt` | `8ad7b042253d1204cef2a5eddd6682072a5d4f9edc3b749df15df7bccdeca1df` |
| MIL-STD-498 with its DIDs, including DI-IPSC-81442 (EverySpec scan) | `everyspec.com/MIL-STD/MIL-STD-0300-0499/download.php?spec=MIL-STD-498.025500.pdf` | `90a72f6a224dd904dffdf94de63e7f3b0d0fd5d2573ce75659d55695e94b83af` (this copy only; see below) |
| NTIA, The Minimum Elements For an SBOM | `ntia.gov/sites/default/files/publications/sbom_minimum_elements_report_0.pdf` | `b0fbbe5e3c5773977df1f402eceb845c4d5715a02cde4d967e54aef51856b716` |
| ECMA-424, 1st edition | `ecma-international.org/wp-content/uploads/ECMA-424_1st_edition_june_2024.pdf` | `cab3ee20198686f050b778a65501061662c58106ebd6a36fd056382f5f896018` |
| NASA Systems Engineering Handbook, Rev 2 | `nasa.gov/wp-content/uploads/2018/09/nasa_systems_engineering_handbook_0.pdf` | `8eeb4887a4dc57a23049da7dd2ed556833cf98e214b240468d987873164ff688` |
| DoD Systems Engineering Guidebook, September 2026 | `cto.mil/wp-content/uploads/2026/09/SE-Guidebook-2026.pdf` | `7cd08a7fbcc34365f83ed06006649b848f3afdb585e67caf7b27dcc2335180b6` |
| FAA Systems Engineering Manual v1.0.1 (EverySpec copy) | `everyspec.com/FAA/FAA-General/download.php?spec=FAA_SEM_V1x0_19JUN2014.052250.pdf` | `a7a894a0fab8b7ffaea6729d8f12970f9b2be193688bd829a8473137e2d9ed66` (this copy only; see below) |
| FHWA-HOP-07-069 (Wayback capture of the ROSA P file, 2025-03-22) | `web.archive.org/web/20250322222807id_/https://rosap.ntl.bts.gov/view/dot/42529/dot_42529_DS1.pdf` | `cfcd6f844306ca6e9f4ba70af1851d78e6856a256280ceaac3dbd61463768087` |
| MITRE Systems Engineering Guide (Wayback capture, 2026-11-08) | `web.archive.org/web/20261108162950id_/https://www.mitre.org/sites/default/files/publications/se-guide-book-interactive.pdf` | `0a35de7393009b985b54a638b7a9f6b1f46cc384a5e55428fc3e6cb06c6c6a52` |
| SSP 57000 Rev. R | `ntrs.nasa.gov/api/citations/20190001390/downloads/20190001390.pdf` | `d20761700c6c7bd160495cb3a574ce474b72e854f0a29e97711a4c571c99607a` |
| The Scrum Guide, November 2020 | `scrumguides.org/docs/scrumguide/v2020/2020-Scrum-Guide-US.pdf` | `ed83eb2378459c9e5da5e695844a24c3770fba33687cafaf0a0683ad5070b3ec` |

That is 27 documents. Seven more files were fetched only to confirm that a
second address serves the same bytes: six NIST DOIs against their `nvlpubs`
addresses, and the FHWA file from a second Wayback address. All seven
matched. The OSCAL catalog has the checksum the corpus pin records.

**Pages with no checksum,** because each request returns generated HTML: the
BCP 14 index at rfc-editor.org; the IEEE Standards Association pages for
1028, 29148 and 15288; the ASSIST record for MIL-STD-498; the NTRS record
for SSP 57000; the ECMA-424 and ECSS pages; 21 SEBoK articles; Keep a
Changelog; semver.org; and the handbook landing pages.

**EverySpec stamps every download,** so two fetches of one address give
different bytes. The two checksums marked above describe the copies that
were read and cannot be reproduced. The sources file records no checksum for
those rows, and `--online` only confirms the address still answers.

## 6. Unverifiable

The owner has no access to ISO/IEC 25010, ISO/IEC/IEEE 29148 or IEEE 1028
(#118, answer 10). Their rows stay `unverifiable` in the register, and each
note says so.

| What | Where it is cited | Why |
|---|---|---|
| ISO/IEC 25010: title, edition and content | `README.md:109`; `phases/lifecycle/requirements.md:336`; `docs/DI-SE-001-process-overview.tex:156` | iso.org refused every scripted request (HTTP 403), as it did on 2026-11-21. Nothing was confirmed |
| ISO/IEC/IEEE 29148, IEEE 1028, ISO/IEC/IEEE 15288: content | `README.md:106-107`; `phases/lifecycle/requirements.md:291,335,369,407`; `phases/lifecycle/verification.md:156`; `phases/README.md:134`; the `.tex`; the viewer example | Paywalled. Designation, title and status were read on the publisher's page. What the repository says they contain ("stable identifiers", "review vocabulary") was not checked |
| ECSS-E-ST-10C Rev. 1: sections | `phases/README.md:130-133` | Registration needed. Title and date read on the public page |
| DI-IPSC-81442: its own publisher record | `README.md:65`; `phases/lifecycle/transition.md:23`; `templates/software-version-description.md` | Read as bound into the EverySpec scan of MIL-STD-498. Its ASSIST record was not located. A later DI-IPSC-81442A exists, and which one is current was not checked |
| MIL-STD-498 and the FAA manual: the publisher's own copy of the text | throughout | Read from EverySpec, a third-party mirror. MIL-STD-498's status and dates are from ASSIST; its document images there were not downloaded |
| FHWA guide: the subtitle "An Introduction for Transportation Professionals" | `phases/README.md:101` | The cover is an image. The report documentation page gives "System Engineering for Intelligent Transportation Systems", January 2007, FHWA-HOP-07-069 |
| FHWA and MITRE: the publisher's live copy | `phases/README.md:101-102` | Both sites answer scripted requests with HTTP 403. Wayback Machine captures were read |
| SEBoK: "CC BY-NC-SA 3.0 for the parts Stevens holds" | `phases/README.md:103` | Not found on the pages fetched |
| DoD guidebook, 2022 edition: "§4.1.x and §4.2.x" | `phases/README.md:124` | Only the 2026 edition was fetched |
| MITRE topic names | `phases/README.md:169-189` | Confirmed present by text search, not by their place in the guide's structure |
| SSP 57000: whether Rev. R is the latest | `case-studies/windows-laptop-dev-stack/README.md:15` | Not checked. Rev. R is what NTRS record 20190001390 holds |

## 7. Notes for other reviews

- **For #117 (scripts).** Three citations in scripts are part of findings
  above and were not edited: `scripts/svd.sh:286` (R2-11),
  `scripts/ver.sh:6` (R2-18) and `scripts/ver-test.sh:82` (R2-13). The
  check does not scan `scripts/`; adding it is one entry in `SCAN`. Done
  with the owner's answer 10: see section 10.
- **`README.md` does not mention the check.** Its repository map row for
  `scripts/` was left alone because parallel reviews edit it. The entry point
  is [`docs/reviews/README.md`](README.md).

## 8. Judgment calls for the owner

One batched list, ready to post. Each has a recommendation. None is applied.

1. **MIL-STD-498 is cancelled (R2-11).** Cancelled on 27 May 1998 and
   superseded by IEEE/EIA 12207, which is paywalled. Recommend: keep citing
   it, because it is open and the SVD content comes from it, and add
   "cancelled 1998; cited as an open reference" to the README row and to
   the line `scripts/svd.sh` prints. Yes, or cite something else?
2. **IEEE 1028 is "Inactive-Reserved" (R2-12).** Recommend: cite it as
   "IEEE 1028-2008 (inactive)" in the README table, or drop the row, since
   nothing in the framework depends on it. Which?
3. **Paywalled standards in examples and fixtures (R2-13, R2-14).** Two
   test fixtures use ISO/IEC/IEEE 29148 as a requirement's `standard`, and
   the viewer example lists it under `governing_standards` unmarked.
   Recommend: switch the fixtures to an open standard, and give the example a
   way to mark an entry context only. That changes
   `templates/requirements-viewer-example.json`, the smoke test and
   `scripts/ver-test.sh`. Approve, or leave the fixtures waived?
4. **The framework has no governing standards register of its own
   (R2-15).** Recommend: add `docs/standards.md` in the form
   `requirements.md` prescribes, with Normative, Not applicable and Context
   only, and have the README table point at it. This is where "is this
   citation normative" gets answered for every open row. Do you want it, and
   which open standards bind the framework itself?
5. **Three control mappings that stretch the control (R2-16, R2-17,
   R2-18).** CM-8 for semantic versioning; AU-3 for "issues as audit log";
   SA-11 for "evidence is current". Recommend: CM-8 to CM-2 or drop the row,
   AU-3 to "AU-2, AU-3, AU-12" or reword to "what each record holds", and
   leave SA-11 with the word "reading" beside it. Approve, or rule each?
6. **MIL-STD-498 paragraph numbers (R2-19, R2-20).** Recommend: cite
   5.12.2 and 5.13.3 for the SVD and say "for each site it is delivered to",
   and cite 4.2.6 for decision records. Approve?
7. **The FAA column (R2-21).** No faa.gov copy was found again. Recommend:
   keep the column with its flag. Or drop it until a publisher copy turns up?
8. **Revision precision (R2-22, R2-23).** Recommend: "Rev. 5" is enough in
   prose, a register row names the release it was read in ("Rev. 5,
   release 5.2.0"), and the viewer example gets "Rev. 5" in its `standard`
   values. Approve?
9. **The case-study sentence about citations (R2-24).** Recommend: reword
   to "Public documents are cited by their real titles", since only
   SSP 57000 is cited. Approve?
10. **The check's reach.** `scripts/citation-check.py` does not scan
    `scripts/` or `CHANGELOG.md`, and paywalled rows stay `unverifiable`
    until someone with access reads them. Recommend: add `scripts/` after
    #117 merges. Do you have access to ISO/IEC 25010, 29148 or IEEE 1028 to
    close those 13 rows?

## 9. Next cycle

1. Start from [`checklists/citations.md`](checklists/citations.md).
2. Run `scripts/citation-check.py --online` first. A `CHECKSUM` line means a
   publisher replaced a file, and every claim on that document needs reading
   again.
3. Re-check section 6. The ISO page and the DI-IPSC-81442 record are the
   two that a person with a browser can close in minutes.
4. A new edition of a handbook changes section numbers (the DoD guidebook
   renumbered between 2022 and 2026). The check cannot see that. Compare the
   edition in `docs/citation-sources.tsv` with the publisher's page.

## 10. The owner's answers, applied

The owner answered the ten questions on #118: all as recommended, with three
specifics (IEEE 1028 is kept as context only; `docs/standards.md` is wanted,
as a proposal to approve; the owner has no access to the paywalled texts).
Each edited claim was read again in its source on 2026-11-22 and re-verified
with `scripts/citation-check.py --update --verified 2026-11-22`.

| # | Finding | What changed |
|---|---|---|
| 1 | R2-11 | `README.md` row and the line `scripts/svd.sh` prints say MIL-STD-498 was cancelled in 1998 and superseded by IEEE/EIA 12207. The overview and `decisions.md` say "cancelled 1998" too. The ASSIST record was read again: "S/S BY IEEE/EIA 12207.0, IEEE/EIA 12207.1 AND IEEE/EIA 12207.2" |
| 2 | R2-12 | "IEEE 1028-2008 (inactive)", context only, in `README.md`, `requirements.md` and the overview. Not dropped |
| 3 | R2-13, R2-14 | The two fixtures cite NIST SP 800-132 5.1, which is open, in place of 29148 5.2: `templates/requirements-viewer-smoke-test.py` and `scripts/ver-test.sh`. The viewer example's 29148 entry says "Context only, not normative (paywalled)" in its `application`. The waiver row is gone from the register |
| 4 | R2-15 | `docs/standards.md` is proposed in a separate pull request that waits for the owner's approval by number. Nothing in this one creates it |
| 5 | R2-16, R2-17, R2-18 | CM-8 to CM-2 (Baseline Configuration) for version numbering; the SBOM row keeps CM-8. AU-3 to "AU-2, AU-3, AU-12" for issues as audit log, with AU-2 and AU-12 added to the `README.md` table. SA-11 stays, and each place says that evidence currency is the project's reading |
| 6 | R2-19, R2-20 | MIL-STD-498 5.12.2 and 5.13.3 for the SVD, "for each site the software is delivered to"; 4.2.6 for decision records. All three paragraphs were read in the EverySpec scan |
| 7 | R2-21 | No change: the FAA column stays, with its flag |
| 8 | R2-22, R2-23 | "Rev. 5" in prose. A register row names the release: the skeleton row in `requirements.md` reads "Rev. 5, release 5.2.0", and the `README.md` row says the control text was read in release 5.2.0. The viewer example's `standard` values say "Rev. 5". Its REQ-1.3 still cites AC-2 for a role-lookup cache; the register row notes the loose fit |
| 9 | R2-24 | "Public documents are cited by their real titles." |
| 10 | section 7 | `scripts/` is in the scan, shell files included; the check and its own test are excluded, because they hold patterns and invented standards. The three flagged lines: `scripts/svd.sh` (answer 1), `scripts/ver.sh` (answer 5) and `scripts/ver-test.sh` (answer 3). One document had no source row, RFC 1918 in `scripts/sensitivity-check.py`; it was fetched, read and added |

**The register after this:** 307 claims in 40 files, citing 37 documents.
12 rows are `unverifiable`, not 13: the fixture row that cited 29148 is gone
with the citation. Two source rows are new: RFC 1918 (open, SHA-256
`56c43465298772bc4d899923f1785b7b7bf8dd2c9f2f9a53422800ddc5cf9337`) and
IEEE/EIA 12207 (paywalled; cited only as what superseded MIL-STD-498).
`scripts/citation-check-test.sh` has 69 tests.

**Sources read again for this:** MIL-STD-498 (EverySpec copy) for 4.2.6,
5.12.2 and 5.13.3; the SP 800-53 OSCAL catalog, release 5.2.0, with the
checksum the corpus pins, for CM-2, AU-2, AU-3, AU-12, SA-11 and the control
ids in the script fixtures; RFC 1918; and the ASSIST record for MIL-STD-498.
