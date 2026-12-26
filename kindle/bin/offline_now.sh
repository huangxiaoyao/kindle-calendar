#!/bin/sh
EXT_DIR="/mnt/us/extensions/kindle-calendar"
. "$EXT_DIR/bin/common.sh"

if apply_offline_card 1; then
    if command -v eips >/dev/null 2>&1; then
        eips -c >/dev/null 2>&1
        eips 2 4 "Offline Top50 card applied!" >/dev/null 2>&1
        eips 4 4 "Press power button to view." >/dev/null 2>&1
    fi
    exit 0
else
    if command -v eips >/dev/null 2>&1; then
        eips -c >/dev/null 2>&1
        eips 2 4 "No offline pack yet." >/dev/null 2>&1
        eips 4 4 "Run USB deploy or online update once." >/dev/null 2>&1
    fi
    exit 1
fi
