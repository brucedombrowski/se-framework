# Requirements

## Purpose

Extract, structure, and validate requirements from governing standards. Transform regulatory text into machine-readable, traceable artifacts.

On the V ([`phases/README.md`](../README.md#v-pairings)) this stage is paired with [Verification](verification.md): Verification checks every requirement written here, and only these.

## Inputs

- Governing standards (NIST SP, FIPS, IEEE, CFR, domain-specific)
- Project scope and applicability statement
- Organizational compliance posture

## Process

1. **Identify applicable standards** — determine which publications, regulations, and frameworks govern the project, and record them in a [governing standards register](#governing-standards-register)
2. **Extract requirements** — AI agent reads standards and generates structured requirements
3. **Classify requirements** — mandatory (SHALL) vs recommended (SHOULD) vs optional (MAY) per BCP 14 (RFC 2119 + RFC 8174)
4. **Assign verification methods** — inspection, test, or analysis for each requirement
5. **Human review** — the human verifies interpretation accuracy and completeness
6. **Baseline** — commit reviewed requirements as versioned artifact

Per RFC 8174, requirement keywords are normative only when written in ALL CAPS;
lowercase instances carry no normative weight. RFC 2119 alone said only that the
keywords are "often capitalized", which left an auditor free to argue that a
lowercase "should" in a rationale field binds the implementation. That ambiguity
is not hypothetical here: agent-drafted rationale and `note` prose contains
lowercase "should" and "may" as ordinary English, and BCP 14 is what makes those
instances plainly non-normative by rule rather than by argument.

## Source Register

A section number is not a stable citation. Governing documents renumber clauses
between revisions, reuse old numbers for unrelated clauses, and change the text
under a number that stays put. The unit a requirement traces to is therefore
**the clause at a revision**, recorded in a source register with one row per
(document, revision, clause): the project's label for it, title, keyword level,
a SHA-256 fingerprint of the clause text as read, where it was read, its marking, and the requirement ids
that depend on it. The project states which revision of each document is in
force.

The fingerprint shows which text was read without storing it, so the register
works for export-controlled and CUI sources whose text cannot be copied. For
those sources the fingerprint is keyed (HMAC-SHA-256, with the key held
alongside the controlled copy and never in the repository), because a plain
hash of a short clause can be confirmed by guessing. Their headings are source
text too: outside the controlled boundary the row holds a keyed fingerprint of
the title in place of the title. A row
without a fingerprint (a clause seen only as a screenshot or a quotation) is
**provisional**, and so is every requirement that traces only to such rows.

In the REQ JSON, `standard` carries the document with its revision and
`section` the clause number in that revision; both are generated from the
register. See
[`templates/requirements-source-register.md`](../../templates/requirements-source-register.md)
for the schema, the normalisation rule, and a worked example.

## Output Format

```json
{
  "document_id": "REQ-YYYY-NNN",
  "title": "Project Requirements Specification",
  "version": "1.0",
  "date": "YYYY-MM-DD",
  "keyword_convention": "BCP 14 (RFC 2119 + RFC 8174) — keywords normative only in ALL CAPS",
  "categories": [
    {
      "name": "Category Name",
      "standard": "NIST SP 800-132",
      "requirements": [
        {
          "id": "REQ-X.Y",
          "standard": "NIST SP 800-132",
          "section": "Section 5.1",
          "text": "The system SHALL...",
          "priority": "mandatory",
          "verification": "inspection"
        }
      ]
    }
  ]
}
```

| Field | Meaning |
|-------|---------|
| `id` | `REQ-X.Y`. Unique, and permanent ([Requirement IDs Are Permanent](#requirement-ids-are-permanent)) |
| `standard`, `section` | The governing standard and the clause the requirement comes from |
| `text` | The requirement, one statement with one requirement keyword in ALL CAPS |
| `priority` | `mandatory` for a SHALL, `recommended` for a SHOULD, or `optional` for a MAY. `scripts/ver.sh` fails on any other value |
| `verification` | `inspection`, `test`, or `analysis`: the method that shows the requirement is met, printed as the Method column of the verification matrix. `scripts/ver.sh` fails on any other value |
| `rationale` | Optional. One or two sentences on why the requirement exists or how the clause was read. It is prose for the reviewer: it binds nothing, and no script reads it |

Every requirement that is not `deleted` carries both `priority` and
`verification`; `scripts/ver.sh` fails on one that lacks either.

### Evidence Anchors

Each requirement also says where its implementation evidence lives, in one of
two forms. Verification generates the verification matrix from these fields, so the
evidence location is reviewed and versioned with the requirement instead of
being re-derived by hand in a separate document that goes stale on the next
commit.

A requirement that is met lists one or more `evidence` anchors:

```json
{
  "id": "REQ-1.4",
  "standard": "NIST SP 800-53 Rev. 5",
  "section": "SA-10; CM-3",
  "text": "Continuous integration SHALL fail when the committed inventory does not match the lockfile.",
  "priority": "mandatory",
  "verification": "test",
  "evidence": [
    {"file": ".github/workflows/supply-chain.yml", "pattern": "scripts/sbom.sh --check"}
  ]
}
```

A requirement that is not yet met says so, and names where the gap is tracked:

```json
{
  "id": "REQ-3.2",
  "standard": "NIST SP 800-53 Rev. 5",
  "section": "CM-3",
  "text": "Every change SHALL be reviewed by a person other than its author.",
  "priority": "mandatory",
  "verification": "inspection",
  "status": "open",
  "tracking": "#9",
  "note": "Practised, not yet enforced."
}
```

| Field | Meaning |
|-------|---------|
| `evidence[].file` | Path to the implementing file, relative to the repository root |
| `evidence[].pattern` | A fixed string (not a regular expression) that appears in that file. Located with `grep -nF`; the matching line becomes the `File:Line` in VER. It should match exactly one line |
| `status` | `"open"` when the requirement is not yet met. Omit it otherwise |
| `tracking` | The issue that tracks an open requirement. Required when `status` is `"open"` |
| `note` | One line on why the requirement is open. Rendered in the VER row |

Choosing anchors:

- **Pick a string that matches exactly one line of the file.** When a pattern
  matches several lines, `scripts/ver.sh` uses the first, warns with the
  requirement, the file, the pattern and the match count, and fails under
  `--check`. Otherwise an unrelated edit that adds an earlier match would move
  the anchor onto the wrong line without anything failing.
- **Anchor the thing that enforces the requirement**, such as the call, the
  configuration value or the CI step. A comment that mentions the requirement
  is not evidence. A requirement tag (below) is a comment too: it marks where
  the evidence is, and the code beside it is the evidence.
- **A requirement with no `evidence` that is neither `open` nor `deleted` is a defect.**
  The generator fails on it, so an unimplemented requirement is visible as
  **OPEN** with its issue and never silently absent.

#### Anchor Styles

A pattern is any fixed string, so `scripts/ver.sh` supports two styles of
anchor without knowing which one it is given.

**Code snippet.** The pattern is a distinctive piece of the code or
configuration itself:

```python
    if now - session.last_seen > IDLE_TIMEOUT_S:
```

```json
"evidence": [{"file": "src/session.py", "pattern": "session.last_seen > IDLE_TIMEOUT_S"}]
```

**Requirement tag.** The pattern is a tag in a comment placed on the enforcing
code:

```python
    if now - session.last_seen > IDLE_TIMEOUT_S:  # [REQ-2.1]
```

```json
"evidence": [{"file": "src/session.py", "pattern": "[REQ-2.1]"}]
```

| | Code snippet | Tag in a comment |
|---|---|---|
| Unique | Not guaranteed. Choose the string carefully | Yes, as long as the project keeps each tag to one line per file. A tag copied along with its code, or an undelimited `REQ-2.1` that also matches `REQ-2.10`, is not unique |
| Code is rewritten | The snippet disappears and the generator exits 1, which forces a second look. Noisy but honest | The tag survives even when the code no longer meets the requirement. Quiet, and it can go stale |
| VER Evidence column | Shows the code | Shows the tag. The reader opens the file to see the code |
| Clutter | None | Tags in the code |
| File types | Any | Only files that allow comments. Not JSON, and not generated files |

A non-unique anchor of either style draws the same warning and fails
`--check`. Tags mostly avoid it, because a requirement ID is unique in the REQ
document, but only the project's own discipline keeps a tag from being
duplicated in a file. Two rules for tags follow from how the match works:

- **Close the tag with a delimiter**, as in `[REQ-2.1]`. The match is a
  substring match, so a bare `REQ-2.1` at the end of a line also matches a
  line tagged `REQ-2.10`.
- **Put the tag on the enforcing line, or as near to it as the language
  allows.** `File:Line` in VER is the line the tag is on.

Suggested default, by verification method:

- **Test:** anchor to the test itself, by its name or its key assertion. A
  test name is normally unique in its file, and the anchor fails for a real
  reason when the test is removed or renamed.
- **Inspection** (configuration, workflows, policy): either style. The project
  decides.
- **Files that cannot hold a comment:** code snippets only.

**If tags are used, whoever edits tagged code confirms the requirement still
holds.** The generator cannot see that a tag has outlived its code, so this
check belongs to the author of the change and to its reviewer.

The framework does not mandate a style. Each project chooses, may mix styles
by verification method, and records the choice and its rationale in a decision
memorandum (`DM-YYYY-NNN`, [Decision Documentation](../cross-cutting/decisions.md)). The two
styles are the options considered. The language, the file types and how often
the code churns all legitimately change the balance.

These fields are additive: tools that read only the fields above ignore them.
A REQ document without them is still readable, but it does not meet the
quality criteria below, and `scripts/ver.sh` fails on it.

### Requirement IDs Are Permanent

A project's own requirement IDs (`REQ-2.3` and so on) are **never reused and
never renumbered**. An ID names one requirement for the life of the project.

- **A removed requirement keeps its ID.** Its entry stays in the REQ document
  with `status: "deleted"`, the baseline it was deleted in, and a pointer to
  where its content went.
- **A new requirement always gets a fresh ID**, one that has never been used,
  even when a deleted ID in the same category looks free. Gaps in the
  numbering are expected and carry no meaning.
- **A requirement that is split, merged or moved to another category** is
  deleted under its old ID and written under fresh ones, which the old entry
  names in `superseded_by`. Rewording a requirement without changing what it
  demands keeps the ID; the document version records the change.

Traces, tests, evidence anchors, review comments and issue threads all refer to
a requirement by its ID, and most of them live outside the REQ document where
a renumbering cannot reach them. If an ID is reused, each of those references
still resolves, but to a different requirement, and nothing fails. Tracing a
governing document by clause and revision guards against publishers that
renumber, which the project cannot control. This rule covers the documents it
does control.

```json
{
  "id": "REQ-2.3",
  "standard": "NIST SP 800-53 Rev. 5",
  "section": "AU-3",
  "text": "The system SHALL record the principal and outcome of every write.",
  "priority": "mandatory",
  "verification": "inspection",
  "status": "deleted",
  "deleted_in": "1.2",
  "superseded_by": ["REQ-2.7", "REQ-2.8"],
  "note": "Split into separate principal and outcome requirements."
}
```

| Field | Meaning |
|-------|---------|
| `status` | `"deleted"` when the requirement has been removed from the baseline |
| `deleted_in` | The REQ document `version` that first omits the requirement from the live set, or the date (`YYYY-MM-DD`) when the project does not version baselines. Required when `status` is `"deleted"` |
| `superseded_by` | List of the IDs that now carry the content. Empty or omitted when the requirement was dropped outright. Each ID SHALL exist in the same document and SHALL NOT itself be deleted |
| `note` | One line on why it was deleted, or where the content went if that is not another requirement. Rendered in the VER row |

A deleted entry keeps its `text` as last baselined, so a reader who follows an
old trace can see what the ID used to demand. It lists no `evidence`, because
it no longer claims any. `scripts/ver.sh` passes a deleted requirement without
evidence, shows it in the VER matrix as **DELETED** with its baseline and
successors, and fails when the deletion record is incomplete.

The term is `deleted`, the usual systems-engineering word for a requirement
removed from a baseline. NIST SP 800-53 is the public model of the same
convention under the name *withdrawn*: a withdrawn control keeps its number and
states what it was incorporated into or moved to. `withdrawn` is not accepted
as a `status` value here. One spelling keeps the check simple, and it keeps
"NIST withdrew this control" distinct from "this project deleted this
requirement" when both appear in one project.

What can be checked, and how:

| Reuse | Caught by |
|-------|-----------|
| Two entries carry the same ID | `scripts/ver.sh`, on every run |
| An ID from an earlier baseline is gone (removed without a deleted entry, or renumbered) | `scripts/ver.sh --since REF`, which compares against the REQ document at git commit `REF` |
| A deleted ID is live again | `scripts/ver.sh --since REF` |
| A live ID keeps its number but now demands something else | Human review of the REQ diff. No tool can tell a rewording from a replacement |

`--since` is optional because it needs git history. In CI, point it at the
last released baseline or at the merge target, for example
`scripts/ver.sh --check --since origin/main docs/REQ-YYYY-NNN.json`.
The ref has to be in the clone: a default CI checkout is shallow and has no
`origin/main`, and `--since` exits 2 on a ref git does not know. Fetch it
first (GitHub Actions: `fetch-depth: 0`).

## Quality Criteria

- Every requirement has a unique, stable ID (practice informed by ISO/IEC/IEEE 29148, which is informative only)
- No requirement ID is reused or renumbered. A removed requirement keeps its ID with `status: "deleted"`, `deleted_in` and `superseded_by`. A reused ID is a finding
- Every requirement cites a specific standard and section
- Every cited clause has a source-register row naming its revision and label (and its title, where the source is public); requirements tracing only to rows without a text fingerprint are marked provisional, not baselined
- No requirements from cited standards are omitted
- Every requirement carries evidence anchors, or is marked `open` with a tracking issue, or is marked `deleted`
- BCP 14 language used correctly, with normative keywords in ALL CAPS
- Every requirement's `priority` and `verification` is one of the listed values (enforced by `scripts/ver.sh`), and the verification method is appropriate for the requirement type
- Every standard a requirement cites is listed as Normative in the governing standards register

## Governing Standards Register

Step 1 produces a document, not a mental list: `docs/standards.md`, with four
sections.

| Section | Holds | Each entry carries |
|---------|-------|--------------------|
| **Normative** | The standards that bind the project. Every `standard` field in the REQ JSON names one of these | Title with revision, and the release it was read in where the publisher issues releases within a revision ("Rev. 5, release 5.2.0"); publisher, what the project uses it for, and where to read it |
| **Not applicable, with reason** | Standards a reader would expect to apply that do not | The reason, specific enough to check |
| **Context only** | Standards the project's vocabulary comes from but whose text it does not depend on | The relationship. These bind nothing |
| **Keyword statement** | The BCP 14 (RFC 2119 + RFC 8174) convention | One sentence: keywords are normative only in ALL CAPS |

The *Not applicable* section records a scoping decision. Without it an auditor
cannot tell a standard that was considered and excluded from one that was
overlooked, and the question is asked again at every review.

### Default: only openly published standards are normative

For projects using this framework, a standard is Normative only if its full text
can be read free of charge at a published address, and that address goes in the
register. Paywalled standards sit under *Context only*, where they bind nothing.
Citing a paywalled standard as context needs no justification.

A project MAY make a paywalled standard Normative only by recording a decision
memorandum ([Decision Documentation](../cross-cutting/decisions.md#when-to-create-a-decision-memo))
that justifies it, for example because a contract names it. The memorandum
cites the standard, the register entry cites the memorandum, and the register
records how reviewers get access to the text.

The reason is checkability. A requirement that cites a text the reviewer cannot
open is taken on trust, and in a public repository most readers are in that
position. Under this rule every requirement can be compared with its source by
anyone who can read the repository.

The framework applies the rule to itself. It cites ISO/IEC/IEEE 29148,
IEEE 1028-2008 (inactive) and ISO/IEC 25010, which are sold, not published openly. They are
informative here, not normative: the framework keeps the practices it took from
them (stable identifiers, review vocabulary, quality characteristics) and no
requirement's `standard` field names them. No open equivalent is named, because
none was confirmed. Making any of them normative would take a decision
memorandum.

### Skeleton

```markdown
# Governing standards

Only openly published standards are normative here. Requirement keywords follow
BCP 14 (RFC 2119 + RFC 8174): SHALL, SHOULD and MAY are normative only in ALL
CAPS.

## Normative

| Standard | Publisher | Used for | Open access |
|---|---|---|---|
| NIST SP 800-53 Rev. 5, release 5.2.0, Security and Privacy Controls | NIST | Control families CM, AU; AC-5 | https://doi.org/10.6028/NIST.SP.800-53r5 |
| BCP 14: RFC 2119 and RFC 8174 | IETF | Requirement level keywords | https://www.rfc-editor.org/info/bcp14 |

## Not applicable, with reason

| Standard | Why it does not apply |
|---|---|
| FIPS 140-3, Security Requirements for Cryptographic Modules | The application performs no cryptography. |

## Context only, not normative here

| Standard | Relationship |
|---|---|
| ISO/IEC/IEEE 29148, Requirements engineering | Source of the stable-identifier vocabulary in REQ documents. Not freely available. |
```

A project that does not adopt the open-access rule drops the first sentence and
renames the last column *Access*.

## Human Review Format

Reviewing requirements as raw JSON does not work: a reviewer either skims it or
asks for a Markdown duplicate that then drifts from the artifact VER traces
against. Use [`templates/requirements-viewer.html`](../../templates/requirements-viewer.html),
which fetches the REQ JSON at runtime and adds per-item markup in the browser.

A completed review arrives as a `human-prompt` issue containing a
machine-readable `annotations` map, keyed by the reviewed item's own ID:

```json
{
  "review_of": "REQ-YYYY-NNN v1.0",
  "annotations": {
    "REQ-1.1": { "verdict": "issue",    "comment": "Cites AC-5 but describes AC-6." },
    "OQ-2":    { "verdict": "accept" },
    "ASM-1":   { "verdict": "question", "comment": "Does this hold on the airgapped node?" }
  }
}
```

Verdicts are `accept`, `issue`, or `question`. Keying on item ID is what lets the
agent apply the review as a reviewable diff against the draft instead of
re-deriving which remark attached to which requirement — and it means a dropped
remark is visible as an unaddressed key rather than vanishing silently.

## Agent Role

**Requirements Agent** (high reasoning demand — use strongest available model)

## Standards

- ISO/IEC/IEEE 29148: Requirements Engineering (paywalled; informative only)
- BCP 14 (RFC 2119 + RFC 8174): Requirement Level Keywords — normative only in ALL CAPS
