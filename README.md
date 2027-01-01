# Kindle 豆瓣电影日历锁屏（离线 Top 50 精选 + 偷开 Wi-Fi 自动更新天气日历）

> 让越狱 Kindle 的锁屏每天变成一张「豆瓣电影日历」：**有电影、有海报、有评分、有一句豆瓣经典台词，还有当天天气与阴晴度**。
> 平时不开 Wi-Fi 也能每天自动轮换本地经典电影卡；脚本可以**偷偷打开 Wi-Fi** 去拉在线图，**拉完无论成败都会把 Wi-Fi 关回原状**。

- **云端定时出图**：GitHub Actions 每天北京时间 **00:20** 自动生成，托管在 GitHub Pages，**你的电脑完全不用开机**。
- **Kindle 端形态**：一个 KUAL 扩展（`kindle-calendar`），通过覆盖系统原生屏保文件生效，**不抢屏、不重启 framework**。
- **本仓库在线地址**（已部署可直接使用）：
  - 今日日历图：`https://huangxiaoyao.github.io/kindle-calendar/today.png`
  - 离线图库包：`https://huangxiaoyao.github.io/kindle-calendar/offline_top50.tar.gz`

---

## 一、锁屏长什么样？

### 1. 在线版 vs 离线版实拍图预览

下表左边是云端生成的**今日天气日历**（每天真实更新），右边两张是**离线 Top 50 精选卡**：

| 在线版：今日日期 + 佛山天气 | 离线版示例 1：肖申克的救赎 | 离线版示例 2：熔炉 |
| :---: | :---: | :---: |
| ![在线今日日历](docs/today.png) | ![离线精选 01](docs/preview/offline_01.png) | ![离线精选 22](docs/preview/offline_22.png) |

### 2. 版面细节说明（两种模式的区别一眼看懂）

**共同点**：尺寸严格固定为 `600×800`、8-bit 灰度 PNG（`bit_depth=8, color_type=0`），白底黑字，专门适配电子墨水屏。

| 版面位置 | 在线版（每日天气日历） | 离线版（Top 50 经典轮换卡） |
| :--- | :--- | :--- |
| **左上** | **超大号当天日数**（如 `26`）+ `2026年12月` + 星期 + 节日小圆角标签（来自豆瓣节日标签，如「元旦」「冬至」） | **大号榜单排名 `01`~`50`** + `豆瓣经典 TOP 50` + `Top 250 精选佳片 · 第 N 部`。**故意不写具体日期**，避免离线时看起来像过期日历 |
| **右上** | 圆角方框 `★ 评分`（豆瓣评分，如 `★ 9.7`） | 同左，右上角保留豆瓣评分 |
| **中部海报** | 完整等比缩放放入 `528×372` 框内，**不裁切**人物与海报字 | 同左 |
| **片名区** | 中文片名（部分带英文原名副标） | 中文片名 |
| **经典台词** | 楷体排版（优先霞鹜文楷），长句在逗号/标点处均衡断行，最多 3 行，来自豆瓣电影日历自带台词 | 同样楷体排版，台词已逐条精修干净（无节日注脚、无人名括号粘连） |
| **底部横栏** | **天气图标 + `佛山 · 晴/多云/阴`** + `最低° ~ 最高°°C 降水 X%`；右侧 **`阴晴度 云量 XX%` 进度条** | 场记板小图标 + `豆瓣经典电影 TOP 50` + `离线精选图库 · 每天自动轮换一部`，右侧 **`离线精选`** 圆角小标 |

### 3. 离线 Top 50 片库是怎么选的？
- 来自**豆瓣官方 Top 250 排行榜前 50 名**（纯电影，不含电视剧、纪录片）。
- 50 部里包括：《肖申克的救赎》《霸王别姬》《泰坦尼克号》《阿甘正传》《千与千寻》《星际穿越》《美丽人生》《这个杀手不太冷》《盗梦空间》《楚门的世界》《忠犬八公的故事》《海上钢琴师》《疯狂动物城》《寻梦环游记》《大话西游》《教父》《哈利·波特与魔法石》《龙猫》《活着》《我不是药神》《让子弹飞》《飞屋环游记》《海蒂和爷爷》《绿皮书》等。
- 其中 4 部（霸王别姬、阿甘正传、我不是药神、鬼子来了）因豆瓣原海报链接失效，已改用 IMDb 正版海报补齐，**50 张无占位图**。

---

## 二、核心功能全览（当前已实现的功能清单）

1. **双模式每天出图**
   - **在线模式**：电影 + 评分 + 豆瓣台词 + **当天真实日期/星期/节日** + **佛山实时天气与云量阴晴度**。
   - **离线模式**：内置 **50 张**经典电影卡，**每天 0 点（北京时间）自动轮换一张**，按日序取模滚动，约 50 天不重样，**完全不消耗流量、不需要 Wi-Fi**。
2. **偷开 Wi-Fi，拉完关回原状**（核心省电机制）

   | 拉取前的 Wi-Fi 状态 | 脚本行为 | 拉完之后（**成功或失败都一样**） |
   | :--- | :--- | :--- |
   | **原本是关闭的** | 自动打开 Wi-Fi，下载今日在线日历 | **自动把 Wi-Fi 关回关闭状态** |
   | **原本是开着的** | 直接下载今日在线日历 | **保持 Wi-Fi 开启，不动** |

3. **离线永远优先兜底，绝不停在昨天的图**
   - 只要发现「今天还没成功换上在线图」，守护进程会先零流量换一张**今天的 Top 50 离线卡**。
   - 手动点「立即联网更新今天」如果联网失败，也会自动顶上离线卡并给出提示。
   - 一旦今天已经成功换上在线图，离线任务**不会再去覆盖**它。
4. **失败限流，不瞎开 Wi-Fi**
   - 只有**过了设定时间（默认早上 6 点）**且**今天还没成功更新在线图**时才偷开 Wi-Fi。
   - 每次失败把失败时间戳写入文件 `last_fail_ts`（重启后台也不会清零），默认间隔 **2 小时（7200 秒）** 才允许重试。
5. **离线包自动补齐**
   - USB 部署时已一次性拷入 50 张。
   - 如果以后离线图片缺失（本地不足 40 张），会在联网成功时**自动下载 `offline_top50.tar.gz` 解压补齐**。
6. **原生屏保全槽位覆盖，休眠即见**
   - 首次写入前自动把系统原生 `bg_ss*.png` 备份到 `/mnt/us/kindle-calendar/orig_backup/`。
   - 每次更新把新图覆盖到**全部 `bg_ss00~19.png`（共 20 个槽位）**，系统原生 blanket 无论随机抽到哪个编号都是这张图，下次按电源键休眠直接显示。
7. **定时唤醒与掉线自拉起**
   - `worker.sh` 常驻守护：通过 `rtcWakeup` 让 Kindle 休眠期间定时短暂自醒检查日期（默认每 3600 秒检查一次），平时 `sleep` 冻结不耗电。
   - `crond` 每分钟检查一次守护进程是否存活，意外退出或设备重启后自动拉起。
   - **USB 连接电脑时不写系统分区**，避免读写冲突。
8. **与「宝宝乐园」等防休眠插件兼容**
   - 一键菜单「恢复自动锁屏」会把 `preventScreenSaver` 设回 `0`，并清理宝宝乐园的 `nosleep.flag`。
9. **跨年与台词脏数据兜底（云端）**
   - 内置 2017–2026 共 **3649 条**豆瓣电影日历数据池（`data/calendar_pool.json`）。
   - 优先取当年官方 JSON 对应日期条目；遇到跨年未发布、占位条目或脏台词时自动从十年池确定性轮换。
   - 台词清洗兼容 2017–2026 各年份混杂格式（去日期、生卒括号、人名前缀、`豆瓣用户` 尾巴、粘连英文等）。
   - 天气用 Open-Meteo 免 Key 接口；非降水天气的「晴/多云/阴」统一按中午云量判定（`<25%` 晴、`<70%` 多云、其余阴），保证**文字、图标、云量百分比三者不矛盾**。
10. **Actions 防 60 天自动休眠**
    - GitHub 对 60 天无仓库活动的定时任务会暂停 schedule。工作流里如果当天图片没变化，会自动提交一个 `docs/last_run.txt` 时间戳保活。

---

## 三、每天 24 小时是怎么自动跑的？

```
00:20 (北京时间)   GitHub Actions 云端 Runner 自动运行 generate.py
                   ├─ 选当天豆瓣电影 + 下载海报 + 拉取佛山 Open-Meteo 天气
                   ├─ 生成 600×800 灰度图 docs/today.png 并提交回仓库
                   └─ GitHub Pages 在几分钟内发布固定地址（电脑无需开机）

00:00 ~ 06:00     Kindle 休眠中定时醒来 / 解锁检查时
                   └─ 发现今天还没换过图 → 直接换一张本地 Top 50 离线卡（0 流量、不开 Wi-Fi）

06:00 以后        Kindle 检查「今天 last_success_date 是否等于今天」
                   ├─ 否 → 偷开 Wi-Fi（若原本关着）→ 下载 today.png → 覆盖 20 个屏保槽位
                   │      ├─ 成功：写入 last_success_date，顺便检查离线包是否齐全
                   │      └─ 失败：记录 last_fail_ts，2 小时内不再重试（屏幕保留离线卡）
                   └─ 恢复原 Wi-Fi 状态（偷开的关掉，原本开着的保持）

白天任意锁屏      原生屏保直接显示已写入的图
```

---

## 四、新手入门：从零部署完整教程

### 0. 前置条件自查（缺一项都可能不生效）

| 检查项 | 要求与说明 |
| :--- | :--- |
| 设备型号 | 已在 **Kindle 8（K8，600×800，固件 5.16.2.1.1，armel）** 实测通过；同为 600×800 屏的机型原理通用 |
| 越狱与工具 | 已越狱，并已通过 MRPI 安装 **KUAL**（能在 Kindle 里打开 KUAL 扩展菜单） |
| 关闭封面锁屏 | Kindle **设置**里关闭「**锁屏显示封面**」（否则原生屏保会被书籍封面顶掉） |
| 关闭广告特惠 | 不能开着 Special Offers 广告屏保（本项目不走广告 `.assets` 路径） |
| 防休眠设置 | 如果装过「宝宝乐园」等带防休眠的插件，需点一次本扩展的「恢复自动锁屏」菜单 |
| 电脑环境（仅部署时用） | 一台 Windows 电脑 + 一根能传数据的 Micro-USB 线；运行 `deploy_to_kindle.bat` 需装有 Python 3（无需任何第三方库） |

### 1. 云端准备（二选一）

#### 方案 A：直接用现成的云端图片（最省事，适合普通使用者）
本仓库已经开好了 GitHub Pages 和每日 Actions，你**不需要 fork，也不用任何配置**，Kindle 直接拉取：
```
https://huangxiaoyao.github.io/kindle-calendar/today.png
```
离线包地址也已经是配好的：
```
https://huangxiaoyao.github.io/kindle-calendar/offline_top50.tar.gz
```
USB 部署时提示输入图片地址，**直接回车用默认地址即可**。

#### 方案 B：Fork 到自己的 GitHub 仓库（想自己掌控、换城市/自定义时推荐）
1. 在 GitHub 右上角点 **Fork**，把本仓库复制到你名下（仓库名保持 `kindle-calendar` 最省事）。
2. **开启 GitHub Pages**：
   进入你的仓库 **Settings → Pages** → `Build and deployment` → Source 选 `Deploy from a branch` → Branch 选 `main` 文件夹选 `/docs` → 点 **Save**。
3. **给 Actions 写权限**（很多新手漏了这一步会导致 Actions 推送失败）：
   进入 **Settings → Actions → General** → 拉到底部 `Workflow permissions` → 勾选 **`Read and write permissions`** → Save。
4. **手动先跑一次出图**：
   点仓库上方 **Actions** 标签 → 左侧选 `Update Kindle Douban Calendar` → 右侧 **Run workflow** 按钮手动触发一次。
   等变绿色勾勾后，浏览器打开 `https://<你的用户名>.github.io/kindle-calendar/today.png` 能看到图就成功了（Pages 首次发布可能要等 1~3 分钟）。
5. 之后每天北京时间 **00:20** 会自动更新（UTC 16:20）。

### 2. Kindle 端 USB 部署（插一次 USB 就装完）

1. **获取本仓库代码**（任选一种）：
   - 在 GitHub 仓库页面点 **Code → Download ZIP**，下载后右键解压。
   - 或用 git 克隆：`git clone https://github.com/huangxiaoyao/kindle-calendar.git`。
2. 把 Kindle 用 USB 线连上电脑，确认识别出一个 U 盘盘符（如 `E:`，里面有 `documents` 文件夹）。
3. 双击仓库根目录的 **`deploy_to_kindle.bat`**（或在终端运行 `python deploy_to_kindle.py`）。
   - 自动识别 Kindle 盘符（找不到时会提示你手动输入如 `E:`）。
   - 询问图片地址时：直接用方案 A 就**按回车**；用方案 B 就把 `https://<你的用户名>.github.io/kindle-calendar/today.png` 粘贴进去。
   - 想免交互全自动：可运行 `python deploy_to_kindle.py E: --yes`。
4. 脚本会自动完成两件事：
   - 把 `kindle/` 下的扩展写入 `<盘符>:\extensions\kindle-calendar\`，并把所有脚本强制转为 **UTF-8（无 BOM）+ LF 换行**（Kindle 的 busybox `sh` 不认 Windows CRLF 换行）。
   - 把 **50 张离线 PNG** 写入 `<盘符>:\kindle-calendar\top50\`（如果你下载的是 ZIP、本地没有散图，它会自动解压自带的 `offline_top50.tar.gz` 再拷入）。
5. 在电脑右下角**安全弹出 Kindle U 盘**，拔掉数据线。

### 3. Kindle 上首次点这几下（重要顺序）

拔掉 USB 后，打开 **KUAL → 豆瓣电影日历锁屏**，按下面顺序操作：

1. 点 **「恢复自动锁屏 (关防休眠)」** → 屏幕提示 `Auto lock screen: ON`。
2. 如果以前装过本扩展的旧版，先点 **「停止每日自动更新」**（让内存里的旧进程退出）。
3. 点 **「立即联网更新今天 (含天气)」**（**就算 Wi-Fi 关着也可以点**，脚本会自己偷开 Wi-Fi 拉完再关掉）。
   - 看到屏幕提示 **`Updated OK! Online calendar.`** 就是在线图成功了。
4. 按一下 **电源键** 锁屏，查看第一张日历效果。
5. 满意后点 **「启动每日自动更新」**，开启后台每日自动维护。

---

## 五、KUAL 菜单逐项说明

打开 **KUAL → 豆瓣电影日历锁屏**，共 6 个菜单：

| 菜单名称 | 功能说明 | 屏幕上的英文提示 |
| :--- | :--- | :--- |
| **1. 立即联网更新今天 (含天气)** | 立即尝试拉取今日在线日历（含实时天气），偷开 Wi-Fi 后自动恢复。若失败，自动换一张离线 Top 50 卡顶上 | 成功：`Updated OK! Online calendar.`<br>失败：`Offline Top50 card applied.` |
| **2. 立即换离线精选 (免Wi-Fi)** | **完全不碰 Wi-Fi**，立刻按今天的日序换一张 Top 50 离线卡（适合测试离线效果） | `Offline Top50 card applied!` |
| **3. 启动每日自动更新** | 启动后台守护进程 + `crond` 每分钟保活。启动瞬间若今天还没更新，会先换一张离线卡 | `worker started`（写入日志） |
| **4. 停止每日自动更新** | 停止后台守护并删除 `crond` 保活任务（已换上的屏保图不会消失） | 日志记录停止原因 |
| **5. 恢复自动锁屏 (关防休眠)** | 设置 `preventScreenSaver=0`，清除宝宝乐园 `nosleep.flag`，让电源键锁屏正常生效 | `Auto lock screen: ON` |
| **6. 还原官方屏保并停止** | 停止守护，并把首次备份的官方原生屏保从 `orig_backup/` 原样恢复回去 | `Original screensaver restored.` |

---

## 六、配置参数怎么改

设备上的配置文件是 `kindle/bin/config.sh`（在电脑上位于 `kindle/bin/config.sh`，改完重新部署或直接改 Kindle 里的 `/mnt/us/extensions/kindle-calendar/bin/config.sh`）：

| 参数 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `IMAGE_URL` | `https://huangxiaoyao.github.io/kindle-calendar/today.png` | 今日在线日历的固定图片地址 |
| `PACK_URL` | `.../offline_top50.tar.gz` | 离线 Top 50 压缩包地址（联网补齐离线库时用） |
| `DAILY_START_HOUR` | `6` | 北京时间早上几点之后才允许偷开 Wi-Fi 拉在线图（离线换卡不受此限制） |
| `KEEP_WIFI` | `0` | `0` = 脚本自己打开的 Wi-Fi 拉完关掉（推荐）；`1` = 拉完保持 Wi-Fi 开启 |
| `RETRY_INTERVAL_SEC` | `7200` | 在线拉取失败后，多少秒后才允许再次偷开 Wi-Fi 重试（默认 2 小时） |
| `WAKE_CHECK_INTERVAL` | `3600` | 休眠期间每隔多少秒 RTC 自醒一次检查日期 |

### 想换天气城市（不在佛山）怎么办？
如果你用的是自己的 Fork（方案 B）：
进入 GitHub 仓库 **Settings → Secrets and variables → Actions → Variables** 标签 → **New repository variable**，添加三个变量：
- `WEATHER_CITY`：城市名，如 `深圳`
- `WEATHER_LAT`：纬度，如 `22.5431`
- `WEATHER_LON`：经度，如 `114.0579`

下次 Actions 运行时自动生效（无需改代码）。

---

## 七、仓库目录结构说明

```
kindle-calendar/
├── generate.py                  # 核心出图脚本：选片、台词清洗、海报缓存、天气、排版与灰度断言
├── gen_top50_offline.py         # 生成 50 张 Top 50 离线卡片并打包 offline_top50.tar.gz
├── deploy_to_kindle.py          # USB 一键部署脚本（拷扩展 + 拷 50 张离线卡 + 强制 LF）
├── deploy_to_kindle.bat         # Windows 双击入口（调用 deploy_to_kindle.py）
├── push_to_github.bat           # 本地推送代码到 GitHub 的辅助脚本
├── requirements.txt             # Python 依赖（仅 pillow）
├── data/
│   ├── calendar_pool.json       # 2017–2026 共 3649 条豆瓣电影日历备用池
│   ├── top50_movies.json        # Top 50 片单、评分、干净台词、海报地址数据
│   ├── year_2026.json           # 当年豆瓣日历缓存
│   └── posters/                 # 云端下载过的海报缓存
├── docs/                        # GitHub Pages 根目录（外网可访问）
│   ├── today.png                # 每天更新的今日日历图（600×800, 8-bit 灰度）
│   ├── status.json              # 当日出图元数据（片名、评分、台词、天气摘要）
│   ├── offline_top50.tar.gz     # 50 张离线卡片压缩包（设备联网自动补齐用）
│   └── preview/                 # README 预览示例图
├── kindle/                      # Kindle 端 KUAL 扩展本体
│   ├── config.xml               # 扩展声明（KUAL 菜单入口）
│   ├── menu.json                # 6 个菜单项定义
│   └── bin/
│       ├── config.sh            # 设备端配置参数
│       ├── common.sh            # 核心公共函数（离线轮换、Wi-Fi 偷开与恢复、覆盖屏保）
│       ├── worker.sh            # 后台守护循环 + crond 保活（start/stop/run/keeper）
│       ├── update_now.sh        # 「立即联网更新今天」逻辑
│       ├── offline_now.sh       # 「立即换离线精选」逻辑
│       ├── allow_sleep.sh       # 恢复自动锁屏（关防休眠）
│       └── restore.sh           # 还原官方屏保并停止守护
└── .github/workflows/daily.yml  # GitHub Actions 定时任务（每天 UTC 16:20 = 北京时间 00:20）
```

---

## 八、常见问题排查（FAQ）

**Q1：提示 `Updated OK!`，但按电源键锁屏还是原来的图？**
- 先确认系统设置里的「锁屏显示封面」已关闭、没有开着广告特惠。
- 再按一次电源键唤醒、再按一次休眠试试（原生屏保在部分固件下会缓存当前会话画面）。
- 看看是不是点了「宝宝乐园」导致防休眠又开了：点一次「恢复自动锁屏 (关防休眠)」。

**Q2：屏幕提示 `Offline Top50 card applied.` 或 `Wi-Fi download failed.`？**
- 说明在线图没拉下来，**但脚本已经自动给你换上了一张 Top 50 离线卡**，锁屏不会断档。
- 常见原因：家里 Wi-Fi 刚开还没连上路由器（脚本每次只等 6 秒，超时后 2 小时再试）、GitHub Pages 偶发网络波动。
- 手动多点一次「立即联网更新今天」通常就能成功（手动点击不受 2 小时限流影响）。

**Q3：Wi-Fi 明明开着，为什么有时一整天都没自动更新？**
旧版脚本有两个叠加原因（2027-01-01 已修复）：
1. **休眠后没被定时唤醒**：Kindle 的 `powerd` 只接受在进入休眠前瞬间（`readyToSuspend` 事件状态）通过 `lipc-set-prop -i com.lab126.powerd rtcWakeup <秒>` 设置的闹钟；在设备醒着时提前设置会被休眠前覆盖，导致锁屏休眠后后台脚本一直冻结，只有你亲自点亮屏幕才会继续跑。
2. **Wi-Fi 开关开着 ≠ 真的连上**：Kindle 休眠后会断开无线，唤醒后经常需要 `wpa_cli -i wlan0 reconnect` 或把 Wi-Fi 关开一次才能重连；旧版只检查了开关状态 `wirelessEnable=1` 就直接下载，自然超时失败。
新版已改为：用 `lipc-wait-event` 监听 `readyToSuspend` 时设置 `rtcWakeup`、`wakeupFromSuspend` 唤醒后立即处理；下载前会检测真实链路（`/sys/class/net/wlan0/carrier` 或 `com.lab126.wifid cmState=CONNECTED`）并自动重连；轮询间隔也从 60 秒缩短到 5 秒。

**Q3-2：更新完成后，它还每小时醒来吗？会不会费电？**
不会无谓醒来。新版会按需设 RTC 闹钟（`wake: readyToSuspend -> rtcWakeup=...`）：
- **今天已成功更新** → 直接睡到**明天 06:02**（期间仅凌晨 00:05 醒一次换离线 Top 50 卡，其余时间不醒）；
- **今天还没更新且未到 06:02** → 睡到 00:05 / 06:02；
- **过了 06:02 仍未成功** → 按失败限流间隔唤醒重试（Wi-Fi 原本开着 15 分钟；偷开失败 2 小时）。
相比固定每小时醒 24 次，一天只需 1~2 次唤醒，大幅省电。

**Q4：如何查看设备上的运行日志和状态？**
用 USB 连电脑，打开 `E:\kindle-calendar\` 目录（即 Kindle 的 `/mnt/us/kindle-calendar/`）：
- `worker.log`：详细运行日志（什么时候偷开了 Wi-Fi、下载尝试次数、离线换的是第几张、Wi-Fi 何时关回、`readyToSuspend` 设置闹钟等）。
- `last_success_date`：最后一次成功换上「在线当日图」的日期（如 `2026-12-26`）。
- `last_offline_date`：最后一次换「离线 Top 50 卡」的日期。
- `last_fail_ts`：最后一次在线失败的 Unix 时间戳，用于重试限流（偷开失败间隔 2 小时；Wi-Fi 原本开着时仅 15 分钟）。
- `last_wakeup_ts`：最近一次被 `wakeupFromSuspend` 事件唤醒的时间戳。

**Q4：老 Kindle HTTPS 证书过期导致下载失败？**
脚本下载统一使用 `curl -k` 和 `wget --no-check-certificate` 跳过证书校验，并在联网时尝试 `ntpdate` 校时，已在 5.16 固件 K8 上实测通过。

**Q5：换了新进程，后台怎么没按新逻辑跑？**
如果你是通过 USB 替换了 `.sh` 文件，内存里旧 `worker.sh` 还在跑旧循环。请在 KUAL 菜单里**先点「停止每日自动更新」，再点「启动每日自动更新」**，让它加载新版脚本。

**Q6：GitHub Pages 上每天 00:20 更新，Kindle 06:00 去拉会不会拿到 CDN 缓存的旧图？**
不会。GitHub Pages 的 CDN 缓存时间通常只有 10 分钟（`max-age=600`），到早上 6 点早已过期，拉到的是当天最新生成的图。

<details>
<summary><b>备用方案：极狐 GitLab（国内平台，点击展开）</b></summary>

仓库里也保留了一套极狐 GitLab 的备用文件，适合 GitHub Pages 完全无法访问的网络环境：
- 文件：`.gitlab-ci.yml`（流水线）、外层 `push_to_jihulab.bat`（推送辅助脚本）。
- 原理：极狐 SaaS 未开放 Pages，因此流水线把 `today.png` 推到独立的 `image` 分支，Kindle 通过极狐文件原图 API 拉取：
  `https://jihulab.com/api/v4/projects/<用户名>%2Fkindle-calendar/repository/files/today.png/raw?ref=image`
- 注意：当前主用并实测的是 GitHub Pages 方案；切到极狐时只需把 `config.sh` 里的 `IMAGE_URL` 改成上面的极狐地址即可（离线 Top 50 与偷开 Wi-Fi 逻辑完全复用）。

</details>

---

## 版权与致谢
- 片单与台词数据整理自公开豆列与豆瓣电影日历（感谢开源整理项目 [`yes1am/douban-movie-calendar`](https://github.com/yes1am/douban-movie-calendar)）。
- 电影海报与经典台词版权归原电影制片方与豆瓣所有，本项目仅供个人 Kindle 美化与学习使用。
- 天气数据来自 [Open-Meteo](https://open-meteo.com/)（免费无需 Key）。
- 字体：霞鹜文楷（LXGW WenKai，SIL Open Font License）与思源宋体/黑体（Noto CJK）。
