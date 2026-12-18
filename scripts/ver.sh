#!/usr/bin/env bash
# Generate a verification matrix (VER-YYYY-NNN.md) from the evidence anchors
# in a requirements document (REQ-YYYY-NNN.json).
#
# Verification (phases/lifecycle/verification.md) requires that "file paths and line
# numbers are current, not stale" (the project's reading of NIST SP 800-53 SA-11). A hand-written
# matrix fails that on the next commit. Here the evidence location lives in
# the REQ document (phases/lifecycle/requirements.md, "Evidence Anchors"): each
# requirement either lists anchors (a file and a fixed string that must
# appear in it) or is marked "open" with a tracking issue. This script
# locates every anchor, records file:line, and exits 1 when an anchor is
# missing or a requirement has neither evidence nor an open status. An
# anchor that matches more than one line is ambiguous: the first match is
# used, a warning names it, and --check fails, so an anchor cannot drift
# onto the wrong line unnoticed. The
# output depends only on the REQ document and the files it points at, so it
# is reproducible; commit it and run --check in CI.
#
# Requirement IDs are permanent (phases/lifecycle/requirements.md, "Requirement IDs
# Are Permanent"). A requirement with status "deleted" needs no evidence and
# stays in the matrix as DELETED, with the baseline it was deleted in and
# the IDs that supersede it. The script exits 1 on a deletion record that is
# incomplete or points at a missing or deleted ID, and on an ID that appears
# twice. With --since it also compares against an earlier commit.
#
# priority and verification are enumerated (phases/lifecycle/requirements.md,
# "Output Format"). The script exits 1 on any other value, and on a
# requirement that is not deleted and lacks either.
#
# Usage:  scripts/ver.sh [--check] [--since REF] REQ.json [VER.md]
#           (no flag)    regenerate the matrix
#           --check      exit 1 if the committed matrix differs from a fresh run,
#                        or if any anchor matches more than one line
#           --since REF  also exit 1 if an ID in the REQ document at git
#                        commit REF is now absent, or was deleted and is live
#         VER.md defaults to VER-YYYY-NNN.md beside the REQ document.
#         Run from the repository root: anchor paths are relative to the
#         working directory, and the REQ path is printed as given.
#         Flags come before REQ.json. A path that starts with "-" is
#         written with a leading "./".
# (end of usage)
#
# Exit:   0 ok, 1 defect in the REQ document or its evidence, stale matrix
#         or ambiguous anchor under --check, 2 usage or unreadable input.
#         -h or --help prints this usage on stdout and exits 0.
#
# Requires: bash 3.2+, jq, grep. --since also requires git.

set -euo pipefail

# --help prints the usage on stdout and exits 0. A usage error prints it on
# stderr and exits 2.
print_usage() { sed -n '/^# Usage:/,/^# (end of usage)/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'; }
usage() { print_usage >&2; exit 2; }

check=0
since=""
while [ $# -gt 0 ]; do
  case "$1" in
    --check) check=1; shift ;;
    --since) [ $# -ge 2 ] || usage; since="$2"; shift 2 ;;
    -h|--help) print_usage; exit 0 ;;
    *) break ;;
  esac
done
{ [ $# -ge 1 ] && [ $# -le 2 ]; } || usage
# A flag after REQ.json would otherwise be taken as the output path:
# "ver.sh REQ.json --check" wrote a file named --check and exited 0.
for arg in "$@"; do
  case "$arg" in
    -*) echo "ver.sh: '$arg' is not a path here; flags come before REQ.json (write ./$arg for a file of that name)" >&2; exit 2 ;;
  esac
done
req="$1"
[ -f "$req" ] || { echo "ver.sh: no such file: $req" >&2; exit 2; }
command -v jq >/dev/null || { echo "ver.sh: jq is required" >&2; exit 2; }

# Shape of the input, checked once, so that a malformed document is exit 2
# with a message and not a jq error part-way through the matrix.
jq -e 'type == "object"' "$req" >/dev/null 2>&1 \
  || { echo "ver.sh: $req is not a JSON object" >&2; exit 2; }
jq -e '(.categories | type) == "array"
       and all(.categories[]; type == "object" and (.requirements | type) == "array")
       and all(.categories[].requirements[]; type == "object")' "$req" >/dev/null 2>&1 \
  || { echo "ver.sh: $req needs a categories array of objects, each with a requirements array of objects" >&2; exit 2; }
jq -e 'all(.categories[].requirements[];
           (.evidence == null) or ((.evidence | type) == "array" and all(.evidence[]; type == "object")))' "$req" >/dev/null 2>&1 \
  || { echo "ver.sh: $req: every evidence value must be a list of {\"file\", \"pattern\"} objects" >&2; exit 2; }

req_id="$(jq -r '.document_id // "" | tostring' "$req")"
req_ver="$(jq -r '.version // "" | tostring' "$req")"
[ -n "$req_id" ] || { echo "ver.sh: $req has no document_id" >&2; exit 2; }
# The document_id names the default output file, so it cannot hold a path.
case "$req_id" in
  */*) echo "ver.sh: $req: document_id '$req_id' contains '/'" >&2; exit 2 ;;
esac
ver_id="VER-${req_id#REQ-}"
out="${2:-$(dirname "$req")/$ver_id.md}"

tmp="$(mktemp)"
log="$(mktemp)"
trap 'rm -f "$tmp" "$log"' EXIT

# Table-cell helpers. A literal | ends a Markdown cell, and anchors such as
# 'TcpStream|UdpSocket' contain one; a backtick ends a code span.
cell() { printf '%s' "$1" | tr '\n' ' ' | sed 's/|/\\|/g'; }
code() {
  case "$1" in
    *'`'*) printf '`` %s ``' "$(cell "$1")" ;;
    *)     printf '`%s`' "$(cell "$1")" ;;
  esac
}
count() { grep -c "^$1 " "$log" || true; }

# Requirement IDs are never reused. Two entries with one ID is the form of
# reuse that the document shows by itself.
ids="$(jq -r '.categories[].requirements[].id // empty | tostring' "$req")"
deleted_ids="$(jq -r '.categories[].requirements[] | select(.status == "deleted") | .id // empty | tostring' "$req")"
listed() { printf '%s\n' "$1" | grep -qxF -- "$2"; }
printf '%s\n' "$ids" | sort | uniq -d | while IFS= read -r id; do
  echo "IDRULE $id: appears more than once in $req; an ID names one requirement" >>"$log"
done

# The other forms need history: an ID that was dropped or renumbered, and a
# deleted ID brought back for a new requirement.
if [ -n "$since" ]; then
  command -v git >/dev/null || { echo "ver.sh: --since requires git" >&2; exit 2; }
  req_dir="$(dirname "$req")"
  git -C "$req_dir" rev-parse --verify -q "$since^{commit}" >/dev/null \
    || { echo "ver.sh: --since: not a commit: $since" >&2; exit 2; }
  old="$(mktemp)"
  if git -C "$req_dir" show "$since:./$(basename "$req")" >"$old" 2>/dev/null; then
    old_ids="$(jq -r '.categories[].requirements[].id // empty | tostring' "$old" 2>/dev/null)" \
      || { rm -f "$old"; echo "ver.sh: --since: $req at $since is not a REQ document" >&2; exit 2; }
    old_deleted="$(jq -r '.categories[].requirements[] | select(.status == "deleted") | .id // empty | tostring' "$old")"
    while IFS= read -r id; do
      [ -n "$id" ] || continue
      if ! listed "$ids" "$id"; then
        echo "IDRULE $id: in $req at $since, now absent; a removed requirement keeps its ID with status deleted" >>"$log"
      elif listed "$old_deleted" "$id" && ! listed "$deleted_ids" "$id"; then
        echo "IDRULE $id: deleted at $since, now live; a deleted ID is never reused" >>"$log"
      fi
    done <<<"$old_ids"
  fi  # A REQ document that did not exist at REF has no history to compare.
  rm -f "$old"
fi

{
cat <<HEADER
# $ver_id: Verification matrix

Generated by \`scripts/ver.sh\` from \`$req\` version $req_ver.
Do not edit by hand; \`scripts/ver.sh --check\` fails if this file does not
match a fresh run.

Each requirement maps to the file and line where it is implemented. Method is
the verification method the requirement specifies. **PASS** means the
evidence anchor was found at that line. **OPEN** means the requirement is not
yet met and names the tracking issue. **DELETED** means the requirement was
removed from the baseline; its ID is kept and never reused.

Traceability chain: standard → requirement → file:line → method → this entry.

| Requirement | Standard | Evidence | File:Line | Method | Status |
|---|---|---|---|---|---|
HEADER

# The loop is the right-hand side of a pipe, so it runs in a subshell and
# its variables are lost. Outcomes go to a log file and are counted there.
jq -c '.categories[].requirements[]' "$req" | while IFS= read -r r; do
  id="$(jq -r '.id // "" | tostring' <<<"$r")"
  if [ -z "$id" ]; then
    # Nothing can trace to a requirement that has no ID.
    id="(no id)"
    echo "IDRULE (no id): a requirement has no id: $(jq -r '.text // "" | tostring' <<<"$r" | cut -c1-60)" >>"$log"
  fi
  id_cell="$(cell "$id")"
  std="$(cell "$(jq -r '[.standard, .section] | map(select(. != null and . != "")) | join(" ")' <<<"$r")")"
  method="$(cell "$(jq -r '.verification // "" | tostring' <<<"$r")")"

  status="$(jq -r '.status // ""' <<<"$r")"

  # priority and verification take one of three values each. A deleted
  # requirement may have lost them; a value it still carries is checked.
  priority="$(jq -c '.priority' <<<"$r")"
  verification="$(jq -c '.verification' <<<"$r")"
  case "$priority" in
    '"mandatory"'|'"recommended"'|'"optional"') ;;
    null|'""') [ "$status" = "deleted" ] || echo "FIELD $id: no priority; use mandatory, recommended or optional" >>"$log" ;;
    *) echo "FIELD $id: priority is $priority; use mandatory, recommended or optional" >>"$log" ;;
  esac
  case "$verification" in
    '"inspection"'|'"test"'|'"analysis"') ;;
    null|'""') [ "$status" = "deleted" ] || echo "FIELD $id: no verification; use inspection, test or analysis" >>"$log" ;;
    *) echo "FIELD $id: verification is $verification; use inspection, test or analysis" >>"$log" ;;
  esac

  if [ "$status" = "deleted" ]; then
    deleted_in="$(jq -r '.deleted_in // ""' <<<"$r")"
    note="$(jq -r '.note // ""' <<<"$r")"
    targets="$(jq -r '.superseded_by // [] | if type == "array" then .[] else . end' <<<"$r")"
    problem=""
    if [ -z "$deleted_in" ]; then
      problem="no deleted_in"
      echo "IDRULE $id: status is deleted but deleted_in is empty" >>"$log"
    fi
    if [ "$(jq '.evidence // [] | length' <<<"$r")" -gt 0 ]; then
      problem="deleted with evidence"
      echo "IDRULE $id: status is deleted but evidence is listed; a deleted requirement claims none" >>"$log"
    fi
    pointer="no successor"
    while IFS= read -r t; do
      [ -n "$t" ] || continue
      if [ "$pointer" = "no successor" ]; then pointer="superseded by $t"; else pointer="$pointer, $t"; fi
      if [ "$t" = "$id" ]; then
        problem="superseded by itself"
        echo "IDRULE $id: superseded_by names itself" >>"$log"
      elif ! listed "$ids" "$t"; then
        problem="successor $t not found"
        echo "IDRULE $id: superseded_by names $t, which is not in $req" >>"$log"
      elif listed "$deleted_ids" "$t"; then
        problem="successor $t is deleted"
        echo "IDRULE $id: superseded_by names $t, which is itself deleted; point at the live requirement" >>"$log"
      fi
    done <<<"$targets"
    if [ -n "$problem" ]; then
      printf '| %s | %s | %s | **%s** | %s | **FAIL** |\n' "$id_cell" "$std" "$(cell "$note")" "$(cell "$problem")" "$method"
    else
      printf '| %s | %s | %s | deleted in %s; %s | %s | DELETED |\n' "$id_cell" "$std" "$(cell "$note")" "$(cell "$deleted_in")" "$(cell "$pointer")" "$method"
      echo "DELETED $id" >>"$log"
    fi
    continue
  fi

  if [ "$status" = "open" ]; then
    tracking="$(jq -r '.tracking // ""' <<<"$r")"
    note="$(jq -r '.note // ""' <<<"$r")"
    if [ -z "$tracking" ]; then
      printf '| %s | %s | %s | **no tracking issue** | %s | **FAIL** |\n' "$id_cell" "$std" "$(cell "$note")" "$method"
      echo "UNTRACKED $id: status is open but tracking is empty" >>"$log"
    else
      printf '| %s | %s | %s | tracked in %s | %s | **OPEN** |\n' "$id_cell" "$std" "$(cell "$note")" "$(cell "$tracking")" "$method"
      echo "OPEN $id" >>"$log"
    fi
    continue
  fi

  n="$(jq '.evidence // [] | length' <<<"$r")"
  if [ "$n" -eq 0 ]; then
    printf '| %s | %s | | **no evidence** | %s | **FAIL** |\n' "$id_cell" "$std" "$method"
    echo "ORPHAN $id: no evidence anchors and not marked open" >>"$log"
    continue
  fi

  i=0
  while [ "$i" -lt "$n" ]; do
    file="$(jq -r ".evidence[$i].file // \"\"" <<<"$r")"
    pattern="$(jq -r ".evidence[$i].pattern // \"\"" <<<"$r")"
    line=""
    # grep -F reads a pattern that holds a newline as several patterns, any
    # one of which matches. An anchor is one line, so such a pattern is
    # never found.
    case "$pattern" in
      *$'\n'*) multiline=1 ;;
      *) multiline=0 ;;
    esac
    if [ -n "$file" ] && [ -n "$pattern" ] && [ "$multiline" -eq 0 ] && [ -f "$file" ]; then
      line="$(grep -n -F -m1 -- "$pattern" "$file" | cut -d: -f1 || true)"
    fi
    label="$id_cell"
    [ "$i" -gt 0 ] && label=""
    if [ -z "$line" ]; then
      printf '| %s | %s | %s | %s: **not found** | %s | **FAIL** |\n' "$label" "$std" "$(code "$pattern")" "$(code "$file")" "$method"
      if [ "$multiline" -eq 1 ]; then
        echo "MISSING $id: the pattern for $file spans more than one line; an anchor is one line" >>"$log"
      else
        echo "MISSING $id: '$pattern' not in $file" >>"$log"
      fi
    else
      printf '| %s | %s | %s | %s | %s | PASS |\n' "$label" "$std" "$(code "$pattern")" "$(code "$file:$line")" "$method"
      echo "PASS $id $file:$line" >>"$log"
      hits="$(grep -c -F -- "$pattern" "$file" || true)"
      if [ "$hits" -gt 1 ]; then
        echo "AMBIGUOUS $id: '$pattern' matches $hits lines in $file; first match (line $line) used" >>"$log"
      fi
    fi
    i=$((i + 1))
  done
done

cat <<FOOTER

## Summary

| Status | Count |
|---|---|
| Evidence anchors found | $(count PASS) |
| Open requirements | $(count OPEN) |
| Deleted requirements | $(count DELETED) |
| Missing evidence | $(count MISSING) |
| Requirements with no evidence and no open status | $(count ORPHAN) |
| Open requirements with no tracking issue | $(count UNTRACKED) |
| Reused IDs and incomplete deletion records | $(count IDRULE) |
| Priority or verification values off the list | $(count FIELD) |

Open requirements are defects against the baseline until closed; each names
its tracking issue. Deleted requirements keep their IDs so that an old trace
never points at a different requirement. Any non-zero count in the last five
rows means the matrix cannot be trusted and the generator exits non-zero.
FOOTER
} >"$tmp"

defects="$(grep -c -E '^(MISSING|ORPHAN|UNTRACKED|IDRULE|FIELD) ' "$log" || true)"
if [ "$defects" -gt 0 ]; then
  grep -E '^(MISSING|ORPHAN|UNTRACKED|IDRULE|FIELD) ' "$log" >&2
  echo "ver.sh: $defects defect(s). Fix $req or the code; $out not written." >&2
  exit 1
fi

# A non-unique anchor resolves to its first match, which may be the wrong
# line and can change when an unrelated edit adds an earlier match. Warn
# when generating; fail under --check so CI holds the line.
ambiguous="$(count AMBIGUOUS)"
if [ "$ambiguous" -gt 0 ]; then
  sed -n 's/^AMBIGUOUS /ver.sh: warning: /p' "$log" >&2
fi

if [ "$check" -eq 1 ]; then
  if [ "$ambiguous" -gt 0 ]; then
    echo "ver.sh: $ambiguous non-unique anchor(s). Make each pattern match exactly one line of its file." >&2
    exit 1
  elif [ ! -f "$out" ]; then
    echo "ver.sh: $out does not exist. Run scripts/ver.sh $req and commit the result." >&2
    exit 1
  elif cmp -s "$tmp" "$out"; then
    echo "$out is up to date."
  else
    diff -u "$out" "$tmp" | head -40 >&2 || true
    echo "ver.sh: $out is stale. Run scripts/ver.sh $req and commit the result." >&2
    exit 1
  fi
else
  cat "$tmp" >"$out"
  echo "Wrote $out: $(count PASS) anchor(s) found, $(count OPEN) open, $(count DELETED) deleted."
fi
