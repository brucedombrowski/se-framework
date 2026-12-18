# Technical Data Management

## Purpose

Keep the record of every human-agent interaction in GitHub issues, so the evidence of process that compliance frameworks require can be queried rather than reconstructed. The record of changes is git, kept under [Configuration Management](configuration-management.md).

## GitHub Issues as Interaction Log

### Label Scheme

| Label | Meaning | Created by |
|-------|---------|------------|
| `human-prompt` | Human directive to agent | Agent (logging human's instruction) |
| `agent-output` | Agent findings or deliverables | Agent |
| `decision` | Design/process decision with rationale | Either |
| `critical` | Severity: blocks progress | Either |
| `minor` | Severity: non-blocking | Either |
| `needs-input` | Waiting on a human answer before work can continue | Agent (when it asks) |

The first five labels record *what happened*. `needs-input` records *what is
waiting on a human*, which is the query a human runs most often: "which issues
are blocked on me?" Without it, a blocked question is indistinguishable from a
live one and the only way to find it is to read every open issue.

It goes on when an agent asks a question and comes off when the question is
answered — **not** when the issue is closed. Work can be delivered and still
hold an open question; in that case the issue stays open, because
`gh issue list --label needs-input` defaults to open issues and an invisible
question is the same as no question.

### When to Create Issues

- Every human directive to an agent
- Every agent analysis or deliverable
- Every design or process decision
- Every review finding

### Audit Queries

```bash
# All human directives
gh issue list --label human-prompt

# All agent deliverables
gh issue list --label agent-output

# All decisions
gh issue list --label decision

# Everything blocked on a human answer
gh issue list --label needs-input
```

The labels are created by [`scripts/bootstrap-labels.sh`](../../scripts/bootstrap-labels.sh); run it once per project that adopts the framework.

## Standards

| Control | Standard | How Addressed |
|---------|----------|--------------|
| AU-2, AU-3, AU-12 | NIST SP 800-53 | GitHub issues as audit log: which events are logged (AU-2), what each record holds (AU-3), and generating the records (AU-12) |

## Agent Role

**All agents** — every agent logs interactions.
