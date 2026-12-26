#!/bin/sh
# 每日自动更新守护脚本：
# 1) 每天先零流量换上本地 Top50 滚动卡（不开 Wi-Fi 也有当天的图）；
# 2) 到设定小时后再偷开 Wi-Fi 升级为「今日日期+实时天气」在线图，拉完把 Wi-Fi 恢复原状。
EXT_DIR="/mnt/us/extensions/kindle-calendar"
DATA_DIR="/mnt/us/kindle-calendar"
. "$EXT_DIR/bin/common.sh"

PID_FILE="$DATA_DIR/worker.pid"
STOP_FLAG="$DATA_DIR/worker.stop"
CRON_FILE="/etc/cron.d/kindle-calendar-keeper"

is_running() {
    [ -f "$PID_FILE" ] || return 1
    P=$(cat "$PID_FILE" 2>/dev/null)
    [ -n "$P" ] && [ -d "/proc/$P" ] && return 0
    return 1
}

run_loop() {
    rm -f "$STOP_FLAG"
    echo $$ > "$PID_FILE"
    log_msg "worker started (pid=$$)"
    while [ ! -f "$STOP_FLAG" ]; do
        # 给 powerd 设 RTC 定时自醒（休眠期间 sleep 冻结，唤醒后继续检查）
        lipc-set-prop -i com.lab126.powerd rtcWakeup "${WAKE_CHECK_INTERVAL:-3600}" >/dev/null 2>&1 || true

        # USB 连接电脑时不刷 rootfs
        if mount 2>/dev/null | grep -q ' on /mnt/us type '; then
            TODAY=$(bj_date)
            HOUR=$(bj_hour)
            LAST_OK=$(cat "$DATA_DIR/last_success_date" 2>/dev/null | tr -d '\r\n ')
            if [ -n "$TODAY" ] && [ "$LAST_OK" != "$TODAY" ]; then
                # 第 1 步：离线卡先顶上（每天一张不重复）
                apply_offline_card 0
                # 第 2 步：尝试偷开 Wi-Fi 升级在线版（失败按文件时间戳限流）
                if [ -n "$HOUR" ] && [ "$HOUR" -ge "${DAILY_START_HOUR:-6}" ]; then
                    NOW_TS=$(date +%s)
                    FAIL_TS=$(cat "$DATA_DIR/last_fail_ts" 2>/dev/null | tr -d '\r\n ')
                    case "$FAIL_TS" in ''|*[!0-9]*) FAIL_TS=0 ;; esac
                    if [ $((NOW_TS - FAIL_TS)) -gt "${RETRY_INTERVAL_SEC:-7200}" ]; then
                        log_msg "auto online update triggered (today=$TODAY, hour=$HOUR)"
                        if do_download; then
                            rm -f "$DATA_DIR/last_fail_ts"
                        else
                            date +%s > "$DATA_DIR/last_fail_ts"
                            log_msg "online update failed, next retry after interval"
                        fi
                    fi
                fi
            fi
        fi
        sleep 60
    done
    rm -f "$PID_FILE"
    log_msg "worker exited"
}

case "${1:-start}" in
    run)
        run_loop
        ;;
    start)
        rm -f "$STOP_FLAG"
        if is_running; then
            log_msg "worker already running"
            exit 0
        fi
        # 立即先换一张今天的离线精选（如果今天还没换在线图）
        apply_offline_card 0 || true
        /usr/sbin/mntroot rw >/dev/null 2>&1 || mntroot rw >/dev/null 2>&1 || true
        mkdir -p /etc/cron.d
        cat > "$CRON_FILE" <<EOF
* * * * * root /bin/sh $EXT_DIR/bin/worker.sh keeper >/dev/null 2>&1
EOF
        /usr/sbin/mntroot ro >/dev/null 2>&1 || mntroot ro >/dev/null 2>&1 || true
        ( sh "$EXT_DIR/bin/worker.sh" run >/dev/null 2>&1 & )
        log_msg "start requested"
        ;;
    keeper)
        if [ ! -f "$STOP_FLAG" ] && ! is_running; then
            ( sh "$EXT_DIR/bin/worker.sh" run >/dev/null 2>&1 & )
        fi
        ;;
    stop)
        touch "$STOP_FLAG"
        if [ -f "$PID_FILE" ]; then
            kill "$(cat "$PID_FILE" 2>/dev/null)" 2>/dev/null || true
        fi
        rm -f "$PID_FILE"
        /usr/sbin/mntroot rw >/dev/null 2>&1 || mntroot rw >/dev/null 2>&1 || true
        rm -f "$CRON_FILE"
        /usr/sbin/mntroot ro >/dev/null 2>&1 || mntroot ro >/dev/null 2>&1 || true
        log_msg "worker stopped by user"
        ;;
esac
exit 0
