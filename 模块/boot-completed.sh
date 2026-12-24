#!/system/bin/sh
# boot-completed.sh：系统稳定后解除熔断锁、采集一次状态快照。
MODDIR="${0%/*}"
. "$MODDIR/common.sh"
k_init
(
    sleep 6
    if [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ]; then
        rm -f "$ST/boot_pending" 2>/dev/null
        mode="ok"
        [ -f "$ST/status_mode" ] && mode="$(cat "$ST/status_mode" 2>/dev/null)"
        k_status "$mode"
        sh "$MODDIR/webui_api.sh" status > "$ST/live.json" 2>/dev/null
        k_log "boot stable, fuse disarmed, live.json updated"
    fi
) &
exit 0
