#!/system/bin/sh
# kaixiang_font 公共库：常量、预检、挂载树、熔断、体检。纯自写。
MODDIR="${MODDIR:-${0%/*}}"
ST="$MODDIR/.state"
LOG="$ST/module.log"
CFG=/data/adb/kaixiang_font/config.prop
HM_CFGS="/data/adb/hybrid-mount/config.toml /data/adb/modules/hybrid_mount/config.toml"
GMS_DIR=/data/data/com.google.android.gms/files/fonts/opentype

# 固定槽位（相对 $MODDIR/system，由 Hybrid Mount system_mirror 挂载）
FONTS="product/fonts/MiSansVF.ttf product/fonts/MiSansTCVF.ttf fonts/DroidSans.ttf"
XMLS="etc/fonts.xml etc/font_fallback.xml system_ext/etc/hyper_fonts.xml system_ext/etc/hyper_font_fallback.xml system_ext/etc/miui_fonts.xml system_ext/etc/miui_font_fallback.xml product/etc/mi_fonts_customization.xml product/etc/misans_variable_fonts.xml"

k_init() { mkdir -p "$ST" "${CFG%/*}" 2>/dev/null; }
k_log() { echo "[$(date '+%F %T' 2>/dev/null || echo boot)] $*" >> "$LOG" 2>/dev/null; }

k_cfg() {
    # k_cfg get KEY / set KEY VALUE
    local k v found=0
    if [ "$1" = set ]; then
        mkdir -p "${CFG%/*}" 2>/dev/null
        : > "$CFG.tmp"
        [ -f "$CFG" ] && while IFS='=' read -r k v; do
            [ "$k" = "$2" ] && continue
            printf '%s=%s\n' "$k" "$v" >> "$CFG.tmp"
        done < "$CFG"
        printf '%s=%s\n' "$2" "$3" >> "$CFG.tmp"
        mv -f "$CFG.tmp" "$CFG"
    else
        [ -f "$CFG" ] && while IFS='=' read -r k v; do
            [ "$k" = "$2" ] && { printf '%s' "$v"; found=1; break; }
        done < "$CFG"
        [ "$found" = 0 ] && printf '0'
    fi
}

k_status() {
    # k_status ok|incompat|fused
    case "$1" in ok|incompat|fused) ;; *) return 1 ;; esac
    printf '%s\n' "$1" > "$ST/status_mode"
    local desc="TPTQ圆体：圆润无衬线可变字体，中文10.25 + 英数小米150，wght 150–700 默认330，来源酷安。模块：KernelSU + Hybrid Mount overlay，防砖熔断、7项实时体检、无常驻进程。"
    [ "$1" = incompat ] && desc="❌ 不兼容当前版本系统，已安全跳过挂载。"
    [ "$1" = fused ] && desc="⚠️ 上次启动异常，本次已防砖熔断跳过挂载；下次重启自动重试。"
    sed -i "s|^description=.*|description=$desc|" "$MODDIR/module.prop" 2>/dev/null
}

k_ttf_ok() {
    local sz
    [ -f "$1" ] || return 1
    sz=$(wc -c < "$1" 2>/dev/null | tr -dc '0-9')
    [ -n "$sz" ] && [ "$sz" -ge "$2" ] 2>/dev/null || return 1
    case "$(dd if="$1" bs=4 count=1 2>/dev/null | od -An -tx1 | tr -dc '0-9a-f')" in
        00010000|4f54544f|74727565) return 0 ;;
        *) return 1 ;;
    esac
}

k_precheck() {
    K_ERR=""
    k_ttf_ok "$MODDIR/assets/MiSansVF.ttf" 1000000 || { K_ERR="主字体资产缺失或损坏"; return 1; }
    k_ttf_ok "$MODDIR/assets/MiSansLatinVF.ttf" 50000 || { K_ERR="拉丁字体资产缺失或损坏"; return 1; }
    [ -n "$(getprop ro.mi.os.version.name 2>/dev/null)$(getprop ro.miui.ui.version.name 2>/dev/null)" ] || { K_ERR="非小米 HyperOS / MIUI 系统"; return 1; }
    [ -f "/product/fonts/MiSansVF.ttf" ] || { K_ERR="系统缺少 /product/fonts/MiSansVF.ttf（OTA 后布局变化）"; return 1; }
    [ -f "/system/etc/font_fallback.xml" ] || { K_ERR="系统缺少 /system/etc/font_fallback.xml"; return 1; }
    return 0
}

k_link() {
    if ln "$1" "$2" 2>/dev/null; then return 0; fi
    if cp -f "$1" "$2" 2>/dev/null; then return 0; fi
    k_log "link failed: $1 -> $2"
    return 1
}

xml_src() {
    case "$1" in
        system_ext/*) printf 'system_ext_etc/%s' "${1#system_ext/etc/}" ;;
        product/*)   printf 'product_etc/%s' "${1#product/etc/}" ;;
        *)           printf '%s' "$1" ;;
    esac
}

k_build_tree() {
    local rel dst src
    rm -rf "$MODDIR/system" 2>/dev/null
    for rel in $FONTS; do
        dst="$MODDIR/system/$rel"
        mkdir -p "${dst%/*}" || return 1
        k_link "$MODDIR/assets/MiSansVF.ttf" "$dst" || return 1
    done
    dst="$MODDIR/system/product/fonts/MiSansLatinVF.ttf"
    k_link "$MODDIR/assets/MiSansLatinVF.ttf" "$dst" || return 1
    for rel in $XMLS; do
        src="$MODDIR/assets/xml/$(xml_src "$rel")"
        [ -f "$src" ] || { k_log "missing XML asset: $src"; return 1; }
        dst="$MODDIR/system/$rel"
        mkdir -p "${dst%/*}" || return 1
        cp -f "$src" "$dst" || { k_log "copy failed: $src -> $dst"; return 1; }
    done
    if ! find "$MODDIR/system" -type f -exec chmod 0644 {} + -exec chown 0:0 {} + -exec chcon u:object_r:system_file:s0 {} +; then
        k_log "chcon/chmod/chown failed on system tree"
        return 1
    fi
    if ! find "$MODDIR/system" -type d -exec chmod 0755 {} + -exec chown 0:0 {} + -exec chcon u:object_r:system_file:s0 {} +; then
        k_log "chcon/chmod/chown failed on system dirs"
        return 1
    fi
    return 0
}

k_umount_fix() {
    # 0=disable_umount 已达标，非 0=修改失败
    local f rc=0
    for f in $HM_CFGS; do
        [ -f "$f" ] || continue
        if grep -q 'disable_umount[[:space:]]*=[[:space:]]*false' "$f" 2>/dev/null; then
            sed -i 's/disable_umount[[:space:]]*=[[:space:]]*false/disable_umount = true/' "$f" || rc=1
            [ "$rc" = 0 ] && k_log "disable_umount enabled: $f"
        fi
    done
    for f in $HM_CFGS; do
        [ -f "$f" ] || continue
        grep -q 'disable_umount[[:space:]]*=[[:space:]]*true' "$f" 2>/dev/null && return 0
    done
    return 1
}

k_fuse_pending() {
    printf '%s|%s|%s\n' "$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)" \
        "$(getprop ro.build.fingerprint 2>/dev/null)" "$(date '+%F %T' 2>/dev/null)" > "$ST/boot_pending" 2>/dev/null
}

k_fuse_check() {
    # 0=放行；2=熔断跳过；1=OTA 清旧记录放行
    local p bid fp
    [ -f "$ST/boot_pending" ] || return 0
    IFS='|' read -r bid fp _ < "$ST/boot_pending"
    [ -n "$bid" ] || return 0
    if [ "$bid" = "$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)" ]; then return 0; fi
    if [ "$fp" = "$(getprop ro.build.fingerprint 2>/dev/null)" ]; then
        p="$ST/last_fuse.info"
        printf 'FUSE_TIME=%s\nPREV_BOOT_ID=%s\nFINGERPRINT=%s\n' "$(date '+%F %T' 2>/dev/null)" "$bid" "$fp" > "$p" 2>/dev/null
        rm -f "$ST/boot_pending" 2>/dev/null
        k_log "bootloop guard fused: prev_boot=$bid"
        return 2
    fi
    k_log "OTA fingerprint changed, clearing boot_pending"
    rm -f "$ST/boot_pending" "$ST/last_fuse.info" 2>/dev/null
    return 0
}

k_chattr_bin() {
    local c
    for c in /system/bin/chattr /data/adb/ksu/bin/busybox /data/adb/magisk/busybox; do
        [ -x "$c" ] || continue
        if [ "$c" = /system/bin/chattr ]; then
            printf '%s' "$c"; return 0
        fi
        if "$c" chattr --help 2>&1 | grep -q -- '-i'; then
            printf '%s chattr' "$c"; return 0
        fi
    done
    return 1
}

k_gms() {
    # k_gms lock|restore；失败明确返回非 0
    local f base owner perm rc=0 ca
    [ -d "$GMS_DIR" ] || return 0
    ca=$(k_chattr_bin) || { k_log "chattr unavailable"; return 1; }
    for f in "$GMS_DIR"/Google_Sans*.ttf; do
        [ -f "$f" ] || continue
        base=${f##*/}
        case "$base" in Google_Sans_Code*) continue ;; esac
        if [ "$1" = lock ]; then
            $ca -i "$f" 2>/dev/null || rc=1
            chown 0:0 "$f" 2>/dev/null || rc=1
            chmod 000 "$f" 2>/dev/null || rc=1
            $ca +i "$f" 2>/dev/null || rc=1
        else
            owner=$(stat -c '%u:%g' "$GMS_DIR" 2>/dev/null)
            perm=$(ls -dZ "$GMS_DIR" 2>/dev/null | awk '{print $1}')
            $ca -i "$f" 2>/dev/null || rc=1
            chmod 0600 "$f" 2>/dev/null || rc=1
            [ -n "$owner" ] && chown "$owner" "$f" 2>/dev/null || rc=1
            case "$perm" in u:object_r:*) chcon "$perm" "$f" 2>/dev/null || rc=1 ;; esac
        fi
    done
    return "$rc"
}

k_checks() {
    # 输出 7 条实时体检 JSON 数组；探针未知时 pass=null
    local p kc vis pass_vis gms_locked=0 gms_total=0 f
    local umount_ok="false" xml_ok="true" rel pre_ok="true" pre_err="" gms_cfg
    p=$(pidof com.android.systemui 2>/dev/null | awk '{print $1}')
    if [ -n "$p" ] && [ -r "/proc/$p/mounts" ]; then
        kc=$(grep -c 'kaixiang_font/system/' "/proc/$p/mounts" 2>/dev/null | tr -dc '0-9')
        [ "$kc" -gt 0 ] 2>/dev/null && vis="true" || vis="false"
    fi
    gms_cfg=$(k_cfg get BLOCK_GMS_FONTS)
    if [ -d "$GMS_DIR" ]; then
        for f in "$GMS_DIR"/Google_Sans*.ttf; do
            [ -f "$f" ] || continue
            case "${f##*/}" in Google_Sans_Code*) continue ;; esac
            gms_total=$((gms_total + 1))
            [ "$(stat -c '%a' "$f" 2>/dev/null)" = "0" ] && gms_locked=$((gms_locked + 1))
        done
    fi
    k_precheck || { pre_ok="false"; pre_err="$K_ERR"; }
    for f in $HM_CFGS; do
        grep -q 'disable_umount[[:space:]]*=[[:space:]]*true' "$f" 2>/dev/null && umount_ok="true"
    done
    for rel in $XMLS; do
        [ -f "$MODDIR/assets/xml/$(xml_src "$rel")" ] || xml_ok="false"
    done
    case "$vis" in
        true)  pass_vis=true ;;
        false) pass_vis=false ;;
        *)     pass_vis=null ;;
    esac
    local gms_pass="true"
    [ "$gms_cfg" = 1 ] && [ "$gms_total" -gt 0 ] && [ "$gms_locked" -lt "$gms_total" ] && gms_pass="false"
    printf '['
    printf '{"name":"字体文件是否完好","pass":%s,"hint":"%s"},' \
        "$(k_ttf_ok "$MODDIR/assets/MiSansVF.ttf" 1000000 && k_ttf_ok "$MODDIR/assets/MiSansLatinVF.ttf" 50000 && echo true || echo false)" \
        "$(k_ttf_ok "$MODDIR/assets/MiSansVF.ttf" 1000000 && k_ttf_ok "$MODDIR/assets/MiSansLatinVF.ttf" 50000 && echo '已检测通过' || echo '字体文件缺失或损坏')"
    printf '{"name":"系统是否支持","pass":%s,"hint":"%s"},' \
        "$pre_ok" "$( [ "$pre_ok" = true ] && echo '已检测通过' || printf '%s' "$pre_err" | sed 's/\\/\\\\/g;s/"/\\"/g')"
    printf '{"name":"系统字体保护是否关闭","pass":%s,"hint":"%s"},' \
        "$umount_ok" "$( [ "$umount_ok" = true ] && echo '已检测通过' || echo '系统字体保护已开启，无法替换' )"
    local vis_hint
    case "$vis" in
        true)    vis_hint="已检测通过" ;;
        unknown) vis_hint="暂时无法检测" ;;
        *)       vis_hint="部分应用可能看不到更换后的字体" ;;
    esac
    printf '{"name":"全部应用都能读取新字体","pass":%s,"hint":"%s"},' "$pass_vis" "$vis_hint"
    printf '{"name":"上次字体修改是否正常","pass":%s,"hint":"%s"},' \
        "$([ -f "$ST/boot_pending" ] && echo false || echo true)" \
        "$([ -f "$ST/last_fuse.info" ] && echo '上次启动异常，建议先恢复默认字体' || echo '已检测通过')"
    printf '{"name":"系统基础字体屏蔽状态","pass":%s,"hint":"%s"},' \
        "$gms_pass" "$( [ "$gms_pass" = true ] && echo '已检测通过' || echo '系统基础字体被锁定' )"
    printf '{"name":"字体配置是否就位","pass":%s,"hint":"%s"}' \
        "$xml_ok" "$( [ "$xml_ok" = true ] && echo '已检测通过' || echo '字体配置文件未准备好' )"
    printf ']'
}

k_json() {
    local g v
    g=$(k_cfg get BLOCK_GMS_FONTS)
    [ "$g" = 1 ] || g=0
    v=$(sed -n 's/^version=//p' "$MODDIR/module.prop" 2>/dev/null | head -n 1 | tr -d '\r\n')
    [ -n "$v" ] || v="0.0.1"
    printf '{"ok":%s,"msg":"%s","gms":%s,"version":"%s","checks":%s}\n' "$1" \
        "$(printf '%s' "$2" | sed 's/\\/\\\\/g;s/"/\\"/g')" "$g" "$v" "$(k_checks)"
}
