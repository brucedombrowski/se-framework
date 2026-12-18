#!/usr/bin/env bash
# Tests for scripts/extract-gguf-from-ollama.sh. Builds a synthetic Ollama
# model store in a temp directory (a few bytes that start with the GGUF
# magic, invented model names) and extracts from it. No model, no Ollama and
# no network are needed.
#
# Usage:  scripts/extract-gguf-test.sh        (exit 0 = all passed)
#
# Set PYTHON3_OLD to an older python3 (for example /usr/bin/python3 on macOS,
# which is 3.9) to run the extraction under it as well. On macOS that path is
# tried without being asked.

set -uo pipefail

tool="$(cd "$(dirname "$0")" && pwd)/extract-gguf-from-ollama.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work" || exit 2

fails=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fails=$((fails + 1)); }
# expect <description> <expected exit> <command...>; output kept in out.txt
expect() {
  local desc="$1" want="$2" got; shift 2
  "$@" >out.txt 2>&1; got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc"; else bad "$desc (exit $got, wanted $want)"; cat out.txt; fi
}
has()   { if grep -qF -- "$2" out.txt; then ok "$1"; else bad "$1 (missing: $2)"; cat out.txt; fi; }
lacks() { if grep -qF -- "$2" out.txt; then bad "$1 (unexpected: $2)"; else ok "$1"; fi; }
sum_of() { { sha256sum 2>/dev/null || shasum -a 256; } <"$1" | cut -d' ' -f1; }

# --- a synthetic store -------------------------------------------------------
store="$work/store with space/models"
lib="$store/manifests/registry.ollama.ai/library"
mkdir -p "$store/blobs" "$lib/tiny" "$lib/notgguf" "$lib/corrupt" "$lib/nomodel" "$lib/noblob" \
  "$store/manifests/registry.ollama.ai/someone/custom"
export OLLAMA_MODELS="$store"

# blob <file>: put a file into the store under its digest, and print the digest
blob() { local d; d="$(sum_of "$1")"; cp "$1" "$store/blobs/sha256-$d"; echo "$d"; }
# manifest <path> <model digest> [template digest] [license digest]
manifest() {
  {
    printf '{"schemaVersion": 2, "layers": ['
    printf '{"mediaType": "application/vnd.ollama.image.model", "digest": "sha256:%s", "size": 3221225472}' "$2"
    [ -n "${3:-}" ] && printf ', {"mediaType": "application/vnd.ollama.image.template", "digest": "sha256:%s", "size": 9}' "$3"
    [ -n "${4:-}" ] && printf ', {"mediaType": "application/vnd.ollama.image.license", "digest": "sha256:%s", "size": 9}' "$4"
    printf ']}'
  } >"$1"
}

printf 'GGUF synthetic weights, not a model' >weights.bin
printf '{{ .Prompt }}' >template.txt
python3 -c 'print("Synthetic licence text. " * 40, end="")' >license.txt
D_MODEL="$(blob weights.bin)"; D_TEMPLATE="$(blob template.txt)"; D_LICENSE="$(blob license.txt)"
manifest "$lib/tiny/latest" "$D_MODEL" "$D_TEMPLATE" "$D_LICENSE"
manifest "$lib/tiny/q4" "$D_MODEL"
manifest "$store/manifests/registry.ollama.ai/someone/custom/v1" "$D_MODEL"
printf 'ZIP! not weights' >other.bin
manifest "$lib/notgguf/latest" "$(blob other.bin)"
printf 'GGUF as first stored' >c.bin; D_C="$(blob c.bin)"; manifest "$lib/corrupt/latest" "$D_C"
printf 'GGUF bytes changed on disk' >"$store/blobs/sha256-$D_C"
manifest "$lib/noblob/latest" "0000000000000000000000000000000000000000000000000000000000000000"
printf '{"schemaVersion": 2, "layers": [{"mediaType": "application/vnd.ollama.image.template", "digest": "sha256:%s", "size": 9}]}' "$D_TEMPLATE" >"$lib/nomodel/latest"

# --- tests -------------------------------------------------------------------
echo "# extracts the weights and writes the provenance record"
out="$work/pay load"
expect "extracts an unqualified model with the default tag" 0 "$tool" tiny "$out"
if cmp -s weights.bin "$out/tiny-latest.gguf"; then ok "the .gguf is byte-identical to the blob"; else bad "the .gguf differs from the blob"; fi
has "reports the size in GiB" "(3.0G)"
has "prints the launch line" "next: llama-server -m $out/tiny-latest.gguf"
prov="$out/tiny-latest.provenance.json"
# field <jq-like key path as python expression>: one value of the record
field() { python3 -c 'import json, sys; print(eval("r" + sys.argv[2], {"r": json.load(open(sys.argv[1]))}))' "$prov" "$1"; }
if [ "$(field '["sha256"]')" = "$D_MODEL" ]; then ok "the record carries the verified SHA-256"; else bad "record sha256"; fi
if [ "$(field '["gguf_bytes"]')" = "$(wc -c <weights.bin | tr -d ' ')" ]; then ok "and the size in bytes"; else bad "record gguf_bytes"; fi
if [ "$(field '["gguf_file"]')" = "tiny-latest.gguf" ]; then ok "and the file name"; else bad "record gguf_file"; fi
if [ "$(field '["source"]["manifest"]')" = "$lib/tiny/latest" ]; then ok "and the source manifest"; else bad "record manifest"; fi
if [ "$(field '["chat_template"]')" = '{{ .Prompt }}' ]; then ok "and the chat template"; else bad "record chat_template"; fi
case "$(field '["license_excerpt"]')" in
  "Synthetic licence text. "*"... [960 chars total]") ok "and a licence excerpt cut at 400 characters, with the full length" ;;
  *) bad "record license_excerpt" ;;
esac

expect "extracts a model with a tag" 0 "$tool" tiny:q4 "$out"
if [ -f "$out/tiny-q4.gguf" ]; then ok "named <model>-<tag>.gguf"; else bad "no tiny-q4.gguf"; fi
prov="$out/tiny-q4.provenance.json"
if [ "$(field '["chat_template"]')" = "None" ] && [ "$(field '["license_excerpt"]')" = "None" ]; then
  ok "a manifest with no template or licence layer records null for both"
else bad "absent layers are not null"; fi
expect "extracts a namespaced model" 0 "$tool" someone/custom:v1 "$out"
if [ -f "$out/someone-custom-v1.gguf" ]; then ok "the slash in the name becomes a dash in the file name"; else bad "no someone-custom-v1.gguf"; fi
cd "$work/store with space" || exit 2
expect "the default output directory is ./payload" 0 "$tool" tiny
if [ -f payload/tiny-latest.gguf ]; then ok "and is created"; else bad "no ./payload"; fi
cd "$work" || exit 2

echo "# fails loudly, with exit 1"
expect "a model with no manifest" 1 "$tool" absent "$out"
has "says where it looked" "no manifest at $lib/absent/latest"
has "and lists what the store holds" "tiny:latest"
# J-11 of the 2026-11-22 script review: the limit is real, and the header states it.
mkdir -p "$store/manifests/hf.co/someone/elsewhere"
manifest "$store/manifests/hf.co/someone/elsewhere/latest" "$D_MODEL"
expect "a model from another registry is not found" 1 "$tool" hf.co/someone/elsewhere "$out"
has "it is looked for under the default registry only" "no manifest at $store/manifests/registry.ollama.ai/hf.co/someone/elsewhere/latest"
if [ -n "$(find "$out" -name '*elsewhere*' 2>/dev/null)" ]; then bad "a payload was written for it"; else ok "and nothing is written for it"; fi
sed -n '2,/^set -euo pipefail/p' "$tool" >out.txt
has "the header states the limit" "LIMIT: only models from Ollama's default registry are found"
has "names the directory it reads" "manifests/registry.ollama.ai/"
has "and says what to do instead" "fetch"
expect "a manifest with no model layer" 1 "$tool" nomodel "$out"
has "says so" "no model layer in manifest"
expect "a manifest whose blob is missing" 1 "$tool" noblob "$out"
has "says so" "missing blob"
expect "a blob that is not GGUF" 1 "$tool" notgguf "$out"
has "says so" "is not GGUF"
if [ -e "$out/notgguf-latest.gguf" ]; then bad "a non-GGUF payload was written"; else ok "and writes no payload"; fi
expect "a blob whose bytes no longer match its digest" 1 "$tool" corrupt "$out"
has "says the blob is corrupt" "blob corrupt in store"
if [ -e "$out/corrupt-latest.gguf" ]; then bad "a corrupt payload was written"; else ok "and writes no payload"; fi
expect "no arguments" 1 "$tool"
has "prints the usage" "usage:"
OLLAMA_MODELS="$work/nowhere" expect "a store that does not exist" 1 "$tool" tiny "$out"

echo "# runs under the python3 an unmodified Mac has"
old="${PYTHON3_OLD:-}"
if [ -z "$old" ] && [ "$(uname -s)" = Darwin ] && /usr/bin/python3 --version >/dev/null 2>&1; then old=/usr/bin/python3; fi
if [ -n "$old" ]; then
  mkdir -p oldbin && ln -s "$old" oldbin/python3
  PATH="$work/oldbin:$PATH" expect "extracts under $("$old" --version 2>&1)" 0 "$tool" tiny "$work/old"
  lacks "without an AttributeError" "AttributeError"
  if cmp -s weights.bin "$work/old/tiny-latest.gguf"; then ok "and the payload is byte-identical"; else bad "payload under the older python3"; fi
else
  echo "skip - no older python3 to try (set PYTHON3_OLD)"
fi
if grep -q 'file_digest(' "$tool"; then bad "the script calls hashlib.file_digest, which needs Python 3.11"; else ok "the script does not call hashlib.file_digest (Python 3.11+)"; fi

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
