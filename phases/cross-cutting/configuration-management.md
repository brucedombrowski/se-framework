# Configuration Management

## Purpose

Maintain an auditable record of all changes (git), providing the evidence of process that compliance frameworks require. The record of human-agent interactions (GitHub issues) is kept under [Technical Data Management](technical-data-management.md), and cutting a release is [Transition](../lifecycle/transition.md).

## Git as Audit Trail

### Commit Discipline

- One atomic commit per logical unit of compliance work
- Commit messages describe the compliance-relevant change
- Reference GitHub issue numbers where applicable
- Never silently amend published commits

### Semantic Versioning

Follow [semver.org](https://semver.org/):
- **MAJOR** (X.0.0): Structural changes (new sections, reorganization)
- **MINOR** (0.X.0): New content (features, case studies, methodology additions)
- **PATCH** (0.0.X): Fixes (typos, corrections, formatting)

### Changelog

Follow [Keep a Changelog](https://keepachangelog.com/):
- Update CHANGELOG.md with every change that reaches `main` through a pull request
- Categories: Added, Changed, Deprecated, Removed, Fixed, Security
- Reference issue numbers
- Keep [Unreleased] section at top
- Moving [Unreleased] items under a version heading is part of cutting a release: see [Transition](../lifecycle/transition.md#release-process)

## Change Classes

A project answerable to a control board does not take every change to the
board. The board approves a classification table **once**. After that each
change is classified by its content, and only the top class returns to the
board.

| Class | What falls in it | Who decides |
|-------|------------------|-------------|
| **Standard** | Colours, wording, documentation, test additions. No change to behaviour, components or platforms | Preapproved. One reviewer who is not the author, then merge |
| **Normal** | A feature within the current scope. Updating a component to a newer version. A change to requirements or policy that does not change a class definition | Technical lead, after review and with all automated checks passing |
| **Major** | A new platform. A new component licence type. Accepting a known weakness. Any change to this table or to the project charter. Cutting a release | The control board, before work starts, shown the risk and the rollback plan |

The rows are a starting point: a project tailors what falls in each class, and
the board approves the tailored table. Two properties are not tailored away:

- **The table protects itself.** Changing the table, or the charter it sits
  under, is always in the top class. Otherwise a Normal change could redefine
  Normal.
- **Misclassification is a finding.** The author states the class in the
  proposal, and the reviewer confirms it as part of the review. A change found
  to have been merged under too low a class is recorded as an issue, like any
  other review finding.

The plan also names who holds each role. In a public repository, name the role
and keep the people in the board's own records:

| Role | Decides | Holder |
|------|---------|--------|
| Reviewer pool | Standard | Any committer other than the author |
| Technical lead | Normal | [name] |
| Control board | Major | [board], or its delegate [name] for urgent items |

A project with no control board does not need the table: every change is
decided by the owner, and the commit discipline above is the whole change
process.

## Standards Alignment

| Control | Standard | How Addressed |
|---------|----------|--------------|
| CM-3 | NIST SP 800-53 | Git commit log as change record |
| CM-3 | NIST SP 800-53 | Change classes: each change is classified, reviewed, and approved at the level its class names |
| CM-9 | NIST SP 800-53 | The approved class table and role holders form the change-control part of the configuration management plan, shaped by NIST SP 800-128 |
| AC-5 | NIST SP 800-53 | No class lets an author approve their own change; the lowest still requires a second person |
| CM-2 | NIST SP 800-53 | Semantic versioning identifies each baseline: a version number names one configuration under change control |
| CM-8 | NIST SP 800-53 | Third-party components inventoried in a committed SBOM that CI regenerates and compares — see [`templates/reproducible-sbom-and-dependency-policy.md`](../../templates/reproducible-sbom-and-dependency-policy.md) |

## Agent Role

**All agents** — every agent follows the commit discipline. **Project Setup Agent** maintains versioning infrastructure.

## Shared-infrastructure backport rule

When an agent makes a project-agnostic improvement to a file that originates from a shared-infrastructure repo (e.g. `launch.bat` from a shared launcher repo, `.gitignore` patterns from `templates/gitignore-base`, the headless smoke-test from `templates/headless-html-smoke-test.md`, etc.), the agent **SHALL** open an issue on the upstream shared-infrastructure repo proposing the backport.

Issue contents:

- Title prefix `[enhancement]` or `[bug]`
- One-line motivation: what failure mode the change avoids, or what UX it improves
- The full code snippet from the consumer project, ready to cherry-pick
- Gotchas (cmd `%var%` vs `!var!`, encoding traps, etc.)
- Pairings / ordering hints (which other backports it depends on)
- Backport source: commit SHA + project name

Rationale:

- Avoids divergence drift across the consumer projects — improvements made in one cascade to all.
- Captures the institutional knowledge of *why* a particular line is in the launcher / template, which would otherwise live only in one project's commit history.
- Lets the upstream maintainer evaluate the change once, then propagate.

Example: the shared launcher repo's issues #20–#23, filed from an analyzer repo (self-tee, UTF-8 forcing, auto-recover from divergent history, detached app launch), were filed when the corresponding patterns shipped in the consumer project.

If an agent isn't sure whether a change is project-agnostic or project-specific, file the issue anyway and let the upstream maintainer decide. The cost of an extra issue is low; the cost of silent divergence is high.
