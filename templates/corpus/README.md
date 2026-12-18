# Public-standards corpus

Openly published standards that this repo has run through the [requirements source register](../requirements-source-register.md) pattern: register rows, fingerprints, and the diff between two revisions. Two uses:

1. **A worked example anyone can check.** The template's first example, `EX-IRD-100`, is invented. These are real documents that really changed, and anyone can fetch the same files and get the same fingerprints.
2. **A regression fixture for the fingerprint tooling.** [`scripts/corpus-test.sh`](../../scripts/corpus-test.sh) fetches the pinned sources, rebuilds every file here and fails if one differs. A change to the text rule, the normalisation or the diff shows up as a diff against real data, not only against a synthetic fixture.

Public standards carry no marking, so they are allowed as real test inputs beside the synthetic ones. Nothing controlled, and nothing from an employer or a project, belongs here.

## Entries

| Entry | Revisions | Scope | Source licence |
|---|---|---|---|
| [`nist-sp-800-53/`](nist-sp-800-53/) | Rev 4 (updates to 2015-01-22) to Rev 5.2.0 | CM family in full; counts for the whole catalog | Public domain (US), CC0 1.0 worldwide |

## What an entry holds

| File | Holds |
|---|---|
| `README.md` | Where the source came from, its licence, the scope, and what the diff found |
| `SOURCES.tsv` | One row per source file: the URL pinned to a commit, the SHA-256, the size |
| `build.sh` | The recipe: which tool, which scope, which revision strings |
| `register-*.tsv` | Register rows in the template's columns, one file per revision |
| `withdrawn-*.tsv` | Numbers the document marks withdrawn, and where it says the content went |
| `diff-*.txt` | The diff between the two revisions: statuses, then the renumbering map |

The source documents are **not** committed. They are large, they have a home, and a copy here would go stale. `SOURCES.tsv` records exactly which bytes were read, and [`scripts/corpus-fetch.sh`](../../scripts/corpus-fetch.sh) refuses a file whose checksum does not match.

## Adding an entry

1. **Check the licence and terms of use first**, and write the finding in the entry's `README.md` with a link. Public domain or CC0: titles, fingerprints and diffs are fine, and so is quoting text. Free to read but copyrighted (most standards bodies): commit clause numbers, titles and fingerprints only, and no clause text anywhere, tests and commit messages included. If the terms do not allow even that, the document does not go in the corpus.
2. Pin the source: a URL that names a commit or a version, never "latest". Record its SHA-256 in `SOURCES.tsv`.
3. State the text rule. A fingerprint is only reproducible if the entry says which part of a clause is hashed and how structured content is turned into text. For OSCAL that rule is in the header of [`scripts/oscal-clause-hash.py`](../../scripts/oscal-clause-hash.py).
4. Write `build.sh`, run `scripts/corpus-test.sh --update`, read the output before committing it, and add a row to the table above.
5. Pick a scope a reviewer can read. One chapter or one control family in full beats a whole document nobody checks.

## Running it

```bash
scripts/corpus-test.sh            # rebuild from the pinned sources and compare
scripts/corpus-test.sh --update   # rewrite the committed files (then review the diff)
```

Sources are cached in `$CORPUS_CACHE` (default `~/.cache/se-standards-corpus`). With no cached copy and no network, the corpus part skips with a message and the script still exits 0; its tests on invented catalogs run regardless.
