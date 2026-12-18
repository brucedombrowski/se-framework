#!/usr/bin/env bash
# Assemble the public Pages site in _site/ from site/include.txt.
#
# Publishes exactly the files the include list names and nothing else. The
# Pages workflow runs this same script, so a local build is the deployed
# build:
#
#   scripts/build-site.sh && (cd _site && python3 -m http.server)
#
# Usage: scripts/build-site.sh [output-dir]     (default: _site)
#
# The output directory is deleted and rebuilt on every run. The script
# refuses an output directory that is the repository, holds it, or is the
# file-system root, because deleting that would delete the source. Inside
# the repository it refuses every directory but _site, for the same reason.
# A directory outside the repository is deleted as given: name one that is
# the build's own.
#
# Exit: 0 built, 1 anything else (bad include list, refused output directory).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd -P)"
list="$root/site/include.txt"
out="${1:-$root/_site}"

case "$out" in
  -*) echo "build-site: output directory '$out' starts with '-'; write ./$out" >&2; exit 1 ;;
esac
if [ ! -f "$list" ]; then
  echo "build-site: include list not found: $list" >&2
  exit 1
fi
# Where the output directory really is, whether or not it exists yet.
if [ -d "$out" ]; then
  out_real="$(cd "$out" && pwd -P)"
else
  out_parent="$(dirname "$out")"
  if [ ! -d "$out_parent" ]; then
    echo "build-site: no such directory: $out_parent" >&2
    exit 1
  fi
  out_real="$(cd "$out_parent" && pwd -P)/$(basename "$out")"
fi
case "$root/" in
  "${out_real%/}/"*)
    echo "build-site: refusing to delete '$out': it is or holds the repository ($root)" >&2
    exit 1 ;;
esac
# Inside the repository only _site is the script's to delete: any other
# directory there is source (docs, scripts, ...).
case "${out_real%/}/" in
  "$root/_site/") ;;
  "$root/"*)
    echo "build-site: refusing to delete '$out': inside the repository the only output directory is _site" >&2
    exit 1 ;;
esac

rm -rf "$out"
mkdir -p "$out"

count=0
# "|| [ -n "$src" ]" keeps a last line that has no newline; without it the
# line is dropped and the file it names is silently not published.
while read -r src dest extra || [ -n "$src" ]; do
  # A CRLF line end is not part of the last path on the line.
  src="${src%$'\r'}"; dest="${dest%$'\r'}"; extra="${extra%$'\r'}"
  case "$src" in ''|'#'*) continue ;; esac
  if [ -z "${dest:-}" ] || [ -n "${extra:-}" ]; then
    echo "build-site: malformed line (want '<source> <dest>'): $src ${dest:-} ${extra:-}" >&2
    exit 1
  fi
  # Both sides stay inside their trees: no absolute paths, no '..' segments.
  for p in "$src" "$dest"; do
    case "/$p/" in
      //*|*/../*) echo "build-site: path must be relative with no '..': $p" >&2; exit 1 ;;
    esac
  done
  if [ ! -f "$root/$src" ] || [ -L "$root/$src" ]; then
    echo "build-site: not a regular file: $src" >&2
    exit 1
  fi
  # A symlinked directory on the way to the file would publish something
  # from outside the tree that was reviewed.
  src_dir="$(cd "$(dirname "$root/$src")" && pwd -P)"
  case "$src_dir/" in
    "$root/"*) ;;
    *) echo "build-site: source is reached through a symlink out of the repository: $src" >&2; exit 1 ;;
  esac
  if [ "$src_dir" != "$(dirname "$root/$src")" ]; then
    echo "build-site: source path goes through a symlink: $src" >&2
    exit 1
  fi
  if [ -e "$out/$dest" ]; then
    echo "build-site: destination listed twice: $dest" >&2
    exit 1
  fi
  mkdir -p "$(dirname "$out/$dest")"
  cp "$root/$src" "$out/$dest"
  count=$((count + 1))
done < "$list"

if [ "$count" -eq 0 ]; then
  echo "build-site: include list is empty" >&2
  exit 1
fi

# The report of what is published, in the job log and on a local run.
echo "Published files ($count):"
(cd "$out" && find . -type f | sed 's|^\./||' | LC_ALL=C sort | sed 's|^|  |')
