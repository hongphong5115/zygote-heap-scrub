# zygote-heap-scrub

[![Build Module](https://github.com/hongphong5115/zygote-heap-scrub/actions/workflows/build.yml/badge.svg)](https://github.com/hongphong5115/zygote-heap-scrub/actions/workflows/build.yml)
[![Latest Release](https://img.shields.io/github/v/release/hongphong5115/zygote-heap-scrub)](https://github.com/hongphong5115/zygote-heap-scrub/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![Arch: ARM64](https://img.shields.io/badge/Arch-ARM64%20(Static%20musl)-orange)

**English** | [Tiếng Việt](README.vi.md)

A lightweight, zero-injection **userspace ART heap scrubber** & APatch/Magisk/KernelSU module that clears dead startup-argument `art::mirror::String` traces of configured hidden packages from `zygote64` / `zygote` idle memory — without `ptrace`, without Zygisk hooks, without overlay mounts, and without triggering ART GC (`art.gc.gc-count` stays `0`).

---

## Technical Background: What Is Zygote Heap Residue?

Whenever Android's `zygote64` (or 32-bit `zygote`) directly forks an application process (e.g., at boot, during preloads, or whenever the USAP pool falls back), `ZygoteConnection.processCommand()` allocates startup argument strings directly on **Zygote's own ART RegionSpace heap** (`[anon:dalvik-main space (region space)]`) prior to `fork()`:
- `--nice-name=<pkg>`
- `--package-name=<pkg>`
- `--app-data-dir=/data/user/0/<pkg>`
- `--pkg-data-info-map=<pkg>,...`
- `wrap.<pkg>` and standalone `<pkg>` / `/data/user/0/<pkg>` strings

After `fork()`, those `String` objects become unreachable in the parent `zygote64` process, yet remain resident in its ART heap until a future GC/compaction. Because Linux `fork()` uses Copy-on-Write, any subsequently spawned `isolatedProcess` inherits a snapshot of `zygote64`'s ART heap and can observe prior launch argument strings via `Debug.dumpHprofData()` — completely bypassing PackageManager filters and `/proc` isolation.

---

## Architecture & Safety Guarantees

```mermaid
flowchart TD
    A["Daemon watches zygote64 & zygote\n(polls voluntary_ctxt_switches every 500ms)"] --> B{"Context switch delta\ndetected?"}
    B -- No --> A
    B -- Yes --> C["Wait 400ms + verify\nTracerPid == 0 AND wchan == do_sys_poll"]
    C --> D["Read /proc/PID/pagemap\nSelect ONLY PAGE_PRESENT | PAGE_SWAPPED\n(skips ~1 GB unmapped reserve)"]
    D --> E["Scan 8-byte aligned ART objects\nValidate 16-byte art::mirror::String header:\nklass_ in boot.art, monitor_ == 0, count_ == (len << 1)"]
    E --> F["Match target packages\n(synced dynamically from HMA-OSS config.json\n+ extra_packages.txt)"]
    F --> G["Re-verify idle + exact header bytes\nReplace package substring in-place with\nequal-length benign package name & reset hash_code_ = 0"]
```

### Why This Approach Is Non-Intrusive
- **No code injection / No `.so` loaded in Zygote or apps** — zero impact on linker/solist/maps/Zygisk detectors.
- **No overlay mounts** — module has no `system/`, `product/`, or `zygisk/` directory.
- **No `ptrace` / No signals** — `TracerPid` stays `0`; never sends `SIGUSR1` (which kills `zygote64` because Zygote runs without `SignalCatcher`).
- **Preserves ART heap & HPROF integrity** — verifies 8-byte object alignment, `boot.art` `java.lang.String` `klass_`, compressed Latin-1 `count_ == (len << 1)`, and printable ASCII payload; writes exact same string length with zero embedded NULs.
- **Preserves normal startup strings & GC count** — only configured hidden packages are replaced; ordinary system/user app startup strings and `GC count before dump: 0` remain untouched.

---

## Code Map

```text
.
├── zygote_heap_scrub.c     # Standalone C11 static daemon & CLI (JSON HMA parser, pagemap scanner, mirror::String validator)
├── build.sh                # Linux/macOS build & module zip packager (Zig musl static)
├── build.ps1               # Windows PowerShell build & module zip packager
└── module/
    ├── module.prop         # APatch / Magisk / KernelSU metadata
    ├── customize.sh        # Permissions & /data/adb/zygote_heap_scrub setup
    ├── service.sh          # Starts --daemon after sys.boot_completed=1
    ├── action.sh           # Action button handler (2s delayed --once pass so APatch's own trace is also cleaned)
    └── uninstall.sh        # Cleanly stops daemon & removes /data/adb/zygote_heap_scrub
```

---

## CLI Usage

```bash
# Inspect dynamically discovered targets from HMA-OSS config.json + extra_packages.txt
zygote_heap_scrub --list-targets

# Read-only scan (prints matched mirror::String virtual addresses without writing)
zygote_heap_scrub --dry-run

# Single cleanup pass for zygote64 & zygote
zygote_heap_scrub --once

# Background daemon with rotating 64 KB log
zygote_heap_scrub --daemon \
  --extra /data/adb/zygote_heap_scrub/extra_packages.txt \
  --log /data/adb/zygote_heap_scrub/runtime.log
```

### Target Package Discovery
1. Automatically finds `/data/misc/hide_my_applist_*/config.json`, watches its `mtime`, and extracts all packages from active blacklist templates (`templates.*.appList` where `isWhitelist: false`) plus `scope.*.extraAppList`.
2. Merges optional manual entries from `/data/adb/zygote_heap_scrub/extra_packages.txt` (one package name per line; `#` comments supported).

---

## Building from Source

Only **Zig** (`0.14+` / `0.17+`) and **Python 3** are required.

### Linux / macOS
```bash
chmod +x build.sh
./build.sh
```

### Windows (PowerShell)
```powershell
.\build.ps1
```

Outputs:
- `build/zygote_heap_scrub` (~90 KB static AArch64 ELF binary)
- `build/zygote_heap_scrub_module.zip` (flashable in APatch / KernelSU / Magisk)

---

## License
Released under the [MIT License](LICENSE).
