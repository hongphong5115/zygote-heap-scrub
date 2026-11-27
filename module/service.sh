#!/system/bin/sh
MODDIR="${0%/*}"
DATA_DIR="/data/adb/zygote_heap_scrub"
EXTRA_FILE="$DATA_DIR/extra_packages.txt"
LOG_FILE="$DATA_DIR/runtime.log"

while [ "$(getprop sys.boot_completed)" != "1" ]; do
    sleep 1
done

mkdir -p "$DATA_DIR"
chmod 0700 "$DATA_DIR"
chown 0:0 "$DATA_DIR"

if [ ! -f "$EXTRA_FILE" ]; then
    cat <<'EOF' > "$EXTRA_FILE"
# Optional extra package names to scrub from Zygote heap (one per line)
EOF
    chmod 0600 "$EXTRA_FILE"
fi

pkill -x zygote_heap_scrub >/dev/null 2>&1 || true
"$MODDIR/bin/zygote_heap_scrub" --daemon --extra "$EXTRA_FILE" --log "$LOG_FILE" >/dev/null 2>&1 &
