# Pre-publication rule

This repository is private. Some of its material is **sensitive, not CUI**: earlier revisions name an employer, internal teams, internal procedure and project identifiers, and the owner. The current files are de-identified (see the [case-study Terms table](../case-studies/windows-laptop-dev-stack/README.md#terms)), but **the git history is not**. The owner chose to leave history as it is while the repo stays private (#82).

## The rule

**Before this repository, or any part of it, becomes public, either scrub the git history or publish a fresh copy that has no history.**

"Any part of it" covers every route by which history could leave:

- changing the repository's visibility to public;
- pushing it, or a fork or mirror of it, to a public remote;
- handing someone a clone, a bundle or an archive that contains `.git`;
- publishing a branch, tag or release whose ancestry reaches the earlier revisions.

Commit messages, branch names, tags, and the text of issues and pull requests count as history too. Several of them carry the identifiers that the files no longer do.

## The only public surface

The GitHub Pages site is the only public surface planned, and it is not live: Pages is not enabled on the repository (checked on 2026-11-22; #70 is open). When it is enabled it publishes **an explicit list of files** ([`site/include.txt`](../site/include.txt), PR #73), not the repository and not its history. Adding a file to that list is a publication decision: check the file against the Terms table first, and run `scripts/sensitivity-check.py --site`, which checks every file on the list.

## How to satisfy the rule

Either route works; pick one and record which in the release notes.

1. **Fresh copy.** Export the current tree without history (for example `git archive`), review it, and start a new repository from it. This is the simpler route and the safer default.
2. **Scrub history.** Rewrite history to remove the identified text, including commit messages, then verify with a search of every ref before changing visibility. Old clones, forks, and cached pull-request refs on the host keep the earlier objects, so a rewrite alone may not be enough.

In both cases, search the result for the employer, agency, team, procedure, project and personal identifiers before it goes out: run [`scripts/sensitivity-check.py --require-patterns`](../scripts/sensitivity-check.py) on it, and read every row of [`docs/sensitivity-allow.tsv`](sensitivity-allow.tsv), because each row is a hit that would be published. The list of what to search for is not in this file or anywhere in the repository. It is kept privately with the #82 and #121 review records, and the check reads it by default from `~/.config/systems-engineering/sensitive-patterns.tsv`, outside the repository (made from [`scripts/sensitive-patterns.example`](../scripts/sensitive-patterns.example)). The check reads the files only; history, issue threads and commit authorship still need the steps above. The [sensitivity checklist](reviews/checklists/sensitivity.md) has the rest.
