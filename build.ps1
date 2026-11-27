$ErrorActionPreference = "Stop"

$RootDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$BuildDir = Join-Path $RootDir "build"
$ModDir = Join-Path $RootDir "module"
$BinOut = Join-Path $BuildDir "zygote_heap_scrub"
$ZipOut = Join-Path $BuildDir "zygote_heap_scrub_module.zip"

New-Item -ItemType Directory -Force -Path $BuildDir | Out-Null

Write-Host "[1/2] Compiling static ARM64 binary (zygote_heap_scrub)..."
zig cc -target aarch64-linux-musl `
    -O2 -Wall -Wextra -static -s `
    (Join-Path $RootDir "zygote_heap_scrub.c") `
    -o $BinOut

Write-Host "[2/2] Packaging APatch/Magisk module zip..."
$py = @"
import os, zipfile
mod_dir = r'''$ModDir'''
bin_out = r'''$BinOut'''
zip_out = r'''$ZipOut'''
files = [
    ("module.prop", os.path.join(mod_dir, "module.prop"), 0o644, True),
    ("customize.sh", os.path.join(mod_dir, "customize.sh"), 0o644, True),
    ("service.sh", os.path.join(mod_dir, "service.sh"), 0o755, True),
    ("action.sh", os.path.join(mod_dir, "action.sh"), 0o755, True),
    ("uninstall.sh", os.path.join(mod_dir, "uninstall.sh"), 0o755, True),
    ("bin/zygote_heap_scrub", bin_out, 0o755, False),
]
with zipfile.ZipFile(zip_out, "w", zipfile.ZIP_DEFLATED) as zf:
    for arc, fp, mode, is_text in files:
        zi = zipfile.ZipInfo(arc)
        zi.external_attr = mode << 16
        with open(fp, "rb") as f:
            data = f.read()
        if is_text:
            data = data.replace(b"\r\n", b"\n")
        zf.writestr(zi, data, compress_type=zipfile.ZIP_DEFLATED)
"@
$py | python -

Write-Host "Binary SHA256: $((Get-FileHash -Algorithm SHA256 $BinOut).Hash.ToLower())"
Write-Host "Module SHA256: $((Get-FileHash -Algorithm SHA256 $ZipOut).Hash.ToLower())"
Write-Host "BUILD SUCCESS: $ZipOut ($((Get-Item $ZipOut).Length) bytes)"
