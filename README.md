# Kindle 8 豆瓣电影日历锁屏（极狐 GitLab 国内版 / GitHub 备用，含佛山天气与阴晴度）

每天一张 `600×800`、8-bit 灰度（PNG color type 0）的豆瓣电影日历图：
- **电影 + 海报 + 豆瓣评分 + 豆瓣自带经典台词**（优先 `yes1am/douban-movie-calendar` 当年豆列数据；含元旦、立秋等节日小标签）
- **佛山实时天气 + 云量阴晴度条**（Open-Meteo 免费接口，无需 API Key，每天早上更新一次）
- **跨年不断档**：当年豆列未发布时自动从 2017–2026 十年 3649 条豆瓣数据中确定性轮换，每天不重复

## 为什么国内推荐用「极狐 GitLab」（不用 GitHub 国际版）

实测（2026-12-26，中国大陆网络直连）：
- `github.com`、`raw.githubusercontent.com` 连接超时；`gitlab.com` 也超时，`*.gitlab.io`（GitLab Pages）国内存在 DNS 污染。
- 极狐 GitLab（`jihulab.com`）境内直连约 1.7 秒，文件原图 API 实测 **0.3 秒返回、未登录 HTTP 200**，响应头 `cache-control: max-age=0, no-store`（绝不发旧缓存图）。
- 极狐 SaaS 官方未开启 Pages，因此本方案**不走 Pages**：CI 把每天生成的图片推到仓库里一个独立的 `image` 分支，Kindle 通过 GitLab 仓库原文件接口直接下载 `image` 分支里的 `today.png`：

```
https://jihulab.com/api/v4/projects/<极狐用户名>%2Fkindle-calendar/repository/files/today.png/raw?ref=image
```

## 一、工作原理（不需要你的电脑开机）

```
极狐 GitLab 流水线（云端 Runner 定时运行，国内网络）
  ├─ 每天北京时间 00:20（Pipeline schedule）自动触发
  ├─ 读取豆瓣日历 JSON → 下海报 → 拉佛山 Open-Meteo 天气 → 渲染 8-bit 灰度图
  └─ 以单提交方式强制更新到仓库的 image 分支（仓库历史不会越来越大）

Kindle 8（KUAL 扩展 kindle-calendar）
  ├─ 平时可保持飞行模式省电；后台守护检查「今天是否已更新」
  ├─ 未更新且已过早上 6 点（北京时间）→ 短暂开 Wi-Fi → curl/wget 下载图片
  └─ 覆盖原生屏保全部 bg_ss*.png（或 linkss 目录），下次休眠原生显示，不重启 framework
```

## 二、部署步骤（极狐 GitLab 国内版）

### 1. 极狐云端（约 3 分钟）
1. 打开 https://jihulab.com ，注册/登录账号（记住你的**用户名**，即个人主页 URL `https://jihulab.com/你的用户名` 里的那一段）。
2. 右上角 **新建项目 → 创建空白项目**：
   - 项目名称填 `kindle-calendar`
   - 项目可见性选 **公开（Public）**（必须公开，Kindle 不带密码才能匿名拉取图片）
   - **取消勾选「使用 README 初始化仓库」**
3. 在电脑上双击本目录上级文件夹里的 **`push_to_jihulab.bat`**，粘贴项目的 HTTPS 克隆地址（如 `https://jihulab.com/你的用户名/kindle-calendar.git`）并回车推送。
   - 若提示输入密码，填极狐密码或勾选了 `write_repository` 权限的个人访问令牌（PAT）。
4. 推送后极狐会自动跑一次流水线（`.gitlab-ci.yml` 里的 `generate_image` 任务）：
   - 打开项目的 **构建（Build）→ 流水线（Pipelines）** 查看绿色对勾；也可点「新建流水线（New pipeline）」手动先跑一次。
5. 设置每天定时运行：
   - 左侧 **构建（Build）→ 流水线计划（Pipeline schedules）→ 新建计划（New schedule）**
   - Interval pattern（Cron 表达式）填：`20 0 * * *`
   - Timezone（时区）选：**`Asia/Shanghai (GMT+8)`**
   - Target branch 选：`main`，保存（状态 Active 开启）。
   - 免费版每月 400 分钟计算额度，本任务每天约 2～4 分钟（公开项目成本系数可能为 0），一个月远低于配额。
6. 验证固定图片地址（把 `你的用户名` 换成实际的）：
   浏览器打开
   `https://jihulab.com/api/v4/projects/你的用户名%2Fkindle-calendar/repository/files/today.png/raw?ref=image`
   能直接显示一张电影日历图即成功（用无痕窗口测一下可确认不需要登录）。

### 2. Kindle 端（插一次 USB）
前置条件：已越狱 + 已装 KUAL；关闭广告特惠与系统设置里的「锁屏显示封面」。

1. 双击 **`deploy_to_kindle.bat`**：
   - 自动识别 Kindle U 盘盘符（也可手动输入，如 `E:`）。
   - 提示输入地址时，**直接输入你的极狐用户名**（如 `zhangsan`），脚本会自动拼好上面的原图 API 地址并写进 `config.sh`（也可以直接粘贴完整 URL）。
   - 自动把所有 `.sh/.json/.xml` 转为 **UTF-8 无 BOM + LF**。
2. 安全弹出 U 盘，在 Kindle 上打开 **KUAL → 豆瓣电影日历锁屏**：
   - 先点 **「恢复自动锁屏 (关防休眠)」**：确保 `preventScreenSaver=0`，并同步清除宝宝乐园的防休眠标记。
   - 确保 Kindle 已连上家里 Wi-Fi，点 **「立即联网更新今天」** → 出现 `Updated OK!` 后按电源键锁屏查看效果。
   - 点 **「启动每日自动更新」**：开启后台守护 + `crond` 保活，之后每天自动更新。

## 三、日常使用与还原

- **每次锁屏都显示今天的图**：更新时覆盖全部 `bg_ss00~19.png`，原生 blanket 抽到哪个编号都是今天的。
- **断网兜底**：拉不到图时保留上一次的图，失败后至少隔 2 小时才重试，不频繁开 Wi-Fi 耗电。
- **切换天气城市**：极狐项目 **设置 → CI/CD → 变量** 添加 `WEATHER_CITY`、`WEATHER_LAT`、`WEATHER_LON`，下次出图生效（默认佛山）。
- **彻底还原官方屏保**：KUAL → 豆瓣电影日历锁屏 → **「还原官方屏保并停止」**（恢复 `/mnt/us/kindle-calendar/orig_backup/` 里的原图并停止守护）。

## 四、常见问题

- **流水线在 `git push ... image` 步报 403/认证失败？**
  到项目 **设置 → CI/CD → 令牌访问权限（Token Access）**，确认允许当前项目的 `CI_JOB_TOKEN` 访问/写入本仓库；并确认 `image` 分支没有被设为保护分支（默认新分支不受保护）。
- **流水线报 apt 下载慢？** 极狐共享 Runner 在国内，默认 Debian 源即可；偶发网络抖动点「重试（Retry）」即可。
- **锁屏没变 / 还是封面？** 看 Kindle 日志 `/mnt/us/kindle-calendar/worker.log`；确认「显示封面」已关、已点「恢复自动锁屏」。脚本已带 `-k` / `--no-check-certificate` 跳过老固件证书问题。
- **PNG 规格**：生成器内置断言，输出固定为 `600×800`、`bit_depth=8`、`color_type=0`，适配 Kindle 原生屏保。

## 五、备用方案：GitHub Actions + GitHub Pages

如果你电脑有代理能顺畅推送 GitHub，也可以用 `repo/.github/workflows/daily.yml`：
- 新建 GitHub 公开仓库 `kindle-calendar` → 双击 `push_to_github.bat` → Settings → Pages 选 `main` 分支 `/docs` 目录。
- 固定图地址为 `https://<用户名>.github.io/kindle-calendar/today.png`（实测国内直连 Pages 下载 1.4 秒可用）。
- 在 `deploy_to_kindle.bat` 提示输入地址时，粘贴这个 `https://` 完整地址即可切换。

版权说明：电影海报与台词版权归原权利人所有，数据整理自公开豆列（`yes1am/douban-movie-calendar`），仅限个人学习使用。
