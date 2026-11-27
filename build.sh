#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$ROOT_DIR/build"
MOD_DIR="$ROOT_DIR/module"
STAGE_DIR="$BUILD_DIR/module_stage"

mkdir -p "$BUILD_DIR"

echo "[1/3] Compiling static ARM64 binary (zygote_heap_scrub)..."
zig cc -target aarch64-linux-musl \
  -O2 -Wall -Wextra -static -s \
  "$ROOT_DIR/zygote_heap_scrub.c" \
  -o "$BUILD_DIR/zygote_heap_scrub"

echo "[2/3] Checking shell script syntax..."
for shf in "$MOD_DIR"/*.sh; do
  sh -n "$shf"
done

echo "[3/3] Packaging APatch/Magisk module zip..."
rm -rf "$STAGE_DIR" "$BUILD_DIR/zygote_heap_scrub_module.zip"
mkdir -p "$STAGE_DIR/bin"
cp "$MOD_DIR/module.prop" "$MOD_DIR/customize.sh" "$MOD_DIR/service.sh" "$MOD_DIR/action.sh" "$MOD_DIR/uninstall.sh" "$STAGE_DIR/"
cp "$BUILD_DIR/zygote_heap_scrub" "$STAGE_DIR/bin/zygote_heap_scrub"
chmod 0644 "$STAGE_DIR/module.prop" "$STAGE_DIR/customize.sh"
chmod 0755 "$STAGE_DIR/service.sh" "$STAGE_DIR/action.sh" "$STAGE_DIR/uninstall.sh" "$STAGE_DIR/bin/zygote_heap_scrub"

python3 - "$STAGE_DIR" "$BUILD_DIR/zygote_heap_scrub_module.zip" <<'PY'
import os, sys, zipfile
stage, out_zip = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out_zip, "w", zipfile.ZIP_DEFLATED) as zf:
    for root, _, files in os.walk(stage):
        for fn in sorted(files):
            fp = os.path.join(root, fn)
            arc = os.path.relpath(fp, stage).replace("\\", "/")
            zi = zipfile.ZipInfo(arc)
            zi.external_attr = (0o755 if (fn.endswith(".sh") or fn == "zygote_heap_scrub") else 0o644) << 16
            with open(fp, "rb") as f:
                data = f.read()
                if fn.endswith((".sh", ".prop")):
                    data = data.replace(b"\r\n", b"\n")
            zf.writestr(zi, data, compress_type=zipfile.ZIP_DEFLATED)
PY

rm -rf "$STAGE_DIR"
if command -v sha256sum >/dev/null 2>&1; then
  (cd "$BUILD_DIR" && sha256sum zygote_heap_scrub zygote_heap_scrub_module.zip)
fi
echo "BUILD SUCCESS: $BUILD_DIR/zygote_heap_scrub_module.zip"
