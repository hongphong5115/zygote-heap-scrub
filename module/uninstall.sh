#!/system/bin/sh
pkill -x zygote_heap_scrub >/dev/null 2>&1 || true
rm -rf /data/adb/zygote_heap_scrub
