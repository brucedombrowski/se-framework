# Checklist: sensitivity and pre-publication review

What a review of the tree for sensitive content checks, how, and which parts
a command does for you. Start the next sensitivity review here, and update
this file when it ends.

- **Last run:** 2026-11-22, [record](../2026-11-22-sensitivity.md) (#121).
- **Scope:** every tracked file, text and binary. Not history, issue threads
  or commit metadata: [`docs/pre-publication-rule.md`](../../pre-publication-rule.md)
  covers those.
- **The rule for everything this review writes:** the matched text goes in a
  private issue comment and nowhere else. Records, exception rows, PR titles
  and bodies, and commit messages carry the category, the file and the line.

## 1. Set up the private pattern file

The identifiers to search for are sensitive themselves, so they are not in
the repository.

```sh
mkdir -p ~/.config/systems-engineering && chmod 700 ~/.config/systems-engineering
cp scripts/sensitive-patterns.example ~/.config/systems-engineering/sensitive-patterns.tsv
chmod 600 ~/.config/systems-engineering/sensitive-patterns.tsv
```

The check reads that path by default, for every worktree, so no shell profile
needs editing. `--patterns FILE` and `$SENSITIVITY_PATTERNS` override it, and a
git-ignored `.sensitive-patterns` at the repository root is the last fallback.

Fill it from the private comments on #82 and #121. One line per pattern:
`label<TAB>regular expression`. Keep the template's labels, because the
exceptions file refers to them. Matching ignores case; wrap a short acronym
in `(?-i:\b...\b)`.

**Update the list first**, before running anything:

1. Read the private threads for terms added since the last run.
2. List the owning account's repositories (`gh repo list <owner> --limit 200`)
   and add each distinctive private name. The last review found a
   source-project name this way that no earlier list had.
3. Add any new employer, team, system, procedure or site name the owner has
   mentioned in an issue since.

## 2. Run the automated checks

```sh
scripts/sensitivity-check.py                     # the tree; exit 0 = pass
scripts/sensitivity-check.py --require-patterns  # exit 3 when the pattern file is missing
scripts/sensitivity-check.py --site              # only the files the Pages site publishes
scripts/sensitivity-check.py --show              # with the matched text: local use only
scripts/sensitivity-check-test.sh                # the tests, then the check on this repository
scripts/review-checks.sh                         # every review check, this one included
```

Never paste `--show` output into an issue, a PR or a commit message.

| Rule | Finding class it holds | Needs |
|---|---|---|
| `home-path` | A home directory with a real-looking user name: `/Users/<name>/`, `/home/<name>/`, `C:\Users\<name>\`, or the dashed form agent tools use for project directories. Placeholder names (`you`, `user`, `name` and the like) pass. Also inside binaries | `python3` |
| `email` | An email address outside `example.com`, `example.org`, `example.net`, `.example`, `.invalid`, `.test` and the no-reply forms | `python3` |
| `account-handle` | The name of the account that owns the repository, in a URL, a `repo=` parameter or prose. Read at run time from `--owner`, `$SENSITIVITY_OWNER` or the `origin` remote; skipped, with a note, when there is none | `python3`, `git` |
| `session-url` | A link to an agent session | `python3` |
| `internal-url` | A URL whose host ends in `.corp`, `.internal`, `.intranet`, `.lan` or `.local` | `python3` |
| `private-ip` | An RFC 1918 address. Loopback and the documentation ranges pass | `python3` |
| `pdf-author` | A PDF whose Author (Info dictionary or XMP) is not empty and not a role such as "Repository owner" | `python3` |
| private labels | Any pattern of the private file, in text, in the printable strings of a binary, in PDF fields and, with `pdftotext`, in PDF page text | the pattern file; `pdftotext` for page text |
| Pages include list | Any of the above in a file `site/include.txt` publishes, and an included file that is not in the tree | `python3` |

**Exceptions** are in [`docs/sensitivity-allow.tsv`](../../sensitivity-allow.tsv):
rule, path, scope, count, reason. Read every row at the start of a review:
each is a hit that is still in the tree, and its reason names the judgment
call it waits on. The count is exact, so one more hit in the same file
fails, and so does a row whose hit has gone. A file on the Pages include
list needs scope `site`; a `tree` row does not cover it. Never write the
matched text in a reason.

**When the check fails on a branch:** remove or generalise the text. Use the
replacements of the private mapping, `example-owner/example-repo` for an
account in a test URL, and a role for a person. Add an exception only when
the owner has accepted the hit or it is listed for a ruling.

## 3. What still needs a reader

The check finds strings. Each of these was done by hand in the last review:

1. **Inventories.** List every capitalised, hyphenated and all-caps token
   with its files, and every URL host, and read both lists for a name that
   is not a public standard, a tool or one of the framework's own terms.
   New names found this way go into the private pattern file.
2. **Identification by inference.** Read the case studies end to end and ask
   whether the generic terms, the named public programme, the hardware and
   the dates together point at one employer or one person. The last review
   read around each hit only; read them in full next time.
3. **A public name used as an employer.** A public agency's handbook is a
   citation; the same agency as the owner of a network or a laptop is not.
   A pattern cannot tell these apart, so the private file holds only the
   second form and a reader checks the rest.
4. **Provenance lines.** "Extracted from", "backported from", "generalised
   from": each should name a kind of project, not a project.
5. **Account and billing detail.** Plan, payment and quota status, in
   `site/README.md`, the usage reviews and template verification notes.
6. **Binaries.** For each PDF: `pdfinfo`, `pdfinfo -meta`, `pdfimages -list`,
   and the page text. For an image or an office file, if one is ever added:
   its metadata (EXIF, document properties) and what it shows. The check
   reads strings, not pixels.
7. **The Pages include list.** Read every published file in full, comments
   included, and what its links point at. Remember that the site's address
   shows the account and repository names.
8. **CHANGELOG history.** Entries are not rewritten without the owner's
   ruling. List them.

## 4. Before anything is published

1. Follow [`docs/pre-publication-rule.md`](../../pre-publication-rule.md):
   fresh copy or scrubbed history. Issue and pull-request threads carry the
   private lists, so a change of visibility publishes them; a fresh copy
   does not.
2. On the exported tree, run `scripts/sensitivity-check.py --require-patterns`.
3. Read `docs/sensitivity-allow.tsv`. Every row is a hit that goes out.
4. Check the identity the commits of the fresh copy will carry.
