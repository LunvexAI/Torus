# Torus 研发任务拆票规格书与落地状态矩阵 (TICKETS.md)

> 诚信基线（遵循 `AGENTS.md` §4）：本表严格如实标明每项工单的当前落地状态（`[已完成]`、`[部分演进]`、`[已撤销]`、`[待后续落地]`），并索引当前真实存在的测试类与测试方法，严禁宣称不存在的测试目标或假功能。

---

## 里程碑 M1：基础骨架与核心硬件遥测

### OB-M1-01: SPM 多 Target 基础设施与 C 硬件桥接层 — `[已完成]`
- **真实落地**：`Package.swift` 划分为 `TorusHardwareBridge`（C）、`TorusCore`（核心库）、`Torus`（应用可执行文件）与 `TorusCoreTests`（单元测试）；原架构中的 `TorusPowerHelper` / `TorusPowerHelperProtocol` 空壳已按 ADR-005 撤销删除。
- **实测覆盖**：`Tests/TorusHardwareBridgeCTests/test_hardware_bridge.c`（物理网卡过滤、DDC 校验和、多屏 Vendor/Model/Serial 匹配）已接入 `scripts/verify-local.sh` 与 `.github/workflows/release.yml`。

### OB-M1-02: Swift 6 `OmniStateProvider` 协议体系与 `AsyncStream` 管道 — `[已完成]`
- **真实落地**：`OmniStateProvider` 与 `OmniStreamBroadcaster` 强制 Sendable 边界与递增世代号抛弃陈旧状态。
- **实测覆盖**：`HardwareAndCoreTests.testGenerationMismatchDiscardsStaleData`。

### OB-M1-03: Darwin Sysctl 64 位网络吞吐采样器 — `[已完成]`
- **真实落地**：`omni_read_net_counters64` 增加结构体长度边界保护（`rtm_msglen` / `nl` 校验），防 32 位 4 GiB 回绕溢出；`OmniNetworkProvider` 实现瞬时上下行吞吐与人性化格式化。
- **实测覆盖**：`HardwareAndCoreTests.testSysctl64BitNetworkCountersFilterRules`、`testThroughputCalculationBeyond4GiBBoundary`、`testFormattingHumanReadable`。

### OB-M1-04: IOKit 电源管理与 CoreAudio HAL 状态提供者 — `[已完成]`
- **真实落地**：`OmniBatteryProvider` 与 `OmniPowerSourceRunLoopMonitor` 接入 IOKit `IOPSNotificationCreateRunLoopSource` 事件推送，保留 `timeRemainingMinutes` 与 `isBatteryPresent`；`OmniAudioProvider` + `OmniSystemHardwareBridge+Audio` 封装 CoreAudio 设备枚举及音量/静音读写（并迁入后台串行门控）。
- **实测覆盖**：`HardwareAndCoreTests.testIOPSNotificationStateMapping`、`testBatteryProviderPreservesTimeRemainingAndBatteryPresence`、`testScrollWheelVolumeThrottling`。

### OB-M1-05: `OmniDemandCoordinator` 按需采样调度器 & 防抖合并器 — `[已完成]`
- **真实落地**：实现 `.idle` / `.backgroundTelemetry` / `.panelActive` 三级需求状态机；当主中心槽位或 `fallbackCenterFocal` 设为 `.liveDownloadThroughput` 时激活后台采样；接入 `OmniCoalescer`（150ms）折叠网络与显示器重配高频事件。
- **实测覆盖**：`HardwareAndCoreTests.testTokenLifecycleTransitions`、`testSlotMappingRequiresBackgroundSamplingForFallbackDownload`、`testCoalescerMergesBurstEventsIntoSingleEmission`。

---

## 里程碑 M2：系统防休眠保活、DDC/CI 显示器与外设遥测

### OB-M2-01: `OmniAwakeProvider` 双模断言引擎与低电量自动熔断 — `[已完成]`
- **真实落地**：实现锁屏运行/屏幕常亮断言及倒计时，并接入 `evaluateBatteryFailsafe` 与 `setFailsafeThreshold(percent:)`（5%~50% 钳制）至 `OmniAppDelegate` 电源刷新流。
- **实测覆盖**：`HardwareAndCoreTests.testBatteryFailsafeTrigger`、`testAwakeSetFailsafeThresholdPercentClampsAndTrips`。

### OB-M2-02: 特权后台守护进程 `TorusPowerHelper` & SMAppService XPC — `[已撤销]`
- **决策说明**：详见 [CONTEXT.md](docs/CONTEXT.md) ADR-005；该空壳与伪 XPC 契约已从源码和清单彻底移除，不参与当前系统运行。

### OB-M2-03: DDC/CI 外接显示器亮度/音量控制与多屏拓扑精准匹配 — `[已完成]`
- **真实落地**：`OmniHardwareBridge.c` 按 `VendorID / ProductID / SerialNumber` 精准匹配 `IOAVService` 并跳过内建屏；支持 VCP `0x10`（亮度）与 VCP `0x62`（硬件音量）写入后回读校验；`OmniDisplayReconfigurationObserver`（基于 `CGDisplayRegisterReconfigurationCallback`）响应热插拔重建缓存。
- **实测覆盖**：`HardwareAndCoreTests.testTopologyChangeClearsStaleDisplayHandles`、`testDDCTopologyUsesRealHardwareReadback`、`testDDCWriteCommitsOnlyAfterVerifiedReadback`、`testDDCDisplayClampIsReportedHonestly`、`testDDCDisplayIdentityMatchingRules`、`testDDCTopologyTimeoutKeepsExistingCache`。

### OB-M2-04: 智能外设状态聚合器与有界进程超时保护 — `[已完成]`
- **真实落地**：`OmniBoundedProcessRunner` 在独立线程排干标准输出并施加有界超时终止（保护 `system_profiler` 5s、`pmset` 3s、`networksetup` 3s）；解析 AirPods 三元组与常规外设电量。
- **实测覆盖**：`HardwareAndCoreTests.testAirPodsTripletParsingAndAlertCooldown`、`WiFiTests.testWiFiKnownNetworkProviderFailsClosedOnInvalidInterface`。

---

## 里程碑 M3：矢量渲染引擎与双表面呈现

### OB-M3-01: Template / Chromatic 双图层矢量渲染引擎 — `[已完成]`
- **真实落地**：120×120 几何映射 + 双图层分离渲染；支持四阶音量点/底部弧线、AirPods 分体双弧外环、`wifi.slash` 及无 RSSI 低透明度扇形可见绘制。
- **实测覆盖**：`RenderingAndDockTests.testDualLayerTemplateSeparationAndDockDebounce`、`testWiFiSlashAndUnknownRSSIRenderVisiblePixels`、`testVolumeDotCountFourStepMapping`、`testAirPodsOuterRingSplitsBudsAndNeverUsesCase`。

### OB-M3-02: Menu Bar `NSStatusItem` 容器集成与悬停滚轮调音 — `[已完成]`
- **真实落地**：自定义鼠标滚轮接管步进（1%~20%）及 `OmniStatusItemController.invalidate()` 资源清理。
- **实测覆盖**：`HardwareAndCoreTests.testScrollWheelStepUsesOneSixteenthByDefault`、`testScrollWheelVolumeThrottling`。

### OB-M3-03: `OmniDockRenderKey` 扩展判重与 Dock Tile 防抖更新 — `[已完成]`
- **真实落地**：在保持剥离 `bytesInPerSec` / `awakeRemainingSeconds` / `chargingAnimationPhase` 的前提下，将插拔电、低电量模式、外环与主/备槽位映射、Wi-Fi 信号桶、AirPods 双耳桶与 DDC 亮度桶全部纳入 `OmniDockRenderKey`，搭配 4 种背景样式渲染。
- **实测覆盖**：`RenderingAndDockTests.testDockRenderKeyIncludesAllAppearanceFields`、`testDockRenderKeyCoversExpandedAppearanceAndHardwareStates`、`testRenderDockIconDiffersAcrossBackgroundStyles`。

### OB-M3-04: 动态槽位编排引擎、面板模块排序与独立外观偏好 — `[已完成]`
- **真实落地**：`OmniSlotMapping`（含 Fallback 与 `.cpuLoad` 外环）、`OmniPopupSectionOrder`（11 模块自由拖拽排列）、`OmniAccentTheme`（默认 `.pine` 冷杉翠绿，共 5 套双态品牌强调色与旧版 JSON 无损兼容）、`OmniSystemAppearance`（应用独立键不锁死深色模式）与 `OmniPreferencesStore` 旧版 JSON 无损升级及导入/导出校验。
- **实测覆盖**：`PreferencesAndLocalizationTests`（共 31 项持久化和本地化门禁测试，含 `testLocalizationKeyParity` 5 语言 567 键对齐门禁、`testSystemAppearanceRoundTripDoesNotStickOnDark`、`testRawValuesRoundTripThroughNormalizedIsIdentity`、`testNewPreferencesFieldsSurviveLegacyJSON`、`testHotKeyComboDisplayFormatting`）。

---

## 里程碑 M4：控制台卡片中枢、引导与通知

### OB-M4-01: 无箭头锚定悬浮面板 `OmniAnchoredPanel` — `[已完成]`
- **真实落地**：边缘避让钳制与紧凑屏幕高度自适应（最低可见高度兼容）。
- **实测覆盖**：`RenderingAndDockTests.testScreenBoundaryClamping`、`testEffectivePanelHeightClampsOnCompactScreen`。

### OB-M4-02: 11 大模块 Bento 驾驶舱面板与交互打磨 — `[已完成]`
- **真实落地**：拆分为 `OmniConsoleView` / `+Cards` / `+Drilldowns` 与 `OmniConsoleViewModel`；采用 `448×640` 双列 Bento 矩阵（`OmniBentoRowPacker` 将 8 半宽磁贴与 3 全宽卡片按行等高编排）、顶部 4 格实时遥测 Hero Strip、分类筛选胶囊与头栏快捷麦克风静音、11 刻度 `OmniPrecisionSlider`（含不支持 DDC 硬件控制时的软件 Gamma 降暗回退）、`OmniSparklineView` 实时折线与 4 段内存占比条、无有效 IPv4 禁用复制及 2s 成功提示自动复原、持久化剪贴板搜索/置顶/清理、Wi-Fi 扫描与三段列表及真实结果反馈。
- **实测覆盖**：`WiFiTests`（35 项 Wi-Fi 状态分类、分区、权限与节奏测试）+ `RenderingAndDockTests.testBentoRowPackerPairsHalfWidthAndExpandsLonelyTile`。

### OB-M4-03: 外设低电量主动预警与系统通知中心 — `[已完成]`
- **真实落地**：`OmniLowBatteryAlertCoordinator` 与 `UNUserNotificationCenter`（App bundle 环境下请求通知授权并发出 1 小时冷却防扰通知及应用内 Toast），并在 `Package.swift` 显式链接 `UserNotifications`。
- **实测覆盖**：`HardwareAndCoreTests.testAirPodsTripletParsingAndAlertCooldown`。

### OB-M4-04: 顶部 4 标签原生设置窗口与首次引导逃生门 — `[已完成]`
- **真实落地**：`OmniSettingsWindowController` + `OmniSettingsView+Panes` 采用居中顶部 4 标签工具栏（图标与胶囊 / 硬件与控制 / 面板与监控 / 通用与热键），纳入实时多胶囊预览横幅与 5 套 `OmniAccentTheme` 强调色选择器；重用 `OmniIconGuideWindowController` 实例防止重复弹窗、自动刷新登录项状态、支持引导页「稍后跳过」。

### OB-M4-05: 视觉重构（对称 OmniRing 图标 × 冷杉翠绿 Bento 驾驶舱） — `[已完成]`
- **真实落地**：交付交互式原型 [ui-redesign-prototype.html](../docs/ui-redesign-prototype.html)；`OmniStatusIconGeometry` 落地镜像对称连续顶弧（`145°~35°`，默认不打断顶部缺口）、对称 4 圆点 `[118.5°, 99.5°, 80.5°, 61.5°]`、居中 Wi-Fi 与 `0.32` 底轨，同步重构 `OmniDesignSystem`、`OmniOnboardingView`、`Config/AppIcon.icns` 及 5 语言 `.strings`（567 键完整对齐）。
- **实测覆盖**：`RenderingAndDockTests`（共 23 项渲染与布局测试，含 `testStatusIconGeometryIsMirrorSymmetric`、`testBentoRowPackerPairsHalfWidthAndExpandsLonelyTile`、`testDockRenderKeyIncludesAllAppearanceFields`）与 `PreferencesAndLocalizationTests`（共 31 项）。

---

## 里程碑 M5：加固、自动化验证与发布通道

### OB-M5-01: 低唤醒调度、进程超时与事件收敛加固 — `[已完成]`
- **真实落地**：Caps Lock 精确事件过滤、闭屏/关闭面板周期任务门控、后台串行 IO Gate、有界外部进程跑道与全仓库核心重构拆分。

### OB-M5-02: 非沙盒签名配置与 Universal 双架构脚本 — `[已完成（本地未配证书仅产出 ad-hoc）]`
- **真实落地**：`Config/Torus.entitlements`（`app-sandbox = false`）、`Config/Info.plist` + `Config/AppIcon.icns` + 5 语言 `InfoPlist.strings`、`scripts/release.sh` Universal 2 构建与完整公证校验闸门，以及 `scripts/release-preflight.sh` 发布前检查脚本。

### OB-M5-03: Sparkle 2 自动更新通道 — `[已集成（仓内不置假密钥，打包时注入公钥激活）]`
- **真实状态**：`Package.swift` 已链接 Sparkle `>= 2.6.0`，`OmniUpdaterController` 已落地 `#if canImport(Sparkle)` 双模条件编译与 GitHub/Gitee/代理双源解析；仓内不置假密钥，注入真实 `SUPublicEDKey` 与 `SUFeedURL` 后启用应用内自动更新，未注入时安全降级为 GitHub Releases API 版本比对；接入步骤见 [SPARKLE_AND_DISTRIBUTION.md](docs/SPARKLE_AND_DISTRIBUTION.md)。

### OB-M5-04: CI 与正式签名公证发布流水线 — `[已就绪（待仓库配置正式 Signing Secrets 触发 tag 发布）]`
- **真实落地**：`.github/workflows/release.yml` 已接入 C 硬件桥接测试、Swift 全量单元测试、`scripts/release.sh` 打包与 `v*` tag 发布硬闸门。

---

## 里程碑 M6：系统性能监控、多胶囊扩展与多语言体系

### OB-M6-01: 既有交互痛点精细修复 — `[已完成]`
- **真实落地**：`showsChargingAnimation` 默认关闭，开启后改为 1.2s 温和透明度呼吸且传入 `skipDockUpdate = true`；菜单栏渲染直径安全限幅 `16...26pt`（Dock 保持 128px）；新增 `invertsScrollWheelVolumeDirection` 滚轮反向开关；移除电池面板伪满充开关，改为跳转系统电池设置；控制台新增顶部 4 键快捷动作条与分类筛选胶囊。
- **实测覆盖**：`PreferencesAndLocalizationTests.testNewPreferencesFieldsSurviveLegacyJSON`。

### OB-M6-02: 后台隐私过滤与持久化剪贴板历史 — `[已完成]`
- **真实落地**：`OmniClipboardFilter` 过滤敏感/瞬态隐私标记（`ConcealedType` / `TransientType` / `AutoGeneratedType` / 主流密码管理器类型）；`@MainActor OmniClipboardMonitor` 按 `changeCount` 触发采集，随 `.clipboard` 模块启停，持久化保存最多 30 条，支持关键词搜索、置顶保护与单条/批量删除。
- **实测覆盖**：`HardwareAndCoreTests.testClipboardFilterRejectsSensitiveTypesAndPreservesPinned`。

### OB-M6-03: 原生设备性能与传感器遥测（C + Core + UI） — `[已完成]`
- **真实落地**：`OmniHardwareBridge.c` 实现 CPU Tick 与均载、内存四分项与 Swap 及内核压力等级、GPU 利用率（`IOAccelerator`）、AppleSMC + 动态 `dlopen` `IOHIDEventSystemClient` 温度风扇、以及 `statfs("/")` + `IOBlockStorageDriver` 磁盘读写；`OmniSystemVitalsProvider` 遵循 ADR-004 仅在面板展开、启用性能胶囊或 `.cpuLoad` 外环时 2s 采样；控制台落地第 11 模块 `.systemVitals` 卡片及详情下钻页。
- **实测覆盖**：`Tests/TorusHardwareBridgeCTests/test_hardware_bridge.c`、`HardwareAndCoreTests`（共 29 项，含 `testSystemVitalsProviderSamplesNonZeroSystemMetrics`、`testSystemVitalsModelsRatioAndFormatting`）。

### OB-M6-04: 可选多胶囊状态栏与渲染管线 — `[已完成]`
- **真实落地**：`OmniWidgetRenderer` 新增 `renderVitalsCapsuleLayers` 与 `renderFocusMicCapsuleLayers`（复用 `120×120` 几何与单色遮罩着色）；`OmniStatusItemController` 支持按需启用 2 号性能/存储胶囊（左键直达 `.systemVitalsDetails`）与 3 号会议麦克风/专注胶囊（左键一键静音/取消静音）。
- **实测覆盖**：`RenderingAndDockTests`（共 21 项，含 `testVitalsAndFocusMicCapsulesRenderVisiblePixels`、`testDockRenderKeyCoversExpandedAppearanceAndHardwareStates`）。

### OB-M6-05: 外接屏软件 Gamma 降暗回退 & Carbon 全局快捷键 — `[已完成]`
- **真实落地**：`OmniDDCController` 为不支持硬件 DDC 的外接屏提供基于 `CGSetDisplayTransferByFormula` 的软件 Gamma 降暗（最低安全限幅 `0.25`），热插拔与退出时通过 `CGDisplayRestoreColorSyncSettings()` 恢复；`OmniGlobalHotKeyManager` 封装 Carbon `RegisterEventHotKey` 并接入设置页面快捷键录制控件，占键冲突时诚实返回 `false` 弹窗告警。
- **实测覆盖**：`PreferencesAndLocalizationTests.testHotKeyComboDisplayFormatting`、`testNewPreferencesFieldsSurviveLegacyJSON`。

### OB-M6-06: 5 语言全量对等、交互演示页、AppIcon 与发布预检 — `[已完成]`
- **真实落地**：补齐 `zh-Hans`、`zh-Hant`、`en`、`ja`、`ko` 全 5 语 `Localizable.strings`（各 547 键）与 `InfoPlist.strings`（各 4 键）；新增零依赖 `docs/icon-demo.html` 交互预览、`scripts/generate-appicon.swift` 生成 `Config/AppIcon.icns`，以及 `scripts/release-preflight.sh` 发布前检查脚本。
- **实测覆盖**：`PreferencesAndLocalizationTests.testLocalizationKeyParity`（覆盖全 5 语两类本地化文件）。
