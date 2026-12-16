# DrinkWater（喝水提醒）

[![CI](https://github.com/TonyMistark/DrinkWater/actions/workflows/ci.yml/badge.svg)](https://github.com/TonyMistark/DrinkWater/actions/workflows/ci.yml)
[![tests](https://img.shields.io/badge/tests-121_brightgreen)](https://github.com/TonyMistark/DrinkWater/actions/workflows/ci.yml)

<p align="center">
  <img src="Assets/AppIcon-1024.png" width="120" alt="DrinkWater 图标">
</p>

DrinkWater 是一个常驻 macOS 菜单栏的喝水提醒应用。它按设定的间隔和作息时段提醒喝水，记录每次饮水量并生成进度与报表，还可以把同一条提醒推送到 iPhone / Apple Watch。应用同时保留 Dock 图标与菜单栏入口，不注册账号，饮水数据只保存在本机。

## 功能

### 菜单栏与主面板

- 菜单栏常显「距上次喝水多久」：从未记录时显示「还没喝水」；有记录后按分钟、小时、天、周、月、年逐级展开（月按 30 天、年按 365 天估算）。
- 顶栏图标用系统 SF Symbol（模板图随明暗反色），不会因为自绘路径画空而消失；提醒闪烁仍用品牌水滴，画空时自动回退到 SF Symbol。
- 菜单栏被系统图标挤满时，可在设置 › 应用 › 菜单栏把顶栏切换成「仅文字」，宽度压到最窄，至少保住时长文字；默认「图标 + 文字」。
- 顶栏项每两秒自检一次：启动时没挂上、被系统摘掉、换过显示器或分辨率、睡眠唤醒后都会自动补回来；右键菜单关闭后才摘掉临时菜单，不会把顶栏项带走。
- Dock 图标常驻。点 Dock 打开主面板，关掉后再点还能重新打开；关掉面板或设置窗口不会退出应用，提醒继续运行。
- 彻底退出：主面板底部固定「彻底退出」按钮，右键菜单同一项，⌘Q 也走同一条路径——终止进程，提醒、后台计时和顶栏项一起停，不是只关窗口。
- 顶栏文字由独立时钟每秒刷新，不受提醒开关影响；暂停提醒后仍会显示距上次喝水的时间。
- 左键点击图标打开 380 × 600 的主面板；右键弹出菜单，包含打开面板、喝一杯、N 分钟后再提醒、设置、检查更新、关于、报告问题、暂停/恢复提醒和彻底退出。
- 主面板分为「今日 / 记录 / 提醒 / 同步」四个页签。

### 今日

- 进度环：今日总量 / 每日目标、完成百分比，以及已喝杯数、目标杯数。
- 单次水量可改：输入框默认取设置中的每杯容量，可随时改成 1–5000 ml 的任意值再点「喝 X ml」；输入为空或非法时按钮不可用。
- 「N 分钟后」稍后提醒，时长可在提醒页选择 5 / 10 / 30 分钟（默认 10 分钟）；「撤销」删除今天最近一条记录，今天没有记录时不可用。
- 最近 7 天柱状图：达到目标为实色、有记录未达标为浅色、无记录为灰底；右上角显示当前连续达标天数。
- 下次提醒卡片：显示倒计时，以及工作时段和间隔摘要；暂停时显示「提醒已暂停」。

### 记录与报表

- 一键生成喝水总结：今日杯数与毫升数、最近 7 天日均与达标天数、连续达标天数、最常喝水的两小时时段、最近 30 天总量与最佳连续天数，并给出一句进度提示；总结可复制。
- 30 天报表：日均饮水量（只统计有记录的天）、30 天中达标天数、当前连续达标天数、平均每杯容量。
- 趋势：可切换周 / 月，查看当前窗口的总量、日均、达标天数、连续天数，以及与上一个等长周期的总量变化；上期没有记录时提示无法比较。
- 时段分布：按夜间（0–6 点）、上午（6–12 点）、下午（12–18 点）、晚上（18–24 点）汇总最近 30 天的饮水量。
- 饮水记录：按天分组列出最近 40 条记录，可逐条编辑日期、时间与水量，或删除。编辑保存后今日进度、7 / 30 天统计与趋势、顶栏「距上次喝水」时长同步刷新；取消或输入非法（水量不在 1–5000 ml）时保持原记录。
- 数据导出：把全部饮水记录导出为 CSV，表头为 `date,time,ml`，按时间从早到晚；默认文件名形如 `drinkwater-<日期>.csv`，没有记录时按钮不可用。

### 提醒节奏与免打扰

| 设置 | 默认值 | 可调范围 |
|---|---|---|
| 提醒间隔 | 45 分钟 | 5–180 分钟，步进 5 |
| 稍后提醒时长 | 10 分钟 | 5 / 10 / 30 分钟 |
| 工作时段开始 | 09:00 | 任意时刻 |
| 工作时段结束 | 21:00 | 任意时刻 |
| 每日目标 | 2000 ml | 500–5000 ml，步进 100 |
| 每杯容量 | 250 ml | 100–600 ml，步进 50 |
| 体重 | 未设置 | 0–200 kg，步进 1；留空表示不填 |

提醒间隔、每日目标、每杯容量和体重都可以**直接在输入框里键入数字**，回车或失焦生效，步进器留作微调。只有合法整数才会写回：输入过程中的空值、半截数字、非整数或越界值都不会改动设置，越界时输入框下方会提示这一项的合法区间。体重清空等于「未设置」。

排期规则：

- 下一次提醒 = 最近一次动作时间 + 间隔；若落在工作时段外，顺延到下一个工作时段开始。
- 工作时段为左闭右开区间；开始时间等于结束时间时视为全天可提醒，开始晚于结束时按跨零点处理。
- 可添加多个免打扰时段，每段支持跨零点（如 22:00–07:00）；开始与结束相同视为空时段，不生效。提醒时间落在免打扰内会顺延到时段结束，多个时段首尾相接会继续后推。
- 系统休眠唤醒后重新计算；若已错过提醒时间会立即补一次，之后恢复正常节奏。
- 启动时如果距上次动作已超过一个间隔，计时基准重置为当前时间，避免一打开就弹出积压提醒。
- 提醒发出后把计时基准推到当前时间，再按间隔计算下一次。

### Mac 提醒通道

各通道可独立开关、任意组合，一次提醒可同时触发多个（窗口类通道例外：置顶卡片与全屏浮层同时打开时只出浮层，不会再叠一张卡片）：

| 通道 | 行为 | 默认 |
|---|---|---|
| 系统通知横幅 | 通知中心横幅，带「我喝了」「稍后 N 分钟」两个操作按钮（文案跟随稍后时长设置）；应用在前台时仍展示 | 开 |
| 置顶提醒卡片 | 屏幕中央的无边框卡片，浮于普通窗口之上、跨桌面空间可见、可拖动；不抢键盘焦点，60 秒后自动关闭 | 关 |
| 全屏浮层 | 半透明遮罩覆盖主屏，适合强打断场景；出现时激活应用，45 秒后自动关闭 | 关 |
| 菜单栏图标闪烁 | 水滴图标在实心/描边之间交替约 6 秒 | 开 |
| 提示音 | 从系统音效中选择并试听，也可导入自定义音频（AIFF、WAV、MP3、M4A、CAF），随时恢复系统音效；每次提醒播放一次 | 开，默认 Glass |
| 语音播报 | 用中文语音朗读标题、文案和今日已喝毫升数 | 关 |

- 默认从内置的 7 条文案中随机选一条，并附带「今日已喝 / 目标」与杯数进度。
- 系统通知权限被拒绝且没有开启任何窗口类通道时，会自动降级为置顶提醒卡片，保证提醒不丢失；提醒页会给出跳转系统通知设置的入口。
- 提醒页提供「测试一下当前通知方式」按钮，用于验证本机通道。

### 专注模式

- 可选择「专注模式期间暂停提醒」。开启时通过系统公开的 Focus Status API 读取专注状态，只有已授权且专注确实开启才生效；读不到状态时照常提醒，不会误吞。
- 专注期间到点的提醒会推迟 5 分钟，不计为已提醒，专注结束后照常补上。
- 权限只会在开启该选项或点击「允许访问专注状态」时请求，不在启动时弹权限框；未授权或拒绝时，提醒页会显示状态和授权入口。

### 手机 / Apple Watch 推送

默认关闭。选择任一方式并填好配置后，每次本地提醒会同时推送同一条标题、文案和进度：

| 方式 | 需要填写 | 说明 |
|---|---|---|
| Bark | 服务地址（默认 `https://api.day.app`）、设备 Key | 通知先到 iPhone；iPhone 锁屏且佩戴 Apple Watch 时由系统镜像到手表 |
| ntfy | 服务地址（默认 `https://ntfy.sh`）、Topic | 需要在 iPhone 安装 ntfy 并订阅同一 Topic |
| Pushover | App Token、User Key | 支持在 Apple Watch 展示 |
| 自定义 Webhook | URL 模板、GET/POST | 模板支持 `{title}`、`{body}` 占位符；POST 发送 JSON |

- 「发送测试推送」会显示成功或失败原因；配置为空或格式不合法时会阻止发送并提示。
- 推送失败只影响同步状态提示，不影响本地提醒与记录。
- 系统请求超时为 12 秒；失败原因会显示在同步页。

### 系统集成与基础建设

- 登录时自动启动（使用系统登录项，仅打包后的 `.app` 支持；可能需要在系统设置中批准一次）。
- 界面语言：简体中文 / English，默认中文；也可以显式选择「跟随系统」。菜单和窗口在启动时构建，切换语言后需重启应用完整生效。
- 设置窗口：左侧「个人信息 / 应用」两页。个人信息可设置昵称和头像（只存本机）；应用页包含语言、版本与检查更新、关于面板、崩溃报告目录入口。
- 检查更新：启动时检查 GitHub 最新 Release，成功检查后 24 小时内不重复，失败 1 小时后重试，也可手动检查。发现新版本后可下载 dmg、核对版本、安装到 `/Applications` 并重启；安装前会询问，失败时可在访达中显示已下载的 dmg 作为退路。
- 崩溃报告：捕获崩溃信号和未捕获异常，并写入启动版本等轨迹信息；报告只存本机，不会自动上传。可在面板中查看、复制、在访达中显示，或打开预填好内容的 GitHub 新建 issue 页面，由用户自己提交。
- 关于面板：显示版本与仓库链接。

## 系统要求

- macOS 13 Ventura 或更高版本（`Package.swift` 的平台声明与 `Info.plist` 的 `LSMinimumSystemVersion` 均为 13.0）。
- 构建需要 Swift 5.10+ 工具链；运行测试需要 Xcode 16 或更新版本（测试使用 Swift Testing）。
- 无第三方依赖。
- 可选权限：系统通知、专注状态、登录项。不需要辅助功能、屏幕录制或完全磁盘访问权限。

## 构建与运行

```bash
git clone https://github.com/TonyMistark/DrinkWater.git
cd DrinkWater

# 编译
swift build --disable-sandbox

# 直接运行（开发用）
swift run --disable-sandbox DrinkWater
```

`swift run` 生成的可执行文件没有 bundle identifier，因此以下功能不可用：

- 系统通知横幅与通知操作按钮；
- 登录时自动启动；
- 正式版崩溃报告目录（开发版会写入单独的 `crashes-dev`）。

其他本机通道（置顶卡片、全屏浮层、提示音、语音、图标闪烁）仍可工作。开发版与打包版共用同一份 `state.json`（崩溃报告则分开存放）。日常使用或联调通知、登录项时，建议打包成 `.app` 运行。

打包版只允许跑一个实例，判定全在 App 内（不用 `LSMultipleInstancesProhibited`——否则同 bundle id 的旧实例还活着时，系统会拦住新进程，用户只看到「闪一下」）。启动时按 bundle identifier 找其它实例：对方版本不低于当前、且带 `DWHandoffListener` 标记（能响应 show-panel 通知）时，激活它并请它打开面板，本次静默退出；旧版本、试用版或路径失效的残留实例（比如依赖的 DMG 卷已卸载）会被结束，由本次启动接管。整个判定不弹任何提示。

## 打包与安装

```bash
# 输出到 dist/，同时生成 dmg
./make-app.sh

# 指定版本号
DW_VERSION=<版本号> ./make-app.sh

# 指定签名身份；不指定时脚本会尝试使用本机第一个代码签名身份，找不到则 ad-hoc 签名
DW_SIGN_IDENTITY="Developer ID Application: ..." ./make-app.sh
```

打完包会自动打印这一版在 GitHub / Gitee 上的发布状态（`./check-releases.sh <版本>` 可以随时单独跑）。发版是两条腿：GitHub 走 `gh release create`，Gitee 走 `./publish-gitee.sh <版本> notes.md`。只发一边不会报错，只会让那一半用户查更新时看不到新版本，所以这一步别省。

脚本依次完成：

1. `swift build -c release --disable-sandbox --product DrinkWater`；
2. 在临时目录组装 `DrinkWater.app`：复制可执行文件和 `Assets/AppIcon.icns`，生成 `Info.plist`；
3. 代码签名并校验；
4. 按拖拽安装布局生成 `dist/drinkwater-<版本号>.dmg`：左边 `DrinkWater.app`、右边指向 `/Applications` 的符号链接，窗口 660 × 380、图标 128 pt，位置与窗口尺寸来自 `Assets/DmgLayout.DS_Store`。中间产物全在临时目录，结束时（含失败）清理，`dist` 里只留 dmg。

打包信息：

| 项目 | 值 |
|---|---|
| Bundle ID | `cn.ice.drinkwater` |
| 显示名称 | 喝水提醒 |
| 最低系统版本 | macOS 13.0 |
| Dock 与菜单栏 | `LSUIElement = false`，Dock 图标常驻；菜单栏顶栏项常显并自动恢复 |
| 版本号 | 由 `make-app.sh` 的 `DW_VERSION` 注入 `CFBundleShortVersionString` / `CFBundleVersion`；README 不写死版本号 |
| 网络 | `NSAllowsArbitraryLoads = true`，用于连接自建的 http 推送服务（ntfy / 内网 Webhook） |
| 架构 | 默认构建当前机器架构，脚本不生成 universal binary |

安装：打开 dmg，把 `DrinkWater.app` 拖进「应用程序」。未使用 Developer ID 签名或未经公证的构建首次启动时，可能需要在 Finder 中右键选择「打开」，或手动移除 quarantine 标记。应用内的一键更新会在安装前自动移除 quarantine。

## 测试

```bash
swift test --disable-sandbox
```

测试使用 Swift Testing，覆盖：

| 测试文件 | 覆盖内容 |
|---|---|
| `QuietHoursTests` | 免打扰时段的普通/跨零点/首尾相接判断，与工作时段一起排期，设置持久化与旧配置兼容 |
| `InsightsTests` | 日均、达标天数、连续达标、平均杯量、时段统计口径，以及周/月趋势与环比 |
| `ElapsedTextTests` | 菜单栏「距上次喝水」中英文文案的逐级展开 |
| `AppVitalsTests` | 语义化版本比较、一键更新的「先确认再安装」流程、崩溃现场入账 |
| `ProfileStoreTests` | 昵称与头像的本地存取、修剪、缩放与删除 |
| `SoundLibraryTests` | 自定义音效的导入、同名覆盖、查找与删除 |
| `CSVExportTests` | CSV 表头、时间排序、字段格式与默认文件名 |
| `RecordEditTests` | 编辑记录的水量校验、保留记录 id、非法更新不改动原记录，以及保存后今日进度、7 / 30 天统计与最后喝水时间同步刷新 |
| `NumberSettingTests` | 数值设置直接键入的区间与步进、边界值、非法输入不写回、体重留空的含义、步进落点夹取与越界提示 |
| `ReminderChannelTests` | 一次提醒只出一个窗口的通道选择、⌘Q 退出快捷键判定、单实例交接/清理判定、顶栏图标像素与显示方式、顶栏项自愈的连续计数 |
| `L10nCoverageTests` | 扫描源码中所有 `t("…")` 键，断言翻译表覆盖全部键 |

测试通过注入固定日历、临时目录和替身步骤，避免依赖真实网络、真实 `Application Support` 或真实 `/Applications`。

## CI

[.github/workflows/ci.yml](.github/workflows/ci.yml) 在以下场景运行：

- 推送到 `main`；
- 任意 Pull Request；
- 手动触发（`workflow_dispatch`）。

任务运行在 `macos-15` 上，执行：

```bash
swift build --disable-sandbox
swift test --disable-sandbox
```

CI 目前只做编译与测试，不产出 dmg，也不做签名或发布。

## 目录结构

```text
.
├── Package.swift                 # SwiftPM 清单：macOS 13+，一个可执行目标 + 一个测试目标
├── make-app.sh                   # release 编译、临时组装 .app、签名、生成 dmg
├── check-releases.sh             # 查这一版 GitHub / Gitee 各发了没有（make-app.sh 末尾会跑）
├── publish-gitee.sh              # 把 dmg 发到 Gitee Release（Gitee 没有 CLI）
├── PRD.md                        # 产品需求、验收标准、路线图与待定问题
├── Sources/DrinkWater/
│   ├── DrinkWaterMain.swift      # @main 入口，启动 NSApplication
│   ├── AppDelegate.swift         # 状态栏图标、弹出面板、右键菜单、全局行为
│   ├── ContentView.swift         # 380 × 600 主面板：今日 / 记录 / 提醒 / 同步
│   ├── Settings.swift            # AppSettings、QuietPeriod、DrinkRecord、时间与时长文案
│   ├── Store.swift               # state.json 读写、饮水记录、今日/最近 N 天汇总
│   ├── RecordEdit.swift          # 编辑已有记录时的水量校验
│   ├── NumberSetting.swift       # 数值设置的合法区间、步进与键入校验
│   ├── NumberSettingRow.swift    # 可键盘直接输入的数值设置行（输入框 + 步进器）
│   ├── ReminderScheduler.swift   # 工作时段、免打扰、排期与倒计时
│   ├── Notifier.swift            # 系统通知、提示音、语音、图标闪烁、通道编排
│   ├── ReminderWindow.swift      # 置顶提醒卡片与全屏浮层的窗口实现
│   ├── RemotePush.swift          # Bark / ntfy / Pushover / 自定义 Webhook
│   ├── SoundLibrary.swift        # 自定义音效的导入、查找与删除
│   ├── Insights.swift            # 统计、总结、时段分布
│   ├── CSVExport.swift           # 饮水记录导出为 CSV
│   ├── SettingsWindow.swift      # 设置窗口与崩溃报告窗口
│   ├── AppSettingsPage.swift     # 设置 › 应用：语言、版本、更新、关于
│   ├── ProfileSettingsView.swift # 设置 › 个人信息
│   ├── Profile.swift             # 昵称/头像存储与头像视图
│   ├── LaunchAtLogin.swift       # 登录项（SMAppService）与专注状态监控
│   ├── UpdateChecker.swift       # GitHub Release 检查、版本比较、节流
│   ├── UpdateInstaller.swift     # 下载、挂载、校验、安装、重启
│   ├── CrashCatcher.swift        # 信号/异常捕获与启动轨迹
│   ├── CrashStore.swift          # 崩溃报告账本
│   ├── CrashReport.swift         # 现场解析与 Markdown 报告
│   ├── CrashPanel.swift          # 崩溃报告面板
│   ├── CrashPrompt.swift         # 崩溃提示逻辑
│   ├── GitHubIssue.swift         # 预填 GitHub 新建 issue 链接
│   ├── L10n.swift                # 语言解析与 t("…") 查表
│   ├── Translations+zh.swift     # 简体中文翻译表
│   ├── BrandIcon.swift           # 提醒闪烁用的品牌水滴（画空自动回退）
│   ├── StatusBarIcon.swift       # 顶栏 SF Symbol 图标与「仅文字 / 图标 + 文字」
│   ├── PathKey.swift             # 路径规范化与比较
│   └── SettingsEntryButton.swift # 可复用的设置入口按钮
├── Tests/DrinkWaterTests/        # Swift Testing 测试
├── Assets/                       # 应用图标源文件、icns 与 dmg 拖拽布局模板
└── .github/workflows/ci.yml      # GitHub Actions
```

`.build/`、`dist/`、`.screenshots/`、`.trae/` 等已在 `.gitignore` 中忽略。

## 数据与隐私

- 设置、饮水记录和计时基准保存在 `~/Library/Application Support/DrinkWater/state.json`，每次变更立即落盘；启动时只保留最近 120 天的记录。
- 崩溃报告保存在 `~/Library/Application Support/drinkwater/crashes/`（开发版为 `crashes-dev/`），最多保留 20 份、90 天；不会自动上传。
- 昵称保存在 `UserDefaults`，头像缩放至最长边不超过 512 px 的 PNG，保存在 `~/Library/Application Support/drinkwater/profile/avatar.png`。
- 自定义提醒音效复制到 `~/Library/Application Support/drinkwater/sounds/custom-sound.<扩展名>`，设置里只记录文件名。
- 手机推送只在用户显式选择方式并填写配置后发出；请求直接访问对应服务商或用户自建的 URL，不经过项目自己的服务器。
- 应用没有账号体系，不采集饮水数据到自有服务器；卸载应用不会自动删除上述本地数据。

## 版本、更新与发布

- 构建产物的版本号来自 `make-app.sh` 的 `DW_VERSION`，运行时从 `Info.plist` 的 `CFBundleShortVersionString` 读取；更新检查也以它作为当前版本。
- 更新检查读取 GitHub 最新 Release，比较语义化版本；预发布版低于同号正式版，tag 无法解析时不会误报「有新版」。
- 现有发布约定：打 `vX.Y.Z` 标签，Release 附件包含 `drinkwater-X.Y.Z.dmg`。具体版本与实际交付以 git tag、GitHub Releases 和 [PRD.md](PRD.md) 为准。
- bundle id 固定为 `cn.ice.drinkwater.app`（见 `make-app.sh`）。别改回 `cn.ice.drinkwater`：macOS 26 会按 bundle id 记住「这个应用的菜单栏项不显示」这类状态，存于受保护的 Control Center 容器，清不掉，只能换身份。

## 路线图

仓库没有单独的 `ROADMAP.md`。版本计划、已完成内容和待定问题都维护在 [PRD.md](PRD.md) 的「版本路线图」与「待定问题」两节；实际交付状态以 git tag 和 GitHub Releases 为准。README 不复制版本表，避免与 PRD 的版本调整产生冲突。

当前代码已经实现的能力以本文「功能」一节为准；PRD 中尚未落到代码的描述属于规划，不应视为已交付功能。

## 许可证

仓库目前没有 `LICENSE` 文件，因此未授予任何开源许可证，默认保留所有权利。如需复用、分发或基于本项目发布衍生版本，请先联系仓库作者获得许可。
