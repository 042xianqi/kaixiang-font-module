#!/system/bin/sh
# customize.sh：安装期只做预检与提示，挂载树交给 post-fs-data。
SKIPUNZIP=0
MODDIR="$MODPATH"
. "$MODPATH/common.sh"

ui_print "KAIYANG · TPTQ圆体 字体模块 v$(sed -n 's/^version=//p' "$MODDIR/module.prop" 2>/dev/null | head -n1)"
k_init
rm -f "$ST/boot_pending" "$ST/last_fuse.info" "$ST/incompat_reason" "$MODPATH/skip_mount"

if ! k_precheck; then
    touch "$MODPATH/skip_mount"
    k_status incompat
    ui_print "! [WARN] $K_ERR，模块已安装但不挂载，不影响开机"
    exit 0
fi

k_cfg set BLOCK_GMS_FONTS 0
k_status ok
k_log "Install: precheck passed"

ku=$(ksud feature get kernel_umount 2>/dev/null | awk '/^Value:/{print $2}')
if [ "$ku" = "1" ]; then
    ui_print "! [注意] KernelSU「默认卸载模块」已开启，非白名单应用看不到字体"
    ui_print "!        请到 KernelSU 设置关闭它，然后重启"
fi
ui_print "- [OK] 重启生效，KSU 模块页点「打开」进入面板"
exit 0
