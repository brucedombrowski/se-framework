# Pattern: adopting the Dev Lead backlog loop in another repo

## Problem

The backlog loop is an unattended agent session that works a repo's GitHub issues: it triages, builds in background agents, opens draft pull requests and reports on the issue. It is written for Claude Code and is started with `/loop 5m /backlog`. What the loop may and may not do is not in the `/backlog` skill. It is in two files the repo commits: `docs/agent-contract.md` (rules, roles and the steps of a tick) and `docs/loop-policy.toml` (the tunable values).

A repo that has neither file gets none of it:

1. **The skill falls back to interactive use.** With no contract to follow, `/backlog` lists the open issues and asks which one to claim.
2. **Nobody is there to answer.** Under `/loop` the chat is not watched, so the question is asked again on every tick and no work starts.
3. **The contract was hard to copy.** The source contract holds this repository's own history, issue numbers and folder names, mixed in with the rules.

## Solution

Two files to copy, and one rule for the skill when they are missing.

| File | Copy to | Role |
|---|---|---|
| [`agent-contract.md`](agent-contract.md) | `docs/agent-contract.md` | The rules, the roles and the loop's steps, with the repo-specific parts as `{{PLACEHOLDER}}`s |
| [`loop-policy.example.toml`](loop-policy.example.toml) | `docs/loop-policy.toml` | Every knob the contract names, with its allowed values and a working default |

Both are taken from the pair this repository runs under ([contract](../docs/agent-contract.md), [policy](../docs/loop-policy.toml)). The rules and steps are unchanged. What was left out is this repository's history: issue numbers, and a retired section kept there only so old links resolve.

### Steps

Run these in the adopting repo. `$SE` is a checkout of this repository.

1. **Labels.** The loop reads and writes `needs-input` and `knob-change`.

   ```sh
   "$SE/scripts/bootstrap-labels.sh"
   gh label create knob-change --color FBCA04 --description "Owner knob change for docs/loop-policy.toml" || true
   ```

   The second command reports an error and changes nothing when the label is already there.

2. **Copy both files.**

   ```sh
   mkdir -p docs
   cp "$SE/templates/agent-contract.md" docs/agent-contract.md
   cp "$SE/templates/loop-policy.example.toml" docs/loop-policy.toml
   mkdir -p .github
   cp "$SE/.github/pull_request_template.md" .github/pull_request_template.md
   ```

   The PR template carries the `## DRY check` section that rule 3 requires before merge (#172).

3. **Fill in the contract.** `grep -n '{{' docs/agent-contract.md` lists what is left.

   | Placeholder or section | What goes there |
   |---|---|
   | `{{REPO_PURPOSE}}` | What the repo is, and whether anything is deployed from it. The contract assumes only an owner question can block an issue; if a deployment or a tester can too, the contract needs a rule for that, and the template has none |
   | `{{REPO_STRUCTURE}}` | The top-level folders that work goes in |
   | Product Owner permission allowlist | Keep it if the repo commits the settings file below, otherwise delete the section |
   | `CHANGELOG.md` and `README.md` in step 2 | The files every pull request touches. Rename them if the repo's differ |
   | `main` | The default branch, if it has another name |

   Then delete the comment at the top and each `FILL IN` comment.

4. **Set the policy.** Every value in `docs/loop-policy.toml` must stay inside the `Allowed:` line above it. Check `[model_policy]` against the models the account can run, and set `owner.availability` to what is true. Check that it parses:

   ```sh
   python3 -c 'import tomllib,sys; tomllib.load(open(sys.argv[1],"rb"))' docs/loop-policy.toml
   ```

5. **Commit both to the default branch.** The loop reads the policy from `origin/main`, whichever branch the session is on, so a copy that exists only locally is not in force.

6. **Start the loop** in the repo: `/loop 5m /backlog`.

### Optional: the Product Owner allowlist

The contract's allowlist section describes a `.claude/settings.json` that lets a session whose whole job is issues run without permission prompts. A repo that wants it commits this file:

```json
{
  "permissions": {
    "allow": [
      "Bash(gh repo view *)",
      "Bash(gh issue list *)",
      "Bash(gh issue view *)",
      "Bash(gh issue create *)",
      "Bash(gh issue comment *)",
      "Bash(gh issue edit *)",
      "Bash(gh label list *)",
      "Bash(gh pr list *)",
      "Bash(gh pr view *)",
      "Bash(gh pr diff *)"
    ]
  }
}
```

## `/backlog` under `/loop` in a repo with no contract

This is the behaviour the `/backlog` skill is required to have. It is written here because the skill is not in any repository; see Limits.

When `/backlog` runs from `/loop` and the repo has no `docs/agent-contract.md`, or has one with no "Dev Lead backlog loop" section:

- **Say so once.** One line of chat output on the first tick: the repo has not adopted the agent contract, and the kit is `templates/backlog-loop-adoption.md` in the systems-engineering repository.
- **Ask nothing.** Do not list issues and ask which to claim. The interactive steps are for a person who typed `/backlog` and is waiting for the answer.
- **Do nothing to the repo.** No claim, no label, no comment, no agent. Without a contract there are no rules to act under.
- **Stop.** End the loop, or, if the session cannot end it, make every later tick a no-op with no question. Do not repeat the message.

`/backlog` typed by a person, outside `/loop`, is unchanged: it lists the issues and asks.

Proposed wording for the skill, as a step beside its autonomous-loop step:

```text
If /backlog is running from /loop and the repo has no
docs/agent-contract.md with a "Dev Lead backlog loop" section: say once,
in one line, that this repo has not adopted the agent contract
(templates/backlog-loop-adoption.md in the systems-engineering repo),
then stop the loop. Do not list issues, do not ask which issue to claim,
and do not claim, label or comment on anything. Skip the interactive
steps.
```

## Limits

- **The skill is not versioned here.** `/backlog` lives in the owner's user-level skills folder, outside every repository, so this pattern states the required behaviour and cannot enforce it. Until the skill is edited to match, a repo with no contract still gets the question on every tick. Where a versioned copy of the skill belongs is an open question.
- **The Product Owner is not in the kit.** The contract names a Product Owner session. Its agent definition is also user-level, and the kit does not ship one. The loop runs without it: the owner answers on the issue directly. Rule 3 lets the Dev Lead merge only on a comment signed `🎙 Product Owner`, so without that session the owner merges the pull requests.
- **The contract is copied, not linked.** A rule that changes in the source contract does not reach an adopting repo until someone copies it across. The template is likewise a copy of the source, kept in step by hand.
- **One account.** Both sessions post as the owner, so the signatures are a convention (rule 5 of the contract).
- **Not run in a second repo.** The templates were checked for form: the policy parses and is inside its allowed values, and the contract names only knobs the policy has. The loop has not been started from them in an adopting repo.
