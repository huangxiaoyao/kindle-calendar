#!/bin/sh
EXT_DIR="/mnt/us/extensions/kindle-calendar"
. "$EXT_DIR/bin/common.sh"

lipc-set-prop com.lab126.powerd preventScreenSaver 0 >/dev/null 2>&1 || true

if do_download; then
    if command -v eips >/dev/null 2>&1; then
        eips -c >/dev/null 2>&1
        eips 2 4 "Updated OK! Online calendar." >/dev/null 2>&1
        eips 4 4 "Press power button to view." >/dev/null 2>&1
    fi
    exit 0
else
    # 在线失败也保证屏幕有一张精选电影卡，绝不停在昨天
    apply_offline_card 1 >/dev/null 2>&1 || true
    if command -v eips >/dev/null 2>&1; then
        eips -c >/dev/null 2>&1
        if [ "$(offline_count)" -gt 0 ]; then
            eips 2 4 "Offline Top50 card applied." >/dev/null 2>&1
            eips 4 4 "Wi-Fi download failed." >/dev/null 2>&1
        else
            eips 2 4 "Update failed. Check log:" >/dev/null 2>&1
            eips 4 4 "kindle-calendar/worker.log" >/dev/null 2>&1
        fi
    fi
    exit 1
fi
