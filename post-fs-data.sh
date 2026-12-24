#!/system/bin/sh
# post-fs-data.sh：在元模块 metamount 之前完成预检、熔断、挂载树构建。
MODDIR="${0%/*}"
. "$MODDIR/common.sh"
k_init

[ -f "$MODDIR/skip_mount" ] && exit 0

if ! k_precheck; then
    k_log "INCOMPAT: $K_ERR"
    printf '%s\n' "$K_ERR" > "$ST/incompat_reason"
    touch "$MODDIR/skip_mount"
    k_status incompat
    exit 0
fi

k_fuse_check
case "$?" in
    2)
        touch "$MODDIR/skip_mount"
        k_status fused
        exit 0
        ;;
esac

if ! k_umount_fix; then
    k_log "WARN: Hybrid Mount disable_umount not satisfied"
fi

if ! k_build_tree; then
    k_log "INCOMPAT: build_tree failed"
    printf '构建字体挂载树失败\n' > "$ST/incompat_reason"
    touch "$MODDIR/skip_mount"
    k_status incompat
    exit 0
fi

rm -f "$MODDIR/skip_mount" "$ST/last_fuse.info" "$ST/incompat_reason"
k_fuse_pending
k_status ok
k_log "Pre-mount check PASSED, tree built"
exit 0
