# 豆瓣电影日历锁屏配置（保存时务必保持 UTF-8 + LF 换行）

# 图片固定下载地址（默认走国内极狐 GitLab 原图接口，极快、不缓存旧图）
# deploy_to_kindle.bat 部署时会引导你输入极狐用户名并自动替换下面这行
IMAGE_URL="https://jihulab.com/api/v4/projects/YOUR_JIHULAB_USER%2Fkindle-calendar/repository/files/today.png/raw?ref=image"

# 北京时间几点之后才允许自动联网更新（避免半夜拉昨天的缓存）
DAILY_START_HOUR=6

# 更新完成后是否关闭脚本自己打开的 Wi-Fi：1=保持开，0=关掉省电
KEEP_WIFI=0

# 休眠时每隔多少秒 RTC 自醒检查一次日期（只在发现今天还没更新时才开 Wi-Fi）
WAKE_CHECK_INTERVAL=3600
