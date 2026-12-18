# Pattern: BugReporter — auto-posted CUI-safe diagnostics on failure

## Problem

A development tool runs on an operator's workstation (Windows test laptop, lab-network machine, etc.) while the dev side iterates on a different OS (Mac, Linux). When something fails on the runtime side, the dev side needs trace data — exit codes, environment, file inventory, exception type, terminal output — but can't reach in to grab it.

Two recurring failure modes the dev side keeps hitting:

1. **The operator can't easily share traces** — typing terminal output into chat is slow and error-prone; copy-paste loses formatting; uploading log files needs them to know where the file lives.
2. **CUI is everywhere in real error messages** — payload acronyms, IP addresses, internal file paths. Slapping the raw terminal output into a GitHub issue leaks sensitive content into the public repo.

Result: every diagnostic round-trip costs a manual upload, OR the dev side asks the operator to retype, OR (worst) the operator pastes raw output and now there's a CUI scrub to do.

Concrete instance that motivated this template (an analyzer repo, 2026-05-28):

> The human: *"you should have the diagnose capability so that the next launch all the data you need gets put in a github issue."*
> 
> Followed by: *"we need to document this pattern as like BugReporter for all my projects, because i have to keep reteaching you this idea."*

## Solution

A two-piece pattern adopted across every project of this shape:

1. **`diagnostics.py` (or equivalent)** — a builder that composes a Markdown diagnostic report from **structured metadata only**, with any free-text fields passed through a CUI redactor before they're emitted. The output is safe to publish in any public repo by construction.

2. **`_main_wrapped()` (or equivalent)** — the entry point's outer try/except. Always writes the diagnostic to `output/diagnostic.txt`; optionally posts it as a `[diagnose]` GitHub issue via the platform's CLI (`gh` / `glab`). Gated by an `*_AUTO_POST_DIAGNOSE=1` env var that the GUI host sets when spawning the analyzer subprocess, so the operator never sees a prompt and never has to type anything.

### What goes into the report (CUI-safe by construction)

| Section | Content | CUI risk |
|---|---|---|
| Run metadata | timestamp, exit code, cwd, repo root | none |
| Environment | language version, OS, git HEAD, embedded-binary hashes | none |
| Input file inventory | per-file: size, sha256-short, exists?, search-path-tried | none (paths are dev machine paths, not payload data) |
| Discovery chain | how many files matched at each search location | none |
| Output file inventory | what got written, sizes, hashes | none |
| Exception | `type:` (class name), `message:` (redacted) | medium → CUI-redactor handles |
| Tail of run log | last 60 lines, redacted | medium → CUI-redactor handles |

### What CUI redaction looks like

Two regexes catch most of the surface area for payload work:

```python
_IPV4 = re.compile(r"\b\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}\b")
_PAYLOAD_NAME = re.compile(
    r"(payload(?:\s+acronym)?\s*[:='\"]+)([^'\"\s]{1,80})",
    re.IGNORECASE,
)

def redact(text: str) -> str:
    out = _IPV4.sub("<ip>", text)
    out = _PAYLOAD_NAME.sub(lambda m: m.group(1) + "<redacted>", out)
    return out
```

For other domains, swap the regexes:
- PII contexts: SSN, email, phone-number patterns
- Financial: account-number-shaped tokens
- Healthcare: MRN patterns

The principle is the same: **structured metadata passes through verbatim; free-text passes through `redact()`**.

### The wrapper

```python
def _main_wrapped() -> int:
    exit_code, exc_type, exc_msg = 0, "", ""
    try:
        exit_code = main()
    except SystemExit:
        raise
    except Exception as exc:
        import traceback
        exit_code = 1
        exc_type = type(exc).__name__
        exc_msg = "\n".join(traceback.format_exception_only(type(exc), exc)).rstrip()
        sys.stderr.write(traceback.format_exc() + "\n")
    finally:
        try:
            report = diagnostics.build_report(
                REPO_ROOT,
                exit_code=exit_code,
                exception_type=exc_type,
                exception_message=exc_msg,
            )
            (OUTPUT_DIR / "diagnostic.txt").write_text(report, encoding="utf-8")
            if os.environ.get("ANALYZER_AUTO_POST_DIAGNOSE", "").lower() in ("1", "true", "yes"):
                _post_diagnose_issue(report, exit_code)
        except Exception as exc:
            sys.stderr.write(f"[diagnose] could not write report: {exc}\n")
    return exit_code
```

### The auto-post

Uses the same `gh` / `glab` CLI path the existing per-launch counts-only issue uses. Soft-fails through every error so the diagnostic write never becomes a new failure mode. Title format: `[diagnose] <ProjectName> · <timestamp> · exit <N>`. Label: `auto-report`. It files only when no open report has the same fingerprint (next section).

### Dedupe before filing

Without this step the reporter files one issue per failure *event*, not per failure. Downstream that produced two identical issues for one crash, nine minutes apart, and four near-identical issues for one log pattern, two seconds apart.

**The rule: one open issue per distinct failure.** Before filing, compute a fingerprint for the failure and look for an open `auto-report` issue that carries it. On a match, comment the new occurrence on that issue and file nothing.

1. **Label.** Every auto-posted report carries the `auto-report` label (create it once per repo: `gh label create auto-report`). The lookup is scoped to it.
2. **Fingerprint.** `sha256(exception type + location + normalized message)`, first 16 hex characters.
   - *Location* is `file:function` of the innermost frame in the project's own code; for a report raised from a log line, the module and function that logged it. No line number: it moves with every edit, and the same bug would get a new fingerprint on every release.
   - *Normalized message* is the message **after `redact()`**, with everything that varies between two occurrences of one failure replaced by a token: timestamps, UUIDs, addresses, hex ids, the directory part of a path, and every remaining run of digits. Then whitespace is collapsed and case folded.
3. **Marker.** The issue body carries the fingerprint twice: in a hidden comment, `<!-- bugreporter-fingerprint: <16 hex> -->`, which is what the reporter matches on, and in a visible `Dedupe key:` line that shows the hash and the three inputs, so a reader can see why two reports were joined. The fingerprint is a hash of redacted text, and the visible inputs are the redacted text itself, so neither adds CUI.
4. **Lookup.** List the open `auto-report` issues and match the marker in their bodies. Use the issue list, not `--search`: the search index lags behind a new issue, and the duplicates above were filed seconds apart. Search is for people: `gh issue list --label auto-report --search '<16 hex> in:body'`.
5. **Match → comment.** Add a short occurrence note (timestamp, exit code, git HEAD: structured metadata only) to the lowest-numbered match. No new issue.
6. **No match → file, then look again.** Two reporters can both find nothing and both file. So after filing, list again. If a lower-numbered open issue has the same fingerprint, close the one just filed with a pointer to it and add the occurrence note there. Lowest number wins, so both sides reach the same answer without talking to each other.
7. **Closed issues do not match.** A failure that comes back after its issue was closed gets a new issue: that is a regression and should be seen.
8. **If the lookup fails, do not file.** `gh` being down or unauthenticated is not a reason to risk a duplicate, and `output/diagnostic.txt` is already written.

```python
"""BugReporter dedupe: one open auto-report issue per distinct failure."""
import hashlib
import json
import os
import re
import subprocess
import traceback

LABEL = "auto-report"
MARKER = "<!-- bugreporter-fingerprint: %s -->"

# What varies between two occurrences of one failure. Order matters: the
# shapes that hold letters go before the rule that takes every digit run.
_VARIABLE = [
    (re.compile(r"\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:[.,]\d+)?(?:Z|[+-]\d{2}:?\d{2})?"), "<ts>"),
    (re.compile(r"\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b", re.I), "<uuid>"),
    (re.compile(r"\b0x[0-9a-f]+\b", re.I), "<addr>"),
    (re.compile(r"\b(?=[a-f]*\d)[0-9a-f]{8,}\b", re.I), "<hex>"),
    (re.compile(r"(?:[A-Za-z]:|[\w.~-]+)?(?:[\\/][\w.~-]+)*[\\/]"), ""),  # directory part of a path
    (re.compile(r"\d+"), "<n>"),
]


def normalize(message):
    """The message with what varies replaced. Pass text that is already redacted."""
    out = message
    for pattern, token in _VARIABLE:
        out = pattern.sub(token, out)
    return " ".join(out.split()).casefold()


def location(exc, repo_root):
    """file:function of the innermost frame in the project's own code."""
    frames = traceback.extract_tb(exc.__traceback__)
    root = os.path.abspath(str(repo_root)) + os.sep
    own = [f for f in frames if os.path.abspath(f.filename).startswith(root)] or frames
    if not own:
        return "unknown"
    return "%s:%s" % (os.path.basename(own[-1].filename), own[-1].name)


def fingerprint(exc_type, where, message):
    key = "\n".join((exc_type, where, normalize(message)))
    return hashlib.sha256(key.encode("utf-8")).hexdigest()[:16]


def dedupe_lines(exc_type, where, message):
    """The two lines a report body carries: the hidden marker and the visible key."""
    fp = fingerprint(exc_type, where, message)
    return "%s\nDedupe key: `%s` = `%s` | `%s` | `%s`" % (
        MARKER % fp, fp, exc_type, where, normalize(message))


def _gh(*args):
    done = subprocess.run(("gh",) + args, capture_output=True, text=True, timeout=60)
    if done.returncode != 0:
        raise RuntimeError("gh %s %s failed (exit %d)" % (args[0], args[1], done.returncode))
    return done.stdout


def open_reports(fp):
    """Numbers of the open auto-report issues that carry this fingerprint, lowest first."""
    rows = json.loads(_gh("issue", "list", "--label", LABEL, "--state", "open",
                          "--limit", "1000", "--json", "number,body"))
    marker = MARKER % fp
    return sorted(row["number"] for row in rows if marker in (row.get("body") or ""))


def post_or_comment(fp, title, body, occurrence):
    """File the report unless an open one has this fingerprint.

    body must contain MARKER % fp (see dedupe_lines). occurrence is the short
    note for a repeat. Returns (action, issue number): "commented", "filed",
    "folded" (filed, then closed in favour of an older one) or "skipped".
    Never raises: a reporter that fails must not become a new failure.
    """
    try:
        matches = open_reports(fp)
        if matches:
            _gh("issue", "comment", str(matches[0]), "--body", occurrence)
            return "commented", matches[0]
        url = _gh("issue", "create", "--label", LABEL, "--title", title, "--body", body)
        mine = int(url.strip().rsplit("/", 1)[-1])
        oldest = min(open_reports(fp) + [mine])
        if oldest == mine:
            return "filed", mine
        _gh("issue", "close", str(mine), "--reason", "not planned",
            "--comment", "Duplicate of #%d (same fingerprint, filed at the same time)." % oldest)
        _gh("issue", "comment", str(oldest), "--body", occurrence)
        return "folded", oldest
    except Exception:
        return "skipped", None
```

`_post_diagnose_issue` appends `dedupe_lines(...)` to the report and calls `post_or_comment` instead of `gh issue create`. The message it passes is the redacted one, the same text the report shows.

#### Worked example (synthetic data)

Two runs of the same tool fail the same way, on different machines, nine minutes apart:

| | Run A | Run B |
|---|---|---|
| Exception type | `KeyError` | `KeyError` |
| Location | `loader.py:read_table` | `loader.py:read_table` |
| Message (redacted) | `2026-05-28T14:03:07Z row 1842 of D:\runs\0042\capture.csv: no column 'ch7' (session 7f3e2a10-9c4b-4d2e-8a61-0b5c6d7e8f90, buffer 0x7ffd3a2c)` | `2026-05-28T14:12:44Z row 96 of /srv/lab/run_0043/capture.csv: no column 'ch7' (session 1b9d4c22-5e6f-4a7b-9c8d-2e3f4a5b6c7d, buffer 0x55e0c1f4)` |

Both normalize to the same text:

```text
<ts> row <n> of capture.csv: no column 'ch<n>' (session <uuid>, buffer <addr>)
```

so both get the fingerprint `251701a1d4cb159f`.

- **Run A** lists the open `auto-report` issues, finds none with that marker, and files issue 26. Its body ends with:

  ```text
  <!-- bugreporter-fingerprint: 251701a1d4cb159f -->
  Dedupe key: `251701a1d4cb159f` = `KeyError` | `loader.py:read_table` | `<ts> row <n> of capture.csv: no column 'ch<n>' (session <uuid>, buffer <addr>)`
  ```

- **Run B** finds issue 26 by its marker and comments on it: `Seen again: 2026-05-28T14:12:44Z · exit 1 · HEAD 3c1d9e2`. No issue 27.
- **A log pattern that fires four times in two seconds** goes the same way: the first report files, the other three find it in the issue list and comment.
- **Two machines at the same second:** both find nothing and file 26 and 27. Each lists again. The reporter of 27 sees 26, closes 27 as a duplicate of 26 and comments there. The reporter of 26 sees nothing older and keeps it.
- **Not the same failure:** the same message from `exporter.py:write_table` is `4a848686dd30d8e7`, and a `ValueError` at the same place is `4e3eed72d0dfdf3e`. Each gets its own issue.

Note what the normalization costs: `ch7` and `ch12` are one failure here. That is usually right (one missing-column bug, many columns). Where a number is the identity of the failure, such as an error code, add a rule above the digit rule that keeps it.

`scripts/snippets-test.sh` extracts the code above from this file and runs it against a stub `gh`: this example, the repeat, the closed-issue case, the race and the failed lookup.

### GUI integration

When the operator runs the tool via a WinForms (or equivalent) host that spawns the analyzer as a subprocess, the host sets `*_AUTO_POST_DIAGNOSE=1` in the child's environment. Failure → issue posted automatically. Operator sees the WinForms status bar say "Analyzer failed (exit 1)" and can click on a "Console" tab; meanwhile the dev side already has the diagnostic on GitHub.

```csharp
new ProcessStartInfo {
    FileName = "python",
    Arguments = "-m src.main",
    Environment = {
        ["ANALYZER_NO_OPEN"] = "1",
        ["ANALYZER_AUTO_POST_DIAGNOSE"] = "1",
    },
    ...
}
```

## What goes wrong if you don't have this

- Dev cycle gets a ~5-minute round trip for every diagnostic: ask, wait, retype, scrub. Across a day of testing, that's hours.
- Operator pastes raw output → CUI in public issue → history-scrub cycle that breaks their clone with divergence.
- Errors that depend on environment state (file presence, hashes, version mismatches) never get caught because the dev side doesn't see what the runtime actually saw.

Saving the operator from having to type the trace is the win; saving the dev side from a manual scrub is the bonus.

## Files in this template

- `bug-reporter.md` (this doc)

When adopting in a new project:
1. Copy the `diagnostics.py` shape from the analyzer repo's `src/diagnostics.py` — adjust the input-file inventory list to your project's actual search locations, and add domain-specific redactor regexes.
2. Wrap your entry point with the `_main_wrapped()` pattern.
3. In your GUI host (WinForms / Electron / whatever), set the `*_AUTO_POST_DIAGNOSE=1` env var when spawning the analyzer subprocess.
4. Add the dedupe step: create the `auto-report` label, copy the dedupe code above, and route the auto-post through `post_or_comment`.
5. Verify the headless test path: trigger a deliberate failure, confirm the `[diagnose]` issue appears in your project's repo, confirm no CUI in the body. Trigger the same failure again and confirm a comment on that issue, not a second issue.

## Maps to Verification

This is automated browser-engine-less inspection — every launch produces a verification artifact (the diagnostic report) that documents *what the system actually saw* at runtime. Pairs cleanly with the [headless-html-smoke-test](headless-html-smoke-test.md) template: that one catches JS regressions before push, this one captures runtime state when something escapes pre-push checks.
