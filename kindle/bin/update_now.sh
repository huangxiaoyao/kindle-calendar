#!/bin/sh
EXT_DIR="/mnt/us/extensions/kindle-calendar"
. "$EXT_DIR/bin/common.sh"

lipc-set-prop com.lab126.powerd preventScreenSaver 0 >/dev/null 2>&1 || true

if do_download; then
    if command -v eips >/dev/null 2>&1; then
        eips -c >/dev/null 2>&1
        eips 2 4 "Kindle Douban Calendar: Updated OK!" >/dev/null 2>&1
        eips 4 4 "Press power button to sleep and view." >/dev/null 2>&1
    fi
    exit 0
else
    if command -v eips >/dev/null 2>&1; then
        eips -c >/dev/null 2>&1
        eips 2 4 "Update FAILED. Check Wi-Fi / IMAGE_URL / log:" >/dev/null 2>&1
        eips 4 4 "/mnt/us/kindle-calendar/worker.log" >/dev/null 2>&1
    fi
    exit 1
fi
