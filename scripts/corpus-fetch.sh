#!/usr/bin/env bash
# Fetch the pinned source files of a public-standards corpus and verify them.
#
# The corpus (templates/corpus/) commits fingerprints and diffs, not the
# standards themselves. Each corpus directory has a SOURCES.tsv naming every
# source file, the URL it was read from (pinned to a commit) and its SHA-256.
# This script downloads what is missing into DEST and checks every file
# against the recorded checksum, so a fingerprint is always recomputed from
# the same bytes it was first computed from.
#
# Usage:  scripts/corpus-fetch.sh CORPUS_DIR DEST
#   exit 0  every source is in DEST and matches its checksum
#   exit 1  a file does not match its checksum (it is removed)
#   exit 2  usage, or SOURCES.tsv is missing or malformed
#   exit 3  a file could not be downloaded (offline, or the URL is gone);
#           a copy already in DEST with the wrong checksum is removed
#
# Whatever the exit code, no file whose checksum does not match is left in
# DEST. Downloads are https only, and so is every redirect they follow.

set -uo pipefail

[ $# -eq 2 ] || { echo "usage: corpus-fetch.sh CORPUS_DIR DEST" >&2; exit 2; }
sources="$1/SOURCES.tsv"
dest="$2"
[ -f "$sources" ] || { echo "corpus-fetch: $sources not found" >&2; exit 2; }
mkdir -p "$dest" || exit 2

if command -v sha256sum >/dev/null 2>&1; then sha() { sha256sum "$1" | cut -d' ' -f1; }
elif command -v shasum >/dev/null 2>&1; then sha() { shasum -a 256 "$1" | cut -d' ' -f1; }
else echo "corpus-fetch: needs sha256sum or shasum" >&2; exit 2; fi

status=0
# "|| [ -n "$file" ]" keeps a last line that has no newline; without it the
# line is dropped and the file it names is neither fetched nor verified.
while IFS=$'\t' read -r file _document _revision url want _rest || [ -n "$file" ]; do
  # A CRLF line end is not part of the last field; checksums compare in lower case.
  file="${file%$'\r'}"; url="${url%$'\r'}"; want="${want%$'\r'}"
  want="$(printf '%s' "$want" | tr 'A-F' 'a-f')"
  case "$file" in ''|'#'*|file) continue ;; esac
  case "$file" in */*|.*|-*) echo "corpus-fetch: bad file name: $file" >&2; exit 2 ;; esac
  case "$url" in https://*) ;; *) echo "corpus-fetch: $file: URL is not https" >&2; exit 2 ;; esac
  case "$want" in
    *[!0-9a-f]*) want="" ;;
  esac
  [ ${#want} -eq 64 ] || { echo "corpus-fetch: $file: no SHA-256 recorded" >&2; exit 2; }
  target="$dest/$file"
  if [ ! -f "$target" ] || [ "$(sha "$target")" != "$want" ]; then
    # --proto-redir: -L follows redirects, and each one must be https too.
    if ! curl -sSfL --proto '=https' --proto-redir '=https' --retry 2 --max-time 300 -o "$target.part" "$url"; then
      rm -f "$target.part"
      echo "corpus-fetch: could not download $file" >&2
      if [ -f "$target" ]; then
        # It is here because its checksum is wrong, and it could not be replaced.
        rm -f "$target"
        echo "corpus-fetch: $file: removed the copy in DEST, whose SHA-256 is not the recorded one" >&2
      fi
      [ "$status" -eq 0 ] && status=3
      continue
    fi
    mv "$target.part" "$target"
  fi
  got="$(sha "$target")"
  if [ "$got" != "$want" ]; then
    echo "corpus-fetch: $file: SHA-256 is $got, SOURCES.tsv records $want" >&2
    rm -f "$target"
    status=1
  fi
done <"$sources"
exit "$status"
