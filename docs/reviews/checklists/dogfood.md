# Checklist: dogfood review

Does the repository follow its own rules? What a dogfood review checks, how,
and which parts a command does for you. Start the next one here, and update
this file when it ends.

- **Last run:** 2026-11-22, [record](../2026-11-22-dogfood.md) (#120).
- **Scope:** the repository's own records (`docs/REQ-*`, `VER-*`, `RISK-*`,
  `DM-*`, `docs/usage-reviews/`), its normative text (`phases/`), the agent
  contract and loop policy, and the GitHub record of issues, comments and
  pull requests for the period since the last run.

## 1. Run the automated checks first

Offline, as part of the one command:

```sh
scripts/review-checks.sh                                   # everything; exit 0 = pass
scripts/review-checks.sh keywords records policy fixtures  # the dogfood checks alone
scripts/review-checks.sh generated                         # ver.sh --check and risk.sh --check
```

Online, by hand. It only reads, through `gh api`:

```sh
scripts/loop-audit.py --since 2026-11-21 --until 2026-11-22      # this repository
scripts/loop-audit.py --since 2026-11-21 --save /tmp/record      # and keep a copy
scripts/loop-audit.py --data /tmp/record --since 2026-11-21      # audit the copy, offline
```

Start `--since` at the **Written** time of the last usage review, or at the
last dogfood review. Exit 1 means at least one `VIOLATION` line.

| Check | Rule it holds | Where the rule is | Needs |
|---|---|---|---|
| `keywords` | A "shall" or "must" in `phases/` is in ALL CAPS. A requirement's text has an ALL CAPS keyword that agrees with its `priority`, and its document has a `keyword_convention` | `phases/lifecycle/requirements.md`, Process and Quality Criteria | `python3` |
| `records` | A `DM-*.md` starts with its id, has the four sections and at least two options. A risk's cited `docs/DM-*.md` exists; an accepted risk cites one, and it names the risk back. No requirement id or risk id that an earlier commit had is gone. A usage review is named by its date and has the Written, Author, Period and Trigger rows | `phases/cross-cutting/decisions.md`, `risk.md`; `requirements.md`, Requirement IDs Are Permanent; `docs/agent-contract.md`, step 9 | `python3`; `git` for the ids |
| `policy` | Every value in `docs/loop-policy.toml` is within the `Allowed:` line above it. Every knob the contract names is in the file | `docs/agent-contract.md`, Loop policy | `python3` |
| `fixtures` | An IPv4 address, e-mail address or MAC address in any tracked file is a reserved documentation value | `templates/synthetic-fixtures-for-cui-projects.md`, rule 2 | `python3` |
| `generated` (from the script review) | `docs/VER-*.md` and `docs/RISK-*.md` match a fresh run: every anchor matches one line, every control is a REQ id | `phases/lifecycle/verification.md`; `phases/cross-cutting/risk.md` | `jq` |
| `loop-audit.py` (online) | Signatures, the dispatched line, claim before spawn, capacity, merge on a recorded approval, never close, `needs-input`, the two written exceptions, closure criteria | `docs/agent-contract.md`, rules 1 to 4 and steps 2, 3 and 6 | `gh`, authenticated; `git` |

**The ratchet.** The four offline checks pass on `main`. A branch that fails
one has broken a rule the repository sets for itself: fix it before merging.
Seeded defects for each are in `scripts/review-checks-test.sh`, and
`scripts/loop-audit-test.sh` tests the audit on a synthetic record.

## 2. Reading `loop-audit.py`

- **`VIOLATION`** is certain from the record. **`REVIEW`** is not: both
  sessions and the owner post from one account, so an unsigned comment, a
  merge or a closure may be the owner's own act. Read each `REVIEW` line.
- **It applies today's contract to the whole period.** Find when each rule
  reached `main` (`git log --first-parent origin/main -- docs/agent-contract.md`)
  and run the audit once per period, or read the earlier lines as history.
  The 2026-11-22 record has the dates up to then.
- **It cannot see** chat, a worker's session, a change to a pull request
  after its approval, or a 🎙 comment that withdraws an approval.
- **A blanket approval is not an approval by number.** The audit reports
  every merge under one. Whether a blanket was in force is in the record: look
  for an issue titled "Owner approval record".

## 3. Then read: what still needs a person

**Records** (the checks say the records are well formed, not that they are true)

- [ ] For each requirement: does the anchored line enforce it, or only
      mention it? Is a PASS that rests on a written rule also true in
      practice? (REQ-1.1 says every issue has closure criteria: read the open
      issues.)
- [ ] For each decision memorandum: did the owner approve the text, and where
      is that recorded? Does its Status row say what happened?
- [ ] For each open risk: has its review trigger fired? For each closed one:
      is the cause still gone?
- [ ] Which choices made since the last review have two defensible options and
      no memorandum? Which known weaknesses were accepted, in an issue, a
      comment or a document, with no entry in the risk register?
      (`grep -rn -i 'accept\|for now\|until\|untested\|not verified' docs phases`
      is a start.)
- [ ] Does the repository keep the records the phases prescribe: a governing
      standards register, a source register for what the requirements trace
      to, a memorandum for the anchor style?

**Change classes** (`phases/cross-cutting/configuration-management.md`)

- [ ] Which merged changes were Major by the table: a contract or charter
      change, an accepted weakness, a release? Was each decided before the
      work started, with the risk and the rollback shown?
- [ ] Did each pull request state its class? Was any merged under too low a
      class?

**Pre-publication rule** (`docs/pre-publication-rule.md`)

- [ ] `gh repo view --json visibility`, `gh api repos/OWNER/REPO/forks`,
      `gh api repos/OWNER/REPO/pages`: is anything public that the rule does
      not name?
- [ ] Every file in `site/include.txt`: read it as a stranger would.

**The loop** (after `loop-audit.py`)

- [ ] Each incident in the usage reviews since the last run: was it handled,
      and did its lesson reach the contract, or only a review file?
- [ ] Each `VIOLATION`: was there an owner instruction, and is it a 🎙 record
      or only a 🛠 note?
- [ ] Each condition in a 🎙 approval: was it applied before the merge?
- [ ] Time from opening to merging each pull request: could a person have
      read it?

## 4. Open from the last review

The judgment calls of the [2026-11-22 record](../2026-11-22-dogfood.md#7-judgment-calls-for-the-owner)
and its [candidate risk entries](../2026-11-22-dogfood.md#6-candidate-risk-entries).
Check each first: is it decided, and is the decision recorded where the
framework says decisions go?
