#!/system/bin/sh
# webui_api.sh：只做状态读取与动作，输出最小 JSON。
MODDIR="${0%/*}"
. "$MODDIR/common.sh"
k_init

case "${1:-status}" in
    status|recheck)
        k_json true "状态已读取"
        ;;
    set_gms)
        m="${2:-0}"
        [ "$m" = 1 ] || [ "$m" = true ] && m=1 || m=0
        k_cfg set BLOCK_GMS_FONTS "$m"
        if [ "$m" = 1 ]; then
            k_gms lock || { k_json false "GMS 字体锁定失败，请检查 chattr 权限"; exit 1; }
        else
            k_gms restore || { k_json false "GMS 字体还原失败，请检查 chattr 权限"; exit 1; }
        fi
        k_json true "已$( [ "$m" = 1 ] && echo 开启 || echo 关闭 ) GMS 字体屏蔽"
        ;;
    fix_umount)
        if k_umount_fix; then
            k_json true "系统字体保护已关闭"
        else
            k_json false "系统字体保护未关闭；请在字体管理工具设置中关闭「默认卸载模块」"
        fi
        ;;
    scan)
        . "$MODDIR/import.sh"
        imp_scan
        ;;
    preview)
        . "$MODDIR/import.sh"
        p=$(imp_path "$2") || { printf '{"ok":false,"msg":"不合法的文件名"}'; exit 1; }
        imp_preview "$p"
        ;;
    apply)
        . "$MODDIR/import.sh"
        imp_apply "$2" "$MODDIR"
        ;;
    restore_tptq)
        . "$MODDIR/import.sh"
        imp_restore tptq "$MODDIR"
        ;;
    restore_default)
        . "$MODDIR/import.sh"
        imp_restore default "$MODDIR"
        ;;
    open_files)
        (am start -a android.intent.action.VIEW -d 'content://com.android.externalstorage.documents/root/primary' >/dev/null 2>&1 ||
         am start -a android.intent.action.OPEN_DOCUMENT -t '*/*' >/dev/null 2>&1) &
        k_json true "已打开系统文件管理"
        ;;
    reboot)
        (sleep 1; svc power reboot 2>/dev/null || reboot 2>/dev/null) &
        k_json true "正在重启设备..."
        ;;
    *)
        k_json false "未知命令"
        exit 1
        ;;
esac
