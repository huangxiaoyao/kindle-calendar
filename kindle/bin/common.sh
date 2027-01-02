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
if [ -z "${PROBE_URL:-}" ] && [ -n "${IMAGE_URL:-}" ]; then
    PROBE_URL="${IMAGE_URL%/*}/status.json"
fi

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

# Wi-Fi 是否真的已连上路由器（开关开着不代表连上了！休眠唤醒后经常假连接）
wifi_connected() {
    C=$(cat /sys/class/net/wlan0/carrier 2>/dev/null | tr -d '\r\n ')
    [ "$C" = "1" ] && return 0
    if command -v lipc-get-prop >/dev/null 2>&1; then
        S=$(lipc-get-prop com.lab126.wifid cmState 2>/dev/null | tr -d '\r\n ')
        [ "$S" = "CONNECTED" ] && return 0
    fi
    return 1
}

# 等待真正连上 Wi-Fi，最多 $1 秒
wait_wifi_connected() {
    MAX="${1:-20}"
    WAITED=0
    while [ "$WAITED" -lt "$MAX" ]; do
        wifi_connected && return 0
        sleep 2
        WAITED=$((WAITED + 2))
    done
    wifi_connected
}

# 真实联网探测：真正 HTTP 访问一次站点。休眠唤醒后 carrier/cmState 常是「假连接」，
# 只有实测能通才算联网正常（探测地址默认取 IMAGE_URL 同目录下的 status.json，很小）
net_probe() {
    PURL="${1:-${PROBE_URL:-}}"
    [ -n "$PURL" ] || return 1
    PF="$DATA_DIR/.net_probe.tmp"
    rm -f "$PF"
    if command -v curl >/dev/null 2>&1; then
        curl -k -s --connect-timeout 4 --max-time 6 -o "$PF" "$PURL" >/dev/null 2>&1 || true
        if [ -s "$PF" ]; then rm -f "$PF"; return 0; fi
    fi
    if command -v wget >/dev/null 2>&1; then
        wget -q -T 6 -t 1 --no-check-certificate -O "$PF" "$PURL" >/dev/null 2>&1 || true
        if [ -s "$PF" ]; then rm -f "$PF"; return 0; fi
    fi
    rm -f "$PF"
    return 1
}

# 等真实联网恢复，最多 $1 秒
wait_net_ok() {
    MAX="${1:-20}"
    WAITED=0
    while [ "$WAITED" -lt "$MAX" ]; do
        net_probe && return 0
        sleep 2
        WAITED=$((WAITED + 2))
    done
    net_probe
}

# 诊断信息（写日志用）
wifi_diag() {
    echo "carrier=$(cat /sys/class/net/wlan0/carrier 2>/dev/null | tr -d '\r\n ') cmState=$(lipc-get-prop com.lab126.wifid cmState 2>/dev/null | tr -d '\r\n ') powerd=$(lipc-get-prop com.lab126.powerd state 2>/dev/null | tr -d '\r\n ')"
}

# 让 Wi-Fi 真正可用：先 wpa_cli reconnect；仍不通就关开一次射频（休眠唤醒后开关标志是 1，
# 但无线射频/链路可能实际没醒，必须彻底关开一次才会重新关联拿 IP）。结束时保持 Wi-Fi 开启。
wifi_reconnect() {
    if command -v wpa_cli >/dev/null 2>&1; then
        wpa_cli -i wlan0 reconnect >/dev/null 2>&1 || true
    fi
    wait_net_ok 8 && return 0
    log_msg "reconnect alone not enough ($(wifi_diag)), toggling Wi-Fi radio off/on..."
    set_wifi 0
    sleep 2
    set_wifi 1
    wait_wifi_connected 15 || true
    wait_net_ok 15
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

# 若设备此时处于屏保/休眠态（如被 RTC 闹钟唤醒后在后台更新），用 eips 全刷让新图立即显示
# 用户主动使用设备（state=Active）时绝不抢屏
refresh_screen_if_asleep() {
    SRC="$1"
    ST=$(lipc-get-prop com.lab126.powerd state 2>/dev/null | tr -d '\r\n ')
    case "$ST" in
        screenSaver|suspended|readyToSuspend)
            if command -v eips >/dev/null 2>&1; then
                eips -f -c >/dev/null 2>&1 || true
                eips -f -g "$SRC" >/dev/null 2>&1 || true
                log_msg "screen refreshed via eips (powerd state=$ST)"
            fi
            ;;
    esac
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
# 结果码写入 LAST_HTTP_RC（curl/wget 的退出码，0=成功），便于日志排查
http_fetch() {
    URL="$1"
    OUT="$2"
    MT="${3:-30}"
    LAST_HTTP_RC=1
    rm -f "$OUT"
    if command -v curl >/dev/null 2>&1; then
        curl -k -L -s --connect-timeout 12 --max-time "$MT" -o "$OUT" "$URL"
        LAST_HTTP_RC=$?
    fi
    if [ ! -s "$OUT" ] && command -v wget >/dev/null 2>&1; then
        wget -T 20 -t 1 --no-check-certificate -O "$OUT" "$URL" >/dev/null 2>&1 || \
            wget -T 20 -t 1 -O "$OUT" "$URL" --no-check-certificate >/dev/null 2>&1
        LAST_HTTP_RC=$?
    fi
    [ -s "$OUT" ] && [ "$LAST_HTTP_RC" != "0" ] && LAST_HTTP_RC=0
    return 0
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

# 联网拉取「今日日期+实时天气」图。
# 规则：原本 Wi-Fi 关着 -> 偷开，结束后（无论成败）关回；原本开着 -> 结束后保持开着。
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
        wait_wifi_connected 25 || log_msg "warn: Wi-Fi not connected yet after 25s"
        if ! wait_net_ok 10; then
            log_msg "stealth Wi-Fi shows ON but real probe failed ($(wifi_diag)), waking radio..."
            wifi_reconnect || true
        fi
    else
        # 开关/链路标志开着不等于能上网：休眠唤醒后常见「标志全对但射频没醒」，必须真实探测
        if wifi_connected && net_probe; then
            log_msg "Wi-Fi already ON and connected (probe ok)"
        else
            log_msg "Wi-Fi ON but real probe failed ($(wifi_diag)), reconnecting/waking radio..."
            wifi_reconnect || log_msg "warn: Wi-Fi still not usable after reconnect ($(wifi_diag))"
        fi
    fi

    # 老固件时间不准会导致 HTTPS 异常，顺手校时；后台跑最多等 8 秒，避免 ntpdate 卡死主流程
    if command -v ntpdate >/dev/null 2>&1; then
        ntpdate -u pool.ntp.org >/dev/null 2>&1 &
        NTP_PID=$!
        NTP_WAIT=0
        while kill -0 "$NTP_PID" 2>/dev/null && [ "$NTP_WAIT" -lt 8 ]; do
            sleep 1
            NTP_WAIT=$((NTP_WAIT + 1))
        done
        kill "$NTP_PID" 2>/dev/null || true
    fi

    OK=0
    START_TS=$(date +%s)
    for attempt in 1 2 3 4 5; do
        NOW_TS=$(date +%s)
        [ $((NOW_TS - START_TS)) -gt 240 ] && break
        http_fetch "$IMAGE_URL" "$TMP_PNG" 30
        if is_valid_png "$TMP_PNG"; then
            OK=1
            break
        fi
        rm -f "$TMP_PNG"
        # 失败时先判真实联网：不通就把无线射频重新唤醒一次，通了则只是对端/网络抖动
        if ! net_probe; then
            log_msg "attempt $attempt failed (curl_rc=${LAST_HTTP_RC:-?}, no real connectivity), re-enabling radio..."
            wifi_reconnect || true
        else
            log_msg "attempt $attempt failed (curl_rc=${LAST_HTTP_RC:-?}, net ok), retry in 3s..."
        fi
        sleep 3
    done

    RESULT=1
    if [ "$OK" = "1" ]; then
        if apply_screensaver "$TMP_PNG"; then
            bj_date > "$DATA_DIR/last_success_date"
            rm -f "$DATA_DIR/last_fail_ts"
            RESULT=0
            log_msg "SUCCESS: online calendar updated for $(bj_date)"
            # 若是被 RTC 唤醒后在屏保态更新的，立即全刷屏幕显示新图
            refresh_screen_if_asleep "$TMP_PNG"
            # 顺便把离线图库补齐，以后断网也能每天轮换
            ensure_offline_pool || true
        fi
    else
        # 记录失败时 Wi-Fi 是否本来开着，worker 据此决定下次重试间隔（开着时 15 分钟，偷开时 2 小时）
        echo "$WAS_ON" > "$DATA_DIR/last_fail_was_on"
    fi
    rm -f "$TMP_PNG"

    if [ "$WAS_ON" = "0" ] && [ "${KEEP_WIFI:-0}" != "1" ]; then
        log_msg "stealth Wi-Fi OFF (restored to original state)"
        set_wifi 0
    fi
    return $RESULT
}
