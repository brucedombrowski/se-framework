#!/usr/bin/env bash
# Extract a GGUF model file + provenance record from an Ollama blob store.
#
# WHY THIS EXISTS
#   Ollama stores model weights as raw GGUF in blobs/sha256-<digest>, addressed by
#   a manifest. llama.cpp consumes GGUF directly. So a machine that already ran
#   `ollama pull` is already holding everything llama.cpp needs — no re-download,
#   no network event, which matters when the destination is an airgapped node.
#
#   This is the migration bridge for issue #2 (Ollama -> llama.cpp) and the
#   payload builder for the case-study bootstrap USB.
#
# WHAT IT EMITS
#   <out>/<name>.gguf              the weights, byte-identical to the blob
#   <out>/<name>.provenance.json   digest, size, source manifest, chat template,
#                                  license excerpt, and the verified SHA-256
#
#   The provenance record is the point: Verification needs evidence that the model on
#   the airgapped node is the model that was pulled, and `ollama pull` leaves no
#   auditable artifact of its own.
#
# RISK — Ollama's on-disk layout is internal and undocumented
#   case-studies/windows-laptop-dev-stack/PHASE-0-WINDOWS-BOOTSTRAP.md logs this
#   as an open Phase 0 validation item: the manifest/blob layout this script
#   reads may change without notice. The script is therefore read-only and fails
#   loudly rather than silently — missing manifest, missing blob, non-GGUF magic,
#   and checksum mismatch each abort with a message.
#
#   Fallback if the layout changes: fetch the GGUF directly from its upstream
#   source and skip this script. Only the `source` block of the provenance record
#   is Ollama-specific; the checksum evidence Verification needs does not depend on it.
#
# LIMIT: only models from Ollama's default registry are found
#   The manifest is looked for under manifests/registry.ollama.ai/ and nowhere
#   else. A model pulled from another registry (hf.co/<user>/<repo>, a private
#   registry) is reported as "no manifest" although `ollama list` shows it, and
#   the "available:" list in that message is only tidy for names under
#   library/. A tag that holds a "/" is not supported. For such a model, fetch
#   the GGUF from its upstream source instead (the fallback above).
#
# USAGE
#   ./scripts/extract-gguf-from-ollama.sh <model[:tag]> [outdir]
#   ./scripts/extract-gguf-from-ollama.sh llama3.1:8b ./payload
#   OLLAMA_MODELS=/path/to/models ./scripts/extract-gguf-from-ollama.sh qwen2.5-coder:14b
#
# Requires: bash 3.2+, python3 3.6+ (standard library only).
# Exit: 0 extracted and verified, 1 anything else.

set -euo pipefail

MODEL="${1:?usage: $0 <model[:tag]> [outdir]}"
OUTDIR="${2:-./payload}"
STORE="${OLLAMA_MODELS:-$HOME/.ollama/models}"
REG="$STORE/manifests/registry.ollama.ai"

NAME="${MODEL%%:*}"
TAG="${MODEL##*:}"
[ "$TAG" = "$MODEL" ] && TAG="latest"

# Ollama namespaces unqualified names under library/ on its default registry.
case "$NAME" in
  */*) NS="" ;;
  *)   NS="library/" ;;
esac
MANIFEST="$REG/$NS$NAME/$TAG"

[ -f "$MANIFEST" ] || {
  echo "error: no manifest at $MANIFEST" >&2
  echo "available:" >&2
  find "$STORE/manifests" -type f 2>/dev/null \
    | sed -e "s|$REG/library/||" -e 's|/|:|' -e 's/^/  /' >&2
  exit 1
}

# Layers are keyed by the last segment of their mediaType — "model" is the
# weights, "template" the chat template, "license" the terms. Both this lookup
# and the provenance emitter below use that same keying.
read -r DIGEST HUMAN_SIZE < <(python3 -c '
import json, sys
layers = {l["mediaType"].rsplit(".", 1)[-1]: l for l in json.load(open(sys.argv[1]))["layers"]}
try:
    m = layers["model"]
except KeyError:
    sys.exit("error: no model layer in manifest")
size = m["size"] / 1024 ** 3
print(m["digest"].replace("sha256:", ""), f"{size:.1f}G")
' "$MANIFEST")

# hashlib, not shasum: shasum is Perl with no hardware SHA and measures 14.2s on a
# 4.6 GB blob where hashlib takes 2.2s. python3 is already required by this script,
# so this costs no new dependency. The file is read in blocks, not with
# hashlib.file_digest, which needs Python 3.11: the python3 that ships with
# macOS (Command Line Tools) is 3.9.
sha256_file() {
  python3 -c 'import hashlib,sys
h = hashlib.sha256()
with open(sys.argv[1], "rb") as f:
    for block in iter(lambda: f.read(1 << 20), b""):
        h.update(block)
print(h.hexdigest())' "$1"
}

BLOB="$STORE/blobs/sha256-$DIGEST"
[ -f "$BLOB" ] || { echo "error: manifest references missing blob $BLOB" >&2; exit 1; }

# Refuse anything that isn't actually GGUF rather than shipping a broken payload.
[ "$(head -c 4 "$BLOB")" = "GGUF" ] || { echo "error: blob at $BLOB is not GGUF" >&2; exit 1; }

mkdir -p "$OUTDIR"
SAFE="${NAME//\//-}-${TAG}"
DEST="$OUTDIR/$SAFE.gguf"

echo "model     $MODEL"
echo "manifest  $MANIFEST"
echo "blob      sha256-$DIGEST ($HUMAN_SIZE)"
echo "dest      $DEST"
echo
# Verify the SOURCE first. Failing here costs one read; failing after the copy
# costs a multi-GB write we then have to delete — and on a bootstrap USB that is
# the slowest thing in the whole pipeline.
echo "verifying source sha256..."
ACTUAL=$(sha256_file "$BLOB")
[ "$ACTUAL" = "$DIGEST" ] || { echo "error: blob corrupt in store — expected $DIGEST got $ACTUAL" >&2; exit 1; }
echo "source OK $ACTUAL"

# Copy-on-write clone where the filesystem supports it (APFS, btrfs, XFS): the
# bytes never move. Both flags degrade to a real copy on filesystems that cannot
# clone, which is the USB-destination case.
echo "copying..."
if   cp -c "$BLOB" "$DEST" 2>/dev/null; then :
elif cp --reflink=auto "$BLOB" "$DEST" 2>/dev/null; then :
else cp "$BLOB" "$DEST"; fi

# Re-verify the destination. A clone makes divergence impossible, but neither cp
# flag reports whether it actually cloned or silently fell back, so the payload
# gets checked either way — a bad USB write is a real failure mode.
echo "verifying destination sha256..."
COPIED=$(sha256_file "$DEST")
[ "$COPIED" = "$DIGEST" ] || { echo "error: copy mismatch! expected $DIGEST got $COPIED" >&2; rm -f "$DEST"; exit 1; }
echo "destination OK $COPIED"

# The license goes into the record because model licensing is a compliance input
# (case-studies/windows-laptop-dev-stack/PLAN.md 2.6), not a footnote.
python3 - "$MANIFEST" "$STORE" "$MODEL" "$DEST" "$ACTUAL" > "$OUTDIR/$SAFE.provenance.json" <<'PY'
import json, sys, os, datetime
manifest_path, store, model, dest, digest = sys.argv[1:6]
m = json.load(open(manifest_path))
layers = {l["mediaType"].rsplit(".", 1)[-1]: l for l in m["layers"]}
def blob_text(key, limit=400):
    l = layers.get(key)
    if not l:
        return None
    p = os.path.join(store, "blobs", "sha256-" + l["digest"].replace("sha256:", ""))
    try:
        t = open(p, encoding="utf-8", errors="replace").read()
    except OSError:
        return None
    return t if len(t) <= limit else t[:limit] + f"... [{len(t)} chars total]"
json.dump({
    "model": model,
    "extracted_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "gguf_file": os.path.basename(dest),
    "gguf_bytes": os.path.getsize(dest),
    "sha256": digest,
    "source": {
        "runtime": "ollama",
        "registry": "registry.ollama.ai",
        "manifest": manifest_path,
        "manifest_schema": m.get("schemaVersion"),
    },
    "chat_template": blob_text("template"),
    "license_excerpt": blob_text("license"),
    "note": ("GGUF extracted byte-identically from the Ollama blob store; sha256 "
             "verified against the manifest digest. Consumable by llama.cpp "
             "llama-server without conversion."),
}, sys.stdout, indent=2)
PY

echo
echo "wrote $OUTDIR/$SAFE.provenance.json"
echo
echo "next: llama-server -m $DEST -c 8192 --host 127.0.0.1 --port 8080"
