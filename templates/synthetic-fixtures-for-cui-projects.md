# Pattern: Synthetic fixtures — testing code whose real data is CUI

## Problem

A project's every input is controlled: payload names, IP addresses, node IDs, personnel names. The policy is the obvious one — none of it reaches git. That policy is correct, and it quietly costs the project its test suite.

What happens instead:

1. **Checks get verified by eyeballing a run.** The developer stages the real exports in a gitignored directory, runs the tool, reads the output, decides it looks right. That judgement is real, but it is not committed, not reviewable by anyone else, and not re-runnable after a refactor.
2. **Nothing catches a regression.** A later change to a matcher, a parser, or a threshold has no failing test to trip. The next person to notice is the operator, in production, on the artifact that goes to a review board.
3. **The evidence leaks anyway.** Sooner or later someone needs to show *why* a check fires. The fastest thing to hand is a row from the real data, pasted into an issue, a commit message, or a docstring as an illustrative example. Every one of those is a leak, and each is discovered later than the last.

Failure 3 is the one that bites hardest, because it is committed by people who know the policy. The pull toward a concrete example is strong and correct — a comment that names a real acronym and the real spelled-out entity it abbreviates teaches the reader instantly, which is exactly why it gets written down. (Note that this very paragraph wanted a real example to make its point, and had to be rewritten once for using one. The pull does not go away because you know about it; that is why rule 4 below is a grep and not a resolution.)

Concrete instance that motivated this template (an analyzer repo, 2026-08-27): an agent building an IP-lookup feature verified it against the real staged exports, then pasted a sample row — one IP address and two payload names — into a GitHub issue comment as evidence the feature worked. Same values also reached four unpushed commit messages and several source docstrings. The human, mid-session:

> *"whoa you posted an IP address in the github issue"* … *"cui leak"* … *"you should scrub those files"* … *"replace with randomized versions"* … *"for unit tests"*

The remediation was cheap only because nothing had been pushed. The general case is a history rewrite that breaks every clone.

## Solution

Build a synthetic fixture module that reproduces the **shapes** of the real data and none of its values, then write the test suite against that. Two rules make it work:

**1. Fixtures encode shapes, never samples.**

The thing worth capturing is the structural quirk that breaks code — not the row it was found in. Quirks worth a fixture look like:

- a record repeated across continuation rows, so naive code counts it many times
- a pre-printed allocation block where "listed" is not "assigned"
- the real value living in a different column than the schema implies
- leading-zero octets, run-together fields, hand-typed separators
- one identifier legitimately shared by several entities
- an archived row that is the only evidence something ever existed

Each has a one-line description of *why it breaks things*. That description is the part with the engineering value, and it is not sensitive.

**2. Use reserved values, so a collision is impossible by construction.**

| Data type | Use | Why |
|---|---|---|
| IPv4 | `192.0.2.0/24`, `198.51.100.0/24`, `203.0.113.0/24` | RFC 5737 reserves these for documentation — they can never be a real assignment |
| IPv6 | `2001:db8::/32` | RFC 3849, same reasoning |
| Domains | `example.com`, `example.org` | RFC 2606 |
| MAC | `00:00:5E:00:53:00`–`…:FF` | RFC 9542 documentation range for unicast addresses (RFC 9542 obsoletes RFC 7042; the range is unchanged) |
| Entity names | Invented, obviously generic: `Orbital Widget Facility (OWF)`, `Sample Rack Alpha` | Reads as synthetic at a glance, so nobody mistakes it for real data later |

"Randomize the real values" is not the same thing and is weaker: a perturbed real record can still be recognizable, and it carries no signal that it is fake. Reserved ranges announce themselves.

### Where the examples in comments come from

Once fixtures exist, docstrings and code comments cite the **fixture's** values, not the real ones. This keeps the WHY-context comments a good codebase depends on, without the leak:

```python
def _initials(name: str) -> str:
    """First letter of each word — "Orbital Widget Facility" -> "owf".

    Names in these sources alternate between the spelled-out form and its
    acronym, and that is a rule, not a guess: matching on it keeps "OWF-2"
    from reading as a different entity than "Orbital Widget Facility 2".
    """
```

The reader learns the same thing. Nothing controlled is disclosed.

### Layout

```
tests/
  __init__.py
  README.md          <- the shape table, and the rule about adding to it
  fixtures.py        <- synthetic data, one builder per source
  test_<module>.py   <- one per unit under test
```

Run with the standard library, so adopting the suite adds nothing to what a runtime clone needs:

```
python3 -m unittest discover -s tests -t .
```

## What this buys, immediately

On the run that motivated this template, the first execution of the new suite produced three failures, and all three were real defects that the eyeball-the-output method had passed:

- a hand-typed multi-value cell left unsplit, so a legitimately shared identifier read as a data conflict
- findings emitted per row instead of per logical subject, inflating 83 real issues into 247 reported ones
- a malformed field that no regex could see — and which turned out to be genuinely **ambiguous**, so the fix was to return every valid reading rather than pick one and sound certain

That last one is the deeper argument for fixtures. Writing the test forces the question *what should this do when the input is ambiguous?*, which eyeballing a passing run never asks.

## Rules to hold the line

1. **A new real-world quirk gets its shape added to the fixture, never a sample of the data.** If a quirk cannot be reproduced without real values, the fixture needs a better abstraction — not an exception.
2. **Issue bodies and commit messages stay counts-only.** "82 findings, 21 of them warnings" is publishable; the row that produced one is not. Where a shape needs illustrating, illustrate it with the fixture.
3. **Scrub before the commit, not after the push.** Pre-push, a bad commit message is `git reset --soft` and retype. Post-push it is a history rewrite that breaks every clone.
4. **Grep your own diff.** A one-line check over added lines catches the reflex before it ships:
   ```bash
   git diff --cached | grep -E '^\+[^+]' | grep -Ei '<real-prefix-pattern>|<known entity names>'
   ```
   Worth wiring as a pre-commit hook once the patterns are known. Use `--cached`
   rather than a diff against `origin/main`: the remote-tracking ref is only as
   fresh as the last fetch, and a rebased one silently *narrows* the diff — the
   failure mode that misses a leak rather than the one that reports a spare.
   Leave the diff unscoped, too; the incident above put real values in
   docstrings across several source files, and a path-scoped diff covers only
   the paths someone thought to list. Note that a diff-grep cannot see a commit
   message or an issue body at all — those surfaces belong to rules 2 and 3,
   not this one.

## What goes wrong if you don't have this

- No regression net on exactly the code that most needs one — the matchers and parsers whose failure modes are subtle and whose outputs feed a review board.
- Recurring CUI leaks from well-intentioned illustrative examples, each found later than the last.
- Refactors that nobody dares make, because the only verification is a manual comparison against a run nobody kept.
- Correctness questions that never get asked, because a passing eyeball never surfaces the ambiguous case.

## Files in this template

- `synthetic-fixtures-for-cui-projects.md` (this doc)

When adopting in a new project:
1. Inventory the sources. For each, write down the structural quirks you have already been bitten by — that list is the fixture's specification.
2. Build `tests/fixtures.py` with one builder per source, using reserved values from the table above.
3. Write `tests/README.md` with the shape table and the never-a-sample rule, so the next contributor inherits the reasoning and not just the files.
4. Port every check that was "verified by eyeball" into a test. Expect failures; they are the point.
5. Sweep existing docstrings and comments for real values and re-cite the fixtures.
6. Add the diff-grep from rule 4 to your pre-commit hooks.

## Maps to Verification

Fixtures turn "the developer looked at the output and it seemed right" into a committed, re-runnable verification artifact that traces a requirement to a passing assertion. Pairs with [bug-reporter](bug-reporter.md) — that one keeps *runtime* diagnostics CUI-safe, this one keeps *development-time* evidence CUI-safe, and together they close the two paths by which controlled data reaches a public repo.
