#!/bin/sh
# 每日自动更新守护：
# 1) wake 守护：按 Kindle powerd 规范，在 readyToSuspend 事件里设置 rtcWakeup 定时自醒；
#    休眠期间只有这种设置方式才真正有效（平时设置会被 powerd 在休眠前覆盖）。
# 2) run 守护：每 5 秒轻量检查；每天先零流量换上 Top50 离线卡，过点后尝试偷开 Wi-Fi 升级在线图。
#    - 原本 Wi-Fi 关着：结束后关回（偷开必关回）
#    - 原本 Wi-Fi 开着：结束后保持开着，且失败后只需 15 分钟即可重试（不额外耗电）
EXT_DIR="/mnt/us/extensions/kindle-calendar"
DATA_DIR="/mnt/us/kindle-calendar"
. "$EXT_DIR/bin/common.sh"

PID_FILE="$DATA_DIR/worker.pid"
WAKE_PID_FILE="$DATA_DIR/wake.pid"
STOP_FLAG="$DATA_DIR/worker.stop"
CRON_FILE="/etc/cron.d/kindle-calendar-keeper"

is_running() {
    [ -f "$PID_FILE" ] || return 1
    P=$(cat "$PID_FILE" 2>/dev/null)
    [ -n "$P" ] && [ -d "/proc/$P" ] && return 0
    return 1
}

is_wake_running() {
    [ -f "$WAKE_PID_FILE" ] || return 1
    P=$(cat "$WAKE_PID_FILE" 2>/dev/null)
    [ -n "$P" ] && [ -d "/proc/$P" ] && return 0
    return 1
}

kill_workers() {
    if [ -f "$PID_FILE" ]; then
        kill "$(cat "$PID_FILE" 2>/dev/null)" 2>/dev/null || true
    fi
    if [ -f "$WAKE_PID_FILE" ]; then
        kill "$(cat "$WAKE_PID_FILE" 2>/dev/null)" 2>/dev/null || true
    fi
    if command -v killall >/dev/null 2>&1; then
        killall lipc-wait-event >/dev/null 2>&1 || true
    fi
    rm -f "$PID_FILE" "$WAKE_PID_FILE"
}

# 是否允许再次尝试在线下载：
# - 从没失败过 -> 允许
# - 上次失败时 Wi-Fi 本开/或当前 Wi-Fi 开着 -> 短间隔（默认 15 分钟，不额外耗电）
# - 上次是偷开 Wi-Fi 失败且当前仍关着 -> 长间隔（默认 2 小时，省电）
retry_allowed() {
    FAIL_TS=$(cat "$DATA_DIR/last_fail_ts" 2>/dev/null | tr -d '\r\n ')
    case "$FAIL_TS" in ''|*[!0-9]*) FAIL_TS=0 ;; esac
    [ "$FAIL_TS" -eq 0 ] && return 0
    WAS_ON_AT_FAIL=$(cat "$DATA_DIR/last_fail_was_on" 2>/dev/null | tr -d '\r\n ')
    if [ "$WAS_ON_AT_FAIL" = "1" ] || wifi_enabled; then
        LIMIT="${RETRY_INTERVAL_ON_SEC:-900}"
    else
        LIMIT="${RETRY_INTERVAL_SEC:-7200}"
    fi
    NOW_TS=$(date +%s)
    [ $((NOW_TS - FAIL_TS)) -gt "$LIMIT" ]
}

# 主轮询：只做轻量本地检查，5 秒一轮，唤醒后最多 5 秒就会触发当日更新
run_loop() {
    rm -f "$STOP_FLAG"
    echo $$ > "$PID_FILE"
    log_msg "worker started (pid=$$, poll=5s, rtcWakeup=${WAKE_CHECK_INTERVAL:-3600}s)"
    while [ ! -f "$STOP_FLAG" ]; do
        # USB 连接电脑时不刷 rootfs
        if mount 2>/dev/null | grep -q ' on /mnt/us type '; then
            TODAY=$(bj_date)
            HOUR=$(bj_hour)
            LAST_OK=$(cat "$DATA_DIR/last_success_date" 2>/dev/null | tr -d '\r\n ')
            if [ -n "$TODAY" ] && [ "$LAST_OK" != "$TODAY" ]; then
                # 第 1 步：离线卡先顶上（每天一张不重复，零流量）
                apply_offline_card 0
                # 第 2 步：过点后尝试在线升级（失败限流）
                if [ -n "$HOUR" ] && [ "$HOUR" -ge "${DAILY_START_HOUR:-6}" ]; then
                    if retry_allowed; then
                        log_msg "auto online update triggered (today=$TODAY, hour=$HOUR)"
                        if do_download; then
                            rm -f "$DATA_DIR/last_fail_ts"
                        else
                            date +%s > "$DATA_DIR/last_fail_ts"
                            log_msg "online update failed, will retry per interval (was_on=$(cat "$DATA_DIR/last_fail_was_on" 2>/dev/null))"
                        fi
                    fi
                fi
            fi
        fi
        sleep 5
    done
    rm -f "$PID_FILE"
    log_msg "worker exited"
}

# 计算下一次 RTC 唤醒应隔多少秒（北京时间）：
# - 今天在线图已成功更新 -> 直接睡到明天 00:05（换离线卡）或明天 06:02（拉在线图），白天不再无谓醒来
# - 今天还没更新且未到 06:02 -> 睡到 00:05（如果还没换离线卡）或 06:02
# - 今天已过 06:02 仍未更新 -> 按失败限流间隔唤醒重试（开着 Wi-Fi 15 分钟 / 偷开失败 2 小时）
next_wake_delay() {
    TODAY=$(bj_date)
    LAST_OK=$(cat "$DATA_DIR/last_success_date" 2>/dev/null | tr -d '\r\n ')
    LAST_OFF=$(cat "$DATA_DIR/last_offline_date" 2>/dev/null | tr -d '\r\n ')
    NOW_SOD=$(( ( $(date +%s) + 28800 ) % 86400 ))
    START_SOD=$(( ${DAILY_START_HOUR:-6} * 3600 + 120 ))
    OFF_SOD=300
    NEXT_DAY_START=$(( 86400 + START_SOD ))

    if [ "$LAST_OK" = "$TODAY" ]; then
        if [ "$NOW_SOD" -lt "$OFF_SOD" ] && [ "$LAST_OFF" != "$TODAY" ]; then
            echo $(( OFF_SOD - NOW_SOD ))
        else
            echo $(( NEXT_DAY_START - NOW_SOD ))
        fi
        return
    fi

    if [ "$NOW_SOD" -lt "$START_SOD" ]; then
        if [ "$LAST_OFF" != "$TODAY" ] && [ "$NOW_SOD" -lt "$OFF_SOD" ]; then
            echo $(( OFF_SOD - NOW_SOD ))
        else
            echo $(( START_SOD - NOW_SOD ))
        fi
        return
    fi

    FAIL_TS=$(cat "$DATA_DIR/last_fail_ts" 2>/dev/null | tr -d '\r\n ')
    case "$FAIL_TS" in ''|*[!0-9]*) FAIL_TS=0 ;; esac
    if [ "$FAIL_TS" -eq 0 ]; then
        echo 60
        return
    fi
    WAS_ON=$(cat "$DATA_DIR/last_fail_was_on" 2>/dev/null | tr -d '\r\n ')
    if [ "$WAS_ON" = "1" ] || wifi_enabled; then
        LIM="${RETRY_INTERVAL_ON_SEC:-900}"
    else
        LIM="${RETRY_INTERVAL_SEC:-7200}"
    fi
    REMAIN=$(( LIM - ( $(date +%s) - FAIL_TS ) ))
    [ "$REMAIN" -lt 60 ] && REMAIN=60
    echo "$REMAIN"
}

# 事件守护：只有在 readyToSuspend（设备即将休眠）时设置 rtcWakeup 才会被 powerd 保留
wake_loop() {
    echo $$ > "$WAKE_PID_FILE"
    if ! command -v lipc-wait-event >/dev/null 2>&1; then
        log_msg "wake: lipc-wait-event not found, fallback periodic rtcWakeup"
        while [ ! -f "$STOP_FLAG" ]; do
            lipc-set-prop -i com.lab126.powerd rtcWakeup "${WAKE_CHECK_INTERVAL:-3600}" >/dev/null 2>&1 || true
            sleep 60
        done
        rm -f "$WAKE_PID_FILE"
        return 0
    fi
    log_msg "wake: listening powerd events (readyToSuspend/wakeupFromSuspend)"
    while [ ! -f "$STOP_FLAG" ]; do
        lipc-wait-event -m com.lab126.powerd 'readyToSuspend,wakeupFromSuspend,goingToScreenSaver' 2>/dev/null | while read -r EV; do
            [ -f "$STOP_FLAG" ] && break
            case "$EV" in
                *readyToSuspend*)
                    DELAY=$(next_wake_delay)
                    case "$DELAY" in ''|*[!0-9]*) DELAY="${WAKE_CHECK_INTERVAL:-3600}" ;; esac
                    [ "$DELAY" -lt 30 ] && DELAY=30
                    lipc-set-prop -i com.lab126.powerd rtcWakeup "$DELAY" >/dev/null 2>&1 || true
                    log_msg "wake: readyToSuspend -> rtcWakeup=${DELAY}s"
                    ;;
                *wakeupFromSuspend*)
                    date +%s > "$DATA_DIR/last_wakeup_ts" 2>/dev/null || true
                    TODAY=$(bj_date)
                    LAST_OK=$(cat "$DATA_DIR/last_success_date" 2>/dev/null | tr -d '\r\n ')
                    if [ "$LAST_OK" != "$TODAY" ]; then
                        log_msg "wake: wakeupFromSuspend (today not updated yet -> worker will handle)"
                    fi
                    ;;
            esac
        done
        sleep 3
    done
    rm -f "$WAKE_PID_FILE"
}

case "${1:-start}" in
    run)
        run_loop
        ;;
    wake)
        wake_loop
        ;;
    start)
        rm -f "$STOP_FLAG"
        # 总是重启，确保加载的是最新脚本（避免旧进程在内存里赖着不走）
        if is_running || is_wake_running; then
            log_msg "worker already running, restarting to load latest scripts"
            kill_workers
            sleep 1
        fi
        # 立即先换一张今天的离线精选（如果今天还没换在线图）
        apply_offline_card 0 || true
        /usr/sbin/mntroot rw >/dev/null 2>&1 || mntroot rw >/dev/null 2>&1 || true
        mkdir -p /etc/cron.d
        cat > "$CRON_FILE" <<EOF
* * * * * root /bin/sh $EXT_DIR/bin/worker.sh keeper >/dev/null 2>&1
EOF
        /usr/sbin/mntroot ro >/dev/null 2>&1 || mntroot ro >/dev/null 2>&1 || true
        ( sh "$EXT_DIR/bin/worker.sh" wake >/dev/null 2>&1 & )
        ( sh "$EXT_DIR/bin/worker.sh" run >/dev/null 2>&1 & )
        log_msg "start requested"
        ;;
    keeper)
        if [ ! -f "$STOP_FLAG" ]; then
            if ! is_wake_running; then
                ( sh "$EXT_DIR/bin/worker.sh" wake >/dev/null 2>&1 & )
            fi
            if ! is_running; then
                ( sh "$EXT_DIR/bin/worker.sh" run >/dev/null 2>&1 & )
            fi
        fi
        ;;
    stop)
        touch "$STOP_FLAG"
        kill_workers
        /usr/sbin/mntroot rw >/dev/null 2>&1 || mntroot rw >/dev/null 2>&1 || true
        rm -f "$CRON_FILE"
        /usr/sbin/mntroot ro >/dev/null 2>&1 || mntroot ro >/dev/null 2>&1 || true
        log_msg "worker stopped by user"
        ;;
esac
exit 0
