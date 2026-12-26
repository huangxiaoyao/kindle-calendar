# 豆瓣电影日历锁屏配置（保存时务必保持 UTF-8 + LF 换行）

# 图片固定下载地址（当前选 GitHub Pages；*.github.io 国内直连一般可用）
# deploy_to_kindle.bat 部署时可确认或修改这一行
IMAGE_URL="https://huangxiaoyao.github.io/kindle-calendar/today.png"

# 北京时间几点之后才允许自动联网更新（避免半夜拉昨天的缓存）
DAILY_START_HOUR=6

# 更新完成后是否关闭脚本自己打开的 Wi-Fi：1=保持开，0=关掉省电
KEEP_WIFI=0

# 休眠时每隔多少秒 RTC 自醒检查一次日期（只在发现今天还没更新时才开 Wi-Fi）
WAKE_CHECK_INTERVAL=3600
