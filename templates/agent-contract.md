<!--
TEMPLATE: agent contract for the Dev Lead backlog loop.

Copy to docs/agent-contract.md in the adopting repo, with
templates/loop-policy.example.toml as docs/loop-policy.toml beside it.
templates/backlog-loop-adoption.md has the steps.

Fill in every {{PLACEHOLDER}}; `grep -n '{{' docs/agent-contract.md`
lists them. Each one has a FILL IN comment beside it that says what
goes there. Then delete this comment and the FILL IN comments.

The rules, roles and loop steps are the framework's. Keep the section
heading "Dev Lead backlog loop" as written: the /backlog skill looks
for it. A change to a rule is a change to the contract, made by pull
request in the adopting repo that quotes the owner's decision.

The default branch is written as `main` throughout. If the repo's is
named otherwise, replace it.
-->

# Agent Contract — Dev Lead

How an unattended agent session works this repo's backlog
(GitHub Issues). {{REPO_PURPOSE}} The only thing that
can block an issue is a question for the owner.

<!-- FILL IN {{REPO_PURPOSE}}: one or two sentences. What this repo is,
and whether anything is deployed from it or has to run on a machine.
The contract as written assumes the last sentence above is true: no
Test Lead, no deployment gate, nothing but an owner question blocks an
issue. If something else can block work in this repo, the contract
needs a rule for it, and this template has none. -->

## Roles

- **🛠 Dev Lead** (the backlog loop): triages, builds, and reports.
- **🎙 Product Owner** (the `po` session): the owner's voice-dictation
  interface. It files and updates issues and posts the owner's answers.
  It never touches code.
- **Owner**: sets direction, uses what ships and gives feedback, answers
  questions, closes issues, makes the final call.

Both agent sessions post as the owner's GitHub account. The signature
on the first line tells them apart.

### Product Owner permission allowlist

<!-- FILL IN: this section describes a `.claude/settings.json` that the
adopting repo commits (templates/backlog-loop-adoption.md has the
file). Keep the section if the repo has that file, and make the
command list below match it. Delete the section if it doesn't. -->

`.claude/settings.json` allows the commands the Product Owner's job
consists of, so that session runs without permission prompts:
`gh repo view`, `gh issue list/view/create/comment/edit`,
`gh label list` and `gh pr list/view/diff`. `jq` is not allowed, because it can
read any file the account can read; `gh`'s own `--jq` flag still works, being
part of the `gh` command. `head` needs no rule,
because the harness already treats it as read-only. Everything else
still prompts: file writes, git, builds, `gh issue close`, and
`gh pr merge/close/edit`.

- **Pipes and chains work, loops don't.** The harness checks each part
  of a `|`, `&&` or `;` command against the rules separately, so
  `gh issue view 40 | head` passes. A `for` loop prompts, on purpose:
  allowing loops would amount to allowing arbitrary shell.
- **The rules are project-wide, not per-role.** Permission rules can't
  be scoped to one agent, so the Dev Lead and any other session in this
  repo get the same allowlist. That is acceptable because every command
  on it is one the Dev Lead already runs.
- **The allowlist removes prompts; it doesn't enforce the role.** What
  keeps the Product Owner out of code is its agent definition (tools
  limited to Bash and Read) plus the prompt on every command that isn't
  listed.

## Rules

1. **Signatures.** Every comment starts with `🛠 Dev Lead` or
   `🎙 Product Owner`. A 🎙 comment carries the owner's words.
2. **`needs-input`**: add it with a 1–2 line question when only the
   owner can unblock an issue. The owner answers on the issue, directly
   or through 🎙 Product Owner, and leaves the label. The Dev Lead
   removes it when it picks up the answer.
3. **Merge when the checks pass.** The owner is not in the merge path.
   The Dev Lead merges a PR when all of these hold:
   - Its checks pass and it merges cleanly into `main`.
   - No 🎙 comment on the PR, or on the issue it references, says to
     hold it. A later 🎙 comment that lifts the hold wins.
   - What it assumed, and what nobody has tested, is written in its
     body, so the owner can correct it after using it.
   - Its body has a `## DRY check` section (#172, owner 2026-12-08: "I'm
     not going to approve a PR until a dry analysis has been done", DRY
     = Don't Repeat Yourself). It says: **Searched** (this repo, its
     sibling repos and the upstream shared repo, for code that already
     does this), **Reused** (what it builds on), **Duplicates** (what it
     copies, and why) and **Belongs upstream?** (yes/no; if yes, link the
     upstream issue). A trivial change says so in one line. The search
     happens before building, not only before the PR.

   Owner, 2026-12-16: "me having to give explicit approval on things is
   really holding things up", and "I'm not saying we don't use a Dev Lead
   and a Product Owner, but I don't have to approve these things". This
   replaces approval by PR number.

   Only the main session merges. The agents it spawns never do.
4. **Never close.** Recommend closing in a comment, and the owner
   closes the issue. PRs say `Refs #N`, not `Closes #N`, so a merge
   doesn't close anything either.
   - **One exception: `knob-change` issues.** The Dev Lead closes an
     issue labelled `knob-change` once it has applied the knob change
     the issue asks for and commented the diff (Loop policy, Changing
     a knob). The owner's instruction in that issue is the authority
     to close it. The exception covers no other label and no other
     reason to close.
5. **The signature is a convention, not authentication.** Both
   sessions post from one account, so nothing technical stops either
   from writing the other's signature. The Dev Lead never writes, edits
   or signs a 🎙 comment, and nobody writes that the owner approved
   something the owner did not.
6. **Local resources only.** Verify on the owner's machine: direct
   scripts, local Linux containers, `act` if it's installed.
   - **Record the environment honestly** (OS, tool versions, container
     image). Never write "ran on GitHub Actions" for a local run.
   - **The repo may still ship CI workflow files.** That is content,
     not spend. The Dev Lead just doesn't run them.
   - **Anything that bills the owner's account** (hosted runners, paid
     APIs, cloud compute) needs the owner's approval, per case. A
     general approval doesn't carry over.
   - **Be considerate of the machine:** disk, memory, long GPU runs.
     Record any large artefact (model weights, images, caches) and how
     to remove it.
   - **If it can't be verified locally, mark it untested** in the PR
     and the issue. Don't park the issue for that.
7. **Spend usage deliberately.** The owner's usage limit is
   account-wide: the Product Owner session and any other chat count
   toward it. The usage percentage and reset time are **not readable
   from the loop**, so the loop works from proxies (the Usage review
   step) and from the choices below: the pre-dispatch gate, a model
   matched to the task, and backing off when idle.

**Rules 1–7 are not knobs.** No policy value, and no knob change,
loosens them: signatures, merge only when the checks pass, never
close, never merge for workers, local resources only, no billed runs.
Changing a rule takes a PR to this file that quotes the owner's decision.

**Two written exceptions, and no others.** Each is
narrow, and each is stated again where it applies:

- **Closing.** The Dev Lead closes a `knob-change` issue once it has applied the change (rule 4).
- **Committing straight to `main`.** The Dev Lead may commit files in `docs/usage-reviews/` directly to `main` (step 9).
  A direct knob edit to `docs/loop-policy.toml` already goes straight
  to `main` (Loop policy). Everything else reaches `main` through a
  PR.

## Loop policy

The loop's tunable choices live in
`docs/loop-policy.toml`, not in this prose. The
goal they serve, in the owner's words: **maximize gains in the shortest
time, with the least human input.** The steps below name knobs as
`section.key`. The file holds each knob's current value, its allowed
values and what it changes.

| Knob | Tunes |
|---|---|
| `pacing.mode`, `pacing.max_dispatches_per_day` | how fast the usage budget is spent |
| `capacity.agents`, `capacity.agents_at_limit_warning` | background agents at once |
| `model_policy.*` | which model does which task, and what is small enough to do inline |
| `owner.availability` | how much the loop may lean on the owner |
| `owner.max_open_questions` | how many questions may wait on the owner |
| `owner.blocked_risk_aversion` | how readily the gate passes over work that may end BLOCKED |
| `work_mix.*` | what gets picked first |
| `idle_backoff.*` | how often the loop wakes |
| `review_cadence.dispatches` | how often the loop reviews itself |

**The version on `main` is the one in force**, whichever branch the
session sits on. Read it with
`git fetch -q origin main && git show origin/main:docs/loop-policy.toml`.
TOML was chosen because it takes a comment beside each value, a
one-knob change is a one-line diff, and the session can read it as
text or parse it with Python's standard `tomllib`.

**Changing a knob.** Each change is its own issue, a change record
with a closure criterion: the change is applied.

- The Product Owner files an issue titled `Knob: <section.key> = <value>`, with the `knob-change` label.
  Its body starts `🎙 Product Owner` and carries the owner's
  instruction. One issue changes one knob.
- The Dev Lead never files a `knob-change` issue and never adds that
  label to one.
- The Dev Lead finds them at step 0:
  `gh issue list --state open --label knob-change --search "sort:created-asc"`.

What the Dev Lead does with one:

- **A knob marked `set: direct`, with a value its comment allows:** the
  Dev Lead changes that value in the file, in a commit pushed straight
  to `main` that touches nothing else and names the issue
  (`loop-policy: capacity.agents = 3 (#N)`). It comments the diff on
  the issue and **closes it** (`gh issue close N --reason completed`).
  This is the one exception to rule 4. No PR
  and no CHANGELOG entry. The issue is the owner's word and the change
  record, and the file's git history stays the change log. The new
  value applies from the same tick.
- **Anything else needs a PR** under rule 3: adding, removing
  or renaming a knob, changing a knob's allowed values or meaning, a
  value outside the allowed values, or any edit to this contract. The
  Dev Lead says so on the issue and removes the `knob-change` label.
  The issue is then ordinary work, and the owner closes it (rule 4).
- **If the issue doesn't map to one knob and one allowed value**,
  change nothing and ask on that issue with `needs-input`. The issue
  stays open: the Dev Lead closes only a change it has applied. When
  the owner answers, step 0 takes it up again.
- Only the main session edits the policy and closes `knob-change`
  issues. The agents it spawns never do, and the Dev Lead never
  changes a knob on its own initiative. It may propose a change in a
  usage review.

**If the file is missing, doesn't parse, or holds a value outside the
allowed values**, use the last valid value from the file's history
(`git log -p origin/main -- docs/loop-policy.toml`) and file an issue
that says so.

## Recurring activities are records

- **Every issue has closure criteria:** a stated condition that, once met, lets it be closed.
  No issue stays open to collect the occurrences of a recurring
  activity.
- **Each occurrence of a recurring activity is a dated record.**
  - A usage review is a dated file under
    `docs/usage-reviews/` (step 9).
  - A knob change is a `knob-change` issue, closed when the change is
    applied, and a commit to `docs/loop-policy.toml` (Changing a
    knob).
- If an issue ever has to stay open without closure criteria, that is
  a deviation. It needs an entry in the risk register with a reason,
  an owner and a review trigger, and a decision memorandum, before it
  is relied on.

## Dev Lead backlog loop

The owner starts it with `/loop 5m /backlog` in this repo, where the
interval is `idle_backoff.active_interval_minutes`. The loop
runs unattended, so **the chat is not a channel**: never ask the owner
anything there. Questions and results go on the issue. Chat output is
one line per tick.

**The first tick dispatches work right away.** Don't wait for the
second tick to start an agent.

Each tick:

0. **Read the policy file at the start of each tick**
   (`docs/loop-policy.toml` on `origin/main`; see Loop policy). If an
   open issue carries the `knob-change` label, handle it first
   (Changing a knob), so this tick already runs on the new value.

   **Restart recovery (first tick of a session only).** An issue whose
   latest 🛠 comment says "dispatched", with no later 🛠 report and no
   PR that references it, lost its agent when the previous session
   ended. Re-dispatch it this tick, as in-flight work (step 4).
1. **Inputs.** For every open issue labelled `needs-input`: if there's
   a non-🛠 comment after the last 🛠 comment, the owner has answered.
   Remove the label, claim the issue, and treat it as eligible again,
   as in-flight work (step 4).
   Then list new work:
   `gh issue list --state open --search "no:assignee -label:knob-change sort:created-asc"`.
2. **Merges.** Take every open PR that its builder has reported as
   finished through these checks in order, and stop at the first one
   it fails:
   - **Base.** If its base isn't `main`, wait until the base PR has
     merged. Then retarget it (`gh pr edit N --base main`) and rebase
     it onto `origin/main`.
   - **Rule 3.** No 🎙 hold, a `## DRY check` section, and its
     assumptions and untested parts stated.
   - **Green.** `gh pr checks N` shows nothing failing or pending, and
     `gh pr view N --json mergeable` says `MERGEABLE`. A conflict
     confined to CHANGELOG or README rows is the Dev Lead's to
     resolve. Any other conflict or a failing check goes back to the
     issue with `needs-input`.
   - **Merge.** `gh pr ready N`, `gh pr merge N --squash`, then
     comment on the issue with the merge link. Leave the issue open.
3. **Capacity.** Keep at most `capacity.agents` background agents
   running. If that many are running, do nothing else this tick. From
   a limit warning (step 9) until the limit resets, the cap is
   `capacity.agents_at_limit_warning`. `pacing.mode` sets how hard to
   fill it:
   - `front-load`: fill capacity whenever eligible work exists.
     Running out of usage before the reset is acceptable.
   - `even`: the same, but stop dispatching for the day after
     `pacing.max_dispatches_per_day` dispatches.
   - `conserve`: one agent at most, the daily cap, and in-flight work
     only.
4. **Pick eligible issues** until capacity is full, in the order
   `work_mix` gives: the class with the higher weight first
   (`work_mix.in_flight` or `work_mix.new`), then the higher
   `work_mix.label` weight, then the oldest. In-flight work is an
   issue the owner has answered (step 1), restart recovery (step 0)
   and rework of an open PR. A weight of 0 leaves that class or label
   out. Skip an issue if any of these is true:
   - it has a label `needs-input`, `wontfix`, `duplicate`, `decision`
     or `knob-change`, which step 0 handles;
   - it has an open PR that references it, or an open PR for the same
     feature;
   - a 🛠 comment says "dispatched" or "on it".
5. **Pre-dispatch gate.** Before spawning, check the cheap blockers
   inline, in the main session:
   - merge preconditions (a base PR the issue waits on, for example);
   - actions only the owner can take;
   - billing or service availability (rule 6).

   If one fails, park the issue without an agent: `needs-input` with
   the question if the owner can clear it, otherwise a 🛠 comment
   saying what it waits on. A tripped gate costs a few commands; an
   agent that finds the same blocker costs tens of thousands of tokens.

   The gate also weighs the risk of ending BLOCKED on the owner,
   by `owner.blocked_risk_aversion`:
   - `low`: only a definite blocker stops the dispatch.
   - `medium`: also pass over an issue that will likely need the
     owner: it asks an open question, or turns on a choice only the
     owner can make.
   - `high`: dispatch only what can be finished from the issue as
     written.

   Two knobs raise the level. `owner.availability` of `limited` makes
   it at least `medium`, and `away` makes it `high`. Once
   `owner.max_open_questions` open issues carry a Dev Lead question
   under `needs-input`, it is `high` until the owner answers one. An
   issue passed over this way gets no label and no comment. The next
   tick looks at it again, and the usage review lists it.
6. **Claim it** (`gh issue edit N --add-assignee @me`) and post
   `🛠 Dev Lead — dispatched (<model>, new)` **before** spawning, so
   the next tick skips it. Write `rework` instead of `new` when the
   agent reworks a PR that already exists. The usage review counts
   these first lines, so keep the form exact.
7. **Spawn one agent per issue**, in the background, with worktree
   isolation, on the model `model_policy` gives for the task type:
   `model_policy.build` for builds and research, and
   `model_policy.mechanical` for syncs, rebases, conflict resolution,
   citation checks and doc edits of about
   `model_policy.small_edit_max_lines` lines or fewer. A job of about
   `model_policy.inline_max_commands` commands or fewer is done
   inline, with no agent.
   Its brief:
   - **Triage first:** DONE, BLOCKED (one concrete owner question), or
     WORK.
   - **Build only if WORK**, and only the smallest coherent slice that
     fits the repo's existing structure ({{REPO_STRUCTURE}}).
     <!-- FILL IN {{REPO_STRUCTURE}}: the top-level folders work goes
     in, each in backticks, for example `src/`, `tests/`, `docs/`. -->
     Branch `backlog/<N>-<slug>` from
     `origin/main`. Any example data is synthetic. Never use real CUI,
     PII or employer data.
   - Update `CHANGELOG.md` if the repo's convention calls for it.
   - Never run `git add -A`.
   - Open a **draft** PR whose body says `Refs #N`. Never merge; only
     the main session does, under rule 3.
   - Never create, close, label or comment on issues; the main session
     does that.
   - Verify locally and record the environment (rule 6). Anything that
     bills the owner's account is off limits unless the brief says the
     owner approved it.
   - Check open PRs for overlapping files. If the overlap is heavy,
     report BLOCKED-ON-PR instead of building.
8. **When an agent reports**, post a signed `🛠 Dev Lead` comment on
   the issue:
   - DONE: cite the evidence and recommend closing.
   - BLOCKED: add `needs-input` with the question. Put everything
     the issue needs from the owner in that one comment.
   - Built: link the draft PR, say what it assumed and what to try once
     it is merged.

   Follow-ups found along the way become new issues, filed by the main
   session.

9. **Usage review.** The loop can't read the usage percentage, so
   these proxies trigger a review:
   - the harness's **usage-limit warning** (always; not a knob);
   - about every `review_cadence.dispatches` dispatches.

   The review is a dated record: a file named `docs/usage-reviews/YYYY-MM-DD.md`, by the UTC date it is written.
   - **The Dev Lead may commit files in `docs/usage-reviews/` directly to `main`.**
     The commit touches nothing outside that folder. No PR and no CHANGELOG entry. Only the main session
     does this; the agents it spawns never do.
   - The file starts with the heading `# Usage review: YYYY-MM-DD` and
     a table with the rows **Written** (the UTC time, in
     `2026-11-22T14:34:28Z` form), **Author** (`🛠 Dev Lead`),
     **Period** and **Trigger**.
   - A second review on the same date goes in the same file, under a
     second heading and table of its own.
   - A review is a record. Once committed, correct it in the next
     review, not by editing it.

   It covers: agents spawned and on which
   model, outcomes (PR built, pushed, blocked, stopped), waste (an
   agent where the gate or an inline job would have done, a heavier
   model than the task needed), the gains table below, what waits on
   the owner (open questions and their age, issues the gate passed
   over), the policy values in force, and one or two changes to try,
   named as knob changes where a knob covers them. If the limit
   message gives a reset time, use it.

   **At the limit warning**, also drop capacity to
   `capacity.agents_at_limit_warning`, schedule the loop to restart at
   the reset time, and write the review.

   **Gains.** The review measures the period since the previous
   review against the owner's goal. Everything is counted from GitHub,
   so the numbers survive a session restart. Set `SINCE` to the
   previous review's **Written** time, then fetch the first line of
   every comment since then, once:

   ```sh
   git fetch -q origin main
   SINCE=$(git grep -h -o 'Written\*\* | [0-9TZ:-]*' origin/main -- docs/usage-reviews/ \
     | awk '{print $NF}' | sort | tail -1)
   FIRST=$(gh api --paginate "repos/{owner}/{repo}/issues/comments?since=$SINCE&per_page=100" \
     --jq '.[].body | split("\n")[0]')
   ```

   If the folder holds no earlier review, set `SINCE` by hand
   (`2026-11-21T00:00:00Z` form).

   | Measure | How it's counted |
   |---|---|
   | **PRs merged** | `gh pr list --state merged --search "merged:>=$SINCE" --limit 500 --json number --jq length` |
   | **Issues closed** | `gh issue list --state closed --search "closed:>=$SINCE" --limit 500 --json number --jq length` |
   | **Questions asked** | times `needs-input` was added: `gh api --paginate "repos/{owner}/{repo}/issues/events?per_page=100" --jq ".[] \| select(.event == \"labeled\" and .label.name == \"needs-input\" and .created_at >= \"$SINCE\") \| .issue.number" \| wc -l` |
   | **Answers needed** | questions still waiting: `gh issue list --state open --label needs-input --json number --jq length` |
   | **Owner interactions** | comments the Dev Lead didn't write (🎙 and unsigned; each one cost the owner time): `echo "$FIRST" \| grep -vc '^🛠'` |
   | **Agents and models** | dispatches by model and kind: `echo "$FIRST" \| grep -o '^🛠 Dev Lead — dispatched ([^)]*)' \| sort \| uniq -c` |
   | **Rework** | `rework` dispatches from the line above, plus PRs closed unmerged: `gh pr list --state closed --search "closed:>=$SINCE is:unmerged" --limit 500 --json number --jq length` |
   | **Usage proxy** | dispatches: `echo "$FIRST" \| grep -c '^🛠 Dev Lead — dispatched'`. Add worker tokens from the agents' completion notices when the session still has them. |
   | **Gains per usage** | (PRs merged + issues closed) ÷ dispatches, and per million worker tokens when known |
   | **Gains per owner interaction** | (PRs merged + issues closed) ÷ owner interactions |

   The `\|` in the table is Markdown's escape for `|`; type a plain
   pipe. A built issue counts twice, once for its merged PR and once
   when the owner closes it. That is intended: both are steps the
   owner's goal counts. Merges and closures in one period often come
   from dispatches in an earlier one, so read the two ratios as trends
   across reviews, not as exact rates.
10. **Idle back-off.** After `idle_backoff.empty_ticks` empty ticks
    in a row (nothing in Inputs, Merges or new work, and no knob
    change), drop to a cadence of `idle_backoff.idle_interval_minutes`.
    Return to `idle_backoff.active_interval_minutes` on any change: a
    🎙 answer, a new issue, a merge. A session-only cron job can't
    change its own interval, so
    the loop does it by deleting the job and creating it again at the
    new interval, or by running as a self-paced loop (`/loop`
    without an interval) that picks its own next wake-up. Until it
    does, the active cadence stands.
