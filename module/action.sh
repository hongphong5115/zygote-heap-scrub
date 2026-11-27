#!/system/bin/sh
MODDIR="${0%/*}"
DATA_DIR="/data/adb/zygote_heap_scrub"
EXTRA_FILE="$DATA_DIR/extra_packages.txt"
LOG_FILE="$DATA_DIR/runtime.log"

echo "Scheduling Zygote Heap Scrubber pass in 2s..."
nohup sh -c "sleep 2; '$MODDIR/bin/zygote_heap_scrub' --once --extra '$EXTRA_FILE' --log '$LOG_FILE'" >/dev/null 2>&1 &
echo "Done. Active daemon status:"
pgrep -a zygote_heap_scrub || echo "(daemon not running; scheduled one-shot pass)"
