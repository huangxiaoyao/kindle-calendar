#!/bin/sh
# 关闭系统防休眠；同时清掉宝宝乐园的 nosleep.flag，避免下次进宝宝乐园又把锁屏关掉。
lipc-set-prop com.lab126.powerd preventScreenSaver 0 >/dev/null 2>&1 || true
rm -f /mnt/us/extensions/baby-playground/bin/nosleep.flag 2>/dev/null || true
if command -v eips >/dev/null 2>&1; then
    eips -c >/dev/null 2>&1
    eips 2 4 "Auto lock screen: ON" >/dev/null 2>&1
fi
exit 0
