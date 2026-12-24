#!/system/bin/sh
# uninstall.sh：清理状态，还原 GMS 字体属性。
MODDIR="${0%/*}"
. "$MODDIR/common.sh"
k_gms restore || k_log "WARN: GMS restore failed on uninstall"
rm -rf "$MODDIR/.state" "$CFG" 2>/dev/null
exit 0
