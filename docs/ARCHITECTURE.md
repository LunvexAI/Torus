# Torus 系统架构与深模块工程设计 (ARCHITECTURE.md)

> 文档定位：**代码现状的单一事实来源（Single Source of Truth）**。架构演进决策与已撤销设计记录详见 [CONTEXT.md](docs/CONTEXT.md)。

---

## 1. 模块边界与 SwiftPM 工程布局

Torus 采用 **严格单向分层 SwiftPM 工程架构**（禁止任何逆向依赖）：

```text
+-------------------------------------------------------------------+
|  Torus (Executable)                                             |
|  - App/       main.swift, OmniAppDelegate{,+Callbacks,            |
|               +AppearanceCallbacks,+HardwareSync}                 |
|  - UI/        OmniStatusItemController（合体 1~13 胶囊：主控 +      |
|               性能 + 麦 + 剪贴板 + CPU/GPU/RAM/NET/TEMP/FPS/SSD/  |
|               PWR + 只读本地 JSON 插件）,                         |
|               OmniAnchoredPanel, OmniConsoleView{,+Cards,+Drilldowns},
|               OmniClipboardFloatingPanel / OmniClipboardPanelView, |
|               OmniConsoleViewModel, OmniSettingsWindowController, |
|               OmniSettingsView+{IconsPane,BatteryAndHardwarePanes,  |
|               MonitorsAndGeneralPanes}, OmniIconDesignerView,       |
|               OmniOnboardingView, OmniDesignSystem (Liquid Glass) |
|  - Services/  OmniUpdaterController（Sparkle 2 双源 + 全屏检查抑制）|
+----------------------------------+--------------------------------+
                                   | 仅单向依赖
                                   v
+-------------------------------------------------------------------+
|  TorusCore (Library, Swift 6 Strict Concurrency)                |
|  - Protocols/   OmniStateProvider                                 |
|  - Coordinator/ OmniDemandCoordinator (含睡眠门控), OmniCoalescer,|
|                 OmniHardwareIOGate, OmniStore                     |
|  - Providers/   OmniBatteryProvider (+IOPSNotificationRunLoop),   |
|                 OmniSystemVitalsProvider (+分级采样 + 5m 缓存     |
|                 + 1 分钟 CPU/GPU 应用能耗窗 + 连续内存压力 %),    |
|                 OmniClipboardProvider (+SQLiteStore + SearchEngine),
|                 OmniLocalIconPluginLoader (只读 64KB JSON 沙箱),  |
|                 OmniGlobalHotKeyManager (Carbon RegisterEventHotKey),
|                 OmniAwakeProvider, OmniDDCController (+BetterDisplay|
|                 协同 + Software Gamma Fallback),                   |
|                 OmniPrivilegedHelperManager (SMAppService XPC v3), |
|                 OmniNetworkProvider, OmniAudioProvider,           |
|                 OmniPeripheralProvider (+pmset 分部件充电 + RFCOMM),|
|                 OmniWiFi{ScanWorker,KnownNetwork,Location,Path},  |
|                 OmniSystemHardwareBridge{+Audio,+BluetoothAndSystem,|
|                 +InputSource,+NetworkVPN,+WiFi}                   |
|  - Models/      OmniSceneState (+OmniDockRenderKey),              |
|                 OmniApplicationEnergyWindow,                      |
|                 OmniFullScreenActivityDetector,                   |
|                 OmniBentoLayout (预设/刘海宽度预警),              |
|                 OmniIconColorPalette (+待机/AirPods 分耳自定义色), |
|                 OmniSystemVitalsModels (OmniHardwareRefreshSchedule),
|                 OmniClipboardModels, OmniControlModels, OmniReleaseChecker
|  - Rendering/   OmniWidgetRenderer{,+Dock,+Capsules}              |
+----------------------------------+--------------------------------+
                                   | 仅单向依赖
                                   v
+-------------------------------------------------------------------+
|  TorusHardwareBridge (C Target) & TorusPowerHelper{Protocol}        |
|  - C 硬件桥: OmniHardwareBridge.c / _DDC.c / _Vitals.c            |
|              (sysctl / kern.memorystatus_level / Mach / AppleSMC   |
|              含 M3–M5 键与 ≥0.05W 背光降噪 / IOHID / IOAccelerator / DDC)
|  - 可选特权守护进程: SMAppService.daemon (低/高功率跨版本回退与    |
|                      PM-* 诊断码、合盖防休眠)                     |
+-------------------------------------------------------------------+
```

> 说明：原 ADR-005 撤销旧占位壳后，现已在第三梯队完整落地经 `SecCode` 验签与真实 `pmset` 回读校验的可选 `TorusPowerHelper`（v3 XPC）及 Sparkle 2（`>= 2.6.0`）双源更新架构。

---

## 2. 核心数据流与系统拓扑

```mermaid
flowchart LR
    HW["底层硬件与系统 API\n(Mach host_processor_info/host_statistics64 /\nIOKit Power & IOAccelerator & IOBlockStorage /\nAppleSMC & IOHID / sysctl / CoreAudio / IOAVService / CGDisplay)"]
    C["TorusHardwareBridge (C)"]
    P["TorusCore Providers & Gates\n(OmniBatteryProvider / OmniSystemVitalsProvider /\nOmniDDCController / OmniNetworkProvider / Carbon HotKey)"]
    D["OmniDemandCoordinator + OmniCoalescer (150ms)\n(.idle / .backgroundTelemetry / .panelActive)"]
    S["MainActor Scene State\nOmniAppDelegate.currentScene (OmniSceneState)"]
    R["OmniWidgetRenderer\n主胶囊 + 性能/专注胶囊双图层 NSImage / Dock Tile"]
    UI["NSStatusItem (1~3 胶囊) + OmniAnchoredPanel\n+ SwiftUI 11 模块控制台与设置窗口"]

    HW --> C --> P
    HW --> P
    P --> D --> S
    S --> R --> UI
    UI -- 用户交互 / DDC 回读与 Gamma 回退 --> P
```

---

## 3. Swift 6 严格并发、事件驱动与隔离边界

### 3.1 `@MainActor` 与后台 Actor / IO Gate 隔离
- **主线程 UI 域（`@MainActor`）**：`OmniAppDelegate`、`OmniConsoleViewModel`、`OmniAnchoredPanel`、`OmniStatusItemController`、`OmniPowerSourceRunLoopMonitor`、`OmniDisplayReconfigurationObserver` 及 `OmniSystemAppearance.apply`。主线程绝不直接发起同步阻塞子进程（如 `ps`、`system_profiler`、`networksetup`、`pmset`）或慢速 CoreAudio/Network 接口扫描。
- **状态提供者域（`actor`）**：所有持久化与流式遥测模块（`OmniAwakeProvider`、`OmniBatteryProvider`、`OmniNetworkProvider`、`OmniDDCController`、`OmniDemandCoordinator`、`OmniCoalescer`、`OmniHardwareIOGate`、`OmniPreferencesStore`）遵循 Sendable 与 Swift 6 严格并发隔离，借助 `OmniStreamBroadcaster` 的单调递增世代号（`generation`）丢弃跨需求切换的陈旧帧。
- **独立串行队列 + 超时闸门**：`OmniHardwareIOGate` 将同步 C/IOKit/CoreAudio/网络查询派发到串行后台队列并施加有界等待超时（超时即隔离卡死句柄并更换新队列，避免拖垮调度池）；外部 CLI 查询统一走 `OmniBoundedProcessRunner`（独立线程排干管道输出 + `DispatchSemaphore` 超时强制 `terminate()`）。

### 3.2 事件驱动监听与 150ms 防抖折叠 (`OmniCoalescer`)
- **电源变化监听**：`OmniPowerSourceRunLoopMonitor` 注册 IOKit `IOPSNotificationCreateRunLoopSource`，电源插拔、充放电转换、剩余续航或电量步进发生时触发事件回调并交由 `OmniBatteryProvider.ingestPowerSourceDictionary` 归一化后广播（透传 `timeRemainingMinutes` 与内置电池存在标记 `isBatteryPresent`）。
- **显示器热插拔监听**：`OmniDisplayReconfigurationObserver` 使用模块级 `CGDisplayRegisterReconfigurationCallback` 全局函数指针监听显示拓扑结束事件（过滤 `.beginConfigurationFlag`），经 `displayChangeCoalescer` 150ms 防抖后清理陈旧句柄并重新探测多外接屏。
- **网络与音频突发合并**：`OmniWiFiPathMonitor`（`NWPathMonitor`）与 `CoreAudio` 变更通过 `pathChangeCoalescer` / `OmniCoalescer` 折叠窗口内的连续抖动事件，仅向上游发射最终态。

---

## 4. 多外接屏 DDC/CI 精准控制与诚实性闭环

1. **按真实身份精准寻址**：在 `OmniHardwareBridge_DDC.c` 中，枚举活跃外部 `CGDirectDisplayID` 的 `VendorNumber`、`ModelNumber`、`SerialNumber` 后，进入 `omni_copy_matching_av_service`：
   - 显式跳过位于 `"Embedded"` 的内建面板节点；
   - 对比 `DisplayAttributes.ProductAttributes`（及回退至 `IODisplayConnect` 树）中硬件报告的厂商 / 型号 / 序列号（`omni_ddc_display_identity_matches`）；
   - 仅当当前桌面只连接**唯一一台外部显示器**时，才允许唯一兜底关联；多外接屏环境下若找不到精确匹配节点则直接返回失败，严禁误控制相邻显示器。
2. **显示名称、VCP 0x10 / 0x62 闭环与软件 Gamma 降暗回退**：通过 `omni_ddc_read_display_name` 读取显示器真实 EDID/ProductName；发送亮度（VCP `0x10`）或音量（VCP `0x62`）指令后，`OmniDDCController` 必须先读取真实返回状态并在延迟后回读校验当前硬件值；遭遇显示器 OSD 硬件钳位（`.clampedByDisplay`）或无响应（`.unverified` / `.failed`）时如实更新或提示，绝不伪造成功状态。对于不支持 DDC 硬件调光的外接显示器，`OmniDDCController` 支持显式开启软件 Gamma 降暗回退（基于 `CGSetDisplayTransferByFormula`，最低亮度安全限幅 `0.25`，并以 `isSoftwareDimming` 如实标记），在屏幕热插拔或应用退出（`applicationWillTerminate`）时自动调用 `CGDisplayRestoreColorSyncSettings()` 还原色彩曲线。

---

## 5. 按需零轮询调度 (`OmniDemandCoordinator` · ADR-004)

`OmniDemandCoordinator` 维护三档全局活跃度，并协同性能遥测与剪贴板门控：
- **`.idle`（默认）**：停止高频网速采样、Wi-Fi 列表扫描与 AppleSMC 细粒度功率轮询；依赖 IOKit / CoreAudio / NSWorkspace / CGDisplay / CapsLock（严格过滤非 `.capsLock` 修饰键，避免按 Command/Shift 误唤醒）事件触发低功耗刷新。
- **`.backgroundTelemetry`**：仅当用户将菜单栏中心主槽位 **或备用槽位**（`OmniSlotMapping.requiresBackgroundThroughputSampling`）设为 `.liveDownloadThroughput` **或开启菜单栏网速胶囊（`showsNetworkCapsule == true`）** 时激活，以 1.0s 节拍通过 `sysctl` 64 位计数器计算增量上下行速率。
- **`.panelActive`**：用户打开 `OmniAnchoredPanel` 时获取活动令牌，允许周期拉取 AppleSMC 功率流、`ps` 高能耗进程与按配置节奏扫描 Wi-Fi/外设，并在关闭面板后立即释放令牌（外加 `audioProbeGate` 与 `networkMetaGate` 串行隔离避免重复叠跑）。
- **熄屏零唤醒与 5 分钟快照缓存**：`OmniAppDelegate` 监听 `NSWorkspace.screensDidSleepNotification` / `screensDidWakeNotification`，熄屏后同步通知 `OmniDemandCoordinator.setDisplayAsleep(true)` 强制降为 `.idle`、停止 `OmniSystemVitalsProvider` 定时器并注销本地插件 3 秒轮询；亮屏唤醒立即恢复并触发单次刷新。`OmniSystemVitalsProvider` 同时维护 `cachedRecentSnapshot(maxAge: 300)` 供面板首开瞬间预填，消除冷启动空白闪烁。
- **性能遥测、分级调度与剪贴板门控**：`OmniSystemVitalsProvider` 仅在面板打开、`requiresContinuousVitalsCapsules == true`（覆盖 `.vitals` / `.cpu` / `.gpu` / `.memory` / `.temperature` / `.fps` / `.disk` 任一胶囊）或主/备用外环/底槽映射性能指标时启动分级采样（由 `OmniHardwareRefreshSchedule` 拆分高频 1–10s 遥测与低频 2–30s 温度/磁盘/内存压力：CPU 采样复用 `host_processor_info` 与 `omni_compute_cpu_usage_percent`，内存压力额外读取 `sysctlbyname("kern.memorystatus_level")` 生成 0–100% 连续值，温度优先扩展 AppleSMC M1–M5 键集并在 Apple Silicon 下通过 `dlopen`/`dlsym` 回退至 64 项前向去重的 `IOHIDEventSystemClient`，背光功耗过滤 `< 0.05 W` 微弱底噪，磁盘容量与多卷速率通过 `statfs` + `IOBlockStorageDriver` 获取，硬件显示帧率在 Apple Silicon 上通过 `libIOReport.dylib` 采样 DCP `"swap"` 计数器跨屏取最大值，非支持硬件诚实返回 `nil`）；同时通过 `OmniApplicationEnergyWindow` 维护 1 分钟滑动窗口汇总 `CPU + 0.6×GPU` 前 10 高能耗应用。`OmniClipboardMonitor` 仅在 `enabledPopupSections` 包含 `.clipboard`、开启 `showsClipboardCapsule` 或绑定剪贴板全局热键时运行 `changeCount` 轻量轮询（SQLite 多 UTI + Vision OCR 持久化）。

---

## 6. 多胶囊渲染、macOS 26 Liquid Glass 设计系统与独立外观体系

- **13 枚可组合多胶囊与 `OmniWidgetRenderer` 分文件架构**：`OmniStatusItemController` 将最多 13 枚胶囊（12 项默认关闭的可选胶囊：`clipboard` / `cpu` / `gpu` / `memory` / `network` / `temperature` / `fps` / `disk` / `power` / `focusMic` / `vitals` / `plugin` + `.primary` 主图标）按 `OmniStatusBarStripLayout` 变宽槽位（支持「极简 / 开发者 / 全量遥测」`OmniCapsulePreset` 一键套用及超过 `160pt` / `220pt` 的刘海屏宽度预警）合体绘制于单个 `NSStatusItem` 内；菜单栏渲染直径限幅 `16~26pt`，Dock 瓷贴维持 `128px`；原大体积 `OmniWidgetRenderer.swift` 拆分为 `OmniWidgetRenderer.swift`（几何/主图标核心）、`OmniWidgetRenderer+Dock.swift`（Dock 瓷贴与主题耦合）与 `OmniWidgetRenderer+Capsules.swift`（12 类副胶囊与双行 `.plugin` 徽标），并内置主音量静音底栏归零防线与外接电源待机（`pluggedInHex`）/ AirPods 左右耳独立色彩（`airPodsLeftHex` / `airPodsRightHex`）自定义支持。
- **全屏更新抑制与只读本地 JSON 图标插件**：`OmniUpdaterController` 借助 `OmniFullScreenActivityDetector`（CGWindowList 窗口几何识别他应用全屏独占）在有他应用全屏期间通过 Sparkle 2.6 `updater(_:mayPerform:)` 与 `updater(_:shouldPostponeRelaunchForUpdate:untilInvokingBlock:)` 抑制/顺延后台检查与自动重启（不拦截用户手动检查），切换回桌面应用时自动补发。`OmniLocalIconPluginLoader` 以严格只读策略加载 `~/Library/Application Support/Torus/IconPlugins/<plugin>/manifest.json` 与 `data.json`（强制单文件 64 KB 上限、拦截符号链接与 `..` 路径穿越、绝不派生脚本）；`OmniPeripheralProvider` 同步扩展 `pmset -g accps -xml` 解析 AirPods 左/右耳及充电盒实时充电标记。
- **macOS 26 Liquid Glass 分层规范与向下兼容**：遵循 Apple 官方 *Designing for macOS* 与 *Materials* 人机界面指南，严格分离**功能控制层**与**内容层**：
  - **功能控制与导航层（Liquid Glass）**：`OmniPanelBackdrop` 在 macOS 26（且未开启「降低透明度」）下通过 `OmniNativeLiquidGlassBackdrop` 直接承载原生 `NSGlassEffectView`（`.regular`），主控制台浮窗/剪贴板浮窗/新手引导的顶底栏按钮、分段选择器（`OmniSegmentedControl` / `OmniGlassControlGroup`）、悬浮筛选胶囊以及设置窗左侧**浮岛式玻璃侧边栏**统一采用 `GlassEffectContainer` + `.glassEffect(_:in:)` + `.glassEffectID` 液态形变与 `.buttonStyle(.glass)` / `.glassProminent`；滚动容器统一开启 `.scrollEdgeEffectStyle(.soft, for: .vertical)`，去除生硬硬分隔线；
  - **内容层（Content Surface）**：`OmniGlassCard` 与剪贴板列表行采用高可读中性语义表面（亮色陶瓷托底 / 暗色石墨轻表面 + 顶部微亮高光描边），绝不向静态卡片或列表行滥用 `glassEffect`；
  - **同心圆角（Concentricity）**：统一 `OmniDesign.panelCornerRadius = 22`、`cardCornerRadius = 14`、`sidebarCornerRadius = 14`、`compactCornerRadius = 8` 与 `.containerShape(...)`；
  - **向下兼容与无障碍回退**：所有 macOS 26 API 均通过 `#if compiler(>=6.2)` + `if #available(macOS 26.0, *)` 隔离；在 macOS 14–15、系统开启「降低透明度（`accessibilityReduceTransparency`）」或偏好切换至「高对比纯色（`.solid`）」时，自动平滑回退至 `NSVisualEffectView` 或实体高对比度材质。
- **Bento 驾驶舱、独立剪贴板与浮岛侧栏设置**：`OmniDesignSystem` 定义 3 档面板尺寸（紧凑 `472×640` / 默认全景 `500×840` 自适应屏高 / 宽屏双栏 `660×780`）、5 套 `OmniAccentTheme` 与统一图标设计器；`OmniClipboardFloatingPanel` 提供默认 `420×700 pt` 可调高独立剪贴板浮窗（含行可见区域悬停命中注册表与侧滑预览）；`OmniSettingsWindowController` 采用浮岛玻璃侧边栏、内置 `.iconGuide` 图标指南模块（移除独立弹窗），以及「图标与胶囊」页顺序布局结合 `ScrollViewReader` + Scroll-Spy 双向同步实现二级导航平滑锚点跳转而不阻塞自由上下滚动；`OmniOnboardingView` 在必填蓝牙/定位权限外提供不阻塞解锁的 11 项可选多胶囊网格（默认全部关闭）。
- **Dock 瓷贴防抖缓存（`OmniDockRenderKey`）、主题色联动与独立外观控制**：`OmniDockRenderKey` 涵盖电池/音量/外环来源/Wi-Fi/AirPods/DDC 分桶及 `accentTheme`（同时剥离高频易变字段）；Dock 图标与预览采用方案 A 随 `accentTheme` 渲染顶部微光、圆角描边及无硬件告警时的常规弧/底部音量着色；`OmniSystemAppearance` 读写 `"com.torus.app.appearanceMode"` 设置 `NSApp.appearance`。

---

## 7. 持久化、快捷键、本地化与安全边界

- **偏好存储与导入/导出**：`OmniPreferencesStore` 通过原子 JSON 写入保存槽位映射、阈值、语言、`accentTheme`（默认 `.pine`）、`panelSizePreset`（默认 `.panoramic`）、面板 11 大模块 `popupSectionOrder` 自由排序、多胶囊开关、滚轮反转、充电动画、剪贴板全量偏好与 4 组 Carbon 全局热键及引导完成状态，支持旧版 JSON 无损兼容与导入前差异预览/一键撤销。
- **全局快捷键**：`OmniGlobalHotKeyManager` 封装 Carbon `InstallEventHandler` + `RegisterEventHotKey`，无需辅助功能权限即可响应展开主面板、开关防休眠、静音麦克风与切换剪贴板浮窗；注册发生占键冲突时诚实返回 `false` 并弹窗提示。
- **剪贴板隐私保护**：`OmniClipboardMonitor` 仅在粘贴板 `changeCount` 递增时触发，显式过滤密码管理器与系统隐私标记类型（`org.nspasteboard.ConcealedType` / `TransientType` / `AutoGeneratedType`）及自定义应用/类型/正则忽略规则。
- **5 语言包与分发边界**：完整提供 `zh-Hans` / `zh-Hant` / `en` / `ja` / `ko` 5 种语言 `Localizable.strings` 与 `InfoPlist.strings`；`Config/Torus.entitlements` 设置 `app-sandbox = false` 面向 Developer ID 公证直发；`Package.swift` 已链接 Sparkle `>= 2.6.0`（`OmniUpdaterController` 仅在真实注入 32 字节 Base64 `SUPublicEDKey` 与 HTTPS `SUFeedURL` 后激活应用内 `SPUStandardUpdaterController`，否则诚实降级为 GitHub Releases API 检查）；可选特权电源守护进程 `TorusPowerHelper`（v3 XPC）经 `SecCode` 验签并与系统 `pmset` 状态回读一致，严禁任何伪造成功。
