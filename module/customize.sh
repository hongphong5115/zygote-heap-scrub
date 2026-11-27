SKIPUNZIP=0

mkdir -p /data/adb/zygote_heap_scrub
chmod 0700 /data/adb/zygote_heap_scrub
chown 0:0 /data/adb/zygote_heap_scrub

if [ ! -f /data/adb/zygote_heap_scrub/extra_packages.txt ]; then
    cat <<'EOF' > /data/adb/zygote_heap_scrub/extra_packages.txt
# Optional extra package names to scrub from Zygote heap (one per line)
EOF
    chmod 0600 /data/adb/zygote_heap_scrub/extra_packages.txt
fi

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/bin/zygote_heap_scrub" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
