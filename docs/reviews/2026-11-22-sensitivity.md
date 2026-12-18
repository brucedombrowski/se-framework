# Sensitivity and pre-publication review, 2026-11-22

Review record for issue #121 (deep review 5 of 6): a sweep of the current
tree for content that must not be published, and what would have to change
before the Pages site or a public repository could go live.

**This record names categories, files and lines only.** The matched text is
not in this file, in the PR or in any commit message. It is in a private
comment on #121.

- **Baseline:** `main` at `6ae9ab7`. Line numbers below are as of that commit.
- **Result:** 18 findings: 3 high, 5 medium, 10 low. 5 are fixed in this PR.
  13 are judgment calls, listed for the owner in section 7 and not changed.
- **Pages site:** **no-go today**, on one open ruling (J-2). The three
  published files are otherwise clean. Section 5.
- **Public repository:** **no-go.** Section 6 lists what stands in the way.
- **Reviewer:** AI agent (Dev Lead worker). Not yet reviewed by the human.
- **Prior records:** [2026-11-21 documentation review](2026-11-21-documentation-review.md)
  (#84), [2026-11-22 scripts](2026-11-22-scripts.md) (#117),
  [2026-11-22 citations](2026-11-22-citations.md) (#118) and
  [2026-11-22 consistency](2026-11-22-consistency.md) (#119). Section 8 says
  where their sensitivity items stand.
- **New in this review:** one check script, its test, a pattern-file
  template, an exceptions file and a checklist. Section 9 lists them.

## 1. Scope and method

**Question:** does any tracked file hold an employer or internal identifier,
the owner's name or account, an internal URL or home path, an organisation
acronym, a project name from the private mapping (#82), or metadata that
names a person?

**Scope:** the 106 tracked files at the baseline, text and binary. History
is out of scope: [`docs/pre-publication-rule.md`](../pre-publication-rule.md)
covers it.

**How the files were covered.**

| Step | What it did | Covers |
|---|---|---|
| Mapping terms | Searched every tracked file for each old term of the private mapping on #82, and for the employer, agency, centre, team, system and procedure identifiers in that thread | All files |
| Repository names | Listed the repositories of the owning account (64, all but one private) and searched every tracked file for each distinctive name | All files |
| Token inventory | Listed every CamelCase, hyphenated-capitalised and all-caps token in the tree with the files it is in, and read the list for names that are not public standards, tools or the framework's own terms | All text files except the corpus data and the citation register |
| Host inventory | Listed every URL host and first path segments, and read the list | All files |
| Generic patterns | Home paths, email addresses, IPv4 addresses, UNC paths, session links, internal host names | All files |
| Context words | Provenance phrases ("extracted from", "backported from"), hardware names, billing, customer, programme and mission words. Each hit was read in its paragraph | All files |
| Binaries | `pdfinfo`, `pdfinfo -meta`, `strings`, `pdftotext`, `pdfimages -list` on both PDFs; `file` on every tracked file to find other binaries | Both PDFs. There is no other binary, no image and no office file |
| Read in full | `site/index.html`, `templates/requirements-viewer.html` (comments and strings), `templates/requirements-viewer-example.json`, `site/include.txt`, `site/README.md`, `docs/pre-publication-rule.md`, `LICENSE`, `.claude/settings.json`, `.gitattributes`, `.github/workflows/pages.yml`, `templates/deployments.example.toml` | Those files |

**Not read end to end:** the other files. They were covered by the searches
above, and every hit was read in context. A search finds a name; it does not
find a paragraph that identifies an employer without naming it. The
case-study prose was read for that around each hit only (R5-18), and the
checklist says a reader should do it in full next time.

**Fix rule.** A hit with a generic replacement in the mapping, or an account
name in a test URL that does not need the real one, is fixed. A CHANGELOG
history entry, a link the page needs, or anything the owner has ruled on
before is a judgment call.

## 2. Environment

Everything ran on the owner's machine (rule 6). Nothing ran on GitHub
Actions. The repository list came from the GitHub API with the owner's own
login; nothing else left the machine.

| | |
|---|---|
| System | macOS 26.6.2, arm64 |
| Python | 3.14.0; the new check also parses as 3.9 |
| Poppler (`pdfinfo`, `pdftotext`, `pdfimages`) | 26.09.0 |
| git | 2.54.0 |

## 3. Findings fixed in this PR

| ID | Severity | File:line | Category | Fix | Status |
|---|---|---|---|---|---|
| R5-01 | low | `templates/requirements-viewer-smoke-test.py:65,115` | Owner's account name and this repository's name in two test URLs (P-02, J-18 of #117). The test does not need the real name | `example-owner/example-repo`. The smoke test still passes | fixed |
| R5-02 | low | `docs/reviews/2026-11-22-scripts.md:354` | The same account name, quoted by the review record that reported it | A placeholder. No other word of that record changed | fixed |
| R5-03 | low | `site/README.md:11` | The account name in an API path | `<owner>/<repo>` | fixed |
| R5-04 | low | `templates/local-llm-endpoint.md:96` | A private repository name that the #82 mapping already replaces elsewhere | The mapping's generic term | fixed |
| R5-05 | low | `docs/pre-publication-rule.md:20,29` | The rule says to search before publishing and names no command; the list "is kept privately" with no way to run it. The line on the include list says to check a file by eye | Both lines name `scripts/sensitivity-check.py`; line 29 also names the private pattern file and the exceptions file | fixed |

## 4. Findings flagged for the owner

| ID | Severity | File:line | Category | Why it is not fixed | Call |
|---|---|---|---|---|---|
| R5-06 | high | `CHANGELOG.md:396,418,439,465,489,601` | A source-project name that contains an agency centre name (P-07, P-45). Six history entries. The project's repository is public under the same account | CHANGELOG history; the owner kept these entries in #93 | J-1: applied (#121 answer 1) - kept: the repository is public (answer 1) |
| R5-07 | high | `CHANGELOG.md:299,518` | Two private source-project names. The one on line 299 is **not in the #82 mapping** and no earlier review listed it | CHANGELOG history | J-1: applied (#121 answer 1) |
| R5-08 | high | `CHANGELOG.md:524` | The employer team acronym that #93 removed from every other file | CHANGELOG history | J-1: applied (#121 answer 1) |
| R5-09 | medium | `site/index.html:45` | Owner's account name and this private repository's name on a page the include list publishes (P-31) | The link needs a repository to file reviews against, and the page text explains it. The Pages address would show both names anyway | J-2: applied (#121 answer 2) |
| R5-10 | medium | `README.md:12-14,182`; `CHANGELOG.md:814` | Links to, and the names of, three other repositories of the same account. All three are private (C-13) | Needs the owner: unlink, describe, or publish them | J-3: applied (#121 answer 3) |
| R5-11 | medium | `templates/gitignore-base:3-4` | This repository's URL and the URL of a fourth private repository, in the header of a file meant to be copied into other projects | The same question as R5-10 | J-3: applied (#121 answer 3) |
| R5-12 | medium | `templates/local-llm-endpoint.md:94,99`; `phases/cross-cutting/configuration-management.md:86,103` | Two private repository names that are not in the mapping. Neither names an employer | The owner's answer 4 on #82 covered named repositories; these two were not on that list | J-4: applied (#121 answer 4) |
| R5-13 | medium | `site/README.md:7,9,10,11`; `docs/usage-reviews/2026-11-21.md:27,40`; `docs/usage-reviews/2026-11-22.md:40,46` | The account's billing and payment status (the category of X-05 and P-21, fixed in the templates and still present here) | A rewording of a status section and of two dated records | J-5: applied (#121 answer 5) - site/README.md applied; dated reviews left |
| R5-14 | low | `LICENSE:3` | The owner's name, in the copyright line | Left on purpose by #93 | J-6: applied (#121 answer 6) - accepted |
| R5-15 | low | `CHANGELOG.md:825-826`; `docs/DI-SE-001-process-overview.tex:59`, and the PDF's page text | The repository's own URL, which carries the account name | The repository's own URL is needed. Left on purpose by #93 | J-6: applied (#121 answer 6) - accepted |
| R5-16 | low | `case-studies/windows-laptop-dev-stack/LLAMA-CPP-RUNTIME.md:503-504,535,656`; `CHANGELOG.md:638` | The exact model identifier and configuration of the owner's own machine | It is test evidence: the measurements mean nothing without the hardware | J-7: applied (#121 answer 7) - hardware kept, identifier dropped |
| R5-17 | low | `templates/requirements-source-register.md:16` | Provenance that states the kind of source project and the month (P-05, low confidence then and now) | Unchanged since #84; no ruling | J-7: applied (#121 answer 7) |
| R5-18 | low | `case-studies/windows-laptop-dev-stack/README.md:13-15`; `PLAN.md:24-28,80` | Inference, not a name: "Company", "Government Agency", the named public programme and "other prime contractors" together narrow the employer to a short list | Follows from the owner's reframe on #82, noted then by #93 | J-8: applied (#121 answer 8) |

## 5. Pre-publication readiness: the Pages site

**Verdict at the time of review: no-go.** The one open ruling (J-2) was answered and applied in #121, and the check now finds nothing on the published files. Hosting is also on hold
for a reason that has nothing to do with content (`site/README.md`).

The include list publishes three files. Each was read in full and each was
run through the check with the private patterns loaded.

| Published file | Generic rules | Private patterns | Result |
|---|---|---|---|
| `site/index.html` | 1 hit: line 45, account name (R5-09) | none | applied (#121 answer 2): the hit is gone |
| `templates/requirements-viewer.html` | none | none | clean. Its default repository is the placeholder `owner/name` |
| `templates/requirements-viewer-example.json` | none | none | clean. Synthetic, and says so |

What has to happen before the site goes live:

1. **Rule on J-2.** Either drop `?repo=...` from the link in `site/index.html:45`
   (the viewer then falls back to its placeholder and "Export review file"
   still works), or accept the hit. The exception row for it in
   `docs/sensitivity-allow.tsv` is marked pending until then.
2. **Know what the address itself shows.** A Pages site for this repository
   is served from the account's name and the repository's name. Publishing
   at all discloses both, whatever the page says.
3. **Run the check on each change to the list.** `scripts/sensitivity-check.py --site`
   reports only the published files. A hit in a published file needs an
   exception with scope `site`; an ordinary exception does not cover it.
4. **Decide whether the Pages workflow runs the check** before it builds
   (J-9). The generic rules can run there. The private patterns cannot,
   unless the list is stored as a secret.

The include list is otherwise safe: it names three files, none is a
directory or a glob, and `scripts/build-site.sh` publishes nothing else
(T-01 of #117 tests that).

## 6. Pre-publication readiness: a public repository

**Verdict: no-go.** In order of weight:

1. **History.** Unchanged from [`docs/pre-publication-rule.md`](../pre-publication-rule.md):
   commits, commit messages, branch names and tags carry what the files no
   longer do. Publish a fresh copy or scrub.
2. **Issue and pull-request threads.** They carry the private mapping (#82),
   the before-and-after table of the first pass (#86) and the private
   comment of this review. A change of visibility publishes all of them. In
   practice that leaves **the fresh copy as the only route**: a new
   repository made from an export of the tree, with no issues carried over.
3. **Commit authorship.** Every commit carries the owner's name and an email
   address. A fresh copy has to be committed under whatever identity the
   owner wants public.
4. **The CHANGELOG history entries** (R5-06, R5-07, R5-08; J-1). These are
   the only places in the current tree where a source-project name, a centre
   name or the team acronym is still written out.
5. **Links to private repositories** (R5-10, R5-11; J-3). Dead for a public
   reader, and they name four private repositories.
6. **Private repository names in prose** (R5-12; J-4).
7. **Account billing status** (R5-13; J-5).
8. **The site link** (R5-09; J-2).
9. **Accepted on purpose, to be confirmed for a public audience:** the name
   in `LICENSE`, the repository's own URL (J-6), the owner's machine in the
   test evidence and the provenance line (J-7), and the inference in the
   case study (J-8).
10. **The unmerged branch** investigated on #82 (item 6) must not be pushed
    to a public remote. It was never scrubbed.
11. **Last step:** on the exported tree, run
    `scripts/sensitivity-check.py --require-patterns` with the private
    pattern file, and read `docs/sensitivity-allow.tsv` row by row. Every
    row still there on that day is a decision to publish that hit.

Not blockers: the review records and the exceptions file name categories,
files and lines, never the text. `.claude/settings.json`, the agent contract
and the loop policy describe a process and hold nothing sensitive. Both PDFs
are clean (section 4 has the one URL): the overview's Author is a role, the
desk instruction's Author is empty, and neither holds an image, a home path
or an XMP packet. Their creation dates carry a UTC offset, which is a time
zone and nothing more.

## 7. Judgment calls for the owner

Each call below was answered by the owner on #121 and applied; the status line says where.

**J-1. The CHANGELOG history entries (R5-06, R5-07, R5-08).** Nine entries
name a source project, and one names the team acronym. The owner kept the
three known entries in #93; the sweep found the rest, including one project
name that is not in the mapping. Options: (a) keep while private and rewrite
them in the fresh copy; (b) rewrite now with the mapping's wording
("a private source project"), which matches what the templates already say.
*Recommend (b) for R5-07 and R5-08, which are private names; either for
R5-06, whose repository is public.*

**Status: applied (#121 answer 1).** The two private names and the acronym are now "a private source project" and "the case study"; the entries naming the public repository stay (allowlist row kept).

**J-2. The account and repository name on the public page (R5-09).**
*Recommend: drop the query string.* The page then names nothing, and the
paragraph under "Filing a review" changes to say the button needs
`?repo=owner/name`. The alternative is to accept it, since the site's
address shows the same two names.

**Status: applied (#121 answer 2).** The `?repo=` query is gone from `site/index.html`.

**J-3. Links to private repositories (R5-10, R5-11; C-13 of #84, still
open).** Four repositories. Options: describe them without a link, publish
them, or remove the table. For `templates/gitignore-base`, the header could
say "from the systems-engineering framework" with no URL. *Recommend:
describe without links until the repositories are public.*

**Status: applied (#121 answer 3).** The four links are described without links in the README, the CHANGELOG and the `.gitignore` template header.

**J-4. Two private repository names in prose (R5-12).** Neither is
employer-related. *Recommend: generic descriptions, as answer 4 on #82 did
for the others* ("a dashboard repo", "a shared launcher repo").

**Status: applied (#121 answer 4).** Both names are generic descriptions.

**J-5. Billing status (R5-13).** The templates already say only that no
runner was allocated. *Recommend: the same wording in `site/README.md`, and
leave the two dated usage reviews as they are while the repository is
private.*

**Status: applied (#121 answer 5).** `site/README.md` says no runner was allocated; the dated usage reviews are unchanged.

**J-6. The owner's name in `LICENSE` and the account name in the
repository's own URL (R5-14, R5-15).** Both were left on purpose in #93.
*Recommend: keep.* A public MIT repository normally carries both. Confirm,
so the exception rows can say "accepted" and not "left".

**Status: applied (#121 answer 6).** Both kept; the exception rows now say "accepted".

**J-7. The owner's machine in the test evidence, and the provenance line
(R5-16, R5-17).** *Recommend: keep the hardware (it is the evidence), drop
the model identifier line if the owner prefers, and shorten the provenance
line to "a private source project, 2026".*

**Status: applied (#121 answer 7).** Hardware description kept, model identifier dropped, provenance line shortened.

**J-8. The employer can be inferred from the case study (R5-18).** This
follows from naming the public programme, which the owner chose on #82.
*Recommend: confirm that the choice also holds for a public repository, or
drop "other prime contractors" from `PLAN.md:80`.*

**Status: applied (#121 answer 8).** The ISS reframe stays; "other prime contractors" is dropped from `PLAN.md`, and no equivalent wording remains in the case studies.

**J-9. Should the Pages workflow run the check?** A step
`scripts/sensitivity-check.py --site` before `build-site.sh` would stop a
deploy on a generic hit. The private patterns would need a repository
secret. Not done here: it changes a workflow that cannot be run at present.

**Status: applied (#121 answer 9).** `.github/workflows/pages.yml` runs `scripts/sensitivity-check.py --site` (generic rules only, no secret) before the build.

**J-10. Where the private pattern list lives.** The check reads
`.sensitive-patterns` at the repository root (git-ignored) or the file
`$SENSITIVITY_PATTERNS` names (before #121; see the status line). The list itself is in the private comment on
#121. One file outside the repository, with the variable set in the shell
profile, serves every worktree. The owner decides where it is kept.

**Status: applied (#121 answer 10).** The check reads `~/.config/systems-engineering/sensitive-patterns.tsv` by default, after `--patterns` and `$SENSITIVITY_PATTERNS` (overrides) and before the repo-local `.sensitive-patterns`. No shell-profile edit is needed.

## 8. Earlier sensitivity findings, re-checked

| Prior ID | Was | Now |
|---|---|---|
| X-01, P-38 (owner's name in prose) | Open | Gone. The name is in `LICENSE` only (R5-14) |
| X-02 (unit acronym in a script header) | Gone at #117 | Still gone |
| X-03, P-18, P-39 (home path and handle in the runbook) | Open | Gone. No home path in the tree |
| X-04, P-40 (internal project names in templates) | Open | Gone from the templates, except the two names of R5-12 and the one fixed as R5-04 |
| X-05, P-21 (billing status, private repository URL) | Open | Gone from the templates. The category remains in `site/README.md` and the usage reviews (R5-13) |
| P-02, J-18 (account name in the smoke test) | Still present at #117 | Fixed here (R5-01) |
| P-05 (provenance line) | Low confidence | Unchanged (R5-17) |
| P-07, P-45 (source-project name in the CHANGELOG) | Owner to rule | Still there. The verification file no longer has it. R5-06 |
| P-31 (account name on the public page) | Open | Still there (R5-09) |
| P-35 (handle in the restructure proposal) | Open | Gone; the file is no longer in the tree |
| P-41 (agency policy identifiers) | Open | Gone. Described by role |
| C-13 (links to private repositories) | Needs owner | Still there (R5-10) |
| #113 (PDF Author) | Fixed by #116 | Holds: "Repository owner". Now a check (`pdf-author`) |
| #119, CHANGELOG source-project names passed to this review | Passed on | R5-06, R5-07 |

## 9. What this review leaves behind

| Artifact | What it is |
|---|---|
| [`scripts/sensitivity-check.py`](../../scripts/sensitivity-check.py) | The check. Seven generic rules that are safe to commit (home path, email, account name read from the remote at run time, session link, internal host, private address, PDF Author) and the private patterns, read from a file that is never committed. It reads binaries too, and checks the Pages include list in the same run |
| [`scripts/sensitivity-check-test.sh`](../../scripts/sensitivity-check-test.sh) | 74 cases. Each seeds one defect in a synthetic tree; the last runs the check on this repository |
| [`scripts/sensitive-patterns.example`](../../scripts/sensitive-patterns.example) | The template for the private pattern file: the labels, with placeholder patterns |
| [`docs/sensitivity-allow.tsv`](../sensitivity-allow.tsv) | The exceptions: rule, path, scope, exact count, reason. 5 rows after #121 (the accepted and kept findings). It holds no matched text |
| `scripts/review-checks.sh sensitivity` | The check, in the one-command run. Without the pattern file the generic rules run and the check is reported as skipped |
| [`checklists/sensitivity.md`](checklists/sensitivity.md) | What to check, how, what is automated and what still needs a reader |

**How the pattern file works.** Copy the template to `~/.config/systems-engineering/sensitive-patterns.tsv`
(the default path; `--patterns` and `SENSITIVITY_PATTERNS` override it), fill it from the private list, and run the
check. Output is `file:line: [label]`; the matched text is printed only with
`--show`. With no pattern file the check says so and runs the generic rules;
`--require-patterns` makes that exit 3, which `review-checks.sh` reports as
a skip and `--strict` counts as a failure.

**Still manual:** reading prose for identification by inference; deciding
whether a public name is being used as an employer; images and office files
if any are added (the binary scan finds strings, not pixels); and history,
issue threads and commit metadata, which the check does not read.
