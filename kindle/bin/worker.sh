#!/bin/sh
# 每日自动更新守护脚本：检查「今天是否已更新」，未更新且已过设定小时则拉取一次。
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
    FAIL_TS=0
    while [ ! -f "$STOP_FLAG" ]; do
        # 给 powerd 设 RTC 定时自醒（设备休眠期间脚本 sleep 会被冻结，醒来后继续）
        lipc-set-prop -i com.lab126.powerd rtcWakeup "${WAKE_CHECK_INTERVAL:-3600}" >/dev/null 2>&1 || true

        # USB 连接电脑时不刷 rootfs
        if mount 2>/dev/null | grep -q ' on /mnt/us type '; then
            TODAY=$(bj_date)
            HOUR=$(bj_hour)
            LAST_OK=$(cat "$DATA_DIR/last_success_date" 2>/dev/null | tr -d '\r\n ')
            NOW_TS=$(date +%s)
            NEED=0
            if [ "$LAST_OK" != "$TODAY" ] && [ -n "$HOUR" ] && [ "$HOUR" -ge "${DAILY_START_HOUR:-6}" ]; then
                # 失败后至少间隔 2 小时再重试，避免频繁开 Wi-Fi 耗电
                if [ $((NOW_TS - FAIL_TS)) -gt 7200 ]; then
                    NEED=1
                fi
            fi
            if [ "$NEED" = "1" ]; then
                log_msg "auto update triggered (today=$TODAY, hour=$HOUR)"
                do_download || FAIL_TS=$(date +%s)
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
        # 写 crond 守护（每分钟检查一次，掉线自动拉起，重启后自启）
        /usr/sbin/mntroot rw >/dev/null 2>&1 || mntroot rw >/dev/null 2>&1 || true
        mkdir -p /etc/cron.d
        cat > "$CRON_FILE" <<EOF
* * * * * root /bin/sh $EXT_DIR/bin/worker.sh keeper >/dev/null 2>&1
EOF
        /usr/sbin/mntroot ro >/dev/null 2>&1 || mntroot ro >/dev/null 2>&1 || true
        # 启动后台进程（子 shell 包裹脱离 KUAL 父进程）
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
