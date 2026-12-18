# Risk Management

## Purpose

Give residual risk a home with an owner. Without a register, the risk a
decision leaves behind ends up as the last paragraph of a decision memorandum,
where no one owns it and nothing causes it to be read again. The register
records each risk, the requirements that reduce it, what remains, who owns
what remains, and the event that re-opens the question.

Risk management is a cross-cutting process, not a step: risks are identified,
re-assessed and retired at every lifecycle stage. Most of them come out of
[Decision Documentation](decisions.md), and
[Verification](../lifecycle/verification.md) shows whether the controls are in
place.

## Inputs

- Requirements document (REQ-YYYY-NNN): the only source of controls
- Decision memoranda (DM-YYYY-NNN), especially their consequences
- Open requirements, review findings, scan results, threat-model discussions

## Process

1. **Identify** — state the risk as a threat event: "If *condition*, then *consequence*." Record where it was identified
2. **Rate** — likelihood and impact before controls, on the SP 800-30 qualitative scale
3. **Trace controls** — list the REQ ids that reduce the risk, and say in `control_note` what they do and do not cover. A control that is not a requirement is not a control yet: write the requirement first (Requirements)
4. **Rate the residual** — likelihood and impact with those controls in place
5. **Respond** — accept, mitigate, transfer (in whole, or shared in part), or avoid. Name an owner by role and a review trigger
6. **Human approval** — the owner reviews the entry. Accepting a risk is a decision, so it gets a decision memorandum (Decision Documentation)
7. **Generate and commit** — `scripts/risk.sh` validates the register and renders the Markdown view; commit both
8. **Review on trigger** — when a risk's trigger fires, re-rate it. Close it with a reference to what closed it; never delete it

## Output Format

Risk register (`docs/RISK-YYYY-NNN.json`), in NIST SP 800-30 Rev. 1
vocabulary. The example is synthetic.

```json
{
  "document_id": "RISK-YYYY-NNN",
  "title": "Project Risk Register",
  "version": "1.0",
  "date": "YYYY-MM-DD",
  "method": "NIST SP 800-30 Rev. 1. Each risk is a threat event stated as condition and consequence, rated before and after the controls that are requirements in REQ-YYYY-NNN.",
  "scale": "Very Low | Low | Moderate | High | Very High, per NIST SP 800-30 Rev. 1 Appendix G (likelihood) and Appendix H (impact)",
  "risks": [
    {
      "id": "RISK-3",
      "title": "Compromise of the public component registry",
      "statement": "If a malicious version of a component we use is published, then the next dependency update could pull it in.",
      "source": "Threat-model review, YYYY-MM-DD",
      "likelihood": "Low",
      "impact": "High",
      "controls": ["REQ-1.5", "REQ-1.6", "REQ-3.2"],
      "control_note": "Checksums protect versions already pinned. An update is a reviewed change. Advisory scanning catches a malicious version after disclosure, not before.",
      "residual_likelihood": "Very Low",
      "residual_impact": "High",
      "response": "accept",
      "owner": "Repository owner",
      "status": "open",
      "review": "At each release, or if the project is adopted for a real deployment",
      "references": ["docs/DM-2026-001.md"]
    }
  ]
}
```

| Field | Meaning |
|-------|---------|
| `id` | `RISK-N`. Unique, stable, never reused |
| `statement` | The threat event as "If *condition*, then *consequence*" |
| `source` | Where the risk was identified: a memorandum, a finding, a scan, a discussion |
| `likelihood`, `impact` | Rating before controls: `Very Low`, `Low`, `Moderate`, `High`, or `Very High` |
| `controls` | REQ ids that reduce the risk. `[]` when nothing does yet |
| `control_note` | What the controls do and do not cover |
| `residual_likelihood`, `residual_impact` | Rating with the controls in place, on the same scale |
| `response` | `accept`, `mitigate`, `transfer`, or `avoid` (the risk responses of NIST SP 800-39 §3.3, Task 3-1). `transfer` covers both sharing and transfer, which SP 800-39 treats under one heading, "Risk Sharing or Transfer": transfer shifts the entire responsibility or liability to another organization, sharing shifts a portion |
| `owner` | A role, not a person's name |
| `status` | `open` or `closed` |
| `review` | The trigger that re-opens the question |
| `references` | Decision memoranda, issues, advisories. Required to accept and to close. A memorandum is cited by its real id, with digits (`docs/DM-2026-001.md`): the script does not take the placeholder `DM-YYYY-NNN` for one, and the file has to exist |

`response` is the response chosen while the risk was open, and it does not
change when the risk closes: a risk that was accepted and later closed by
removing its cause stays `accept`, and its `references` say what closed it.

`method` and `scale` at document level are optional prose, printed at the top
of the view.

### Generating the View

```bash
scripts/risk.sh docs/RISK-2026-001.json docs/REQ-2026-001.json          # validate and render
scripts/risk.sh --check docs/RISK-2026-001.json docs/REQ-2026-001.json  # CI: fail if stale
```

The script writes `RISK-YYYY-NNN.md` beside the register: a summary table, a
detail section per risk, and counts. It refuses to write the view, and exits
1, when:

- a control names a REQ id that does not exist in the requirements document
- a control of a risk that is not `closed` names a requirement whose status is `deleted`
- a rating is not on the scale, or `response` or `status` is not one of its values
- a risk has no `id`, `title`, `statement`, `owner`, or `review`
- an `id` is not `RISK-` and a number
- `controls` is not a list (use `[]` when nothing reduces the risk)
- a risk with response `accept` cites no decision memorandum (`DM-YYYY-NNN`) in `references`
- a cited decision memorandum is not a file: at the path the reference gives (`docs/DM-2026-001.md`, relative to where the script runs), or beside the register when the reference is the bare id
- a risk with status `closed` has no reference
- two risks share an id

The first two checks are the point. A requirement id is permanent
(Requirements), so a requirement is removed by marking it
`"status": "deleted"`, and its id still exists. Delete a requirement, or name
an id that was never there, and the register fails until someone decides what
that means for the risks it controlled: name another control, remove the
control, or close the risk. A `closed` risk may keep a deleted requirement
among its controls, because a closed entry is history; the view shows that
control as `REQ-X.Y (deleted)`.

If the requirements document marks a requirement `"status": "open"`, the view
shows that control as `REQ-X.Y (open)`, and the summary counts open risks with
no control in effect. A risk whose only controls are unmet requirements is
uncontrolled, whatever the register says.

`scripts/risk-test.sh` exercises the script against a synthetic register.

## Risk and Decisions

The link runs in both directions:

- **A risk with response `accept` cites a DM.** Acceptance is a choice between
  defensible options (accept, or pay for another control), which is what a
  decision memorandum is for. `scripts/risk.sh` enforces this.
- **A DM that accepts residual risk cites a RISK id.** The memorandum says why;
  the register says who owns the result and when it is looked at again. This
  direction is a review criterion for now, not a script check.

For a worked example, see this repository's own [`RISK-2026-001`](../../docs/RISK-2026-001.md), [`DM-2026-001`](../../docs/DM-2026-001.md) and [`DM-2026-002`](../../docs/DM-2026-002.md) (standing issues: accept, then retire).

## Outcome Requirements Need an Exception Clause

A requirement that states an outcome, such as "the product SHALL be free from
known vulnerabilities at delivery", is false the day it is written if any
known weakness has been accepted. Word the outcome so the register is part of
it:

> The product SHALL be free from known vulnerabilities at delivery, except
> those recorded in the risk register as accepted, each with a written reason,
> an owner and a review trigger.

Without the clause the requirement contradicts the practice of tracking
accepted weaknesses (NIST SP 800-53 CA-5). With it, the requirement is
checkable: every exception is a RISK entry that `scripts/risk.sh` has already
required to carry a decision memorandum, an owner and a review trigger.

## Quality Criteria

- Every control is a REQ id that exists, and no risk that is not closed is controlled by a deleted requirement (enforced by `scripts/risk.sh`)
- Every risk has an owner by role and a review trigger
- Every accepted risk cites a decision memorandum; every memorandum that accepts residual risk cites a RISK id
- Closing a risk is a status change with a reference, never a deletion; the history is the point
- Ratings are qualitative on purpose. The SP 800-30 Appendix G and H scales are enough for a project register; a number would claim precision the estimate does not have
- The committed view matches a fresh run (`scripts/risk.sh --check`)
- No commit hash in the register or its view. A committed file that names its own commit is stale on arrival; the view depends only on the two JSON files

## Agent Role

**Review Agent** (identifies and drafts) + **Documentation Agent** (generates the view). Accepting a risk is a human decision; an agent never sets `response` to `accept` without a decision memorandum the owner approved.

## Standards

- NIST SP 800-30 Rev. 1: Guide for Conducting Risk Assessments (vocabulary; Appendix G and H scales)
- NIST SP 800-39 (March 2011): Managing Information Security Risk, §3.3 Responding to Risk, Task 3-1 (pp. 42–43), and Appendix H, Risk Response Strategies. It names five responses: accept, avoid, mitigate, share, and transfer. The register records share and transfer as `transfer`. §3.4 is Monitoring Risk, which is the review trigger, not the responses
- NIST SP 800-53 RA-3: Risk Assessment
- NIST SP 800-53 CA-5: Plan of Action and Milestones
