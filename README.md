# Kindle 8 豆瓣电影日历锁屏（含佛山天气与阴晴度）

每天一张 `600×800`、8-bit 灰度（PNG color type 0）的豆瓣电影日历图：
- **电影 + 海报 + 豆瓣评分 + 豆瓣自带经典台词**（优先 `yes1am/douban-movie-calendar` 当年豆列数据，与原版豆瓣电影日历同一天同一部电影；含春节、元旦、立秋等节日小标签）
- **佛山实时天气 + 云量阴晴度条**（Open-Meteo 免费接口，无需 API Key，每天早上更新一次）
- **跨年不断档**：2027 年豆列未发布时自动从 2017–2026 十年 3649 条豆瓣数据中确定性轮换，每天不重复

## 一、工作原理（不需要你的电脑开机）

```
GitHub Actions（云端服务器，每天北京时间 00:20 自动跑）
  ├─ 读取豆瓣电影日历 JSON → 下载海报 → 拉佛山 Open-Meteo 天气
  └─ 渲染 600×800 8-bit 灰度 PNG → 发布到 docs/today.png（GitHub Pages）

Kindle 8（设备端 KUAL 扩展 kindle-calendar）
  ├─ 平时飞行模式省电；后台脚本检查「今天是否已更新」
  ├─ 未更新且已过早上 6 点（北京时间）→ 短暂开 Wi-Fi → 下载 today.png → 关 Wi-Fi
  └─ 覆盖 /usr/share/blanket/screensaver/ 下全部 bg_ss*.png（或 linkss 目录）
     原生系统下次休眠时自己绘制，不重启 framework，不用 eips 抢屏
```

固定图片地址格式：

```
https://<你的GitHub用户名>.github.io/<仓库名>/today.png
```

例如本机默认配置的是：`https://huangweiqin.github.io/kindle-calendar/today.png`

## 二、部署步骤

### 1. GitHub 云端（约 3 分钟）
1. 在 GitHub 新建一个 **Public（公开）** 空仓库，名字建议就叫 `kindle-calendar`（**不要勾选 README 初始化**，避免首次推送冲突）。
2. 把本仓库全部文件推送到该仓库的 `main` 分支（或直接双击上级目录的 `push_to_github.bat`）。
3. 仓库页面 → **Settings** → 左侧 **Pages** → **Build and deployment**：
   - Source 选 `Deploy from a branch`
   - Branch 选 `main` 和 `/docs`，点 **Save**
4. 仓库页面 → **Actions** → 左侧 **Update Kindle Douban Calendar** → 右侧 **Run workflow** 手动运行一次。
   - 约 1～2 分钟后，浏览器打开 `https://<用户名>.github.io/kindle-calendar/today.png` 能看到电影日历图即成功。
   - 以后每天北京时间 00:20 自动运行；即使 GitHub 因仓库不活跃暂停定时任务，每次运行产生的自动提交也会保持活跃。

### 2. Kindle 端（插一次 USB）
前置条件：已越狱 + 已装 KUAL；无广告特惠（或已关闭广告屏保）；系统设置里关闭「锁屏显示封面」（Display Cover）。

1. 双击上级目录的 `deploy_to_kindle.bat`，按提示确认 Kindle 盘符。它会自动：
   - 把 `kindle/` 目录部署为 Kindle U 盘里的 `extensions/kindle-calendar/`
   - 把所有 `.sh/.json/.xml` 转成 **UTF-8 无 BOM + LF** 换行（避免 busybox sh 静默失败）
   - 校验 `IMAGE_URL` 是否和你的 GitHub 仓库一致
2. 安全弹出 Kindle U 盘，在 Kindle 上打开 **KUAL → 豆瓣电影日历锁屏**：
   - 先点 **「恢复自动锁屏 (关防休眠)」**：确保 `preventScreenSaver=0`，并同步关闭宝宝乐园的防休眠标记（否则设备根本不会进入锁屏）。
   - 确认 Kindle 已连上家里 Wi-Fi，点 **「立即联网更新今天」**。屏幕出现 `Updated OK!` 后，按电源键锁屏即可看到效果。
   - 点 **「启动每日自动更新」**：写入后台守护 + `crond` 每分钟保活任务，以后每天自动换图、定时 RTC 唤醒检查。

## 三、日常使用与还原

- **每次锁屏都显示今天的图**：因为会把今天的图覆盖到全部 `bg_ss00~19.png`，原生 blanket 随机/轮播哪一张都是今天的。
- **断网兜底**：Kindle 拉不到新图时不会清空屏保，继续显示上一次成功的图，失败至少间隔 2 小时才重试（不耗电）。
- **想在锁屏图里换城市**：仓库 Settings → Secrets and variables → Actions → **Variables** 添加 `WEATHER_CITY`、`WEATHER_LAT`、`WEATHER_LON`（或在本地改 `generate.py` 默认参数重新推送）。
- **改图片网址**：编辑 `kindle/bin/config.sh` 里的 `IMAGE_URL`（保持 LF），重新运行 `deploy_to_kindle.bat` 或插 USB 覆盖。
- **彻底还原官方屏保**：KUAL → 豆瓣电影日历锁屏 → **「还原官方屏保并停止」**。
  - 会停止后台守护、删除 crond 保活、把首次运行前备份在 `/mnt/us/kindle-calendar/orig_backup/` 里的官方原图全部写回。
  - 确认无误后可直接删除 Kindle 上的 `extensions/kindle-calendar` 文件夹和 `kindle-calendar` 数据文件夹。

## 四、常见问题

- **锁屏还是书封面？** 在 Kindle 设置里关闭「显示封面」，并确认设备不是广告版（Special Offers 屏保优先级高）。
- **更新了但没变？** 看 Kindle 里的日志文件 `/mnt/us/kindle-calendar/worker.log`。如果报证书错误属正常（脚本已用 `curl -k` / `wget --no-check-certificate` 绕过，并尝试 `ntpdate` 校时）。如果 `IMAGE_URL` 还是旧的 GitHub Pages 缓存，可在 GitHub 仓库 Actions 手动重跑一次后再点「立即联网更新今天」。
- **下载 PNG 格式**：本脚本强制校验 `600×800`、8-bit 灰度（IHDR `bit_depth=8, color_type=0`），可直接给 Kindle 原生屏保使用。
- **版权说明**：电影海报与台词版权归原权利人所有，数据来自公开豆列整理（`yes1am/douban-movie-calendar`），仅用于个人 Kindle 屏保学习用途，请勿商用。
