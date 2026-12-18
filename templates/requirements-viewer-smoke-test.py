"""Headless smoke test for templates/requirements-viewer.html.
Per templates/headless-html-smoke-test.md: load in a real browser engine,
fail on any console.error / console.warning / uncaught exception."""
import atexit, functools, http.server, json, socketserver, sys, threading
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parent.parent
# The minimal document exercises the graceful-degradation guards: it carries only
# the fields the Requirements output format requires, and none of the optional blocks.
MINIMAL = {
    "document_id": "REQ-2099-002",
    "title": "Minimal conforming document",
    "version": "1.0",
    "date": "2026-08-27",
    "categories": [{
        "name": "Only Category", "standard": "NIST SP 800-132",
        "requirements": [{
            "id": "REQ-1.1", "standard": "NIST SP 800-132", "section": "5.1",
            "text": "The system SHALL do the one thing.",
            "priority": "mandatory", "verification": "inspection"}]}],
}
MINIMAL_PATH = ROOT / "templates" / "_minimal.json"
MINIMAL_PATH.write_text(json.dumps(MINIMAL))
# The fixture sits in the working tree while the test runs. Remove it however
# the run ends, including when the browser cannot be launched.
atexit.register(lambda: MINIMAL_PATH.unlink() if MINIMAL_PATH.exists() else None)

Handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(ROOT))
class Q(socketserver.TCPServer): allow_reuse_address = True
httpd = Q(("127.0.0.1", 0), Handler)
port = httpd.server_address[1]
threading.Thread(target=httpd.serve_forever, daemon=True).start()

BASE = f"http://127.0.0.1:{port}/templates/requirements-viewer.html"
failures, results = [], []

def run(page, name, url, checks, expect_404=False):
    msgs = []
    page.on("console", lambda m: msgs.append((m.type, m.text)))
    page.on("pageerror", lambda e: msgs.append(("pageerror", str(e))))
    page.goto(url, wait_until="networkidle")
    bad = [m for m in msgs if m[0] in ("error", "warning", "pageerror")]
    if expect_404:
        # These cases point the viewer at a document that is meant not to exist.
        # The browser logs the failed request itself; that is the network layer
        # reporting, not the page misbehaving. Anything else still fails.
        bad = [m for m in bad if "404" not in m[1] and "Failed to load resource" not in m[1]]
    if bad:
        failures.append(f"{name}: console/page errors: {bad}")
    for label, fn in checks:
        try:
            ok, detail = fn(page)
        except Exception as exc:
            ok, detail = False, f"raised {exc!r}"
        results.append(f"  {'PASS' if ok else 'FAIL'}  {name} :: {label} — {detail}")
        if not ok:
            failures.append(f"{name}/{label}: {detail}")

with sync_playwright() as pw:
    b = pw.chromium.launch()

    # --- 1. full example document, all optional blocks present ---------------
    p = b.new_page()
    run(p, "full", BASE + "?doc=requirements-viewer-example.json&repo=example-owner/example-repo", [
        ("renders all 5 requirements",
         lambda pg: ((n := pg.locator(".req").count()) == 5, f"{n} .req cards")),
        ("title from JSON",
         lambda pg: ("synthetic" in (t := pg.title()), t)),
        ("open questions section rendered",
         lambda pg: ((n := pg.locator("#openq .oq").count()) == 2, f"{n} open questions")),
        ("assumptions rendered",
         lambda pg: ((n := pg.locator("#assumptions .asm").count()) == 2, f"{n} assumptions")),
        ("validation cases rendered",
         lambda pg: ((n := pg.locator("#valcases .vc").count()) == 2, f"{n} validation cases")),
        ("standards table rendered",
         lambda pg: ((n := pg.locator("#standards table tr").count()) == 4, f"{n} rows incl header")),
        ("doc path shown as source of truth",
         lambda pg: ((t := pg.locator("#meta").inner_text()), "requirements-viewer-example.json" in t, t)[1:]),
        ("no error box",
         lambda pg: (pg.locator("#error").inner_text().strip() == "", "empty")),
        ("deleted status badge and strike-through card",
         lambda pg: ((n := pg.locator(".req.deleted").count()) == 1 and
                     "DELETED" in pg.locator(".req.deleted .badge").last.inner_text(), f"{n} deleted card")),
        ("open status badge and tracking shown",
         lambda pg: ((t := pg.locator(".req", has_text="REQ-2.2").inner_text()),
                     "OPEN" in t and "Tracking: #9" in t, t)[1:]),
        ("note rendered, as text not markup",
         lambda pg: ((t := pg.locator(".req", has_text="REQ-2.2").inner_text()),
                     "Note: Enforced by convention" in t and "<b>not markup</b>" in t
                     and pg.locator(".req b", has_text="not markup").count() == 0, t)[1:]),
        ("legacy notes still renders as Note",
         lambda pg: ("Note: Legacy field" in pg.locator(".req", has_text="REQ-1.1").inner_text(),
                     "REQ-1.1 notes fallback")),
        ("evidence anchors list file and pattern",
         lambda pg: ((t := pg.locator(".req", has_text="REQ-2.1").inner_text()),
                     pg.locator(".req", has_text="REQ-2.1").locator("ul.evidence li").count() == 2
                     and "src/audit/writer.py" in t and "def test_entry_has_three_fields" in t, t)[1:]),
        ("search matches evidence file",
         lambda pg: (pg.fill("#search", "audit/writer.py") or pg.locator(".req:not(.hidden)").count() == 1,
                     "1 card visible")),
        ("search cleared again",
         lambda pg: (pg.fill("#search", "") or pg.locator(".req:not(.hidden)").count() == 5,
                     "5 cards visible")),
        ("annotation writes to localStorage",
         lambda pg: (
             pg.locator(".req").first.locator("button.vbtn").first.click() or
             (lambda st: (json.loads(st or "{}") != {}, st))(
                 pg.evaluate("localStorage.getItem('reqview-REQ-2099-001-v1.0')")))),
    ])
    p.close()

    # --- 2. minimal document: every optional block absent --------------------
    p = b.new_page()
    run(p, "minimal", BASE + "?doc=_minimal.json&repo=example-owner/example-repo", [
        ("renders the one requirement",
         lambda pg: ((n := pg.locator(".req").count()) == 1, f"{n} .req cards")),
        ("no Open Questions heading",
         lambda pg: (pg.locator("#openq h2").count() == 0, "absent as expected")),
        ("no Assumptions heading",
         lambda pg: (pg.locator("#assumptions h2").count() == 0, "absent as expected")),
        ("no Validation Cases heading",
         lambda pg: (pg.locator("#valcases h2").count() == 0, "absent as expected")),
        ("no Governing Standards heading",
         lambda pg: (pg.locator("#standards h2").count() == 0, "absent as expected")),
        ("no error box",
         lambda pg: (pg.locator("#error").inner_text().strip() == "", "empty")),
    ])
    p.close()

    # --- 3. hostile query strings fall back to CONFIG ------------------------
    p = b.new_page()
    run(p, "reject-abs-doc", BASE + "?doc=https://example.com/evil.json", expect_404=True, checks=[
        ("absolute doc URL rejected, falls back to CONFIG default",
         lambda pg: ((t := pg.locator("#error").inner_text()),
                     "example.com" not in t and "REQ-2099-001.json" in t, t)[1:]),
    ])
    p.close()

    p = b.new_page()
    run(p, "reject-bad-repo", BASE + "?doc=requirements-viewer-example.json&repo=evil.com/x/../../y", [
        ("malformed repo slug rejected, issue URL stays on CONFIG default",
         lambda pg: ((u := pg.evaluate("REPO_ISSUE_URL")) == "https://github.com/owner/name/issues/new", u)),
    ])
    p.close()

    # --- 4. missing document surfaces the HTTP hint, does not throw ----------
    p = b.new_page()
    msgs = []
    p.on("pageerror", lambda e: msgs.append(str(e)))
    p.goto(BASE + "?doc=does-not-exist.json", wait_until="networkidle")
    t = p.locator("#error").inner_text()
    ok = "python3 -m http.server" in t and not msgs
    results.append(f"  {'PASS' if ok else 'FAIL'}  missing-doc :: shows HTTP hint, no uncaught error — {t[:80]!r}")
    if not ok: failures.append(f"missing-doc: {t!r} / {msgs}")
    p.close()
    b.close()

httpd.shutdown()
print("\n".join(results))
print()
if failures:
    print(f"FAILED ({len(failures)}):"); [print("  -", f) for f in failures]; sys.exit(1)
print("ALL CHECKS PASSED — no console errors, no page errors")
