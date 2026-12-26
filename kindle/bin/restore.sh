#!/bin/sh
EXT_DIR="/mnt/us/extensions/kindle-calendar"
. "$EXT_DIR/bin/common.sh"

sh "$EXT_DIR/bin/worker.sh" stop >/dev/null 2>&1 || true

SS_DIR=$(get_ss_dir)
if [ -d "$BACKUP_DIR" ] && [ -f "$BACKUP_DIR/.done" ]; then
    case "$SS_DIR" in
        /usr/*) mntroot rw >/dev/null 2>&1 || true ;;
    esac
    for f in "$BACKUP_DIR"/bg_ss*.png; do
        [ -e "$f" ] || continue
        BN=$(basename "$f")
        if [ -e "$SS_DIR/$BN" ]; then
            cp "$f" "$SS_DIR/$BN"
        fi
    done
    sync
    case "$SS_DIR" in
        /usr/*) mntroot ro >/dev/null 2>&1 || true ;;
    esac
    log_msg "restored original screensavers from backup"
fi

# 重新打开原生封面/官方屏保流程无需重启 framework，下次休眠即生效
if command -v eips >/dev/null 2>&1; then
    eips -c >/dev/null 2>&1
    eips 2 4 "Original screensaver restored." >/dev/null 2>&1
fi
exit 0
