#!/usr/bin/env bash
# Generate a Software Version Description (SVD) for the commit at HEAD, laid
# out section for section as MIL-STD-498 Data Item Description DI-IPSC-81442.
#
# An SVD is written for a recipient, and releases outnumber installations: a
# site on 1.0 receiving 1.4 needs the changes from 1.0 to 1.4, including the
# 1.1 to 1.3 releases it never installed. "Changes installed" (section 3.3)
# therefore spans from the version THEY have, not from our last tag. Pass
# --from with the tag or commit the recipient has installed; the releases in
# between are listed as skipped and their changes are included. Or keep the
# site-to-installed-version record in a committed deployments.toml and pass
# --site with the site's name.
#
# deployments.toml is read as this subset of TOML and nothing more:
#
#     # comment
#     [sites]
#     north-depot = "v1.0.0"    # site = "tag or commit installed there"
#
#   - one [sites] table; each line in it is  name = "ref"
#   - name is a bare key: letters, digits, - and _
#   - ref is a double-quoted string on one line, with no \ escapes
#   - full-line and trailing # comments, blank lines, CRLF line ends
#   - other tables are skipped, so the file can carry more than this
#   Anything else inside [sites] (quoted or dotted keys, 'literal' strings,
#   inline tables, [sites.x] subtables, a site named twice) is an error, not
#   a guess.
#
# Everything in the document is read from the repository at the build commit:
# git history and tags, the committed tree, an optional CycloneDX SBOM, and
# the prose fragments under docs/svd/ (see templates/software-version-
# description.md). Nothing comes from the working tree or the clock, so the
# same commit and arguments always yield the same document. Because the
# document names its own commit, committing it would make it stale: it is a
# build output, written under build/svd/ by default.
#
# Usage:  scripts/svd.sh [--from REF | --site NAME] [--deployments FILE]
#                        [--name NAME] [--sections DIR] [--sbom FILE] [OUT.md]
#           --from REF      baseline for 3.3: the version the recipient has
#                           installed (default: our previous tag)
#           --site NAME     take that baseline from the site's entry in the
#                           deployments file; cannot be combined with --from
#           --deployments FILE  committed site-to-version record (default:
#                           deployments.toml)
#           --name NAME     software name (default: repository directory name)
#           --sections DIR  committed prose fragments (default: docs/svd)
#           --sbom FILE     committed CycloneDX JSON SBOM (default:
#                           sbom.cdx.json when the commit has one)
#         Run inside the repository to describe. DIR and FILE are paths
#         relative to the repository root, read from the commit.
# (end of usage)
#
# Exit:   0 written, 2 usage or an input that would give a wrong document
#         (unknown or non-ancestor baseline, shallow checkout, bad
#         deployments file, unreadable SBOM).
#         -h or --help prints this usage on stdout and exits 0.
#
# Requires: bash 3.2+, git, sha256sum or shasum; jq only when an SBOM is used.

set -euo pipefail

die() { echo "svd.sh: $1" >&2; exit 2; }
# --help prints the usage on stdout and exits 0. A usage error prints it on
# stderr and exits 2.
print_usage() { sed -n '/^# Usage:/,/^# (end of usage)/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'; }
usage() { print_usage >&2; exit 2; }

from=""; site=""; deployments=""; name=""; sections="docs/svd"; sbom=""; out=""
while [ $# -gt 0 ]; do
  case "$1" in
    --from|--site|--deployments|--name|--sections|--sbom)
      [ $# -ge 2 ] || die "$1 needs a value"
      case "$1" in
        --from) from="$2" ;;
        --site) site="$2" ;;
        --deployments) deployments="$2" ;;
        --name) name="$2" ;;
        --sections) sections="${2%/}" ;;
        --sbom) sbom="$2" ;;
      esac
      shift 2 ;;
    -h|--help) print_usage; exit 0 ;;
    -*) die "unknown option: $1" ;;
    *) [ -z "$out" ] || usage; out="$1"; shift ;;
  esac
done

if [ -n "$site" ]; then
  [ -z "$from" ] || die "--site and --from both set the baseline; pass one of them"
  case "$site" in
    *[!A-Za-z0-9_-]*) die "--site: '$site' is not a site name (letters, digits, - and _)" ;;
  esac
elif [ -n "$deployments" ]; then
  die "--deployments is only used with --site"
fi
deployments="${deployments:-deployments.toml}"

root="$(git rev-parse --show-toplevel 2>/dev/null)" || die "not inside a git repository"
commit="$(git rev-parse --verify --quiet 'HEAD^{commit}')" || die "the repository has no commits"

# A shallow checkout has no tags and a truncated history, so the baseline and
# the change list would be wrong without any error. CI release jobs need the
# full history (GitHub Actions: fetch-depth: 0).
if [ "$(git rev-parse --is-shallow-repository 2>/dev/null)" = "true" ]; then
  die "shallow checkout: tags and history are incomplete; fetch the full history first"
fi

if command -v sha256sum >/dev/null 2>&1; then
  sha() { sha256sum | cut -d' ' -f1; }
elif command -v shasum >/dev/null 2>&1; then
  sha() { shasum -a 256 | cut -d' ' -f1; }
else
  die "sha256sum or shasum is required"
fi

in_commit() { git cat-file -e "$commit:$1" 2>/dev/null; }
# check_ref <source> <ref>: every ref that did not come from git itself goes
# through here before it reaches a git command. A value that starts with "-"
# is refused by name: git would read it as an option, and no tag, branch or
# commit id can start with one. The check is on the text, so it does not
# depend on the installed git knowing --end-of-options.
check_ref() {
  case "$2" in
    -*) die "$1: '$2' starts with '-', so it is an option, not a tag or commit" ;;
  esac
  git rev-parse --verify --quiet "$2^{commit}" >/dev/null \
    || die "$1: '$2' is not a known tag or commit"
}
# A literal | ends a Markdown table cell, and a newline ends the row.
cell() { printf '%s' "$1" | tr '\n' ' ' | sed 's/|/\\|/g'; }
# A path as a code span. A backtick in the path would end a single-backtick
# span early, so such a path gets a double-backtick span, as in ver.sh.
code() {
  case "$1" in
    *'`'*) printf '`` %s ``' "$(cell "$1")" ;;
    *)     printf '`%s`' "$(cell "$1")" ;;
  esac
}

[ -n "$name" ] || name="$(basename "$root")"
short="$(git rev-parse --short=12 "$commit")"
commit_date="$(git log -1 --format=%cd --date=short "$commit")"
tag="$(git describe --tags --exact-match "$commit" 2>/dev/null || true)"
head_tags="$(git tag --points-at "$commit")"

if [ -n "$tag" ]; then
  version="$tag"
  release_id="$tag"
else
  version="$(git describe --tags --always --abbrev=12 "$commit")"
  release_id="$version (development build, not a tagged release)"
fi

# --site: look the installed version up in the deployments file. Like every
# other input it is read from the build commit, not the working tree. The awk
# program accepts only the subset described at the top of this file and
# answers with one line: "ok <ref>", "unknown <site names>" or "error <why>".
from_opt="--from"; from_label="installed at the recipient"; site_slug=""
if [ -n "$site" ]; then
  if ! in_commit "$deployments"; then
    if [ -e "$root/$deployments" ]; then
      die "--site: '$deployments' exists but is not committed; the SVD reads it from the build commit"
    fi
    die "--site: '$deployments' is not in the commit (see --deployments)"
  fi
  answer="$(git show "$commit:$deployments" | awk -v site="$site" '
    function fail(why) { if (!failed) print "error line " NR ": " why; failed = 1 }
    { sub(/\r$/, "") }
    /^[ \t]*(#.*)?$/ { next }
    /^[ \t]*\[/ {
      line = $0; sub(/^[ \t]*/, "", line); sub(/[ \t]*(#.*)?$/, "", line)
      if (line == "[sites]") {
        if (seen_table) fail("[sites] appears twice")
        seen_table = 1; in_sites = 1
      } else if (line ~ /^\[+[ \t]*sites[] \t.]/) {
        fail("only a plain [sites] table is supported, not " line)
      } else {
        in_sites = 0
      }
      next
    }
    !in_sites { next }
    !/^[ \t]*[A-Za-z0-9_-]+[ \t]*=[ \t]*"[^"\\]*"[ \t]*(#.*)?$/ {
      fail("expected  name = \"ref\"  (bare key, double-quoted value)"); next
    }
    {
      key = $0; sub(/^[ \t]*/, "", key); sub(/[ \t]*=.*$/, "", key)
      val = $0; sub(/^[^"]*"/, "", val); sub(/".*$/, "", val)
      if (key in refs) fail("site " key " is listed twice")
      if (val == "") fail("site " key " has an empty installed version")
      refs[key] = val; names = names " " key
    }
    END {
      if (failed) exit
      if (site in refs) print "ok " refs[site]
      else if (!seen_table) print "notable"
      else print "unknown" names
    }')"
  case "$answer" in
    "ok "*) from="${answer#ok }" ;;
    "error "*) die "$deployments: ${answer#error }" ;;
    notable) die "--site: $deployments has no [sites] table" ;;
    unknown) die "--site: no site '$site' in $deployments; its [sites] table is empty" ;;
    "unknown "*) die "--site: no site '$site' in $deployments; it lists: ${answer#unknown }" ;;
    *) die "$deployments could not be read" ;;
  esac
  from_opt="--site $site: installed version"
  from_label="installed at site $site, per \`$deployments\`"
  site_slug="$site-"
fi

# A tag such as release/2 would put the default output in a subdirectory of
# build/svd/, where a release job that uploads build/svd/*.md does not look.
version_slug="$(printf '%s' "$version" | tr '/' '-')"

# Baseline for section 3.3. A mistyped --from must fail here: a ref that
# resolves but is not an ancestor still gives a plausible, wrong document.
# The same holds for a version recorded against a site.
if [ -n "$from" ]; then
  check_ref "$from_opt" "$from"
  git merge-base --is-ancestor "$from" "$commit" \
    || die "$from_opt: '$from' is not an ancestor of HEAD"
  baseline="$from"
  baseline_label="$from ($from_label)"
  from_slug="$(printf '%s' "$from" | tr -c 'A-Za-z0-9.' '-')"
  default_out="$root/build/svd/SVD-$site_slug$from_slug-to-$version_slug-$short.md"
else
  baseline="$(git describe --tags --abbrev=0 "$commit^" 2>/dev/null || true)"
  baseline_label="$baseline (our previous release)"
  default_out="$root/build/svd/SVD-$version_slug-$short.md"
fi
out="${out:-$default_out}"

if [ -n "$sbom" ]; then
  in_commit "$sbom" || die "--sbom: '$sbom' is not in the commit"
elif in_commit "sbom.cdx.json"; then
  sbom="sbom.cdx.json"
fi
if [ -n "$sbom" ]; then
  command -v jq >/dev/null 2>&1 || die "jq is required to read the SBOM ($sbom)"
  git show "$commit:$sbom" | jq -e '.components | type == "array"' >/dev/null 2>&1 \
    || die "$sbom is not a CycloneDX JSON document with a components list"
  components="$(git show "$commit:$sbom" | jq '.components | length')"
fi

# fragment <file> <section>: committed prose for a section no tool can derive.
# A missing fragment is reported as missing, never as "None": absence of a
# record is not a record of absence.
fragment() {
  if in_commit "$sections/$1"; then
    git show "$commit:$sections/$1"
  else
    echo "Not recorded: \`$sections/$1\` does not exist at the build commit."
  fi
}

if ! git diff --quiet || ! git diff --cached --quiet; then
  echo "svd.sh: note: uncommitted changes are present; the SVD describes commit $short, not the working tree" >&2
fi

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

{
echo "# Software Version Description"
echo
echo "**$name**, version $release_id"
echo
echo "| | |"
echo "|---|---|"
echo "| Document type | Software Version Description (SVD), per MIL-STD-498 DI-IPSC-81442 |"
echo "| Software | $(cell "$name") |"
echo "| Version | $release_id |"
echo "| Build identifier | commit \`$commit\` |"
echo "| Build date | $commit_date |"
if [ -n "$baseline" ]; then
  echo "| Baseline for section 3.3 | $baseline_label |"
else
  echo "| Baseline for section 3.3 | none: first release |"
fi
echo "| Generated by | \`scripts/svd.sh\` from the repository at that commit |"
echo
echo "## 1. Scope"
echo
echo "### 1.1 Identification"
echo
echo "This document applies to **$name** version **$release_id**, identified by"
echo "git commit \`$commit\`."
echo
echo "### 1.2 System overview"
echo
fragment overview.md
echo
echo "### 1.3 Document overview"
echo
echo "This SVD identifies and describes the software version named in 1.1. Section 3"
echo "lists the materials released, the files that make up the software, the changes"
echo "since the baseline version, adaptation data, installation instructions and known"
echo "problems. It is generated from the repository and is reproducible from the"
echo "commit identified in 1.1."
echo
echo "## 2. Referenced documents"
echo
echo "| Document | Location |"
echo "|---|---|"
echo "| MIL-STD-498, Software Development and Documentation | US Department of Defense, 1994. Cancelled 1998 (superseded by IEEE/EIA 12207); cited as an open reference |"
echo "| DI-IPSC-81442, Software Version Description | Data Item Description under MIL-STD-498 |"
if [ -n "$sbom" ]; then
  echo "| Software Bill of Materials for this version | $(code "$sbom") in the repository at the build commit |"
fi
echo
echo "## 3. Version description"
echo
echo "### 3.1 Inventory of materials released"
echo
echo "| Material | Description |"
echo "|---|---|"
echo "| Source | The repository at commit \`$short\`, as a git tag or archive |"
if [ -n "$sbom" ]; then
  echo "| $(code "$sbom") | Software Bill of Materials, $components components, SHA-256 \`$(git show "$commit:$sbom" | sha)\` |"
fi
echo "| Software Version Description | This document |"
echo
fragment materials.md
echo
echo "### 3.2 Inventory of software contents"
echo
echo "#### 3.2.1 Files"
echo
echo "Every file in the tree of the build commit, with the SHA-256 checksum of its"
echo "committed content."
echo
echo "| File | SHA-256 |"
echo "|---|---|"
git ls-tree -r -z --full-tree "$commit" | while IFS= read -r -d '' entry; do
  meta="${entry%%$'\t'*}"
  path="${entry#*$'\t'}"
  # shellcheck disable=SC2086
  set -- $meta
  if [ "$2" = "blob" ]; then
    printf '| %s | `%s` |\n' "$(code "$path")" "$(git cat-file blob "$3" | sha)"
  else
    printf '| %s | submodule at commit `%s` |\n' "$(code "$path")" "$3"
  fi
done
echo
echo "#### 3.2.2 Third-party components"
echo
if [ -n "$sbom" ]; then
  echo "$components components, from \`$sbom\` at the build commit, which is the complete"
  echo "record. Summary by name and version:"
  echo
  echo "| Component | Version | Licence |"
  echo "|---|---|---|"
  git show "$commit:$sbom" | jq -r '
    .components[]
    | [.name, (.version // ""), (.licenses[0].expression // .licenses[0].license.id // .licenses[0].license.name // "see SBOM")]
    | map(tostring | gsub("\\|"; "\\|") | gsub("[\r\n]+"; " "))
    | "| " + join(" | ") + " |"'
else
  echo "Not recorded: the build commit has no SBOM (\`sbom.cdx.json\`, or pass \`--sbom\`)."
fi
echo
echo "### 3.3 Changes installed"
echo
if [ -n "$baseline" ]; then
  echo "This section spans from **$baseline_label** to the version described"
  echo "in 1.1. Everything listed here is new to a recipient on $baseline."
  skipped=""
  for t in $(git tag --merged "$commit" --no-merged "$baseline" --sort=version:refname); do
    printf '%s\n' "$head_tags" | grep -qxF -- "$t" || skipped="$skipped $t"
  done
  if [ -n "$skipped" ]; then
    echo
    echo "Releases made between the two that were **not** installed at the"
    echo "recipient, whose changes are therefore included below:"
    echo
    echo "| Skipped release | Date |"
    echo "|---|---|"
    for t in $skipped; do
      echo "| $t | $(git log -1 --format=%cd --date=short "$t^{commit}") |"
    done
  fi
  range="$baseline..$commit"
else
  echo "No previous tagged release exists. All changes since the start of the"
  echo "repository:"
  range="$commit"
fi
echo
if [ -n "$(git rev-list -n 1 "$range")" ]; then
  echo "| Commit | Date | Change |"
  echo "|---|---|---|"
  git log "$range" --abbrev=12 --date=short --format='%h%x09%cd%x09%s' \
    | while IFS=$'\t' read -r h d s; do
        echo "| \`$h\` | $d | $(cell "$s") |"
      done
else
  echo "None: the baseline is the build commit."
fi
echo
echo "### 3.4 Adaptation data"
echo
fragment adaptation.md
echo
echo "### 3.5 Related documents"
echo
fragment related.md
echo
echo "### 3.6 Installation instructions"
echo
fragment installation.md
echo
echo "### 3.7 Possible problems and known errors"
echo
fragment known-problems.md
echo
echo "## 4. Notes"
echo
fragment notes.md
echo
echo "---"
echo
echo "Generated from commit \`$commit\` ($commit_date) by \`scripts/svd.sh\`."
} >"$tmp"

mkdir -p "$(dirname "$out")"
cp "$tmp" "$out"
echo "Wrote $out"
