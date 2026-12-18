#!/usr/bin/env python3
"""Check that the framework is consistent with itself.

Kept from the consistency review of 2026-11-22 (docs/reviews/, issue #119).
Each check below is a class of finding that review had to find by reading.
None of them fetches anything, and only the standard library is used.

  terms      Retired words have not come back:
             - "Phase 1" and `phases/01-...` for a stage (the V-model
               restructure, #62, names stages and numbers nothing);
             - `notes` for the REQ field `note`;
             - "engineer" for the human actor in framework guidance (#81);
             - an AI vendor or product name in framework guidance (#80);
             - "Track A" / "Track B" in the case studies (one track each, #91).
  schema     What the prose says a file holds is what the scripts read:
             - REQ fields, and the allowed values of priority and
               verification: phases/lifecycle/requirements.md against ver.sh;
             - RISK fields and their allowed values:
               phases/cross-cutting/risk.md against risk.sh;
             - the VER table header: phases/lifecycle/verification.md
               against the header ver.sh writes;
             - issue labels: bootstrap-labels.sh against the label table in
               technical-data-management.md and the list in README.md;
             - source-register columns: the column table in
               templates/requirements-source-register.md against the header
               the corpus build writes and the columns clause-hash.py and
               oscal-clause-hash.py read;
             - deployments.toml tables: the example against svd.sh;
             - loop-policy knobs: every `section.key` the agent contract
               names is in docs/loop-policy.toml, and every knob in that
               file is named in the contract.
  index      The lists agree with the files:
             - every file under phases/lifecycle/ and phases/cross-cutting/
               is linked from phases/README.md and from README.md under its
               own title, and the "N with a file" count is right;
             - the one-page overview (docs/DI-SE-001-process-overview.tex,
               and the PDF when pdftotext is installed) names every stage
               and process that has a file, and carries README.md's version;
             - README.md's repository map has a row for every top-level
               directory and names every script and template;
             - docs/reviews/README.md lists every record and checklist;
             - every term in a case study's Terms table is used in that
               case study.
  changelog  Every repository path the [Unreleased] section of CHANGELOG.md
             names exists, unless it is listed as removed or renamed.
  method     The V model of phases/README.md agrees with the files (the
             systems engineering method review, #122):
             - every row of the stage and process tables that names a file
               names one that exists, whose title is the row's name, and
               every row that says "Placeholder" has no file;
             - the 17 process numbers (the first handbook column) are each in exactly one row, and
               "N with a file and M named placeholders" is the count;
             - every Left and Right stage is in the V pairings table, a
               pairing's two sides are on the sides the stage table gives
               them, "Both placeholders" is said of two placeholders and of
               nothing else, and two stages that both have a file link each
               other in their own text;
             - every stage and process is a row of the handbook
               cross-reference, and "Empty cells, N of M" is the count;
             - README.md's two "Placeholders ..." sentences list the
               placeholders the index has.

Usage:  scripts/consistency-check.py [--root DIR] [--allow FILE] [CHECK...]
          (no CHECK)    run all five
          --root DIR    check the tree at DIR (default: this script's
                        repository)
          --allow FILE  the exceptions file (default:
                        ROOT/docs/consistency-allow.tsv)
          --list        print the names of the checks and stop

Exceptions live in docs/consistency-allow.tsv, one per line, tab-separated:
check, path (a glob), pattern (a regular expression matched against the
finding's line or item, or - for any), reason. A row that suppresses nothing
is itself reported, so the file cannot collect dead exceptions.

Exit:   0 nothing found, 1 findings (one per line, as file:line: [check]
        message), 2 usage or a file the check needs is missing.

Requires: python3 3.8+. pdftotext is optional (the PDF part of `index`).
"""

import argparse
import fnmatch
import os
import re
import shutil
import subprocess
import sys

CHECKS = ("terms", "schema", "index", "changelog", "method")
TEXT_EXTENSIONS = (".md", ".tex", ".sh", ".py", ".toml", ".html", ".ps1", ".json", ".txt", ".tsv")
SKIP_DIRS = {".git", "_site", "node_modules", "__pycache__"}
PHASE_DIRS = ("phases/lifecycle", "phases/cross-cutting")

# terms: (rule, regular expression, flags, path globs it applies to, message)
GUIDANCE = ("README.md", "phases/*", "templates/*", "docs/DI-SE-001-process-overview.tex")
TERM_RULES = (
    ("phase-number", r"\bPhase[ -]?\d|\bphases/0\d-|\b(?:five|six)[ -]phases?\b", 0, ("*",),
     "a numbered phase; stages are named, not numbered (phases/README.md)"),
    ("notes-field", r"`notes`|\"notes\"\s*:|\.notes\b|\bnotes (?:field|prose)\b", 0, ("*",),
     "`notes`; the REQ field is `note` (phases/lifecycle/requirements.md)"),
    ("human-term", r"\bengineers?\b(?!-)", re.I, GUIDANCE,
     "\"engineer\" for the human actor; README.md Key Principles names two actors, the human and the AI"),
    ("vendor-term", r"\b(?:Claude|CLAUDE\.md|Anthropic|OpenAI|ChatGPT|GPT-\d|Copilot|Cursor|Gemini)\b", 0, GUIDANCE,
     "an AI vendor or product name in framework guidance; the framework is model-agnostic (README.md)"),
    ("retired-track", r"\bTrack [AB]\b", 0, ("case-studies/*",),
     "\"Track A\" / \"Track B\"; each case study has one track"),
)

# Fields the documents carry that no script reads. They are part of the
# documented schema, so the check has to know they are deliberate.
REQ_DOCUMENT_ONLY = {"title", "date", "keyword_convention", "name", "text", "rationale"}
RISK_DOCUMENT_ONLY = {"date"}


class Checker:
    def __init__(self, root, allow_path):
        self.root = root
        self.findings = []
        self.missing = []
        self.allow = []
        self.allow_path = allow_path
        self.used = set()
        self._files = None
        if os.path.isfile(allow_path):
            with open(allow_path, encoding="utf-8") as handle:
                for number, line in enumerate(handle, 1):
                    line = line.rstrip("\n")
                    if not line.strip() or line.startswith("#"):
                        continue
                    parts = line.split("\t")
                    if len(parts) != 4 or parts[0] == "check":
                        if parts[0] != "check":
                            self.findings.append("%s:%d: [allow] expected 4 tab-separated fields, found %d"
                                                 % (self.rel(allow_path), number, len(parts)))
                        continue
                    try:
                        pattern = None if parts[2] == "-" else re.compile(parts[2])
                    except re.error as error:
                        self.findings.append("%s:%d: [allow] bad pattern: %s" % (self.rel(allow_path), number, error))
                        continue
                    self.allow.append((number, parts[0], parts[1], pattern))

    # -- files ---------------------------------------------------------------
    def rel(self, path):
        return os.path.relpath(path, self.root).replace(os.sep, "/")

    def files(self):
        """Paths below root, relative to it: what git tracks, or every file."""
        if self._files is None:
            found = None
            if os.path.exists(os.path.join(self.root, ".git")):
                try:
                    out = subprocess.run(["git", "-C", self.root, "ls-files", "-z", "--cached", "--others",
                                          "--exclude-standard"], check=True, capture_output=True)
                    found = [name for name in out.stdout.decode("utf-8").split("\0") if name]
                except (OSError, subprocess.CalledProcessError):
                    found = None
            if found is None:
                found = []
                for folder, dirs, names in os.walk(self.root):
                    dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
                    for name in names:
                        found.append(self.rel(os.path.join(folder, name)))
            self._files = sorted(name for name in found if os.path.isfile(os.path.join(self.root, name)))
        return self._files

    def read(self, rel, required=True):
        path = os.path.join(self.root, rel)
        if not os.path.isfile(path):
            if required:
                self.missing.append(rel)
            return None
        with open(path, encoding="utf-8", errors="replace") as handle:
            return handle.read()

    # -- findings ------------------------------------------------------------
    def allowed(self, check, rel, item):
        for number, name, glob, pattern in self.allow:
            if name == check and fnmatch.fnmatch(rel, glob) and (pattern is None or pattern.search(item)):
                self.used.add(number)
                return True
        return False

    def report(self, check, rel, line, message, item=None):
        """Record a finding unless an exception covers it. item is what an
        exception's pattern is matched against (default: the message)."""
        if not self.allowed(check, rel, message if item is None else item):
            where = "%s:%d" % (rel, line) if line else rel
            self.findings.append("%s: [%s] %s" % (where, check, message))

    def unused_allow(self, ran):
        for number, name, glob, pattern in self.allow:
            if number not in self.used and RULE_OWNER.get(name, name) in ran:
                self.findings.append("%s:%d: [allow] this exception suppresses nothing; remove it"
                                     % (self.rel(self.allow_path), number))

    # -- terms ---------------------------------------------------------------
    def terms(self):
        for rel in self.files():
            # This script and its test spell the retired words out to look for them.
            if not rel.endswith(TEXT_EXTENSIONS) or rel == self.rel(self.allow_path) \
                    or rel.startswith("scripts/consistency-check"):
                continue
            rules = [rule for rule in TERM_RULES if any(fnmatch.fnmatch(rel, glob) for glob in rule[3])]
            if not rules:
                continue
            text = self.read(rel)
            for number, line in enumerate(text.split("\n"), 1):
                for name, pattern, flags, _globs, message in rules:
                    found = re.search(pattern, line, flags)
                    if found:
                        self.report(name, rel, number, "%s: \"%s\"" % (message, found.group(0)), item=line)

    # -- schema --------------------------------------------------------------
    def schema(self):
        self.schema_req()
        self.schema_risk()
        self.schema_ver_header()
        self.schema_labels()
        self.schema_register()
        self.schema_deployments()
        self.schema_knobs()

    def schema_req(self):
        prose, script = "phases/lifecycle/requirements.md", "scripts/ver.sh"
        text, code = self.read(prose), self.read(script)
        if text is None or code is None:
            return
        documented = documented_fields(text, "## Output Format", "## Quality Criteria")
        read = jq_fields(code)
        for field in sorted(read - documented):
            self.report("schema", script, line_of(code, "." + field),
                        "ver.sh reads the REQ field `%s`, which %s does not document" % (field, prose), item=field)
        for field in sorted(documented - read - REQ_DOCUMENT_ONLY):
            self.report("schema", prose, line_of(text, field),
                        "%s documents the REQ field `%s`, which ver.sh does not read" % (prose, field), item=field)
        # Allowed values: the first arm of the case statement ver.sh tests
        # each enumerated field with, against that field's table row.
        rows = {}
        for line in between(text, "## Output Format", "\n### Evidence Anchors").split("\n"):
            cells = table_cells(line)
            if len(cells) >= 2 and "`" in cells[0]:
                for name in re.findall(r"`([a-z_]+)`", cells[0]):
                    rows[name] = cells[1]
        for field in ("priority", "verification"):
            found = re.search(r'case "\$%s" in\s*\n\s*([^\n]*?)\) ;;' % field, code)
            if not found:
                self.report("schema", script, 0, "cannot find the allowed values of `%s` in ver.sh" % field)
                continue
            accepted = re.findall(r'"([a-z]+)"', found.group(1))
            listed = [value for value in re.findall(r"`([^`]+)`", rows.get(field, "")) if "/" not in value]
            for value in accepted:
                if value not in listed:
                    self.report("schema", prose, line_of(text, "| `%s`" % field),
                                "ver.sh accepts %s `%s`, which the `%s` row does not list" % (field, value, field),
                                item=value)
            for value in listed:
                if value not in accepted:
                    self.report("schema", prose, line_of(text, "| `%s`" % field),
                                "the `%s` row lists `%s`, which ver.sh does not accept" % (field, value), item=value)

    def schema_risk(self):
        prose, script = "phases/cross-cutting/risk.md", "scripts/risk.sh"
        text, code = self.read(prose), self.read(script)
        if text is None or code is None:
            return
        documented = documented_fields(text, "## Output Format", "### Generating the View")
        read = jq_fields(code) - {"key", "value"}  # to_entries, not fields of the register
        for field in sorted(read - documented - {"categories", "requirements"}):
            self.report("schema", script, line_of(code, "." + field),
                        "risk.sh reads the RISK field `%s`, which %s does not document" % (field, prose), item=field)
        for field in sorted(documented - read - RISK_DOCUMENT_ONLY):
            self.report("schema", prose, line_of(text, field),
                        "%s documents the RISK field `%s`, which risk.sh does not read" % (prose, field), item=field)
        # Allowed values: every list of strings risk.sh tests membership of.
        rows = {}
        for line in text.split("\n"):
            cells = table_cells(line)
            if len(cells) >= 2 and "`" in cells[0]:
                for name in re.findall(r"`([a-z_]+)`", cells[0]):
                    rows[name] = cells[1]
        scale = re.search(r"def scale:\s*\[([^\]]*)\]", code)
        lists = [("likelihood", scale.group(1))] if scale else []
        for field in ("response", "status"):
            found = re.search(r"\(\.%s as \$v\s*\|\s*select\(\[([^\]]*)\]" % field, code)
            if found:
                lists.append((field, found.group(1)))
            else:
                self.report("schema", script, 0, "cannot find the allowed values of `%s` in risk.sh" % field)
        if not scale:
            self.report("schema", script, 0, "cannot find `def scale` in risk.sh")
        for field, body in lists:
            accepted = re.findall(r'"([^"]+)"', body)
            cell = rows.get(field, "")
            listed = re.findall(r"`([^`]+)`", cell)
            for value in accepted:
                if value not in listed:
                    self.report("schema", prose, line_of(text, "| `%s`" % field),
                                "risk.sh accepts %s `%s`, which the `%s` row does not list" % (field, value, field),
                                item=value)
            for value in listed:
                if value not in accepted and value != field and not value.startswith("["):
                    self.report("schema", prose, line_of(text, "| `%s`" % field),
                                "the `%s` row lists `%s`, which risk.sh does not accept" % (field, value), item=value)

    def schema_ver_header(self):
        prose, script = "phases/lifecycle/verification.md", "scripts/ver.sh"
        text, code = self.read(prose), self.read(script)
        if text is None or code is None:
            return
        header = next((line.strip() for line in code.split("\n") if line.startswith("| Requirement |")), None)
        if header is None:
            self.report("schema", script, 0, "cannot find the table header ver.sh writes")
            return
        seen = False
        for number, line in enumerate(text.split("\n"), 1):
            if line.startswith("| Requirement |"):
                seen = True
                if line.strip() != header:
                    self.report("schema", prose, number,
                                "this VER table header is not the one ver.sh writes (%s)" % header, item=line)
        if not seen:
            self.report("schema", prose, 0, "no table with the header ver.sh writes (%s)" % header)

    def schema_labels(self):
        script, prose, readme = ("scripts/bootstrap-labels.sh", "phases/cross-cutting/technical-data-management.md",
                                 "README.md")
        code, text, top = self.read(script), self.read(prose), self.read(readme)
        if code is None or text is None or top is None:
            return
        created = re.findall(r'^\s*"([a-z][a-z0-9-]*)\|[0-9A-Fa-f]{6}\|', code, re.M)
        section = between(text, "### Label Scheme", "### When to Create Issues")
        table = [found.group(1) for found in (re.match(r"\|\s*`([a-z][a-z0-9-]*)`\s*\|", line)
                                              for line in section.split("\n")) if found]
        step = next((line for line in top.split("\n") if "bootstrap-labels.sh owner/repo" in line), "")
        listed = re.findall(r"`([a-z][a-z0-9-]*)`", step.split("creates", 1)[-1])
        if not created:
            self.report("schema", script, 0, "cannot find the LABELS list in bootstrap-labels.sh")
        for name, where, have in ((prose, "its label table", table), (readme, "its Getting Started step", listed)):
            for label in created:
                if label not in have:
                    self.report("schema", name, line_of(self.read(name), "bootstrap-labels.sh"),
                                "bootstrap-labels.sh creates `%s`, which %s does not list" % (label, where), item=label)
            for label in have:
                if label not in created:
                    self.report("schema", name, line_of(self.read(name), "`%s`" % label),
                                "%s lists `%s`, which bootstrap-labels.sh does not create" % (where, label), item=label)

    def schema_register(self):
        prose = "templates/requirements-source-register.md"
        text = self.read(prose)
        if text is None:
            return
        section = between(text, "### 1. One row per", "\n### 2.")
        columns = [found.group(1) for found in (re.match(r"\|\s*`([a-z_0-9]+)`\s*\|", line)
                                                for line in section.split("\n")) if found]
        if not columns:
            self.report("schema", prose, 0, "cannot find the column table under \"### 1. One row per\"")
            return
        build = "templates/corpus/nist-sp-800-53/build.sh"
        code = self.read(build)
        if code is not None:
            header = re.search(r"printf '(document\\trevision\\tclause\\tlabel[^']*)\\n'", code)
            if not header:
                self.report("schema", build, 0, "cannot find the register header the corpus build writes")
            elif header.group(1).split("\\t") != columns:
                self.report("schema", build, line_of(code, header.group(1)),
                            "the corpus build writes the columns %s; %s documents %s"
                            % (" ".join(header.group(1).split("\\t")), prose, " ".join(columns)))
        for script in ("scripts/clause-hash.py", "scripts/oscal-clause-hash.py"):
            code = self.read(script)
            if code is None:
                continue
            for column in sorted(set(re.findall(r"""\brow(?:\.get\(|\[)["']([a-z_0-9]+)["']""", code))):
                if column not in columns:
                    self.report("schema", script, line_of(code, '"%s"' % column),
                                "reads the register column `%s`, which %s does not document" % (column, prose),
                                item=column)

    def schema_deployments(self):
        example, script = "templates/deployments.example.toml", "scripts/svd.sh"
        text, code = self.read(example), self.read(script)
        if text is None or code is None:
            return
        for number, line in enumerate(text.split("\n"), 1):
            found = re.match(r"\s*\[([^\]]+)\]\s*(?:#.*)?$", line)
            if found and "[%s]" % found.group(1) not in code:
                self.report("schema", example, number,
                            "the example has a [%s] table, which svd.sh does not name" % found.group(1),
                            item=found.group(1))

    def schema_knobs(self):
        policy, contract = "docs/loop-policy.toml", "docs/agent-contract.md"
        toml, text = self.read(policy), self.read(contract)
        if toml is None or text is None:
            return
        knobs, section = {}, ""
        for number, line in enumerate(toml.split("\n"), 1):
            head = re.match(r"\s*\[([A-Za-z0-9_.]+)\]\s*(?:#.*)?$", line)
            key = re.match(r"\s*([A-Za-z0-9_]+)\s*=", line)
            if head:
                section = head.group(1)
            elif key and section:
                knobs["%s.%s" % (section, key.group(1))] = number
        sections = sorted({name.split(".")[0] for name in knobs})
        named = {}
        pattern = re.compile(r"`((?:%s)\.[a-z_.*]+)`" % "|".join(map(re.escape, sections))) if sections else None
        for number, line in enumerate(text.split("\n"), 1):
            for name in (pattern.findall(line) if pattern else ()):
                named.setdefault(name, number)
        tables = {name.rsplit(".", 1)[0] for name in knobs}
        for name, number in sorted(named.items()):
            if name.endswith(".*"):
                if not any(knob.startswith(name[:-1]) for knob in knobs):
                    self.report("schema", contract, number, "names `%s`; %s has no such section" % (name, policy),
                                item=name)
            elif name not in knobs and name not in tables:
                self.report("schema", contract, number, "names the knob `%s`, which is not in %s" % (name, policy),
                            item=name)
        for knob, number in sorted(knobs.items()):
            covered = knob in named or any(star.endswith(".*") and knob.startswith(star[:-1]) for star in named) \
                or knob.rsplit(".", 1)[0] in named
            if not covered:
                self.report("schema", policy, number, "the knob `%s` is not named in %s" % (knob, contract), item=knob)

    # -- index ---------------------------------------------------------------
    def index(self):
        self.index_phases()
        self.index_readme_map()
        self.index_reviews()
        self.index_terms_tables()

    def phase_files(self):
        return [rel for rel in self.files() if rel.endswith(".md") and os.path.dirname(rel) in PHASE_DIRS]

    def index_phases(self):
        index, readme, overview = "phases/README.md", "README.md", "docs/DI-SE-001-process-overview.tex"
        text, top, tex = self.read(index), self.read(readme), self.read(overview)
        if text is None or top is None or tex is None:
            return
        phases = self.phase_files()
        if not phases:
            self.report("index", index, 0, "no files under %s" % " or ".join(PHASE_DIRS))
        pdf_text = self.pdf_text(overview[:-4] + ".pdf")
        for rel in phases:
            body = self.read(rel)
            title = re.search(r"^# (.+)$", body, re.M)
            title = title.group(1).strip() if title else ""
            if not title:
                self.report("index", rel, 1, "no level-1 heading")
                continue
            inside = rel[len("phases/"):]
            if "(%s)" % inside not in text:
                self.report("index", index, 0, "does not link to %s" % rel, item=rel)
            if "[%s](%s)" % (title, rel) not in top:
                self.report("index", readme, 0, "has no link [%s](%s); the title is the file's heading"
                            % (title, rel), item=rel)
            words = title.split()
            short = words[0] if len(words) == 2 and words[1] in ("Documentation", "Management") else title
            for where, content in ((overview, tex), (overview[:-4] + ".pdf", pdf_text)):
                if content is not None and not re.search(r"\b%s" % re.escape(short.lower()),
                                                         " ".join(content.lower().split())):
                    self.report("index", where, 0, "does not name \"%s\" (%s)" % (title, rel), item=rel)
        count = re.search(r"(\d+) with a file", text)
        if count and int(count.group(1)) != len(phases):
            self.report("index", index, line_of(text, count.group(0)),
                        "says \"%s\"; there are %d files under %s" % (count.group(0), len(phases),
                                                                      " and ".join(PHASE_DIRS)))
        version = re.search(r"^Version (\d+\.\d+\.\d+)", top, re.M)
        if version and ("v" + version.group(1)) not in tex:
            self.report("index", overview, 0, "does not carry README.md's version, v%s" % version.group(1))

    def pdf_text(self, rel):
        path = os.path.join(self.root, rel)
        if not os.path.isfile(path) or not shutil.which("pdftotext"):
            return None
        try:
            out = subprocess.run(["pdftotext", path, "-"], check=True, capture_output=True)
        except (OSError, subprocess.CalledProcessError):
            return None
        # A name that breaks across lines is hyphenated in the PDF text.
        return out.stdout.decode("utf-8", errors="replace").replace("-\n", "")

    def index_readme_map(self):
        readme = "README.md"
        top = self.read(readme)
        if top is None:
            return
        section = between(top, "## Repository Map", "\n## ")
        tops = sorted({rel.split("/")[0] for rel in self.files() if "/" in rel and not rel.startswith(".")})
        for folder in tops:
            if not re.search(r"^\|\s*\[`%s/`\]" % re.escape(folder), section, re.M):
                self.report("index", readme, line_of(top, "## Repository Map"),
                            "the repository map has no row for `%s/`" % folder, item=folder + "/")
        for rel in self.files():
            folder, name = os.path.split(rel)
            if folder == "scripts" and not name.endswith("-test.sh") or folder == "templates":
                if name not in top:
                    self.report("index", readme, line_of(top, "## Repository Map"),
                                "README.md does not name %s" % rel, item=rel)

    def index_reviews(self):
        readme = "docs/reviews/README.md"
        text = self.read(readme)
        if text is None:
            return
        for rel in self.files():
            folder, name = os.path.split(rel)
            if name == "README.md" or not name.endswith(".md"):
                continue
            if folder == "docs/reviews" and "(%s)" % name not in text:
                self.report("index", readme, 0, "does not list the record %s" % rel, item=rel)
            if folder == "docs/reviews/checklists" and "(checklists/%s)" % name not in text:
                self.report("index", readme, 0, "does not list the checklist %s" % rel, item=rel)

    def index_terms_tables(self):
        for rel in self.files():
            if not fnmatch.fnmatch(rel, "case-studies/*/README.md"):
                continue
            text = self.read(rel)
            section = between(text, "## Terms", "\n## ")
            folder = os.path.dirname(rel)
            rest = "\n".join(self.read(other) for other in self.files()
                             if other.startswith(folder + "/") and other != rel
                             and other.endswith((".md", ".ps1", ".sh")))
            rest += text.replace(section, "")
            for number, line in enumerate(text.split("\n"), 1):
                cells = table_cells(line)
                if line not in section or len(cells) < 2 or not cells[0].startswith("**"):
                    continue
                for term in cells[0].strip("*").split(" / "):
                    if not re.search(re.escape(term), rest, re.I):
                        self.report("index", rel, number,
                                    "the Terms table defines \"%s\", which this case study never uses" % term,
                                    item=term)

    # -- changelog -----------------------------------------------------------
    def changelog(self):
        name = "CHANGELOG.md"
        text = self.read(name)
        if text is None:
            return
        start = text.find("## [Unreleased]")
        if start < 0:
            self.report("changelog", name, 0, "no [Unreleased] section")
            return
        end = text.find("\n## [", start + 1)
        first = text.count("\n", 0, start) + 1
        section = text[start:end if end > 0 else len(text)]
        tracked = set(self.files())
        folders = {os.path.dirname(rel) for rel in tracked}
        folders |= {part for rel in folders for part in parents(rel)}
        tops = {rel.split("/")[0] for rel in tracked}
        seen = set()
        for offset, line in enumerate(section.split("\n")):
            for token in re.findall(r"`([^`\s]+)`", line):
                path = token.rstrip("/.,:;")
                if "/" in path:
                    if path.split("/")[0] not in tops:
                        continue
                elif not re.match(r"^[A-Z][A-Za-z-]*\.md$|^LICENSE$", path) or path not in ("README.md", "CHANGELOG.md",
                                                                                           "LICENSE"):
                    continue
                if re.search(r"[*<>{}$]|YYYY|NNN|\.\.\.|…", path) or path in seen:
                    continue
                seen.add(path)
                if path in tracked or path in folders:
                    continue
                # A name given without its extension: `docs/DI-SE-001-process-overview`.
                if any(rel.startswith(path + ".") for rel in tracked):
                    continue
                self.report("changelog", name, first + offset,
                            "names `%s`, which is not in the repository; if it was removed or renamed, "
                            "list it in the exceptions file" % path, item=path)


    # -- method --------------------------------------------------------------
    def method(self):
        index = "phases/README.md"
        text = self.read(index)
        if text is None:
            return
        stages = self.method_rows(text, "## Lifecycle stages (the V)")
        procs = self.method_rows(text, "## Cross-cutting processes (technical management)")
        if not stages or not procs:
            self.report("method", index, 0, "no stage table or no process table found")
            return
        # name -> (side, file cell, process cell, line)
        rows = {}
        for cells, number in stages:
            if len(cells) >= 4:
                rows[cells[1]] = (cells[0], cells[2], cells[3], number)
        for cells, number in procs:
            if len(cells) >= 3:
                rows[cells[0]] = ("Cross", cells[1], cells[2], number)
        titles = {}
        for rel in self.phase_files():
            body = self.read(rel)
            found = re.search(r"^# (.+)$", body, re.M)
            titles[rel] = found.group(1).strip() if found else ""
        linked = {}
        for name, (side, cell, nasa, number) in rows.items():
            link = re.search(r"\]\(([^)]+)\)", cell)
            if link:
                rel = "phases/" + link.group(1)
                if rel not in titles:
                    self.report("method", index, number, "%s: the row names %s, which is not a stage or process file"
                                % (name, rel), item=rel)
                    continue
                linked[name] = rel
                if not self.same_name(name, titles[rel]):
                    self.report("method", index, number, "%s: the row's file %s is titled \"%s\""
                                % (name, rel, titles[rel]), item=rel)
            elif "placeholder" not in cell.lower():
                self.report("method", index, number, "%s: the file cell is neither a link nor \"Placeholder\""
                            % name, item=name)
            else:
                for rel, title in titles.items():
                    if self.same_name(name, title):
                        self.report("method", index, number, "%s is a placeholder, and %s is its file" % (name, rel),
                                    item=rel)
        for rel, title in titles.items():
            if rel not in linked.values():
                self.report("method", index, 0, "%s (\"%s\") is in no row of the stage or process tables"
                            % (rel, title), item=rel)
        self.method_numbers(text, index, rows, linked)
        self.method_pairs(text, index, rows, linked)
        self.method_crossref(text, index, rows)
        self.method_readme(rows, linked)

    def same_name(self, name, title):
        """A row name and a file title name the same stage: equal ignoring case
        and a trailing parenthesis ("Transition (release, ...)")."""
        def strip(value):
            return re.sub(r"\s*\(.*\)\s*$", "", value).strip().casefold()
        return strip(name) == strip(title)

    def method_rows(self, text, heading):
        section = between(text, heading, "\n## ")
        out = []
        for line in section.split("\n"):
            cells = table_cells(line)
            if len(cells) < 3 or set(cells[0]) <= set("-: ") or cells[0] in ("Side", "Process"):
                continue
            out.append((cells, line_of(text, line)))
        return out

    def method_numbers(self, text, index, rows, linked):
        seen, with_file, placeholder = {}, 0, 0
        for name, (side, cell, nasa, number) in rows.items():
            for n in re.findall(r"(?<![\d§.])(\d+)\. [A-Z]", nasa):
                seen[int(n)] = seen.get(int(n), 0) + 1
                if name in linked:
                    with_file += 1
                else:
                    placeholder += 1
        for n in range(1, 18):
            if seen.get(n, 0) != 1:
                self.report("method", index, 0, "process number %d is in %d rows of the stage and process tables; "
                            "each of the 17 is in exactly one" % (n, seen.get(n, 0)), item="nasa-%d" % n)
        count = re.search(r"(\d+) with a file and\s+(\d+)\s+named placeholders", text)
        if count and (int(count.group(1)), int(count.group(2))) != (with_file, placeholder):
            self.report("method", index, line_of(text, count.group(0)),
                        "says \"%s\"; the tables have %d processes with a file and %d placeholders"
                        % (" ".join(count.group(0).split()), with_file, placeholder), item="count")

    def method_pairs(self, text, index, rows, linked):
        section = between(text, "## V pairings", "\n## ")
        paired = set()
        for line in section.split("\n"):
            cells = table_cells(line)
            if len(cells) != 3 or cells[0] == "Left (definition)" or set(cells[0]) <= set("-: "):
                continue
            number = line_of(text, line)
            left, right, state = cells
            if not right:  # the vertex row: no right-hand partner
                continue
            sides = []
            for cell, want in ((left, "Left"), (right, "Right")):
                label = re.sub(r"^\[(.+?)\]\(.*$", r"\1", cell).strip()
                match = [n for n in rows if self.same_name(n, label)]
                if not match:
                    self.report("method", index, number, "the pairing names \"%s\", which is not a stage" % label,
                                item=label)
                    sides.append(None)
                    continue
                name = match[0]
                paired.add(name)
                if rows[name][0] != want:
                    self.report("method", index, number, "%s is on the %s of the V in the stage table, "
                                "and in the %s column here" % (name, rows[name][0], want.lower()), item=name)
                sides.append(name)
            if None in sides:
                continue
            have = [s in linked for s in sides]
            says = "both placeholders" in state.lower()
            if says != (not any(have)):
                self.report("method", index, number, "the State says \"%s\", and %s and %s %s"
                            % (state, sides[0], sides[1],
                               "have no file" if not any(have) else "do not both lack a file"),
                            item=" ".join(sides))
            if all(have):
                for here, there in ((sides[0], sides[1]), (sides[1], sides[0])):
                    body = self.read(linked[here]) or ""
                    targets = [os.path.normpath(os.path.join(os.path.dirname(linked[here]), t)).replace(os.sep, "/")
                               for t in re.findall(r"\]\(([^)#\s]+\.md)(?:#[^)]*)?\)", body)]
                    if linked[there] not in targets:
                        self.report("method", linked[here], 0, "%s is paired with %s on the V (phases/README.md:%d) "
                                    "and does not link %s" % (here, there, number, linked[there]),
                                    item=linked[here] + " " + linked[there])
        for name, (side, cell, nasa, number) in rows.items():
            if side in ("Left", "Right") and not name.startswith("Transition") and name not in paired:
                self.report("method", index, number, "%s is a %s stage and is in no row of the V pairings"
                            % (name, side.lower()), item=name)

    def method_crossref(self, text, index, rows):
        section = between(text, "## Handbook cross-reference", "Reading the table")
        names, empty, total = set(), 0, 0
        for line in section.split("\n"):
            cells = table_cells(line)
            if len(cells) < 7 or cells[0] in ("Stage", "Process") or set(cells[0]) <= set("-: "):
                continue
            names.add(cells[0])
            empty += sum(1 for cell in cells[1:] if not cell)
            total += len(cells) - 1
            if not any(self.same_name(n, cells[0]) for n in rows):
                self.report("method", index, line_of(text, line), "the cross-reference row \"%s\" is not a stage "
                            "or process of the tables above" % cells[0], item=cells[0])
        for name in rows:
            if not any(self.same_name(name, n) for n in names):
                self.report("method", index, 0, "%s has no row in the handbook cross-reference" % name, item=name)
        count = re.search(r"Empty cells, (\d+) of (\d+)", text)
        if count and (int(count.group(1)), int(count.group(2))) != (empty, total):
            self.report("method", index, line_of(text, count.group(0)),
                        "says \"%s\"; the cross-reference has %d empty of %d" % (count.group(0), empty, total),
                        item="empty")

    def method_readme(self, rows, linked):
        readme = "README.md"
        top = self.read(readme)
        if top is None:
            return
        sentences = re.findall(r"^Placeholders, named in the \[index\]\(phases/README\.md#([\w-]+)\)[^:]*: (.+)\.$",
                               top, re.M)
        if len(sentences) != 2:
            self.report("method", readme, 0, "expected two \"Placeholders, named in the [index]...\" sentences "
                        "(lifecycle and cross-cutting), found %d" % len(sentences), item="placeholders")
            return
        for anchor, listing in sentences:
            cross = anchor.startswith("cross-cutting")
            want = {n.casefold() for n, (side, cell, nasa, number) in rows.items()
                    if n not in linked and (side == "Cross") == cross}
            got = {part.strip().casefold() for part in listing.split(", ")}
            for name in sorted(want - got):
                self.report("method", readme, line_of(top, listing), "the placeholders sentence for #%s does not "
                            "name \"%s\", which the index lists as a placeholder" % (anchor, name), item=name)
            for name in sorted(got - want):
                self.report("method", readme, line_of(top, listing), "the placeholders sentence for #%s names \"%s\", "
                            "which the index does not list as a placeholder" % (anchor, name), item=name)


RULE_OWNER = {rule[0]: "terms" for rule in TERM_RULES}


def parents(rel):
    parts = rel.split("/")
    return ["/".join(parts[:count]) for count in range(1, len(parts))]


def between(text, start, end):
    """The text from the line holding start up to the next end, or ''."""
    begin = text.find(start)
    if begin < 0:
        return ""
    stop = text.find(end, begin + len(start))
    return text[begin:stop if stop > 0 else len(text)]


def table_cells(line):
    line = line.strip()
    if not line.startswith("|"):
        return []
    return [cell.strip() for cell in line.replace("\\|", "\0").strip("|").split("|")]


def line_of(text, needle):
    position = (text or "").find(needle)
    return text.count("\n", 0, position) + 1 if position >= 0 else 0


def documented_fields(text, start, end):
    """Field names a phase file documents between two headings: the keys of
    its fenced JSON examples, and the backticked names in the first cell of
    a table row."""
    section = between(text, start, "\n" + end)
    fields, fenced = set(), False
    for line in section.split("\n"):
        if line.strip().startswith("```"):
            fenced = not fenced
            continue
        if fenced:
            fields.update(re.findall(r'"([a-z_]+)"\s*:', line))
        else:
            cells = table_cells(line)
            if cells and "`" in cells[0]:
                for name in re.findall(r"`([a-z_\[\].]+)`", cells[0]):
                    fields.add(name.split(".")[-1].replace("[]", ""))
    return fields


def jq_fields(code):
    """Field names a shell script reads through jq: every .name in a line
    that is part of a jq program. Shell text is filtered out by requiring
    the dot to follow a jq boundary, and by dropping file extensions."""
    fields = set()
    for line in code.split("\n"):
        if line.lstrip().startswith("#"):
            continue
        for found in re.finditer(r"(?<![A-Za-z0-9_\"$/.-])\.([a-z_]+)\b(?!\.(?:sh|md|json|py)\b)(?![(/])", line):
            name = found.group(1)
            if name not in ("md", "json", "sh", "py", "yml", "toml", "tsv", "txt", "git"):
                fields.add(name)
    return fields


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    parser = argparse.ArgumentParser(description="Check that the framework is consistent with itself.",
                                     epilog="See the top of this file for what each check covers.")
    parser.add_argument("--root", default=os.path.dirname(here), help="repository root (default: this script's)")
    parser.add_argument("--allow", help="exceptions file (default: ROOT/docs/consistency-allow.tsv)")
    parser.add_argument("--list", action="store_true", help="print the names of the checks and stop")
    parser.add_argument("checks", nargs="*", metavar="CHECK", help="one or more of: %s" % ", ".join(CHECKS))
    args = parser.parse_args()
    if args.list:
        print("\n".join(CHECKS))
        return 0
    unknown = [name for name in args.checks if name not in CHECKS]
    if unknown:
        parser.error("unknown check: %s (choose from %s)" % (", ".join(unknown), ", ".join(CHECKS)))
    root = os.path.abspath(args.root)
    if not os.path.isdir(root):
        parser.error("not a directory: %s" % args.root)
    checker = Checker(root, os.path.abspath(args.allow) if args.allow else
                      os.path.join(root, "docs", "consistency-allow.tsv"))
    ran = args.checks or list(CHECKS)
    for name in ran:
        getattr(checker, name)()
    checker.unused_allow(set(ran))
    if checker.missing:
        for rel in sorted(set(checker.missing)):
            print("consistency-check: %s is missing; the check reads it" % rel, file=sys.stderr)
        return 2
    for finding in checker.findings:
        print(finding)
    if checker.findings:
        print("consistency-check: %d finding(s) in %s" % (len(checker.findings), ", ".join(ran)), file=sys.stderr)
        return 1
    print("consistency-check: %s: nothing found" % ", ".join(ran))
    return 0


if __name__ == "__main__":
    sys.exit(main())
