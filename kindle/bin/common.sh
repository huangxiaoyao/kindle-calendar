#!/bin/sh
# 公共函数库（Kindle busybox ash 兼容，必须 LF 换行）

PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-/usr/bin:/bin}"
export PATH

EXT_DIR="/mnt/us/extensions/kindle-calendar"
DATA_DIR="/mnt/us/kindle-calendar"
BACKUP_DIR="$DATA_DIR/orig_backup"
OFFLINE_DIR="$DATA_DIR/top50"
TMP_PNG="$DATA_DIR/download.tmp.png"
LOG_FILE="$DATA_DIR/worker.log"

mkdir -p "$DATA_DIR" 2>/dev/null

[ -f "$EXT_DIR/bin/config.sh" ] && . "$EXT_DIR/bin/config.sh"

log_msg() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >> "$LOG_FILE" 2>/dev/null
}

bj_date() { TZ="<+08>-8" date +%Y-%m-%d 2>/dev/null; }
bj_hour() { TZ="<+08>-8" date +%H 2>/dev/null | sed 's/^0//'; }

# 优先使用 linkss 目录（如果装了屏保插件），否则用原生 blanket 目录
get_ss_dir() {
    if [ -d /mnt/us/linkss/screensavers ]; then
        echo "/mnt/us/linkss/screensavers"
    else
        echo "/usr/share/blanket/screensaver"
    fi
}

wifi_enabled() {
    if command -v lipc-get-prop >/dev/null 2>&1; then
        V=$(lipc-get-prop com.lab126.cmd wirelessEnable 2>/dev/null | tr -d '\r\n ')
        [ "$V" = "1" ] && return 0
        [ "$V" = "0" ] && return 1
    fi
    return 1
}

set_wifi() {
    if [ "$1" = "1" ]; then
        lipc-set-prop com.lab126.cmd wirelessEnable 1 >/dev/null 2>&1 || \
            lipc-set-prop com.lab126.wifi enable 1 >/dev/null 2>&1 || true
    else
        lipc-set-prop com.lab126.cmd wirelessEnable 0 >/dev/null 2>&1 || \
            lipc-set-prop com.lab126.wifi enable 0 >/dev/null 2>&1 || true
    fi
}

# 检查文件是否为 PNG 且大小合理（>10KB）
is_valid_png() {
    [ -f "$1" ] || return 1
    SZ=$(wc -c < "$1" 2>/dev/null | tr -d ' ')
    [ -n "$SZ" ] && [ "$SZ" -gt 10000 ] || return 1
    SIG=$(dd if="$1" bs=1 skip=1 count=3 2>/dev/null)
    [ "$SIG" = "PNG" ]
}

# 覆盖所有 bg_ss*.png，让系统原生屏保无论抽到哪个编号都是这张图
apply_screensaver() {
    SRC="$1"
    SS_DIR=$(get_ss_dir)
    [ -d "$SS_DIR" ] || { log_msg "ERR: screensaver dir not found: $SS_DIR"; return 1; }

    if [ ! -f "$BACKUP_DIR/.done" ]; then
        mkdir -p "$BACKUP_DIR"
        cp "$SS_DIR"/bg_ss*.png "$BACKUP_DIR/" 2>/dev/null
        touch "$BACKUP_DIR/.done"
        log_msg "original screensavers backed up to $BACKUP_DIR"
    fi

    if [ "$SS_DIR" != "${SS_DIR#/usr/}" ]; then
        /usr/sbin/mntroot rw >/dev/null 2>&1 || mntroot rw >/dev/null 2>&1 || mount -o remount,rw / >/dev/null 2>&1 || true
    fi

    CNT=0
    for f in "$SS_DIR"/bg_ss*.png; do
        [ -e "$f" ] || continue
        cp "$SRC" "$f" 2>/dev/null && CNT=$((CNT + 1))
    done
    sync

    if [ "$SS_DIR" != "${SS_DIR#/usr/}" ]; then
        /usr/sbin/mntroot ro >/dev/null 2>&1 || mntroot ro >/dev/null 2>&1 || mount -o remount,ro / >/dev/null 2>&1 || true
    fi

    cp "$SRC" "$DATA_DIR/today.png" 2>/dev/null || true
    log_msg "applied screensaver ($1) to $CNT files in $SS_DIR"
    [ "$CNT" -gt 0 ]
}

# 找到可用的离线 Top50 目录（优先 /mnt/us/kindle-calendar/top50）
get_offline_dir() {
    if ls "$OFFLINE_DIR"/??.png >/dev/null 2>&1; then
        echo "$OFFLINE_DIR"
    elif ls "$EXT_DIR/top50"/??.png >/dev/null 2>&1; then
        echo "$EXT_DIR/top50"
    else
        echo "$OFFLINE_DIR"
    fi
}

offline_count() {
    ODIR=$(get_offline_dir)
    N=0
    for f in "$ODIR"/*.png; do
        [ -e "$f" ] && N=$((N + 1))
    done
    echo "$N"
}

# 按北京时间天数对 50 取模，每天 00:00 自动轮换一张（无需任何网络）
today_offline_index() {
    DAYS=$(( ($(date +%s) + 28800) / 86400 ))
    echo $(( (DAYS % 50) + 1 ))
}

# 换上今天的离线精选卡。force=1 时强制换；否则今天已有在线卡或已换过离线卡则跳过
apply_offline_card() {
    FORCE="${1:-0}"
    TODAY=$(bj_date)
    [ -n "$TODAY" ] || return 1
    LAST_OK=$(cat "$DATA_DIR/last_success_date" 2>/dev/null | tr -d '\r\n ')
    if [ "$FORCE" != "1" ] && [ "$LAST_OK" = "$TODAY" ]; then
        return 0
    fi
    LAST_OFF=$(cat "$DATA_DIR/last_offline_date" 2>/dev/null | tr -d '\r\n ')
    if [ "$FORCE" != "1" ] && [ "$LAST_OFF" = "$TODAY" ]; then
        return 0
    fi

    ODIR=$(get_offline_dir)
    IDX=$(today_offline_index)
    FN=$(printf "%02d.png" "$IDX" 2>/dev/null)
    SRC=""
    [ -n "$FN" ] && [ -f "$ODIR/$FN" ] && SRC="$ODIR/$FN"
    if [ -z "$SRC" ]; then
        for f in "$ODIR"/*.png; do
            if [ -f "$f" ]; then SRC="$f"; break; fi
        done
    fi
    [ -n "$SRC" ] || { log_msg "offline pool empty, cannot apply offline card"; return 1; }

    if apply_screensaver "$SRC"; then
        echo "$TODAY" > "$DATA_DIR/last_offline_date"
        log_msg "offline Top50 card applied: $FN (idx=$IDX)"
        return 0
    fi
    return 1
}

# 通用下载到指定文件（curl / wget 双兜底，忽略自签名证书）
http_fetch() {
    URL="$1"
    OUT="$2"
    MT="${3:-30}"
    rm -f "$OUT"
    if command -v curl >/dev/null 2>&1; then
        curl -k -L -s --connect-timeout 12 --max-time "$MT" -o "$OUT" "$URL"
    fi
    if [ ! -s "$OUT" ] && command -v wget >/dev/null 2>&1; then
        wget -T 20 -t 1 --no-check-certificate -O "$OUT" "$URL" >/dev/null 2>&1 || \
            wget -T 20 -t 1 -O "$OUT" "$URL" --no-check-certificate >/dev/null 2>&1
    fi
}

# 在 Wi-Fi 已开启的前提下，补齐离线 Top50 图库（本地不足 40 张时才下载）
ensure_offline_pool() {
    [ -z "$PACK_URL" ] && return 1
    case "$PACK_URL" in *YOUR_*) return 1 ;; esac
    mkdir -p "$OFFLINE_DIR"
    N=0
    for f in "$OFFLINE_DIR"/??.png; do [ -e "$f" ] && N=$((N + 1)); done
    [ "$N" -ge 40 ] && return 0

    log_msg "offline pool incomplete ($N), fetching pack from $PACK_URL"
    PKG="$DATA_DIR/offline_pack.tar.gz"
    http_fetch "$PACK_URL" "$PKG" 60
    if [ -f "$PKG" ] && [ "$(wc -c < "$PKG" | tr -d ' ')" -gt 200000 ]; then
        if tar -zxf "$PKG" -C "$OFFLINE_DIR" 2>/dev/null || tar -xf "$PKG" -C "$OFFLINE_DIR" 2>/dev/null; then
            sync
            log_msg "offline Top50 pack extracted to $OFFLINE_DIR"
            rm -f "$PKG"
            return 0
        fi
    fi
    rm -f "$PKG"
    log_msg "WARN: offline pack download/extract failed"
    return 1
}

# 联网拉取「今日日期+实时天气」图。无论成败，脚本自己开的 Wi-Fi 都会关回。
do_download() {
    [ -z "$IMAGE_URL" ] && { log_msg "ERR: IMAGE_URL empty"; return 1; }
    case "$IMAGE_URL" in
        *YOUR_*) log_msg "ERR: please edit IMAGE_URL in bin/config.sh"; return 1 ;;
    esac

    WAS_ON=0
    wifi_enabled && WAS_ON=1
    if [ "$WAS_ON" = "0" ]; then
        log_msg "stealth Wi-Fi ON..."
        set_wifi 1
        sleep 6
    fi

    # 老固件时间不准会导致 HTTPS 异常，顺手校时（失败忽略）
    command -v ntpdate >/dev/null 2>&1 && ntpdate -u pool.ntp.org >/dev/null 2>&1 || true

    OK=0
    START_TS=$(date +%s)
    for attempt in 1 2 3 4; do
        NOW_TS=$(date +%s)
        [ $((NOW_TS - START_TS)) -gt 90 ] && break
        http_fetch "$IMAGE_URL" "$TMP_PNG" 30
        if is_valid_png "$TMP_PNG"; then
            OK=1
            break
        fi
        rm -f "$TMP_PNG"
        log_msg "online download attempt $attempt failed, retry in 6s..."
        sleep 6
    done

    RESULT=1
    if [ "$OK" = "1" ]; then
        if apply_screensaver "$TMP_PNG"; then
            bj_date > "$DATA_DIR/last_success_date"
            rm -f "$DATA_DIR/last_fail_ts"
            RESULT=0
            log_msg "SUCCESS: online calendar updated for $(bj_date)"
            # 顺便把离线图库补齐，以后断网也能每天轮换
            ensure_offline_pool || true
        fi
    fi
    rm -f "$TMP_PNG"

    if [ "$WAS_ON" = "0" ] && [ "${KEEP_WIFI:-0}" != "1" ]; then
        log_msg "stealth Wi-Fi OFF (restored to original state)"
        set_wifi 0
    fi
    return $RESULT
}
