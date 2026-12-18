#!/usr/bin/env bash
# Validate a risk register (RISK-YYYY-NNN.json) against the requirements
# document it draws its controls from, and render a Markdown view of it.
#
# Risk management (phases/cross-cutting/risk.md): the JSON is the register, in NIST SP 800-30
# Rev. 1 vocabulary; the Markdown is a readable view, generated so the two
# cannot disagree. Every control a risk names must be a requirement id that
# exists in the REQ document (phases/lifecycle/requirements.md), and not one
# that is deleted there unless the risk is closed, so the register cannot
# drift from the requirements. The output depends only on the two
# JSON files, never on the commit, so it is reproducible; commit it and run
# --check in CI.
#
# Two more rules of the phase are checked. A risk id is RISK-N: "RISK-" and
# a number. Every decision memorandum a risk cites (DM-YYYY-NNN in
# references) is a file: at the path the reference gives, relative to the
# working directory ("docs/DM-2026-001.md"), or, for a bare "DM-2026-001",
# beside the register. "owner is a role, not a person's name" is not
# something a script can check.
#
# Usage:  scripts/risk.sh [--check] RISK.json REQ.json [RISK.md]
#           (no flag)  validate, then regenerate the Markdown view
#           --check    validate, then exit 1 if the committed view differs
#                      from a fresh run
#         RISK.md defaults to RISK-YYYY-NNN.md beside the register.
#         The register path is printed as given, so run it from the same
#         directory every time (the repository root).
#         --check comes before RISK.json. A path that starts with "-" is
#         written with a leading "./".
# (end of usage)
#
# Exit:   0 ok, 1 defect in the register or stale view, 2 usage or input.
#         -h or --help prints this usage on stdout and exits 0.
#
# Requires: bash 3.2+, jq 1.6+.

set -euo pipefail

# --help prints the usage on stdout and exits 0. A usage error prints it on
# stderr and exits 2.
print_usage() { sed -n '/^# Usage:/,/^# (end of usage)/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'; }
usage() { print_usage >&2; exit 2; }

check=0
if [ "${1:-}" = "--check" ]; then check=1; shift; fi
case "${1:-}" in -h|--help) print_usage; exit 0 ;; esac
{ [ $# -ge 2 ] && [ $# -le 3 ]; } || usage
# A flag after the paths would otherwise be taken as the output path:
# "risk.sh RISK.json REQ.json --check" wrote a file named --check and exited 0.
for arg in "$@"; do
  case "$arg" in
    -*) echo "risk.sh: '$arg' is not a path here; --check comes before RISK.json (write ./$arg for a file of that name)" >&2; exit 2 ;;
  esac
done
reg="$1"
req="$2"
command -v jq >/dev/null || { echo "risk.sh: jq is required" >&2; exit 2; }
for f in "$reg" "$req"; do
  [ -f "$f" ] || { echo "risk.sh: no such file: $f" >&2; exit 2; }
  jq -e 'type == "object"' "$f" >/dev/null 2>&1 \
    || { echo "risk.sh: $f is not a JSON object" >&2; exit 2; }
done

reg_id="$(jq -r '.document_id // "" | tostring' "$reg")"
case "$reg_id" in
  RISK-?*) ;;
  *) echo "risk.sh: $reg has no document_id of the form RISK-YYYY-NNN" >&2; exit 2 ;;
esac
# The document_id names the default output file, so it cannot hold a path.
case "$reg_id" in
  */*) echo "risk.sh: $reg: document_id '$reg_id' contains '/'" >&2; exit 2 ;;
esac
jq -e '(.risks | type) == "array"' "$reg" >/dev/null \
  || { echo "risk.sh: $reg has no risks array" >&2; exit 2; }
jq -e '(.categories | type) == "array"' "$req" >/dev/null \
  || { echo "risk.sh: $req has no categories array" >&2; exit 2; }
out="${3:-$(dirname "$reg")/$reg_id.md}"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

# Defects, one per line. An empty result means the register is sound.
defects="$(jq -r --slurpfile r "$req" '
  def scale: ["Very Low", "Low", "Moderate", "High", "Very High"];
  def blank: . == null or (type == "string" and test("^\\s*$"));
  def strs: if type == "array" then map(select(type == "string")) else [] end;
  [$r[0].categories[]?.requirements[]?.id] as $ids
  | [$r[0].categories[]?.requirements[]? | select(.status == "deleted") | .id] as $deleted
  | (
      ([.risks[] | objects | .id] | group_by(.)[] | select(length > 1)
        | "\(.[0]) appears \(length) times; risk ids are unique and never reused"),
      (.risks | to_entries[] | .key as $n | .value
        | if type != "object" then "risks[\($n)] is not an object" else
          (if (.id | blank) then "risks[\($n)]" else (.id | tostring) end) as $rid
          | (
              (if (.id | blank) then "\($rid) has no id"
                elif (.id | type) != "string" or (.id | test("^RISK-[0-9]+$") | not)
                then "\($rid): id is not of the form RISK-N (RISK- and a number)"
                else empty end),
              (("title", "statement", "owner", "review") as $k
                | select(.[$k] | blank or type != "string")
                | "\($rid) has no \($k)"),
              (("likelihood", "impact", "residual_likelihood", "residual_impact") as $k
                | .[$k] as $v | select(scale | index([$v]) | not)
                | "\($rid) \($k) is \($v | tojson); use one of \(scale | join(", "))"),
              (.response as $v
                | select(["accept", "mitigate", "transfer", "avoid"] | index([$v]) | not)
                | "\($rid) response is \($v | tojson); use accept, mitigate, transfer or avoid"),
              (.status as $v
                | select(["open", "closed"] | index([$v]) | not)
                | "\($rid) status is \($v | tojson); use open or closed"),
              (if (.controls | type) != "array"
                then "\($rid) controls is not an array; use [] when nothing reduces the risk"
                else (
                  (.controls[] | . as $c | select($ids | index([$c]) | not)
                    | "\($rid) names unknown control \($c | tojson)"),
                  # A deleted requirement keeps its id, so it is not "unknown",
                  # but it no longer reduces anything. A closed risk may keep
                  # it: the entry is history.
                  (select(.status != "closed") | .controls[] | . as $c
                    | select($deleted | index([$c]))
                    | "\($rid) names control \($c | tojson), a deleted requirement; replace or remove the control, or close the risk")
                ) end),
              (if .references == null or (.references | type) == "array" then empty
                else "\($rid) references is not an array; use a list of memoranda, issues or advisories" end),
              (if .response == "accept"
                  and ((.references | strs | map(select(test("DM-[0-9]{4}-[0-9]{3}"))) | length) == 0)
                then "\($rid) is accepted but cites no decision memorandum (DM-YYYY-NNN) in references"
                else empty end),
              (if .status == "closed" and ((.references | strs | length) == 0)
                then "\($rid) is closed with no reference to what closed it"
                else empty end)
            )
          end)
    )' "$reg")"

# Every decision memorandum a risk cites has to be a file: at the path the
# reference gives (relative to the working directory), or, when the reference
# is the bare id, beside the register.
cited="$(jq -r '
  .risks[] | objects
  | (if (.id | type) == "string" and (.id | test("^\\s*$") | not) then .id else "a risk" end) as $rid
  | (if (.references | type) == "array" then .references[] else empty end)
  | strings | select(test("DM-[0-9]{4}-[0-9]{3}"))
  | gsub("[\t\r\n]"; " ") as $ref
  | ($ref | [scan("DM-[0-9]{4}-[0-9]{3}")] | unique[]) as $dm
  | ($ref | [scan("[^ ]*" + $dm + "\\.md")] | first // "") as $path
  | [$rid, $dm, $path] | @tsv' "$reg" 2>/dev/null || true)"
reg_dir="$(dirname "$reg")"
while IFS="$(printf '\t')" read -r rid dm path; do
  [ -n "$dm" ] || continue
  if [ -n "$path" ]; then
    [ -f "$path" ] && continue
    missing="$rid cites $dm, but there is no file $path"
  else
    [ -f "$reg_dir/$dm.md" ] && continue
    missing="$rid cites $dm, but there is no file $reg_dir/$dm.md"
  fi
  if [ -n "$defects" ]; then defects="$defects
$missing"; else defects="$missing"; fi
done <<EOF
$cited
EOF

if [ -n "$defects" ]; then
  printf '%s\n' "$defects" >&2
  echo "risk.sh: $(printf '%s\n' "$defects" | grep -c .) defect(s) in $reg; $out not written." >&2
  exit 1
fi

jq -r --slurpfile r "$req" --arg reg "$reg" --arg req "$req" '
  # A literal | ends a Markdown table cell; a newline ends the row.
  def cell: (. // "") | tostring | gsub("[\r\n]+"; " ") | gsub("\\|"; "\\|");
  def text: (. // "") | tostring;
  [$r[0].categories[]?.requirements[]? | select(.status == "open") | .id] as $open
  | [$r[0].categories[]?.requirements[]? | select(.status == "deleted") | .id] as $deleted
  | def control: if . as $c | $open | index([$c]) then "\(.) (open)"
      elif . as $c | $deleted | index([$c]) then "\(.) (deleted)" else . end;
  "# \(.document_id): \(.title | text)",
  "",
  "Generated by `scripts/risk.sh` from `\($reg)` version \(.version | text), with",
  "controls checked against `\($req)`. Do not edit by hand;",
  "`scripts/risk.sh --check` fails if this file does not match a fresh run.",
  "",
  (if .method then (.method | text), "" else empty end),
  (if .scale then "Scale: \(.scale | text).", "" else empty end),
  "Every control is a requirement id that exists in the requirements document.",
  "A control marked (open) is a requirement that is not yet met, so it is not",
  "yet reducing the risk.",
  "",
  "## Register",
  "",
  "| Id | Risk | Likelihood | Impact | Controls | Residual | Response | Owner | Status |",
  "|---|---|---|---|---|---|---|---|---|",
  (.risks[]
    | "| \(.id | cell) | **\(.title | cell)** | \(.likelihood) | \(.impact) | \(if (.controls | length) == 0 then "none" else (.controls | map(control | cell) | join(", ")) end) | \(.residual_likelihood) / \(.residual_impact) | \(.response) | \(.owner | cell) | \(.status) |"),
  "",
  "## Detail",
  "",
  (.risks[]
    | "### \(.id | text): \(.title | text)",
      "",
      "**Statement.** \(.statement | text)",
      "",
      (if .source then "**Source.** \(.source | text)", "" else empty end),
      (if .control_note then "**Controls.** \(.control_note | text)", "" else empty end),
      "**Review.** \(.review | text)",
      "",
      "**References.** \(if ((.references // []) | length) == 0 then "none" else (.references | map(text) | join(", ")) end)",
      ""),
  "## Summary",
  "",
  "| | Count |",
  "|---|---|",
  "| Risks | \(.risks | length) |",
  "| Open | \([.risks[] | select(.status == "open")] | length) |",
  "| Closed | \([.risks[] | select(.status == "closed")] | length) |",
  "| Accepted (response = accept) | \([.risks[] | select(.response == "accept")] | length) |",
  "| Open with no control in effect | \([.risks[] | select(.status == "open") | select([.controls[] | select(. as $c | $open | index([$c]) | not)] | length == 0)] | length) |"
' "$reg" >"$tmp"

n="$(jq '.risks | length' "$reg")"
if [ "$check" -eq 1 ]; then
  if [ ! -f "$out" ]; then
    echo "risk.sh: $out does not exist. Run scripts/risk.sh $reg $req and commit the result." >&2
    exit 1
  elif cmp -s "$tmp" "$out"; then
    echo "$out is up to date."
  else
    diff -u "$out" "$tmp" | head -40 >&2 || true
    echo "risk.sh: $out is stale. Run scripts/risk.sh $reg $req and commit the result." >&2
    exit 1
  fi
else
  cat "$tmp" >"$out"
  echo "Wrote $out: $n risk(s)."
fi
