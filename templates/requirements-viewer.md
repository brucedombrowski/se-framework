# Pattern: Requirements viewer — human markup of a machine-readable REQ artifact

## Problem

The Requirements stage produces requirements as JSON, which is the right format for traceability and the wrong one for review. A reviewer handed a ~900-line JSON file does one of two things, and both are bad:

1. **Skims it.** The review is nominally complete and actually didn't happen. The requirements get baselined carrying whatever the agent misread from the standard.
2. **Asks for a Markdown version.** Now there are two documents. The Markdown is the one people read and the JSON is the one that traces to VER, so the moment either changes they disagree — and the disagreement is invisible until an auditor pulls the thread.

There is a third failure hiding behind those. Even a reviewer who reads carefully has nowhere to *put* the review. Comments come back as chat messages or a wall of prose, so the agent applying them has to re-derive which requirement each remark attaches to, and a remark that gets dropped leaves no trace that it existed.

## Solution

A single-file HTML viewer that **fetches the REQ JSON at runtime** and renders it for reading, then lets the reviewer mark up each item in the browser.

Because it fetches rather than embeds, there is no second copy of the content to drift — the viewer is presentation only, and deleting it loses nothing but convenience.

**Markup model.** Every requirement, assumption, open question, and validation case gets a verdict and a free-text comment. The buttons read OK, Issue and Discuss; the values stored, exported and written to the `annotations` block are `accept`, `issue` and `question`. Markup is keyed by the item's own ID and persisted in `localStorage` under `reqview-<document_id>-v<version>`. Keying on document and version means a reviewer can hold markup on several documents at once, and a version bump starts a clean review rather than silently inheriting stale verdicts.

**Two ways out, and the small one is lossy on purpose.**

- **File review as GitHub issue** — opens a prefilled `issues/new` page labelled `human-prompt`, body containing the per-item verdicts as prose plus a machine-readable `annotations` block in a `<details>` element. The reviewer still presses Submit; the viewer never posts on its own.
- **Export review file** — downloads the same payload as JSON, losslessly.

The issue path is the one that closes the loop, because it lands the review in the Technical Data Management interaction log where it is queryable. The export path exists because GitHub silently truncates a prefilled issue URL somewhere around 8 KB; the viewer refuses above 7500 characters and redirects the reviewer to the file instead of handing them a review that looks complete and isn't.

## Adopting it

Copy `requirements-viewer.html` into the project — `tools/` is a reasonable home — and set the two defaults at the top of its script block:

```js
const CONFIG = {
  doc:  "../requirements/REQ-2099-001.json",  // path to the REQ JSON, relative to this file
  repo: "owner/name",                         // GitHub repo that review issues are filed against
};
```

Both are overridable per-load without editing the file:

```
requirements-viewer.html?doc=../requirements/REQ-2099-001.json&repo=owner/name
```

`doc` is honoured only as a same-origin relative path and `repo` only as an `owner/name` slug; anything else falls back to `CONFIG` rather than erroring, so a mangled link degrades into a normal session instead of a broken one.

**It must be served over HTTP.** `file://` blocks `fetch`, and the viewer says so in its error box rather than rendering blank:

```
python3 -m http.server        # from the repo root
```

## Use it locally

From the repo root, serve over HTTP and open the viewer with the bundled synthetic example:

```
python3 -m http.server 8000 --bind 127.0.0.1
# open: http://127.0.0.1:8000/templates/requirements-viewer.html?doc=requirements-viewer-example.json
```

Stop it with Ctrl-C. `doc` is resolved relative to the viewer's own URL, so the example (which sits beside the viewer) needs `?doc=requirements-viewer-example.json`. The built-in default, `../requirements/REQ-2099-001.json`, only exists in a project that has a `requirements/` directory, or in the built site below; from this repo's root it returns 404. To preview exactly what Pages would publish (no network, no Actions):

```
scripts/build-site.sh && python3 -m http.server 8001 --bind 127.0.0.1 --directory _site
# open: http://127.0.0.1:8001/templates/requirements-viewer.html   (default doc loads)
```

Tested 2026-11-21 with `curl`: the viewer page and the example JSON return 200; `_site/` also serves the default JSON at `/requirements/REQ-2099-001.json`.

## Schema it expects

Required — this is the Requirements output format:

- `document_id`, `title`, `version`, `date`
- `categories[]` → `{ name, standard, requirements[] }`
- `requirements[]` → `{ id, text, priority, verification, standard, section }`, optional `rationale`, `note` (singular; `notes` is read as a fallback for older documents), `status`, `tracking`, `evidence`, `deleted_in`, `superseded_by`

Requirement-level fields (see Evidence Anchors in `phases/lifecycle/requirements.md`), each rendered only when present:

- `status` — a badge beside the priority. `open` and `deleted` get their own styling; a `deleted` requirement's text is struck through. Any other value is shown as plain text
- `tracking` — the issue that tracks an open requirement, shown as "Tracking"
- `note` — shown as "Note". Documents that still use `notes` keep displaying; `note` wins when both exist
- `evidence[]` → `{ file, pattern }` — one compact `file — pattern` line per anchor. These fields also feed the search box
- `rationale` — shown as "Rationale". Optional prose, defined in the Requirements output format
- `deleted_in`, `superseded_by` — the deletion record of a `deleted` requirement (Requirement IDs Are Permanent in `phases/lifecycle/requirements.md`). **The viewer does not render these two.** A deleted requirement shows its badge, its struck-through text and its `note`; the baseline it was deleted in and its successors are in the JSON and in the verification matrix

Optional, rendered only when present and non-empty:

- `status` — shown in the header
- `open_questions[]` → `{ id, question, disposition }` — rendered first, because that is where reviewer decisions belong
- `assumptions[]` → `{ id, text, consequence, evidence? }`
- `validation_cases[]` → `{ id, name, description, tests, expected_behaviour }`
- `governing_standards[]` → `{ id, title, application }`

A document carrying only the required fields renders without a single empty heading. `requirements-viewer-example.json` is a synthetic document exercising every optional block; per [synthetic-fixtures](synthetic-fixtures-for-cui-projects.md), it encodes shapes and uses reserved values, never samples of anything real.

## Rules to hold the line

1. **Every source-derived string goes in via `textContent`, never `innerHTML`.** Requirement text quotes standards, and standards contain angle brackets and ampersands. This is the rule most likely to be casually broken by someone adding a feature.
2. **The viewer never writes to the REQ JSON.** It is a reader and a markup surface. Applying a review is the agent's job, against a diff a human can see.
3. **The viewer never posts an issue by itself.** It prefills; the human submits. A review is a human act of record, and Technical Data Management wants it attributable.
4. **Verify it in a real browser engine.** `requirements-viewer-smoke-test.py` loads the page in headless Chromium and fails on any console error, page error, or missing section — see [headless-html-smoke-test](headless-html-smoke-test.md) for why string-checking the HTML is not enough.

## Files in this template

- `requirements-viewer.md` (this doc)
- `requirements-viewer.html` — the viewer
- `requirements-viewer-example.json` — synthetic REQ document exercising every block. Its id, `REQ-2099-001`, is in a year no real document will carry, so it cannot be taken for a project's own `REQ-YYYY-NNN`; replace the viewer's default path with the project's document when adopting it
- `requirements-viewer-smoke-test.py` — headless Chromium check

## Maps to Requirements → Technical Data Management

This closes the requirements loop inside the browser: the agent drafts, the human marks up, the review lands in the interaction log as a `human-prompt` issue carrying a machine-readable `annotations` map, and the agent applies it to the draft. Requirements gets the human review its quality criteria already demand, in a form Technical Data Management can query. Pairs with [headless-html-smoke-test](headless-html-smoke-test.md), which is how you keep the viewer itself honest.
