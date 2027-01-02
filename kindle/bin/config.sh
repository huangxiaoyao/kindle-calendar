# 豆瓣电影日历锁屏配置（保存时务必保持 UTF-8 + LF 换行）

# 图片固定下载地址（GitHub Pages；*.github.io 国内直连一般可用）
IMAGE_URL="https://huangxiaoyao.github.io/kindle-calendar/today.png"

# 真实联网探测地址（很小；Wi-Fi 标志可能是假连接，用一次真实 HTTP 请求判断网络是否通）
PROBE_URL="https://huangxiaoyao.github.io/kindle-calendar/status.json"

# Top 50 离线精选图库压缩包（断网时本地滚动用；联网时若本地不足 50 张会自动补齐）
PACK_URL="https://huangxiaoyao.github.io/kindle-calendar/offline_top50.tar.gz"

# 北京时间几点之后才允许自动偷开 Wi-Fi 拉在线图（离线 Top50 换图不受此限制，到 0 点就换）
DAILY_START_HOUR=6

# 偷开 Wi-Fi 拉完后是否保持开启：0=关回原状（推荐省电），1=保持开
KEEP_WIFI=0

# 在线拉取失败后，多久（秒）才允许再次「偷开 Wi-Fi」重试（默认 2 小时，省电）
RETRY_INTERVAL_SEC=7200

# Wi-Fi 原本就开着（不用偷开、不额外耗电）时，失败后多久（秒）即可重试（默认 15 分钟）
RETRY_INTERVAL_ON_SEC=900

# 仅当系统没有 lipc-wait-event（无法监听休眠事件）时的兜底轮询间隔（秒）。
# 正常情况使用智能定时：今天已更新则直接睡到明天 06:02；未更新时才按重试间隔唤醒。
WAKE_CHECK_INTERVAL=3600
