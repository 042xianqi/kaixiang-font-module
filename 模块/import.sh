#!/system/bin/sh
# 字体导入辅助：扫描收件目录、读取字体信息、预览、应用、恢复。
INBOX=/sdcard/Download/KAIYANG字体
MASTER=/data/adb/kaixiang_font/tptq_master.ttf

imp_init() { mkdir -p "$INBOX" 2>/dev/null; }
imp_esc() { printf '%s' "$1" | sed 's/\\/\\\\/g;s/"/\\"/g'; }

imp_ttf_ok() {
    local m
    [ -f "$1" ] || return 1
    m=$(dd if="$1" bs=4 count=1 2>/dev/null | od -An -tx1 | tr -dc '0-9a-f')
    case "$m" in 00010000|4f54544f|74727565) return 0 ;; *) return 1 ;; esac
}

# 大端 u16/u32
imp_u16() {
    local a b
    a=$(dd if="$1" bs=1 skip="$2" count=1 2>/dev/null | od -An -tx1 | tr -dc '0-9a-f')
    b=$(dd if="$1" bs=1 skip=$(( $2 + 1 )) count=1 2>/dev/null | od -An -tx1 | tr -dc '0-9a-f')
    [ ${#a} = 2 ] && [ ${#b} = 2 ] && echo $(( 0x$a * 256 + 0x$b ))
}

imp_u32() {
    local a b c d
    a=$(dd if="$1" bs=1 skip="$2" count=1 2>/dev/null | od -An -tx1 | tr -dc '0-9a-f')
    b=$(dd if="$1" bs=1 skip=$(( $2 + 1 )) count=1 2>/dev/null | od -An -tx1 | tr -dc '0-9a-f')
    c=$(dd if="$1" bs=1 skip=$(( $2 + 2 )) count=1 2>/dev/null | od -An -tx1 | tr -dc '0-9a-f')
    d=$(dd if="$1" bs=1 skip=$(( $2 + 3 )) count=1 2>/dev/null | od -An -tx1 | tr -dc '0-9a-f')
    [ ${#a} = 2 ] && [ ${#b} = 2 ] && [ ${#c} = 2 ] && [ ${#d} = 2 ] &&
        echo $(( 0x$a * 16777216 + 0x$b * 65536 + 0x$c * 256 + 0x$d ))
}

# 解析 TTF name 表：nameID 4(完整名) 优先，1(字体族) 兜底
imp_ttf_name() {
    local f=$1 num i t p fmt cnt strbase off plat enc nid length o hex txt full=""
    num=$(imp_u16 "$f" 4)
    [ -n "$num" ] && [ "$num" -lt 200 ] 2>/dev/null || return 1
    i=0
    while [ "$i" -lt "$num" ]; do
        p=$((12 + i * 16))
        t=$(dd if="$f" bs=1 skip=$p count=4 2>/dev/null)
        if [ "$t" = "name" ]; then
            fmt=$(imp_u32 "$f" $((p + 8)))
            [ -n "$fmt" ] && [ "$fmt" -gt 0 ] 2>/dev/null || return 1
            break
        fi
        i=$((i + 1))
    done
    [ -n "$fmt" ] || return 1
    cnt=$(imp_u16 "$f" $((fmt + 2)))
    strbase=$(imp_u16 "$f" $((fmt + 4)))
    [ -n "$cnt" ] && [ "$cnt" -lt 500 ] && [ -n "$strbase" ] 2>/dev/null || return 1
    strbase=$((strbase + fmt))
    i=0
    while [ "$i" -lt "$cnt" ]; do
        off=$((fmt + 6 + i * 12))
        plat=$(imp_u16 "$f" "$off")
        enc=$(imp_u16 "$f" $((off + 2)))
        nid=$(imp_u16 "$f" $((off + 6)))
        length=$(imp_u16 "$f" $((off + 8)))
        o=$(imp_u16 "$f" $((off + 10)))
        if [ "$plat" = 3 ] && [ -n "$length" ] && [ "$length" -gt 0 ] && [ "$length" -lt 1024 ] &&
           [ -n "$o" ] && [ -n "$nid" ] 2>/dev/null && { [ "$nid" = 4 ] || [ "$nid" = 1 ]; }; then
            hex=$(dd if="$f" bs=1 skip=$((strbase + o)) count="$length" 2>/dev/null | od -An -tx1 | tr -dc '0-9a-f')
            if [ "$enc" = 1 ] || [ "$enc" = 10 ]; then
                txt=$(printf "$(echo "$hex" | sed 's/../\\x&/g')" 2>/dev/null | iconv -f UTF-16BE -t UTF-8 2>/dev/null)
            else
                txt=$(printf "$(echo "$hex" | sed 's/../\\x&/g')" 2>/dev/null)
            fi
            txt=$(printf '%s' "$txt" | tr -d '\0\r\n' | sed 's/["\\]/ /g')
            if [ "$nid" = 4 ] && [ -n "$txt" ]; then printf '%s' "$txt"; return 0; fi
            [ "$nid" = 1 ] && [ -n "$txt" ] && [ -z "$full" ] && full="$txt"
        fi
        i=$((i + 1))
    done
    [ -n "$full" ] && { printf '%s' "$full"; return 0; }
    return 1
}

# id = 文件名（不含 /），仅用于安全映射到收件目录
imp_path() { [ -n "$1" ] && [ "${1##*/}" = "$1" ] || return 1; printf '%s/%s' "$INBOX" "$1"; }

imp_entry() {
    # imp_entry ID NAME TYPE PATH SIZE INFO
    printf '{"id":"%s","name":"%s","type":"%s","path":"%s","size":%s,"info":"%s"}' \
        "$(imp_esc "$1")" "$(imp_esc "$2")" "$3" "$(imp_esc "$4")" "$5" "$(imp_esc "$6")"
}

imp_scan() {
    imp_init || { printf '{"ok":false,"msg":"字体存放文件夹创建失败，请检查存储权限"}'; return 1; }
    local f base sz name info tmp inner first=1 out=""
    for f in "$INBOX"/*.ttf; do
        [ -f "$f" ] || continue
        base=${f##*/}
        sz=$(stat -c %s "$f" 2>/dev/null || echo 0)
        if imp_ttf_ok "$f"; then
            name=$(imp_ttf_name "$f")
            if [ -n "$name" ]; then info="可以从这个字体读取名称"
            else name="${base%.ttf}"; info="无法读取字体详细名称，可以正常应用"; fi
        else
            name="${base%.ttf}"; info="文件无法识别，请检查文件"
        fi
        [ "$first" = 1 ] || out="$out,"
        first=0
        out="$out$(imp_entry "$base" "$name" ttf "$f" "$sz" "$info")"
    done
    for f in "$INBOX"/*.mtz; do
        [ -f "$f" ] || continue
        base=${f##*/}
        if ! unzip -t "$f" >/dev/null 2>&1; then
            [ "$first" = 1 ] || out="$out,"
            first=0
            out="$out$(imp_entry "$base" "${base%.mtz}" mtz "$f" 0 "文件损坏，无法读取主题包")"
            continue
        fi
        for inner in $(unzip -Z1 "$f" 2>/dev/null | grep -i '\.ttf$'); do
            [ "$first" = 1 ] || out="$out,"
            first=0
            name="${inner##*/}"
            out="$out$(imp_entry "$base::$inner" "${name%.ttf}" mtz "$f" 0 "来自主题包 $base")"
        done
    done
    printf '{"ok":true,"list":[%s],"msg":""}' "$out"
}

imp_preview() {
    local f=$1 sz
    [ -f "$f" ] || { printf '{"ok":false,"msg":"找不到这个字体文件"}'; return 1; }
    sz=$(stat -c %s "$f" 2>/dev/null | tr -dc '0-9')
    [ -n "$sz" ] || { printf '{"ok":false,"msg":"无法读取文件大小"}'; return 1; }
    if [ "$sz" -ge 6000000 ]; then
        printf '{"ok":false,"large":true,"msg":"字体体积较大，暂不支持预览，应用后生效"}'
        return 0
    fi
    printf '{"ok":true,"data":"'
    base64 -w 0 "$f" 2>/dev/null
    printf '"}'
}

imp_apply() {
    local id=$1 moddir=$2 src tmp f
    src=$(imp_path "$id") || { printf '{"ok":false,"msg":"不合法的文件名"}'; return 1; }
    [ -f "$src" ] || { printf '{"ok":false,"msg":"找不到这个字体文件"}'; return 1; }
    tmp="$moddir/.state/_imp.ttf"
    if [ "${src##*.}" = mtz ]; then
        f=${id#*::}
        unzip -p "$src" "$f" > "$tmp" 2>/dev/null || { rm -f "$tmp"; printf '{"ok":false,"msg":"主题包读取失败"}'; return 1; }
        src="$tmp"
    fi
    imp_ttf_ok "$src" || { rm -f "$tmp"; printf '{"ok":false,"msg":"文件无法识别，请检查文件"}'; return 1; }
    if [ ! -f "$MASTER" ]; then
        cp -f "$moddir/assets/MiSansVF.ttf" "$MASTER.tmp" 2>/dev/null &&
        imp_ttf_ok "$MASTER.tmp" && mv -f "$MASTER.tmp" "$MASTER" 2>/dev/null ||
        { rm -f "$MASTER.tmp"; printf '{"ok":false,"msg":"母版保存失败"}'; return 1; }
    fi
    cp -f "$src" "$moddir/assets/MiSansVF.ttf.tmp" 2>/dev/null || { printf '{"ok":false,"msg":"字体写入失败"}'; return 1; }
    imp_ttf_ok "$moddir/assets/MiSansVF.ttf.tmp" || { rm -f "$moddir/assets/MiSansVF.ttf.tmp" "$tmp"; printf '{"ok":false,"msg":"字体校验失败，已自动恢复"}'; return 1; }
    mv -f "$moddir/assets/MiSansVF.ttf.tmp" "$moddir/assets/MiSansVF.ttf" 2>/dev/null || { printf '{"ok":false,"msg":"字体写入失败"}'; return 1; }
    rm -f "$moddir/skip_mount" "$tmp" 2>/dev/null
    printf '{"ok":true,"msg":"字体设置完成，请重启设备生效"}'
}

imp_restore() {
    local mode=$1 moddir=$2
    [ -f "$MASTER" ] || { printf '{"ok":false,"msg":"还没有生成母版，请先应用一次字体"}'; return 1; }
    imp_ttf_ok "$MASTER" || { printf '{"ok":false,"msg":"母版字体损坏，无法恢复"}'; return 1; }
    cp -f "$MASTER" "$moddir/assets/MiSansVF.ttf.tmp" 2>/dev/null || { printf '{"ok":false,"msg":"恢复失败"}'; return 1; }
    imp_ttf_ok "$moddir/assets/MiSansVF.ttf.tmp" || { rm -f "$moddir/assets/MiSansVF.ttf.tmp"; printf '{"ok":false,"msg":"恢复失败"}'; return 1; }
    mv -f "$moddir/assets/MiSansVF.ttf.tmp" "$moddir/assets/MiSansVF.ttf" 2>/dev/null || { printf '{"ok":false,"msg":"恢复失败"}'; return 1; }
    if [ "$mode" = default ]; then
        touch "$moddir/skip_mount"
        printf '{"ok":true,"msg":"模块将停止提供字体，重启设备后恢复系统原生字体"}'
    else
        rm -f "$moddir/skip_mount"
        printf '{"ok":true,"msg":"已准备切换为 TPTQ 圆体，重启设备后生效"}'
    fi
}
