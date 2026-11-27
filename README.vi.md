# zygote-heap-scrub

[![Build Module](https://github.com/hongphong5115/zygote-heap-scrub/actions/workflows/build.yml/badge.svg)](https://github.com/hongphong5115/zygote-heap-scrub/actions/workflows/build.yml)
[![Latest Release](https://img.shields.io/github/v/release/hongphong5115/zygote-heap-scrub)](https://github.com/hongphong5115/zygote-heap-scrub/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
![Arch: ARM64](https://img.shields.io/badge/Arch-ARM64%20(Static%20musl)-orange)

[English](README.md) | **Tiếng Việt**

Công cụ **dọn vùng nhớ ART heap của Zygote ở tầng userspace** (binary C tĩnh ARM64 + module APatch/Magisk/KernelSU) giúp xóa sạch dấu vết chuỗi `art::mirror::String` đã chết của các ứng dụng ẩn trong bộ nhớ rảnh của `zygote64` / `zygote` — **không tiêm code/hook**, **không dùng `ptrace`**, **không tạo overlay mount**, và **giữ nguyên `GC count before dump: 0`**.

---

## Bản chất kỹ thuật của `Zygote heap residue`

Mỗi khi `zygote64` (hoặc `zygote` 32-bit) fork trực tiếp một ứng dụng (lúc khởi động máy, preload nền, hoặc khi USAP pool bận), hàm `ZygoteConnection.processCommand()` sẽ cấp phát các chuỗi tham số khởi tạo ngay trên **ART RegionSpace heap của chính `zygote64`** (`[anon:dalvik-main space (region space)]`) trước khi gọi `fork()`:
- `--nice-name=<pkg>`
- `--package-name=<pkg>`
- `--app-data-dir=/data/user/0/<pkg>`
- `--pkg-data-info-map=<pkg>,...`
- `wrap.<pkg>` và các chuỗi tách rời `<pkg>`, `/data/user/0/<pkg>`

Sau `fork()`, các chuỗi này trở thành rác trong tiến trình cha `zygote64` nhưng chưa bị dọn cho tới đợt GC sau. Nhờ cơ chế Copy-on-Write của Linux `fork()`, bất kỳ `isolatedProcess` nào fork sau đó từ `zygote64` đều thừa hưởng nguyên bản sao vùng heap này và có thể đọc lại bằng `Debug.dumpHprofData()` — hoàn toàn đi vòng qua bộ lọc PackageManager hay cách ly `/proc`.

---

## Kiến trúc & Nguyên tắc an toàn

```mermaid
flowchart TD
    A["Daemon giám sát zygote64 & zygote\n(đọc voluntary_ctxt_switches mỗi 500ms)"] --> B{"Phát hiện có\nchuyển ngữ cảnh mới?"}
    B -- Không --> A
    B -- Có --> C["Đợi 400ms + kiểm tra\nTracerPid == 0 VÀ wchan == do_sys_poll"]
    C --> D["Đọc /proc/PID/pagemap\nChỉ lọc trang PAGE_PRESENT | PAGE_SWAPPED\n(bỏ qua ~1 GB vùng ảo chưa cấp phát)"]
    D --> E["Quét đối tượng ART căn lề 8-byte\nXác thực header 16-byte art::mirror::String:\nklass_ trong boot.art, monitor_ == 0, count_ == (len << 1)"]
    E --> F["Khớp danh sách app ẩn\n(đồng bộ tự động từ HMA-OSS config.json\n+ extra_packages.txt)"]
    F --> G["Kiểm tra lại trạng thái rảnh + byte gốc\nThay phần tên package bằng tên giả cùng độ dài\nvà đặt lại hash_code_ = 0"]
```

### Vì sao cơ chế này sạch & an toàn?
- **Không tiêm code / Không nạp `.so` vào `zygote64` hay app** — không tạo bất kỳ dấu vết nào trong `maps`, `solist`, linker hay Zygisk.
- **Không mount overlay** — module không chứa thư mục `system/`, `product/` hay `zygisk/`.
- **Không dùng `ptrace` / Không gửi signal** — `TracerPid` luôn bằng `0`; tuyệt đối không gửi `SIGUSR1` (sẽ làm chết `zygote64` vì Zygote không chạy thread `SignalCatcher`).
- **Bảo toàn 100% tính toàn vẹn ART heap & HPROF** — kiểm tra đủ 4 lớp (căn lề 8-byte, `klass_` của `java.lang.String` nằm trong `boot.art`, chuỗi nén ASCII `count_ == (len << 1)`, biên ký tự hợp lệ) và thay chuỗi đúng độ dài gốc không chèn byte `\0`.
- **Giữ tự nhiên chỉ số môi trường** — toàn bộ chuỗi app hệ thống/app thường (~300+ chuỗi) và `GC count before dump: 0` được giữ nguyên vẹn.

---

## Giải thích cấu trúc mã nguồn (Code Map)

```text
.
├── zygote_heap_scrub.c     # Mã nguồn C11 thuần (parser JSON HMA-OSS, quét pagemap, xác thực mirror::String, daemon/CLI)
├── build.sh                # Script biên dịch & đóng gói module zip cho Linux/macOS (Zig musl tĩnh)
├── build.ps1               # Script biên dịch & đóng gói module zip cho Windows PowerShell
└── module/
    ├── module.prop         # Metadata module APatch / Magisk / KernelSU
    ├── customize.sh        # Thiết lập quyền & thư mục /data/adb/zygote_heap_scrub khi cài đặt
    ├── service.sh          # Tự khởi chạy --daemon sau khi sys.boot_completed=1
    ├── action.sh           # Xử lý nút Action (đợi 2 giây rồi chạy --once để dọn luôn dấu vết vừa mở APatch)
    └── uninstall.sh        # Dừng daemon & dọn sạch /data/adb/zygote_heap_scrub khi gỡ module
```

---

## Cách dùng CLI

```bash
# Xem danh sách package mục tiêu đọc tự động từ HMA-OSS config.json + extra_packages.txt
zygote_heap_scrub --list-targets

# Quét mô phỏng chỉ đọc (liệt kê các chuỗi mirror::String khớp, không ghi vào bộ nhớ)
zygote_heap_scrub --dry-run

# Dọn 1 lượt ngay lập tức cho zygote64 & zygote
zygote_heap_scrub --once

# Chạy daemon nền kèm log xoay vòng tối đa 64 KB
zygote_heap_scrub --daemon \
  --extra /data/adb/zygote_heap_scrub/extra_packages.txt \
  --log /data/adb/zygote_heap_scrub/runtime.log
```

### Tự động đồng bộ danh sách ẩn
1. Tự động tìm `/data/misc/hide_my_applist_*/config.json`, theo dõi `mtime` để nạp lại mỗi khi bạn sửa trong app HMA-OSS mà không cần khởi động lại daemon.
2. Hỗ trợ bổ sung thêm package thủ công tại `/data/adb/zygote_heap_scrub/extra_packages.txt` (mỗi dòng 1 package, hỗ trợ dòng chú thích `#`).

---

## Hướng dẫn biên dịch từ mã nguồn

Chỉ cần cài sẵn **Zig** (`0.14+` / `0.17+`) và **Python 3**.

### Linux / macOS
```bash
chmod +x build.sh
./build.sh
```

### Windows (PowerShell)
```powershell
.\build.ps1
```

Đầu ra:
- `build/zygote_heap_scrub` (~90 KB, binary tĩnh ARM64)
- `build/zygote_heap_scrub_module.zip` (cài trực tiếp trong APatch / KernelSU / Magisk)

---

## Giấy phép
Phát hành theo [MIT License](LICENSE).
