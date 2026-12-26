#!/bin/sh
# 公共函数库（Kindle busybox ash 兼容，必须 LF 换行）

PATH="/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-/usr/bin:/bin}"
export PATH

EXT_DIR="/mnt/us/extensions/kindle-calendar"
DATA_DIR="/mnt/us/kindle-calendar"
BACKUP_DIR="$DATA_DIR/orig_backup"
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

# 覆盖所有 bg_ss*.png，让系统原生屏保无论抽到哪个编号都是今天的图
apply_screensaver() {
    SRC="$1"
    SS_DIR=$(get_ss_dir)
    [ -d "$SS_DIR" ] || { log_msg "ERR: screensaver dir not found: $SS_DIR"; return 1; }

    # 首次写入前备份原图到 /mnt/us（只需备份一次）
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
    log_msg "applied screensaver to $CNT files in $SS_DIR"
    [ "$CNT" -gt 0 ]
}

# 下载 + 应用一次。返回 0 表示成功。
do_download() {
    [ -z "$IMAGE_URL" ] && { log_msg "ERR: IMAGE_URL empty"; return 1; }
    case "$IMAGE_URL" in
        *YOUR_*) log_msg "ERR: please edit IMAGE_URL in bin/config.sh"; return 1 ;;
    esac

    WAS_ON=0
    wifi_enabled && WAS_ON=1
    if [ "$WAS_ON" = "0" ]; then
        log_msg "turning Wi-Fi on..."
        set_wifi 1
    fi

    # 校时（老固件时间不准会导致 HTTPS 校验失败），失败忽略
    command -v ntpdate >/dev/null 2>&1 && ntpdate -u pool.ntp.org >/dev/null 2>&1 || true

    OK=0
    START_TS=$(date +%s)
    for attempt in 1 2 3 4 5; do
        NOW_TS=$(date +%s)
        [ $((NOW_TS - START_TS)) -gt 100 ] && break

        rm -f "$TMP_PNG"
        if command -v curl >/dev/null 2>&1; then
            curl -k -L -s --connect-timeout 15 --max-time 40 -o "$TMP_PNG" "$IMAGE_URL"
        fi
        if ! is_valid_png "$TMP_PNG"; then
            rm -f "$TMP_PNG"
            if command -v wget >/dev/null 2>&1; then
                wget -T 25 -t 1 --no-check-certificate -O "$TMP_PNG" "$IMAGE_URL" >/dev/null 2>&1 || \
                wget -T 25 -t 1 -O "$TMP_PNG" "$IMAGE_URL" --no-check-certificate >/dev/null 2>&1
            fi
        fi

        if is_valid_png "$TMP_PNG"; then
            OK=1
            break
        fi
        log_msg "download attempt $attempt failed, retry in 8s..."
        sleep 8
    done

    RESULT=1
    if [ "$OK" = "1" ]; then
        if apply_screensaver "$TMP_PNG"; then
            bj_date > "$DATA_DIR/last_success_date"
            RESULT=0
            log_msg "SUCCESS: calendar updated for $(bj_date)"
        fi
    fi
    rm -f "$TMP_PNG"

    if [ "$WAS_ON" = "0" ] && [ "${KEEP_WIFI:-0}" != "1" ]; then
        log_msg "turning Wi-Fi off (power saving)"
        set_wifi 0
    fi
    return $RESULT
}
