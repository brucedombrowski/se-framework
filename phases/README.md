# Lifecycle Stages and Cross-Cutting Processes

This directory is the normative text of the framework. It is laid out on the
systems engineering **V model**:

- **Lifecycle stages** ([`lifecycle/`](lifecycle/)) run down the left side of
  the V (definition) and up the right side (realization). Each right-side
  stage checks the left-side stage it pairs with.
- **Cross-cutting processes** ([`cross-cutting/`](cross-cutting/)) are
  technical management. They run at every stage and are not steps.

Order lives here and nowhere else. File names carry no numbers, so a stage
that gains a file later does not renumber its neighbours. In prose, a stage or
process is referred to by name ("Verification"), not by number.

**A placeholder is a stage or process that is named here and has no file and
no content yet.** The framework does not cover it today. It is listed so the
gap is visible, not to suggest guidance exists.

## The V

```
  DEFINITION (left, top down)                          REALIZATION (right, bottom up)

  Stakeholder expectations  . . . . . validated by . . . . . .  Validation (*)  -->  Transition
  and concept of operations (*)
        \                                                          /
         Requirements  -------- verified by: REQ -> VER -------  Verification
              \                                                /
               Architecture and design (*)  . . . . . .  Integration (*)
                    \                                    /
                     `---------- Implementation --------'

  ================================================================================
   CROSS-CUTTING, at every stage:  Decision Documentation | Configuration Management
   | Risk Management | technical planning (*) | requirements management (*)
   | interface management (*) | Technical Data Management | technical assessment (*)
  ================================================================================

  (*) placeholder: named, no file, no content yet
```

## V pairings

| Left (definition) | Right (realization) | State |
|-------------------|---------------------|-------|
| Stakeholder expectations and concept of operations | Validation | Both placeholders |
| [Requirements](lifecycle/requirements.md) | [Verification](lifecycle/verification.md) | **Both exist.** `REQ-YYYY-NNN` to `VER-YYYY-NNN`, made mechanical by the [evidence anchors](lifecycle/requirements.md#evidence-anchors) and [`scripts/ver.sh`](../scripts/ver.sh) |
| Architecture and design | Integration | Both placeholders |
| [Implementation](lifecycle/implementation.md), at the vertex | | Exists |

[Transition](lifecycle/transition.md) follows the top of the right side and has no left partner. It exists: release, the SVD and the release workflow.

Implementation sits at the vertex. Some sources draw it on the left and NASA
groups it with product realization (§5.1). The file path does not encode a
side, so nothing moves if that is argued either way.

## Lifecycle stages (the V)

| Side | Stage | File | NASA process (section) |
|------|-------|------|------------------------|
| Left | Stakeholder expectations and concept of operations | Placeholder, no content yet | 1. Stakeholder Expectations Definition (§4.1) |
| Left | Requirements | [`lifecycle/requirements.md`](lifecycle/requirements.md) | 2. Technical Requirements Definition (§4.2) |
| Left | Architecture and design | Placeholder, no content yet | 3. Logical Decomposition (§4.3), 4. Design Solution Definition (§4.4) |
| Vertex | Implementation | [`lifecycle/implementation.md`](lifecycle/implementation.md) | 5. Product Implementation (§5.1) |
| Right | Integration | Placeholder, no content yet | 6. Product Integration (§5.2) |
| Right | Verification | [`lifecycle/verification.md`](lifecycle/verification.md) | 7. Product Verification (§5.3) |
| Right | Validation | Placeholder, no content yet | 8. Product Validation (§5.4) |
| Right | Transition (release, operation, maintenance) | [`lifecycle/transition.md`](lifecycle/transition.md) | 9. Product Transition (§5.5) |

## Cross-cutting processes (technical management)

| Process | File | NASA process (section) |
|---------|------|------------------------|
| Decision documentation | [`cross-cutting/decisions.md`](cross-cutting/decisions.md) | 17. Decision Analysis (§6.8) |
| Configuration management | [`cross-cutting/configuration-management.md`](cross-cutting/configuration-management.md) | 14. Configuration Management (§6.5) |
| Risk management | [`cross-cutting/risk.md`](cross-cutting/risk.md) | 13. Technical Risk Management (§6.4) |
| Technical planning | Placeholder, no content yet | 10. Technical Planning (§6.1) |
| Requirements management | Placeholder, no content yet | 11. Requirements Management (§6.2) |
| Interface management | Placeholder, no content yet | 12. Interface Management (§6.3) |
| Technical data management | [`cross-cutting/technical-data-management.md`](cross-cutting/technical-data-management.md) | 15. Technical Data Management (§6.6) |
| Technical assessment | Placeholder, no content yet | 16. Technical Assessment (§6.7) |

That is all 17 of NASA's common technical processes: 8 with a file and 9
named placeholders.

## References

The structure is mapped to six openly available handbooks from different
kinds of publisher, so that it does not lean on one agency's process. Each
handbook's table of contents was read on 2026-11-21, and the section numbers
below are from the edition listed here and no other. The links were requested
again on 2026-11-22: all answered except ROSA P and mitre.org, which refuse
scripted requests (HTTP 403), and SEBoK still showed v. 2.14.

| Handbook | Edition | Publisher (type) | Access | Uses the V? |
|----------|---------|------------------|--------|-------------|
| **NASA** Systems Engineering Handbook, NASA/SP-2016-6105 Rev 2 ([PDF](https://www.nasa.gov/wp-content/uploads/2018/09/nasa_systems_engineering_handbook_0.pdf), [web](https://www.nasa.gov/reference/systems-engineering-handbook/)) | Rev 2, 2016 | NASA (civil agency) | Free download, no registration | **No.** Uses the "SE engine" (see below) |
| **DoD** Systems Engineering Guidebook ([PDF](https://www.cto.mil/wp-content/uploads/2026/09/SE-Guidebook-2026.pdf), [library page](https://www.cto.mil/sea/pg/)) | September 2026 | Office of Systems Engineering and Architecture, Office of the Under Secretary of War for Research and Engineering, as printed (military) | Free download, no registration. Distribution Statement A | **No.** 16 processes: 8 technical ("design and realization processes", §1.4) and 8 technical management. No V figure and no use of the term |
| **FAA** Systems Engineering Manual ([EverySpec mirror](https://everyspec.com/FAA/FAA-General/FAA_SEM_V1x0_19JUN2014_52250/)) | Version 1.0.1, 19 June 2014 | Federal Aviation Administration (civil agency) | **Publisher copy not found.** Read from a third-party mirror. See the note below | **Partly.** A "V" diagram for verification and validation only (§4.7, Figure 49) |
| **FHWA** Systems Engineering for Intelligent Transportation Systems: An Introduction for Transportation Professionals, FHWA-HOP-07-069 ([ROSA P record](https://rosap.ntl.bts.gov/view/dot/42529)) | January 2007 | US DOT, Federal Highway Administration, Office of Operations (civil agency) | Free download, no registration, from the US DOT repository (ROSA P) | **Yes.** The whole guide is organized on it (§3.3, Figure 7) |
| **MITRE** Systems Engineering Guide ([PDF](https://www.mitre.org/sites/default/files/publications/se-guide-book-interactive.pdf)) | 2014, ISBN 978-0-615-97442-2 | The MITRE Corporation (not-for-profit) | Free download, no registration. © MITRE, "Approved for public release; distribution unlimited" | **Yes.** "V-model" figure in "The Evolution of Systems Engineering" and in the introduction to "SE Life-Cycle Building Blocks" |
| **SEBoK**, Guide to the Systems Engineering Body of Knowledge ([sebokwiki.org](https://sebokwiki.org/)) | v. 2.14, released 18 May 2026 | BKCASE: INCOSE, IEEE Systems Council and SERC at Stevens Institute of Technology (community) | Free on the web, no registration. CC BY-NC-SA 3.0 for the parts Stevens holds | **Yes.** "Vee model" in the articles "Sequential Development Approach" and "System Realization". It notes the Vee covers development, not the whole life cycle |

Notes on the list:

- **Three of the six use the V by name** (FHWA, MITRE, SEBoK), one uses it
  for verification and validation only (FAA), and two do not use it (NASA,
  DoD). All six have the same shape underneath: definition processes applied
  downward, realization processes applied upward, and management processes
  across both.
- **FAA is flagged.** The FAA's own site did not yield the manual. The
  section numbers were read from the EverySpec copy, but "openly published
  by its publisher" is not confirmed. Under the framework's
  [open-standards default](lifecycle/requirements.md#default-only-openly-published-standards-are-normative)
  that makes it context only until an faa.gov link is found. The column is
  kept so the mapping is visible.
- **FHWA has moved.** The guide is gone from `ops.fhwa.dot.gov`. ROSA P, the
  National Transportation Library repository, holds the same PDF. It is
  from 2007 and has not been revised.
- **MITRE and SEBoK have no section numbers.** Their cells cite topic or
  article titles. The MITRE PDF was read from a Wayback Machine capture of
  the mitre.org address taken on 2026-11-08.
- **DoD renumbered.** The 2022 edition had the processes at §4.1.x and
  §4.2.x. The September 2026 edition has them at §6.1.x and §6.2.x. The
  cells below use the 2026 numbers.
- **NASA's section numbers** were carried from the first draft of the
  mapping. They were re-read in the handbook on 2026-11-22
  ([citations review](../docs/reviews/2026-11-22-citations.md)); one was
  wrong and is corrected below (§2.3).
- **Context only, not in the table:**
  - ESA ECSS-E-ST-10C Rev. 1, System engineering general requirements
    (15 February 2017). It is free of charge, but ecss.nl asks users to
    register before using the site, so it does not count as openly
    published. Its sections were not read.
  - ISO/IEC/IEEE 15288 (paywalled).

### NASA: SE engine, not V

**The NASA handbook does not use the term "V model".** Its body text never
says "V" or "Vee"; the only occurrence is a paper title in the bibliography.
What it has is the **SE engine** (§2.1, Figure 2.1-1), which is the same
shape:

- **System design processes** (Chapter 4, processes 1 to 4), applied "from
  the top of the structure to the bottom". This is the left side of the V.
  §2.3 itself calls it "the left side of the SE engine".
- **Product realization processes** (Chapter 5, processes 5 to 9), applied
  "starting from the lowest level product and working up". This is the right
  side.
- **Technical management processes** (Chapter 6, processes 10 to 17), which
  §2.1 calls "crosscutting tools for carrying out the processes".

So this index uses "V model" as the common name, which FHWA, MITRE and SEBoK
also use, and cites the SE engine sections as NASA's source for each stage.
The verification and validation pairing is from §2.4: verification "relates
back to the approved requirements set", validation "relates back to the
ConOps document".

## Handbook cross-reference

One column per handbook. A cell is **empty where the handbook has no clean
match**; nothing is forced. NASA, DoD, FAA and FHWA cells are section
numbers. MITRE cells are topic names (an article name is in quotes). SEBoK
cells are article titles.

Lifecycle stages:

| Stage | NASA | DoD | FAA | FHWA | MITRE | SEBoK |
|-------|------|-----|-----|------|-------|-------|
| Stakeholder expectations and concept of operations | §4.1 | §6.2.1 | §3.1 | §4.3 | Concept Development | Stakeholder Needs Definition |
| Requirements | §4.2 | §6.2.2 | §3.3 | §4.4 | Requirements Engineering | System Requirements Definition |
| Architecture and design | §4.3, §4.4 | §6.2.3 | §3.2, §3.4 | §4.5 | System Architecture; System Design and Development | System Architecture Design Definition; System Detailed Design Definition |
| Implementation | §5.1 | §6.2.4 | | §4.6 | Implementation, O&M, and Transition | System Implementation |
| Integration | §5.2 | §6.2.5 | | §4.7 | Systems Integration | System Integration |
| Verification | §5.3 | §6.2.6 | §4.7.2 | §4.7 | "Verification and Validation" | System Verification |
| Validation | §5.4 | §6.2.7 | §4.7.3 | §4.9 | "Verification and Validation" | System Validation |
| Transition (release, operation, maintenance) | §5.5 | §6.2.8 | §5.2.3 | §4.8, §4.10 | Implementation, O&M, and Transition | System Transition |

Cross-cutting processes:

| Process | NASA | DoD | FAA | FHWA | MITRE | SEBoK |
|---------|------|-----|-----|------|-------|-------|
| Decision documentation | §6.8 | §6.1.2 | §4.6 | | | Decision Management |
| Configuration management | §6.5 | §6.1.6 | §4.4 | §5.4 | Configuration Management | Configuration Management |
| Risk management | §6.4 | §6.1.5 | §4.3 | §5.3 | Risk Management | Risk Management |
| Technical planning | §6.1 | §6.1.1 | §4.1.3 | §5.1 | | Project Planning |
| Requirements management | §6.2 | §6.1.4 | §3.3.2 | | | Requirements Management |
| Interface management | §6.3 | §6.1.8 | §4.2 | | "Interface Management" | |
| Technical data management | §6.6 | §6.1.7 | §4.5 | | | Information Management |
| Technical assessment | §6.7 | §6.1.3 | §4.1.4 | §5.2 | | Project Assessment and Control |

Reading the table:

- **Every stage and process has at least four sources.** Eight of the
  sixteen have all six: every lifecycle stage except implementation and
  integration, plus configuration management and risk.
- **Empty cells, 12 of 96:**
  - FAA (2): implementation and integration. The manual treats them as
    acquisition phases (§2.2.5 Solution Implementation), not as SE
    processes.
  - FHWA (4): decision documentation, requirements management, interface
    management, technical data management. Its management chapter has four
    processes only (§5.1 to §5.4).
  - MITRE (5): decision documentation, technical planning, requirements
    management, technical data management, technical assessment. The guide
    is a set of articles, and its nearest ones are about acquisition
    programs, not these processes.
  - SEBoK (1): interface management. There is no article by that name in
    v. 2.14.
  - NASA and DoD (0 each). They have the same 16 or 17 processes.
- **Shared cells are the handbook's choice, not a gap.** FHWA §4.7 is
  "Integration and Verification", one step. MITRE covers verification and
  validation in one article, and implementation and transition in one
  topic. FAA puts both verification and validation under §4.7.
- **The names differ more than the content.** NASA's "Technical Data
  Management" is the FAA's "Systems Engineering Information Management" and
  SEBoK's "Information Management". NASA's "Technical Assessment" is
  "Project Monitoring and Control" in FHWA and "Technical Monitoring and
  Control" in the FAA manual.
- **The V pairing is stated by four of the six.** FHWA (§3.3), MITRE, SEBoK
  and the FAA (§4.7) draw the left-to-right pairing of definition with
  verification and validation. NASA states it in words (§2.4).

## Content that sits in a different process than its file

The restructure moved whole files; #95 then split two parts out of
configuration management. These parts still belong to a stage or process
other than the file they are in:

| Content | Lives in | Process it belongs to (NASA section) | Follow-up |
|---------|----------|--------------------------------------|-----------|
| Source register, revision changes, requirement change handling | [`lifecycle/requirements.md`](lifecycle/requirements.md), [`lifecycle/verification.md`](lifecycle/verification.md) | Requirements management (§6.2) | None filed |
| Governing standards register | [`lifecycle/requirements.md`](lifecycle/requirements.md) | Nearest to stakeholder expectations (§4.1): what binds the project | None filed |
| "Human review" steps | every file | Technical assessment (§6.7) | None filed |

## Old paths

The files were numbered `01` to `06` until the V-model restructure (#62). No
stub was left at an old path. `git log --follow` on a new path shows the
history from before the move.

| Old path | New path |
|----------|----------|
| `phases/01-requirements.md` | [`phases/lifecycle/requirements.md`](lifecycle/requirements.md) |
| `phases/02-implementation.md` | [`phases/lifecycle/implementation.md`](lifecycle/implementation.md) |
| `phases/04-verification.md` | [`phases/lifecycle/verification.md`](lifecycle/verification.md) |
| `phases/03-decision-documentation.md` | [`phases/cross-cutting/decisions.md`](cross-cutting/decisions.md) |
| `phases/05-version-control.md` | [`phases/cross-cutting/configuration-management.md`](cross-cutting/configuration-management.md) |
| `phases/06-risk.md` | [`phases/cross-cutting/risk.md`](cross-cutting/risk.md) |

"Phase N" in an older changelog entry or review record means the file with
that number in the left column.
