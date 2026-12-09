#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INPUT=""
MODULE=""
OUTPUT=""
ALLOW_BOOTSTRAP=0

usage() {
  cat <<'EOF'
Build one unsigned Prosto Tok IPA locally.

Usage:
  tools/build_unsigned_ipa.sh --input TikTok.ipa --module ProstoTok-mod.zip --output ProstoTok.ipa [--allow-bootstrap]

The default mode refuses the current bootstrap-only runtime. Use --allow-bootstrap
only for internal packaging tests; it does not make the result a usable mod.
The script never signs the IPA or uploads TikTok's app binary to a public release.
EOF
}

while (($#)); do
  case "$1" in
    --input) INPUT="${2:?Missing value for --input}"; shift 2 ;;
    --module) MODULE="${2:?Missing value for --module}"; shift 2 ;;
    --output) OUTPUT="${2:?Missing value for --output}"; shift 2 ;;
    --allow-bootstrap) ALLOW_BOOTSTRAP=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ -z "$INPUT" || -z "$MODULE" || -z "$OUTPUT" ]]; then
  usage >&2
  exit 2
fi
for file in "$INPUT" "$MODULE" "$ROOT/tools/ipa_patcher.py"; do
  [[ -f "$file" ]] || { echo "File not found: $file" >&2; exit 2; }
done

python3 - "$MODULE" "$ALLOW_BOOTSTRAP" <<'PY'
import json, sys, zipfile
module, allow = sys.argv[1], sys.argv[2] == "1"
with zipfile.ZipFile(module) as archive:
    manifest = json.loads(archive.read("mod.json"))
    dylib = archive.read(manifest["dylib"])
marker = b"feature hooks are not enabled in this bootstrap build"
if marker in dylib and not allow:
    raise SystemExit(
        "Refusing release build: this module is bootstrap-only and has no enabled feature hooks. "
        "Use --allow-bootstrap for an internal packaging test only."
    )
print("Module manifest:", json.dumps(manifest, ensure_ascii=False))
PY

mkdir -p "$(dirname "$OUTPUT")"
python3 "$ROOT/tools/ipa_patcher.py" --input "$INPUT" --mod "$MODULE" --output "$OUTPUT"
python3 - "$OUTPUT" <<'PY'
import hashlib, os, sys
path = sys.argv[1]
digest = hashlib.sha256()
with open(path, "rb") as stream:
    for block in iter(lambda: stream.read(1024 * 1024), b""):
        digest.update(block)
print(f"\nUnsigned IPA ready: {os.path.abspath(path)}")
print(f"Size: {os.path.getsize(path):,} bytes")
print(f"SHA-256: {digest.hexdigest()}")
print("Signing: not performed. Sign locally with your own trusted sideloading tool.")
PY
