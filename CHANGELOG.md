# Changelog

All notable releases and engineering updates of **Torus** are documented in this file (English first, Simplified Chinese below). Official website: [torus.lunvexai.com](https://torus.lunvexai.com).

本文档记录 **Torus（环枢）** 的版本发布与能力演进（英文在上，中文在下）。官方网站：[torus.lunvexai.com](https://torus.lunvexai.com)。

## [1.1.0] - 2026-12-20

### English

Major feature & productivity milestone **Torus v1.1.0** (Version `1.1.0`, Build `110`), introducing Liquid Glass visual calibration, compact menu bar capsule spacing, Apple Silicon P/E core vitals, zero-polling hardware privacy indicators, an on-demand Live HUD, a native screen color sampler, safe system maintenance & cache cleanup, AES-256-GCM encrypted clipboard storage with a File Shelf, EventKit calendar meeting quick-join, a Pomodoro timer engine, delayed multi-step automation workflows, window tiling via `⌘K`, opt-in LRC synced lyrics, and `torus://` / local HUD automation hooks.

#### Visuals, Liquid Glass & Menu Bar Ergonomics
- **Liquid Glass Calibration & Compact Menu Bar Capsules**: Refines translucent Liquid Glass surface contrast across light/dark themes, optimizes primary ring rendering, and tightens menu bar inter-capsule gaps and side padding to preserve horizontal space.
- **On-Demand Live HUD & Zero-Polling Privacy Monitor**: Adds a floating Live HUD overlay synced cleanly with volume, brightness, and status feedback, paired with an event-driven `CoreAudio` + `CoreMediaIO` microphone/camera indicator (`OmniPrivacyIndicatorMonitor`) that avoids background polling.
- **Cockpit Layout Fix & Native Screen Color Picker**: Removes the misplaced `focusTimer` menu inside `memoryStackedBar` and integrates an `NSColorSampler` eyedropper (`OmniColorSamplerController`) with HEX/RGB/HSL copying and an 8-swatch history bar into System Controls.

#### Hardware Telemetry, System Maintenance & Safe Cleanup
- **Apple Silicon P/E Cores, Peak CPU Thermal & Purgeable Memory Mode**: Reports Performance/Efficiency core counts (`XP + YE`) and per-cluster utilization, peak CPU die temperature, and an optional toggle for effective memory calculation with or without purgeable pages.
- **System Maintenance Toggles & Quarantine Repair (`OmniSystemMaintenanceProvider`)**: Adds quick switches for Stage Manager, Finder hidden files, Dock auto-hide, emptying Trash, quitting regular apps, inspecting/clearing `com.apple.quarantine` attributes, True Tone toggles, one-click external volume ejection (`OmniVolumeEjector`), and Startup Items management.
- **Trash-First Safe Storage Cleaner (`OmniStorageCleaner`)**: Scans Xcode DerivedData/Archives, Homebrew caches, SwiftPM, npm, pip, system logs, and large downloads, moving confirmed items safely via `FileManager.trashItem` instead of permanent deletion.

#### Productivity, Clipboard Vault & Meeting / Focus Workflows
- **AES-256-GCM Clipboard Vault & Reuse Auto-Bump**: Adds optional Keychain-backed AES-256-GCM encryption (`OmniClipboardCryptoVault`) for local SQLite text and binary entries with seamless legacy plaintext decoding, plus `moveReusedToTop` auto-promotion when reusing historical entries.
- **Integrated File Shelf (`OmniFileShelfStore`)**: Adds a switchable File Shelf mode inside the clipboard panel supporting drag-in/out files, ZIP archiving, PNG/JPEG/HEIC conversion, and AirDrop sharing.
- **Opt-In EventKit Calendar Reminders & Multi-Platform Join**: Reads upcoming meetings on demand (disabled by default until enabled and authorized) and displays a live banner with one-click Join links for Zoom, Microsoft Teams, Google Meet, Feishu/Lark, Tencent Meeting, and Webex.
- **Zero-Drift Focus Timer & Pomodoro Engine**: Adds work/break Pomodoro cycles (`OmniFocusTimerMode.pomodoro`) and an on-demand `focusTimerStatusItem` menu bar badge visible only while running or paused.

#### Automation Workflows, Window Tiling, Lyrics & External Integrations
- **Delayed Multi-Step Automation Workflows**: Expands automation rules with `.dailySchedule`, `.appLaunched`, `.focusTimerStarted`, and `.focusTimerCompleted` triggers plus `.delaySeconds`, `.setDarkMode`, `.setNightShift`, `.setTrueTone`, `.startFocusTimer`, `.ejectAllExternalVolumes`, and `.showLiveHUD` steps, complete with manual test runs in Settings.
- **Window Switcher, `AXUIElement` 6-Preset Tiling & Per-App Input Rules**: Adds open window switching and 6 window tiling presets (`leftHalf`, `rightHalf`, `topHalf`, `bottomHalf`, `center80`, `maximize`) in `⌘K`, alongside per-app automatic keyboard input source switching (`OmniAppInputSourceRule`).
- **Opt-In LRC Synced Lyrics (`OmniSyncedLyricsProvider`)**: Adds LRC parsing, local caching, and on-demand `lrclib.net` lookup inside the Now Playing drilldown (disabled by default).
- **`torus://` URL Routing & Script Live HUD Push**: Supports structured `torus://` action routes, external script JSON pushes via `live-hud-push.json` (16 KB cap with deduplication token), and hardened bounded subprocess execution (`OmniBoundedProcessRunner`).

---

#### Work & Break Reminder, Per-Metric Collectors & Stability Fixes
- **Work & Break Reminder (`OmniWorkBreak*`) & Custom Steaming-Cup Ring Capsule**: Introduces unified Work/Break intervals (quick presets + direct custom minute typing), 20-20-20 eye rest, hydration logging, and user-defined recurring reminders; defaults to a gentle non-activating top-right Liquid Glass corner overlay with optional macOS system notifications (real `UNUserNotificationCenter` status check and authorization guidance) or full-screen break mask; full-screen mode adds **+5m Break**, manual Lock Screen / Sleep, and **default 2-minute idle Screen Saver** (switchable to Lock Screen with inline toggle — exiting Screen Saver returns directly to the active break mask); ships a persistent custom vector **steaming cup + progress micro-ring** menu bar capsule routed into the unified panel with live per-reminder countdowns, inline controls, a uniform 14-day `MM/dd` bar chart, and JSON backup/merge import.
- **7 Per-Metric Telemetry Collectors (`OmniVitalsCollectorFlags`)**: Adds independent switches for `CPU / Memory / GPU / FPS / Thermals & Fans / Disk & Volumes / Top Processes & Energy` with Minimal / Balanced (default) / Full presets; disabled collectors skip underlying hardware calls, hide linked menu bar capsules, and display honest `--` instead of fake `0 KB`.
- **Liquid Glass 70% Clarity Ceiling, Scrolling & Launch Fixes**: Caps Liquid Glass intensity at `0%–70%` on single-layer `Glass.regular` with unified Settings preview stages and default menu bar placement near Wi-Fi/Battery; fixes scroll-wheel dead-zones across the transparent gaps of all 11 dropdown `ScrollView` panes (plus Clipboard & Settings); moves `OmniScreenshotWatcher` startup off the main thread so Desktop TCC prompts never block launch; refreshes all 5 READMEs with 44 compressed Retina WebP screenshots (`111.74 MB -> 2.97 MB`) and adds the independent open-source / Apple non-affiliation disclaimer to the website footer.

### 简体中文

**Torus（环枢）v1.1.0**（版本号 `1.1.0`，构建号 `110`）是一个全面的功能与体验升级版本，带来 Liquid Glass 视觉校准、更紧凑的菜单栏胶囊间距、Apple Silicon P/E 大小核体征监测、零轮询音视频隐私状态栏提示、实时 Live HUD、原生桌面取色器、系统维护与废纸篓优先的安全空间清理、AES-256-GCM 剪贴板加密与文件暂存架、可选日程一键入会、番茄钟与菜单栏倒计时胶囊、多步骤延时自动化工作流、基于 `⌘K` 的窗口平铺、可选 LRC 同步歌词以及外部脚本联动能力。

#### 视觉材质、实时提示与菜单栏空间优化
- **Liquid Glass 质感校准与菜单栏紧凑排布**：精细校准浅色/深色主题下的 Liquid Glass 半透明层次与主图标渲染效果，收紧多胶囊之间的间距与左右边距，显著降低菜单栏横向空间占用。
- **按需 Live HUD 浮层与零轮询硬件隐私监测**：在调节音量、系统亮度或触发焦点动作时展示自适应 Live HUD 浮层；新增基于 `CoreAudio` 与 `CoreMediaIO` 事件回调的麦克风/摄像头使用状态监测（`OmniPrivacyIndicatorMonitor`），杜绝无效后台轮询。
- **驾驶舱菜单错位修复与原生屏幕取色器**：移除误嵌在 `memoryStackedBar` 中的 `focusTimer` 菜单，并在系统控制区集成原生 `NSColorSampler` 取色器（`OmniColorSamplerController`），支持 HEX/RGB/HSL 复制与最近 8 个色板历史记录。

#### 硬件体征增强、系统维护与安全清理
- **Apple Silicon P/E 核心体征与有效内存口径切换**：展示性能核/能效核数量（`XP + YE`）与分簇负载、CPU 最高核心温度，支持切换是否将可清除内存（Purgeable）计入有效内存占用百分比。
- **系统维护快捷工具与 Quarantine 检视（`OmniSystemMaintenanceProvider`）**：支持一键切换台前调度（Stage Manager）、Finder 显示隐藏文件、Dock 自动隐藏、清空废纸篓、退出常规应用、检视并移除 `com.apple.quarantine` 隔离属性，同时集成原彩显示（True Tone）切换、外置磁盘一键推出（`OmniVolumeEjector`）及开机自启项管理。
- **废纸篓优先的安全清理器（`OmniStorageCleaner`）**：扫描 Xcode 编译缓存与归档、Homebrew、SwiftPM、npm、pip 缓存、系统日志与大体积下载文件，严格通过 `FileManager.trashItem` 移入废纸篓而非直接永久抹除。

#### 生产力工作台、剪贴板加密与日程/专注引擎
- **剪贴板本地 AES-256-GCM 加密与复选置顶**：新增由 Keychain 懒加载密钥保护的本地 `AES-256-GCM` SQLite 文本与二进制加密存储（`OmniClipboardCryptoVault`），无缝兼容读取历史明文记录，并支持开启「重用条目自动置顶」（`moveReusedToTop`）。
- **剪贴板集成文件暂存架（File Shelf）**：在剪贴板面板顶部提供「历史记录 / 文件暂存架」切换模式，支持文件拖入与拖出、ZIP 打包归档、PNG/JPEG/HEIC 格式转换及原生 AirDrop 分享。
- **可选 EventKit 日程提醒与多平台一键入会**：按需读取近期日历会议（默认关闭，仅在用户开启并授权后读取），识别 Zoom、Microsoft Teams、Google Meet、飞书、腾讯会议、Webex 链接并在驾驶舱展示一键入会横幅。
- **零漂移番茄钟与按需菜单栏倒计时胶囊**：支持工作/休息交替循环的 `OmniFocusTimerMode.pomodoro` 模式，并新增仅在计时运行或暂停时按需展示的菜单栏倒计时徽标（`focusTimerStatusItem`）。

#### 进阶自动化、窗口管理、同步歌词与外部联动
- **多步骤延时自动化工作流**：扩展每日定时、应用启动、专注开始/完成触发器，新增延时等待、切换深色模式、夜览、原彩显示、启动番茄钟、推出全部外置卷及触发 Live HUD 等动作，并支持在设置页点击按钮立即试跑验证。
- **`⌘K` 窗口快速切换与 6 预设窗口平铺**：结合 `CGWindowListCopyWindowInfo` 与 `AXUIElement` 实现打开窗口列表切换，以及左半/右半/上半/下半/居中 80%/最大化六种平铺操作；同步加入按应用自动切换键盘输入法规则（`OmniAppInputSourceRule`）。
- **可选 LRC 同步歌词与 `torus://` / 脚本 HUD 推送**：在「正在播放」详情中增加默认关闭的 LRC 同步歌词（本地缓存 + 按需 `lrclib.net` 查询）；支持 `torus://` 深度路由与本地 `live-hud-push.json`（上限 16 KB，带防重 Token）外部脚本推送，同时强化有界子进程执行超时与退出码处理。

#### 工作休息提醒、逐项采集开关与稳定性修复
- **工作休息提醒（`OmniWorkBreak*`）与自定义热气杯进度微环胶囊**：支持工作/休息节律（预设胶囊 + 直接键盘输入自定义分钟数）、20-20-20 护眼远眺、饮水打卡与用户自定义周期提醒增删改；默认采用温和不抢焦点的右上角 Liquid Glass 角落浮窗，可选系统通知（含真实 `UNUserNotificationCenter` 权限状态检测与授权引导）或全屏遮罩；全屏休息支持 **「再休息 5 分钟」**、手动锁屏/休眠与 **默认无操作 2 分钟启动屏保**（可切换为自动锁屏或一键开关，退出屏保仍回到休息界面）；新增跨重启持久化的矢量 **「热气杯 + 进度微环」** 菜单栏胶囊，并入统一主面板显示全部提醒实时倒计时、就地快捷设置、统一 `MM/dd` 近 14 日柱状统计图与 JSON 导入导出。
- **7 项逐项设备状态采集开关（`OmniVitalsCollectorFlags`）**：提供 `CPU / 内存 / GPU / FPS / 温度与风扇 / 磁盘与卷 / Top 进程与能耗` 独立开关与三档预设（精简省电 / 均衡推荐默认 / 完整监控）；关闭某项后直接跳过底层传感器调用并联动隐藏对应菜单栏胶囊，界面诚实显示 `--`（杜绝假 `0 KB`）。
- **Liquid Glass 70% 清晰上限、空隙滑动与启动修复**：锁定 `0%–70%` 通透上限、统一设置页预览舞台与默认靠拢系统 Wi-Fi/电池位置；修复全部 11 处下拉面板（含剪贴板与设置页）卡片空隙处滚轮滑不动的问题；将 `OmniScreenshotWatcher` 目录监听移至后台队列异步执行，杜绝桌面权限弹窗阻塞应用启动；全部 5 份 README 替换为压缩后的 44 张 WebP 截图（`111.74 MB -> 2.97 MB`），全站页脚补齐独立开源项目与 Apple 非隶属声明。

## [1.0.3] - 2026-12-16

### English

Feature & stability update **Torus v1.0.3** (Version `1.0.3`, Build `103`), resolving the Apple Intelligence self-test state lock and eligibility false negatives while expanding on-device `FoundationModels`, native Apple Writing Tools, and `AppIntents` workflows.

#### Apple Intelligence Reliability & Diagnostics Fixes
- **Eliminate Self-Test Hanging & State Lock**: Adds a read-only probe gate (`shouldRunAutoProbe(force:)`) and resets or restores UI state deterministically when skipping duplicate probes; clears runtime caches (`resetRuntimeProbeCache()`) when clicking Refresh, and auto-refreshes availability from Settings `.onAppear`, menu bar right-click Settings, and app menu hooks.
- **Multi-Instance Probe & Guardrail-Safe Self-Test**: Checks both `SystemLanguageModel.default` and fresh `SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)` instances, replaces the trigger-prone probe prompt with a benign summarization prompt, and enforces a 12-second timeout guard (`timedOut`). Diagnostic lines now include `permissive:`, `tagging:`, and `lastErr:`.

#### Expanded On-Device AI, Writing Tools & AppIntents
- **Clipboard Translation, Formatting Cleanup & Content Tagging**: Adds offline bidirectional Chinese/English translation (`translateBilingual`), log/text formatting restoration (`cleanFormat`), and clickable topic tag extraction backed by `SystemLanguageModel(useCase: .contentTagging)` (with general-model fallback) inside the clipboard slideout preview.
- **Native Apple Writing Tools**: Enables macOS 15.1+ `NSTextView.writingToolsBehavior` (`.complete` in editor, `.limited` in read-only preview) across clipboard text views.
- **Streaming Hardware Diagnostics (`prewarm` + `streamResponse`)**: Upgrades hardware power and thermal diagnosis in the System Vitals drilldown to stream incremental on-device analysis.
- **Extended `⌘K` Controls & 4 New `AppIntents`**: Adds external display DDC/CI input switching (`setDisplayInputSource`), Night Shift, appearance toggle, and Clean Screen intents to `⌘K`, alongside 4 new Siri / Spotlight / Shortcuts intents (`TorusToggleNightShiftIntent`, `TorusStartScreenCleaningIntent`, `TorusHardwareAIDiagnosisIntent`, and `TorusSummarizeClipboardIntent`).

---

### 简体中文

**Torus（环枢）v1.0.3**（版本号 `1.0.3`，构建号 `103`）重点修复 Apple Intelligence「当前未满足资格」与「正在测试端侧 FoundationModels 模型响应...」状态卡死问题，并全面拓展 `FoundationModels` 端侧能力、原生 Writing Tools 与 `AppIntents` 集成。

#### Apple Intelligence 可用性检测与自检修复
- **根除端侧自检永久卡死**：新增只读探针门禁 `shouldRunAutoProbe(force:)` 与跳过时状态恢复机制；手动点击「重新检测」时通过 `resetRuntimeProbeCache()` 重置缓存，并在设置卡片 `.onAppear`、菜单栏右键设置及主菜单入口同步触发自动复核。
- **多通道探测与护栏防误拒超时保护**：同时检测 `SystemLanguageModel.default` 与 `.permissiveContentTransformations` 实例状态，将易触发系统护栏拒答的旧自检提示替换为中性端侧摘要提示，并接入 12 秒超时熔断保护（`.timedOut`）；诊断行新增 `permissive`、`tagging` 与 `lastErr` 字段。

#### 端侧能力拓展、原生 Writing Tools 与 AppIntents
- **剪贴板中英互译、排版整理与 `.contentTagging` 标签提取**：端侧工具栏新增离线中英自动互译、日志/文本排版整理，以及基于专用 `SystemLanguageModel(useCase: .contentTagging)` 适配器的可点击标签提取（点击标签即可筛选历史）。
- **编辑器原生 Apple Writing Tools**：在剪贴板大文本预览与编辑框中启用 macOS 15.1+ `writingToolsBehavior`，支持系统级重写、校对与总结。
- **流式硬件功耗诊断**：系统负载钻取页升级使用 `session.prewarm()` 与 `session.streamResponse(to:)` 实时流式输出排查建议。
- **拓展 `⌘K` 自然语言控制与 4 项新 `AppIntents`**：`⌘K` 支持外接屏 DDC/CI 输入源切换、夜览护眼、深浅外观切换与清洁屏幕；Siri / Spotlight / 快捷指令新增切换夜览、清洁屏幕、硬件 AI 诊断与最新剪贴板摘要动作。

---

## [1.0.2] - 2026-12-16

### English

Feature & stability update **Torus v1.0.2** (Version `1.0.2`, Build `102`), delivering multi-display icon scaling fixes, stricter Now Playing web media gating, `CHTE` battery firmware support, DDC/CI input switching, public CoreGraphics display mode & rotation controls, Night Shift, and Clean Screen locking mode.

#### External Display Controls, Charge Firmware & System Quick Tools
- **AppleSMC `CHTE` Charge Limit Support (`macOS 15.7+`)**: Extends `TorusHardwareBridge` with 4-byte and 1-byte `CHTE` key detection, payload encoding, and write-then-readback verification alongside existing `CH0B`, `CH0C`, and `BCLM` support.
- **DDC/CI Input Source Switching (MCCS VCP `0x60`)**: Reads current active external display input sources during topology discovery and lets you switch inputs (`DisplayPort 1/2`, `HDMI 1/2`, `USB-C 1/2`, `DVI`, `VGA`) directly from external display cards with real hardware outcome verification.
- **Public CoreGraphics Resolution, Refresh Rate & Apple Silicon Rotation**: Uses public `CGDisplayMode` APIs (zero private overrides, zero admin password) to switch resolutions, HiDPI scaling, and refresh rates with readback verification, plus `0° / 90° / 180° / 270°` rotation controls on Apple Silicon external displays.
- **Night Shift Toggle & Full-Screen Clean Screen Mode**: Adds a live Night Shift quick tile (`CoreBrightness` runtime bridge) and a full-screen **Clean Screen Mode** (`OmniScreenCleaningController` covering all displays, locking keypresses when Accessibility is granted, and exiting via `⌥⌘C`, triple `Esc`, or the center button), both wired into the cockpit quick-action grid and `⌘K` command palette.

#### Menu Bar Visual & Media Detection Fixes
- **Multi-Display Chromatic Overlay Scaling Fix**: Rasterizes `OmniDualLayerStatusView` chromatic overlays at an explicit high-DPI scale (`max(windowScale, maxScreenScale, 2.0)`), locks the layer to `.resize` at exact point bounds, overrides `viewDidChangeBackingProperties()`, and observes `NSApplication.didChangeScreenParametersNotification` so the primary ring no longer balloons 200% across mixed `1x` / `2x` displays.
- **1:1 Menu Bar Clipboard Icon & Tighter Proportions**: Restores the standalone Clipboard capsule slot width to full `1:1` icon proportions matching the primary icon and removes the unintended secondary Y-axis squishing transform.
- **Positive Web Media Gate & Idle Redraw Elimination**: Replaces the generic fallback allowlist with positive media URL/title signals, prevents AppleScript tab-enumeration empty results from falling back to window-title guessing, expands sustained 450ms CoreAudio re-verification across all browser matches, filters IM/conferencing/IDE chimes, and compares display-relevant Now Playing state (`hasSameDisplayState(as:)`) to stop per-poll redundant UI redraws.

---

### 简体中文

**Torus（环枢）v1.0.2**（版本号 `1.0.2`，构建号 `102`）重点修复多屏混用主图标缩放异常、剪贴板图标偏小与网页正在播放误报，并新增 `CHTE` 新固件充电上限、DDC/CI 输入源切换、分辨率与刷新率/旋转切换、夜览开关及清洁屏幕全屏锁定模式。

#### 外接显示器控制、新固件限充与系统快捷工具
- **AppleSMC 充电上限新增 `CHTE`（macOS 15.7+）固件支持**：在原有 `CH0B` / `CH0C` / `BCLM` 基础上新增 4 字节与 1 字节 `CHTE` 键位探测、载荷编码与写后回读校验。
- **DDC/CI 输入源一键切换（MCCS VCP `0x60`）**：拓扑探测回读当前显示器输入源，支持在外接屏卡片中一键切换 `DisplayPort 1/2`、`HDMI 1/2`、`USB-C 1/2`、`DVI` 与 `VGA`，严格返回真实硬件结果。
- **公开 CoreGraphics 分辨率 / 刷新率 / Apple Silicon 旋转控制**：通过公开 `CGDisplayMode` 接口（无需私有覆盖与管理员密码）切换分辨率、HiDPI 缩放与刷新率并回读校验；Apple Silicon 外接屏同步支持 `0° / 90° / 180° / 270°` 方向旋转切换。
- **夜览护眼（Night Shift）与清洁屏幕全屏锁定模式**：系统快捷卡片拓展为 2×3 网格并同步接入 `⌘K` 命令面板，新增「夜览护眼」实时切换与全屏纯黑「清洁屏幕」模式（覆盖所有显示器，已授辅助功能时锁定误触按键，支持 `⌥⌘C`、2 秒内连按 3 次 `Esc` 或居中按钮安全退出）。

#### 菜单栏双图层与正在播放精准修复
- **修复多屏混用主图标彩色环异常放大 200% Bug**：显式指定高分率离屏光栅化并锁定 `.resize` 居中点矩形，覆写 `viewDidChangeBackingProperties()` 并监听屏参变化，彻底消除 `1x` / `2x` 多屏切换时外环突然变大的错位。
- **菜单栏剪贴板图标 1:1 放大与比例校准**：恢复剪贴板胶囊与主图标一致的 `1:1` 槽宽，移除非正方形画布二次压扁问题并放大绘制尺寸。
- **「正在播放」正向媒体门禁与零空转刷新**：改用正向音视频信号门禁拦截普通论坛/文档/官网误识别，修复 AppleScript 枚举无媒体标签后错误跌落窗口标题猜谜的漏洞，将 CoreAudio `450ms` 持续发声复核扩展至全部浏览器匹配并隔离微信/飞书/会议等提示音，同时按展示内容去重跳过无效 UI 重绘。

---

## [1.0.1] - 2026-12-15

### English

Incremental update **Torus v1.0.1** (Version `1.0.1`, Build `101`) focusing on CoreAudio-backed Now Playing accuracy and a more space-efficient menu bar multi-capsule strip.

#### Accurate CoreAudio-Backed Now Playing & Web False-Positive Guard
- **CoreAudio Output Gate (`macOS 14.2+`)**: Enumerates active CoreAudio HAL audio output processes before inspecting browser tabs, eliminating false playback detection during silent web browsing while retaining Apple Music / Spotify paused fallback.
- **Safari WebContent PID Isolation & Sustained-Audio Verification**: Restricts Safari media matching strictly to tabs owning an active audible `WebContent` PID (returning `nil` on mismatch), applies a 350ms sustained-output check for generic fallbacks to ignore transient notification chimes, and ignores common non-media tools (Xcode, Terminal, iTerm2, VSCode, Mail, Messages, Preview).
- **Stricter Web Media Rules & Non-Media Page Filtering**: Removes wildcard `"/"` rules and text-only paths (such as Zhihu Q&A/articles) across social/portal domains, and filters everyday non-media developer, AI, search, and analytics dashboard pages (GitHub, Cloudflare, ChatGPT, Google Search, Umami dashboards, `localhost`).

#### Ultra-Compact Menu Bar Multi-Capsule Layout
- **Tighter Spacing Presets**: Compresses `OmniCapsuleSpacingPreset` inter-capsule gaps to `1.0 pt` (Ultra-Compact), `2.0 pt` (Compact default), and `5.0 pt` (Comfortable), with slimmer edge insets (`0.5 / 1.0 / 2.0 pt`).
- **Slimmer Capsule Slots**: Narrowed metric pills (`CPU`, `GPU`, `RAM`, `TEMP`, `FPS`, `SSD`, `PWR`) to `29 pt`, network speed to unit-compact `38 pt` (`↑1K / ↓68K`), Now Playing to `61 pt`, JSON plugins to `34 pt`, and the Clipboard icon to `21 pt` while keeping its square aspect ratio centered.

---

### 简体中文

**Torus（环枢）v1.0.1**（版本号 `1.0.1`，构建号 `101`）聚焦「正在播放」网页误识别治理与菜单栏多胶囊极致瘦身优化。

#### 「正在播放」CoreAudio 发声归属与网页防误报加固
- **macOS 14.2+ CoreAudio 真实发声门槛**：先枚举 CoreAudio HAL 活跃音频输出进程再检索浏览器标签，彻底消除静默浏览普通网页时被误判为正在播放的情况（同时保留 Apple Music / Spotify 官方暂停回退）。
- **Safari WebContent PID 精确隔离与 350ms 持续发声复核**：检测到发声 WebContent PID 时仅匹配对应标签页，未命中不越权读取其余页；通用网页与未知桌面应用兜底新增 350ms 持续发声复核，过滤系统及开发工具（Xcode、Terminal、iTerm2、VSCode、Mail、Messages、Preview）短促提示音。
- **收紧站点规则与日常非媒体页面拦截**：移除抖音、小红书、微博、知乎、X 的通配 `"/"` 及知乎问答/专栏匹配，主动屏蔽 GitHub、Cloudflare、ChatGPT、Google 搜索、Umami 统计后台及 `localhost` 等日常非媒体页面。

#### 菜单栏多胶囊宽度与间距极致瘦身
- **压缩多胶囊间隙预设**：将间距预设收紧至极紧 `1.0 pt` / 紧凑（默认）`2.0 pt` / 舒展 `5.0 pt`，同步收窄两侧边缘留白（`0.5 / 1.0 / 2.0 pt`）。
- **收窄全系胶囊宽度**：CPU/GPU/RAM/温度/FPS/磁盘/功耗收窄至 `29 pt`，网速采用紧凑无 `/s` 读数收窄至 `38 pt`，正在播放收窄至 `61 pt`，JSON 插件收窄至 `34 pt`，剪贴板图标保持正方形比例同时收窄至 `21 pt`，大幅减少多胶囊同时开启时的顶栏占用空间。

---

## [1.0.0] - 2026-12-13

### English

Initial open-source release of **Torus v1.0.0** (Version `1.0.0`, Build `100`) — a native macOS menu bar status and hardware control hub built with SwiftUI, AppKit, IOKit, and Mach C bridges.

#### Highlights & Visual Identity
- **Polar-Grid Blue Sculpted App Icon & 3 Symmetric Primary Icon Styles**:
  - Vector-generated high-contrast polar-grid Apple Blue glass desktop icon (`Config/AppIcon.icns`, `docs/assets/torus-icon.png`) aligned with the runtime Dock `.brand` backdrop and default **Avionics Cobalt** (`.cobalt`) accent theme, supporting **Brand Blue / System / Dark / Light** Dock backdrops.
  - Added `OmniWidgetRenderer+PrimaryStyles.swift`: four-way symmetric **Open Squircle (1:1)** (`prismCapsule`) as default, alongside **Split Torus** (`splitTorus`) and **Classic 3-in-1 Ring** (`classicRing`), with refined center glyph proportions across the menu bar, Dock, and Icon Guide.
- **Redesigned 4-Group / 8-Channel Settings Center & Liquid Glass Interactions**:
  - Dedicated settings window with `⌘F` global search across 8 channels: **Menu Bar & Icons**, **Theme & Console**, **Power & Awake**, **Devices, Display & Network**, **Vitals & Sensors**, **Clipboard**, **Scenes, Rules & Intelligence**, and **General, Keys & About**.
  - 8 full-app visual themes, 5 accent palettes, a continuous `0%–100%` Liquid Glass transparency slider, and transient sliding-lens interactive controls without idle GPU overhead.
  - Drag-and-drop ordering across 14 menu bar slots (primary hub + 13 optional capsules), automatic notch overflow collapse, and a 500ms anti-accidental hover trigger delay.

#### 11 System Modules & 13 Optional Capsules
- **Keep Awake (`awake`)**: `IOPMAssertion` Lock Active / Display On toggle, countdown presets, and automatic low-battery cutoff protection.
- **Battery & Power Flow (`battery`)**: `IOKit` and `AppleSMC` (including M3–M5 keys and noise filtering) real-time wattage flow and 1-minute CPU+GPU per-app energy leaderboard; optional privileged daemon `TorusPowerHelper` (XPC v4) adds Low/High Power Mode switching, AC clamshell keep-awake, and SMC charge limit write-back (50%–95% with read-back verification).
- **Network & Live Throughput (`network`)**: `sysctl` 64-bit wrap-free throughput engine, live sparkline, 3-section CoreWLAN switcher, and transparent macOS Location authorization guidance.
- **VPN & System Proxy (`vpn`)**: Detects system VPN tunnels, active `utun` interfaces, HTTP/HTTPS/SOCKS proxies, and common TUN clients.
- **Audio Output, Volume & Now Playing (`volume`)**: CoreAudio output selection, scroll-to-adjust volume (off by default), Bluetooth active volume tinting, and optional `nowPlaying` marquee capsule supporting Apple Music, Spotify, NetEase Cloud Music, QQ Music, Soda Music, Kugou Music, and active Chrome / Arc / Safari / Edge / Brave media tabs.
- **Audio Input (`audioInput`), Bluetooth (`bluetooth`) & Input Source (`inputSource`)**: Microphone gain and active-use indicator, multi-brand Bluetooth and AirPods L/R/Case split battery badges with ANC controls, plus Caps Lock and keyboard layout monitoring.
- **External Display DDC/CI & System Controls (`systemControls`)**: Native MacBook display adjustment plus Vendor / Model / Serial targeted external monitor DDC/CI (`VCP 0x10`/`0x62`) with automatic software Gamma dimming fallback and BetterDisplay coordination.
- **SQLite Clipboard Workbench (`clipboard`)**: SQLite3 WAL persistence for 1–999 multi-UTI history items and separate Snippets, background/manual Vision OCR, sequential Paste Stack (`⌘V` pop), Screen Pin overlays, region capture to pin/OCR, and zero-polling Desktop screenshot collection.
- **System Vitals & Startup Audit (`systemVitals`)**: Tiered CPU / `kern.memorystatus_level` memory pressure / GPU / SMC+IOHID thermal & fan / disk / DCP FPS telemetry, plus `LaunchAgents` / `LaunchDaemons` code-signature trust auditing.

#### On-Device Intelligence, Automation & Plugins
- **`⌘K` Command Palette, Apple Intelligence & `AppIntents`**: Strict macOS 26+ `FoundationModels` local availability checks and intent parsing, plus macOS 14+ Siri / Spotlight / Shortcuts integration.
- **Edge-Triggered Automation & Multi-Display Desk Profiles**: `Triggers -> Actions` rules engine and monitor topology hot-plug restoration honoring zero-polling screen-off policy.
- **5 Built-In Read-Only JSON Icon Plugin Templates**: `git-branch`, `docker-containers`, `pomodoro-focus`, `ci-build-status`, and `ai-token-quota` (64 KB size cap, path-traversal guard, zero child processes).
- **Updates & 5-Language Localization**: Full `en`, `zh-Hans`, `zh-Hant`, `ja`, and `ko` support, three-stage update sheet (with `Local-Sign-Torus.command` helper for preserving local TCC permissions across ad-hoc upgrades), and Sparkle 2.x key-injection readiness.

#### Installation & Verification Notes
- Attached asset `Torus-1.0.0.dmg` is a **Universal 2 (`arm64` + `x86_64`) ad-hoc signed build** (no paid Developer ID certificate or Apple notarization in this open-source build). Right-click -> Open or clear quarantine (`xattr -cr /Applications/Torus.app`) on first launch if Gatekeeper prompts.
- Source website included in `website/`, live at [https://torus.lunvexai.com](https://torus.lunvexai.com).

---

### 简体中文

正式发布 **Torus（环枢）v1.0.0** 开源版本（版本号 `1.0.0`，构建号 `100`）—— 基于 SwiftUI、AppKit、IOKit 与 Mach C 硬件桥构建的原生 macOS 菜单栏状态与控制中枢。

#### 核心亮点与品牌视觉
- **极坐标斜轴雷达蓝底 AppIcon 与 3 套四向对称主图标**
  - 纯矢量生成全新高对比 **极坐标斜轴雷达弧 + 苹果蓝雕塑玻璃** 桌面图标（`Config/AppIcon.icns`、`docs/assets/torus-icon.png`），并与运行期 Dock `.brand` 品牌蓝底及首次启动默认 **航电冷蓝（`.cobalt`）** 主题对齐，支持 **品牌蓝底 / 跟随系统 / 深色背景 / 浅色背景** 4 档切换。
  - 新增 `OmniWidgetRenderer+PrimaryStyles.swift`：默认启用四向对称 **双豁口方环 (1:1)**（`prismCapsule`），同时保留 **双弧环枢**（`splitTorus`）与 **经典三合一微环**（`classicRing`），并在设置中心与图鉴内优化了中心焦点符号比例。
- **全新 4 分组 8 频道设置中心与 Liquid Glass 交互**
  - 独立设置窗口提供侧边栏 `⌘F` 全局检索与 8 频道架构：**菜单栏与图标**、**主题与控制台**、**电源与防休眠**、**外设、显示与网络**、**性能与传感器**、**剪贴板**、**场景、自动化与智能**、**通用、快捷键与关于**。
  - 提供 8 套全应用氛围主题、5 套强调色、`0%–100%` Liquid Glass 连续通透度滑块，以及零常驻 GPU 开销的瞬态滑动玻璃透镜控件。
  - 全部 14 枚菜单栏槽位（主图标 + 13 枚可选胶囊）支持纯手势拖拽排序、刘海屏自动防溢出收起，以及 500ms 防误触悬停延迟。

#### 11 大系统感知与硬件控制模块 + 13 类可选胶囊
- **防休眠保活 (`awake`)**：`IOPMAssertion` 锁屏保活/屏幕常亮切换、倒计时预设与低电量阈值自动熔断。
- **电池与功耗流向 (`battery`)**：`IOKit` 与 `AppleSMC`（含 M3–M5 键与降噪优化）实时功率流向、1 分钟 CPU+GPU 应用能耗排行；可选特权守护进程 `TorusPowerHelper`（XPC v4）支持高/低功率模式、合盖防休眠与 AppleSMC 硬件停充上限写控（50%–95% + read-back 回读校验）。
- **网络与实时测速 (`network`)**：`sysctl` 64 位无溢出测速、实时波形、CoreWLAN 三段分区列表与透明定位授权引导。
- **VPN 与系统代理 (`vpn`)**：识别系统 VPN 隧道、活跃 `utun` 接口、系统代理与常见 TUN 客户端。
- **音量、音频与「正在播放」(`volume`)**：CoreAudio 输出控制、默认关闭的悬停滚轮调音、蓝牙三态音量着色；内置并可选开启菜单栏 `nowPlaying` 跑马灯与详情页，支持 Apple Music / Spotify / 网易云 / QQ 音乐 / 汽水 / 酷狗及 Chrome / Arc / Safari / Edge / Brave 前台音视频标签页。
- **音频输入 (`audioInput`)、蓝牙外设 (`bluetooth`) 与输入法 (`inputSource`)**：麦克风增益与真实占用检测、多品牌蓝牙与 AirPods L/R/Case 分部件电量徽标与主动降噪切换、Caps Lock 与输入法监听。
- **外接显示器 DDC/CI 与系统控制 (`systemControls`)**：MacBook 内建屏调节与多台外接屏按 Vendor / Model / Serial 定向读写 DDC/CI（`VCP 0x10`/`0x62`），硬件不可用时自动启用软件 Gamma 降暗回退，支持 BetterDisplay 防冲突协同。
- **SQLite 剪贴板工作台 (`clipboard`)**：基于 SQLite3 WAL 持久化 1–999 条多 UTI 历史与独立常用片段（Snippets），支持后台/手动 Vision OCR、顺序粘贴栈（`⌘V` 出栈）、屏幕置顶贴图、区域截图直达贴图/OCR 与零轮询桌面截图收集。
- **设备性能与启动项审计 (`systemVitals`)**：CPU / `kern.memorystatus_level` 内存压力 / GPU / SMC+IOHID 温控风扇 / 磁盘 / DCP FPS 快慢分频采样，并内置 `LaunchAgents` / `LaunchDaemons` 代码签名信任审计。

#### 端侧智能、自动化工作流与可扩展插件
- **控制台 `⌘K` 命令栏、Apple Intelligence 与 `AppIntents`**：支持 macOS 26+ `FoundationModels` 本地资格校验与意图解析，以及 macOS 14+ Siri/Spotlight/快捷指令集成。
- **边沿触发自动化与多屏工作台快照（Desk Profiles）**：`Triggers -> Actions` 规则引擎与显示器拓扑签名热插拔恢复，遵循熄屏零轮询原则。
- **5 套内置只读 JSON 图标插件模板**：内置 `git-branch`、`docker-containers`、`pomodoro-focus`、`ci-build-status`、`ai-token-quota` 模板库（64 KB 上限、路径穿越拦截、零子进程派生）。
- **原生更新管线与 5 语言本地化**：完整支持 `zh-Hans`、`zh-Hant`、`en`、`ja`、`ko`，内置三阶段更新弹窗（配合 `Local-Sign-Torus.command` 本机固定重签保权）并支持 Sparkle 2.x 密钥注入。

#### 安装与校验说明
- 本版本附带的 `Torus-1.0.0.dmg` 为 **Universal 2（`arm64` + `x86_64`）纯 Ad-hoc 签名构建**（不含付费 Developer ID 签名与 Apple 公证）。首次打开如遇系统安全提示，请右键「打开」或在拖入 `/Applications` 后执行 `xattr -cr /Applications/Torus.app`。
- 官方源码与交互展示站位于 `website/`，访问地址：[https://torus.lunvexai.com](https://torus.lunvexai.com)。
