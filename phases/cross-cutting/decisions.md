# Decision Documentation

## Purpose

Formally document design and policy decisions with traceable rationale. Government compliance requires documenting *why* approaches were chosen, not just *what* was implemented.

## Inputs

- Design choice or policy decision requiring documentation
- Options considered
- Applicable standards and constraints

## Process

1. **Identify decision** — recognize when a design choice warrants formal documentation
2. **Enumerate options** — minimum two alternatives considered
3. **Evaluate against criteria** — regulatory compliance, technical feasibility, licensing, risk
4. **Select and document** — generate formal decision memo
5. **Human approval** — the human reviews and approves the decision
6. **Commit and log** — version-controlled artifact + GitHub issue

## Output Format

Decision Memoranda (DM-YYYY-NNN) using template-wrapper pattern:

```
DM-YYYY-NNN
├── Purpose: Why the decision was needed
├── Options Considered: Alternatives evaluated (minimum 2)
├── Decision: Selected approach
└── Rationale: Why, with regulatory references
```

### File Format

The four sections are the requirement; the file format is the project's choice.
MIL-STD-498 4.2.6 specifies content, not medium: rationale is recorded "in
documents, code comments, or other media".

| Format | Fits when |
|--------|-----------|
| Markdown | The repository is read on GitHub or another forge. Renders without a toolchain, and every change is a readable diff |
| LaTeX with committed PDF | A recipient requires formal, paginated documents throughout |
| Markdown, with LaTeX or PDF produced at release | Day-to-day work happens in the repository, and a recipient needs a paginated copy of what was delivered |

Each of these is an accepted convention, so choosing one needs no decision memo
of its own. State the choice once (the project README or the first DM) and keep
it for every DM in the project.

The same choice applies to verification documents, with one further constraint:
a VER that is generated from the requirements and compared in CI has to be in a
text format, Markdown or JSON, because a PDF cannot be diffed
([Verification](../lifecycle/verification.md)). Requirements stay JSON in every case
([Requirements](../lifecycle/requirements.md)).

## When to Create a Decision Memo

- Selecting an algorithm, library, or framework
- Choosing between implementation approaches
- Deviating from a standard's default recommendation
- Making a trade-off between competing requirements
- Making a paywalled standard normative ([Requirements](../lifecycle/requirements.md#default-only-openly-published-standards-are-normative))
- Any choice an auditor might question

For a worked example, see this repository's own [`RISK-2026-001`](../../docs/RISK-2026-001.md), [`DM-2026-001`](../../docs/DM-2026-001.md) and [`DM-2026-002`](../../docs/DM-2026-002.md) (standing issues: accept, then retire).

## Quality Criteria

- At least two options considered
- Rationale references applicable standards
- Decision is unambiguous
- Document ID follows DM-YYYY-NNN convention

## Agent Role

**Documentation Agent** (medium reasoning demand — structured template following)

## Standards

- MIL-STD-498 4.2.6, Recording rationale: the developer records rationale for key decisions, including the trade-offs considered (cancelled 1998; cited as an open reference)
