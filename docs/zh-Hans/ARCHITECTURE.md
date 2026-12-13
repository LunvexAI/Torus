> **语言**: [English](../ARCHITECTURE.md) · **简体中文** · [繁體中文](../zh-Hant/ARCHITECTURE.md) · [日本語](../ja/ARCHITECTURE.md) · [한국어](../ko/ARCHITECTURE.md)

# Torus 系统架构与深模块工程设计 (ARCHITECTURE.md)

> 文档定位：**代码现状的单一事实来源（Single Source of Truth）**。架构演进决策与历史记录详见 [CONTEXT.md](CONTEXT.md)。

---

## 1. 模块边界与 SwiftPM 工程布局

Torus 采用 **严格单向分层 SwiftPM 工程架构**（禁止任何逆向依赖）：

```text
+-------------------------------------------------------------------+
|  Torus (Executable)                                               |
|  - App/       main.swift, OmniAppDelegate{,+Callbacks,            |
|               +AppearanceCallbacks,+HardwareSync}                 |
|  - UI/        OmniStatusItemController（合体 1~14 图标胶囊：主控 + |
|               性能 + 麦 + 剪贴板 + CPU/GPU/RAM/NET/TEMP/FPS/SSD/  |
|               PWR + NowPlaying + 只读 JSON 插件）,                |
|               OmniAnchoredPanel, OmniConsoleView{,+Cards,           |
|               +CommandPalette,+Drilldowns},                       |
|               OmniClipboardFloatingPanel / SlideoutPreview (+OCR),|
|               OmniConsoleViewModel, OmniSettingsWindowController,   |
|               OmniSettingsNavigationCatalog（8 频道侧边栏设置）,   |
|               OmniSettingsView+{IconsPane,BatteryAndHardwarePanes,|
|               MonitorsAndGeneralPanes,AdvancedProPane},             |
|               OmniIconDesignerView, OmniOnboardingView,             |
|               OmniDesignSystem (Liquid Glass + 瞬态滑动透镜)       |
|  - Services/  OmniUpdaterController（Sparkle 2 双源 + 全屏抑制）,  |
|               OmniAppIntents（macOS 14+ Siri/Spotlight/快捷指令） |
+----------------------------------+--------------------------------+
                                   | 仅单向依赖
                                   v
+-------------------------------------------------------------------+
|  TorusCore (Library, Swift 6 Strict Concurrency)                  |
|  - Protocols/   OmniStateProvider                                 |
|  - Coordinator/ OmniDemandCoordinator (含睡眠门控), OmniCoalescer,|
|                 OmniHardwareIOGate, OmniStore                     |
|  - Providers/   OmniBatteryProvider (+IOPSNotificationRunLoop),   |
|                 OmniSystemVitalsProvider (+分级采样 + 5m 缓存     |
|                 + 1 分钟 CPU/GPU 应用能耗窗 + 连续内存压力 %),    |
|                 OmniClipboardProvider (+SQLiteStore + Search),    |
|                 OmniLocalIconPluginLoader (+5 套内置只读 JSON 模板 |
|                 + 多插件切换与 64KB 沙箱),                        |
|                 OmniAppleIntelligenceService (FoundationModels),  |
|                 OmniGlobalHotKeyManager (Carbon RegisterEvent),   |
|                 OmniAwakeProvider, OmniDDCController (+BetterDisplay|
|                 协同 + Software Gamma Fallback),                  |
|                 OmniPrivilegedHelperManager (SMAppService XPC v4),|
|                 OmniNetworkProvider, OmniAudioProvider,           |
|                 OmniPeripheralProvider (+pmset 分部件充电 + RFCOMM),|
|                 OmniWiFi{ScanWorker,KnownNetwork,Location,Path},  |
|                 OmniSystemHardwareBridge{+Audio,+BluetoothAndSystem,|
|                 +InputSource,+NetworkVPN,+WiFi}                   |
|  - Models/      OmniSceneState (+OmniPrimaryIconStyle/DockKey),   |
|                 OmniCommandPaletteEngine (+⌘K 索引与兜底解析),    |
|                 OmniAutomationRules (+零轮询边沿规则引擎),        |
|                 OmniDeskProfiles (+多外接屏工作台快照与签名匹配), |
|                 OmniApplicationEnergyWindow,                      |
|                 OmniFullScreenActivityDetector,                   |
|                 OmniBentoLayout (预设/刘海宽度预警),              |
|                 OmniIconColorPalette (+待机/AirPods 分耳自定义色), |
|                 OmniSystemVitalsModels (OmniHardwareRefreshSchedule),|
|                 OmniClipboardModels, OmniControlModels, OmniReleaseChecker|
|  - Rendering/   OmniWidgetRenderer{,+Dock,+Capsules,+PrimaryStyles}|
+----------------------------------+--------------------------------+
                                   | 仅单向依赖
                                   v
+-------------------------------------------------------------------+
|  TorusHardwareBridge (C Target) & TorusPowerHelper{Protocol}      |
|  - C 硬件桥: OmniHardwareBridge.c / _DDC.c / _Vitals.c            |
|              (sysctl / kern.memorystatus_level / Mach / AppleSMC  |
|              含 M3–M5 键与 ≥0.05W 背光降噪 / IOHID / IOAccelerator / DDC)|
|  - 可选特权守护进程: SMAppService.daemon (低/高功率跨版本回退、    |
|                      AppleSMC 充电上限写控与合盖防休眠)            |
+-------------------------------------------------------------------+
```

> 说明：原 ADR-005 撤销旧占位壳后，现已完整落地经 `SecCode` 验签与真实 `pmset` / AppleSMC 回读校验的可选 `TorusPowerHelper`（v4 XPC，支持硬件充电上限写控）、Sparkle 2（`>= 2.6.0`）双源更新架构、`⌘K` 快捷命令、边沿触发自动化、多外接屏工作台快照、`FoundationModels` 端侧 AI 与 macOS 14+ `AppIntents`。

---

## 2. 核心数据流与系统拓扑

```mermaid
flowchart LR
    HW["底层硬件与系统 API\n(Mach host_processor_info/host_statistics64 /\nIOKit Power & IOAccelerator & IOBlockStorage /\nAppleSMC & IOHID / sysctl / CoreAudio / IOAVService / CGDisplay)"]
    C["TorusHardwareBridge (C)"]
    P["TorusCore Providers & Gates\n(OmniBatteryProvider / OmniSystemVitalsProvider /\nOmniDDCController / OmniNetworkProvider / Carbon HotKey)"]
    D["OmniDemandCoordinator + OmniCoalescer (150ms)\n(.idle / .backgroundTelemetry / .panelActive)"]
    S["MainActor Scene State\nOmniAppDelegate.currentScene (OmniSceneState)"]
    R["OmniWidgetRenderer\n主胶囊 + 扩展胶囊双图层 NSImage / Dock Tile"]
    UI["NSStatusItem (1~14 槽位) + OmniAnchoredPanel\n+ SwiftUI 11 模块控制台与 8 频道设置窗口"]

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
- **电源变化监听**：`OmniPowerSourceRunLoopMonitor` 注册 IOKit `IOPSNotificationCreateRunLoopSource`，电源插拔、充放电转换、剩余续航或电量步进发生时触发事件回调并交由 `OmniBatteryProvider.ingestPowerSourceDictionary` 归一化后广播。
- **显示器热插拔监听**：`OmniDisplayReconfigurationObserver` 使用 `CGDisplayRegisterReconfigurationCallback` 监听显示拓扑结束事件，经 `displayChangeCoalescer` 150ms 防抖后清理陈旧句柄并重新探测多外接屏。
- **网络与音频突发合并**：`OmniWiFiPathMonitor`（`NWPathMonitor`）与 `CoreAudio` 变更通过 `pathChangeCoalescer` / `OmniCoalescer` 折叠连续抖动事件，仅向上游发射最终态。

---

## 4. 多外接屏 DDC/CI 精准控制与诚实性闭环

1. **按真实身份精准寻址**：在 `OmniHardwareBridge_DDC.c` 中枚举活跃外部 `CGDirectDisplayID` 的 `VendorNumber`、`ModelNumber`、`SerialNumber` 后，进入 `omni_copy_matching_av_service`，显式跳过 `"Embedded"` 内建屏，比对 `DisplayAttributes.ProductAttributes`（及回退至 `IODisplayConnect` 树）。仅在连接单台外接显示器时允许唯一兜底关联；多外接屏环境下找不到精确匹配节点则直接返回失败，严禁误控制相邻显示器。
2. **显示名称、VCP `0x10` / `0x62` 闭环与软件 Gamma 降暗回退**：发送亮度（`0x10`）或音量（`0x62`）指令后，`OmniDDCController` 先读返回状态并在延迟后回读校验当前硬件值；对于不支持 DDC 硬件调光的外接显示器，支持显式开启软件 Gamma 降暗回退（基于 `CGSetDisplayTransferByFormula`，最低亮度安全限幅 `0.25`），热插拔或应用退出时自动调用 `CGDisplayRestoreColorSyncSettings()` 还原色彩曲线。

---

## 5. 按需零轮询调度 (`OmniDemandCoordinator` · ADR-004)

- **`.idle`（默认）**：停止高频网速采样、Wi-Fi 列表扫描与 AppleSMC 细粒度功率轮询；依赖 IOKit / CoreAudio / NSWorkspace / CGDisplay / 严格过滤后的 `.capsLock` 事件低功耗刷新。
- **`.backgroundTelemetry`**：仅当主/备用中心槽位设为 `.liveDownloadThroughput` 或开启 `showsNetworkCapsule == true` 时激活 1.0s `sysctl` 64 位网速采样。
- **`.panelActive`**：打开 `OmniAnchoredPanel` 时获取活动令牌，面板关闭瞬间立即释放并中止挂起任务。
- **熄屏零唤醒与 5 分钟快照缓存**：`screensDidSleepNotification` 强制降为 `.idle`、停掉性能定时器和插件轮询；亮屏唤醒恢复；`cachedRecentSnapshot(maxAge: 300)` 消除首开面板空白闪烁。
- **分级性能遥测与剪贴板门控**：通过 `OmniHardwareRefreshSchedule` 拆分 1–10s 高频与 2–30s 温控/磁盘/内存压力（`kern.memorystatus_level`）采样，并用 `OmniApplicationEnergyWindow` 汇总 1 分钟内 `CPU + 0.6*GPU` 应用能耗排名。

---

## 6. 多胶囊渲染、macOS 26 Liquid Glass 设计系统与独立外观体系

- **14 枚可组合自由排序胶囊**：`OmniStatusItemController` 将 `.primary` 主图标与 13 项按需胶囊合体绘制于单一 `NSStatusItem` 内（`16~26pt` 菜单栏尺寸，Dock 维持 `128px`），支持拖拽排序与 `OmniNotchOverflowGuard` 刘海屏防溢出自动折叠。
- **macOS 26 Liquid Glass 分层与兼容回退**：功能控制层在 macOS 26+ 采用 `NSGlassEffectView` / `GlassEffectContainer` / `.glassEffect` / `.glassEffectID` 与瞬态滑动透镜，内容卡片保持高可读中性语义表面，并在 macOS 14–15、降低透明度或高对比纯色模式下平滑回退。
- **Bento 驾驶舱、路由自适应尺寸与 8 频道设置**：提供紧凑 (`472×640`) / 默认全景 (`500×840`) / 宽屏双栏 (`660×780`) 三档尺寸、8 套氛围主题、5 套强调色（默认 `.cobalt` 航电冷蓝）、`0%–100%` 连续通透度滑块、独立 SQLite WAL 剪贴板浮窗（含 snippets 与离线 OCR）以及支持 `⌘F` 搜索的 8 频道设置窗。
- **Dock 瓷贴缓存 (`OmniDockRenderKey`)**：纳入电量、音量、Wi-Fi、AirPods、DDC、CPU 桶及外观设置，剥离高频易变字段，支持 `.brand` 品牌蓝 / `.system` / `.dark` / `.light` 四档背景。

---

## 7. 持久化、快捷键、本地化与安全边界

- **偏好存储**：`OmniPreferencesStore` 原子写入 JSON，支持旧版配置无损迁移及导入前差异预览与撤销。
- **全局快捷键**：`OmniGlobalHotKeyManager` 基于 Carbon `RegisterEventHotKey` 实现，无需辅助功能权限，占键冲突诚实提示。
- **剪贴板隐私保护**：过滤密码管理器及 `ConcealedType` / `TransientType` / `AutoGeneratedType` 等系统隐私标记，支持自定义过滤规则。
- **5 语言包与分发边界**：`zh-Hans` / `zh-Hant` / `en` / `ja` / `ko` 键集全等校验；[Config/Torus.entitlements](../../Config/Torus.entitlements) 配置 `app-sandbox = false` 且 `automation.apple-events = true`，`TorusPowerHelper`（v4 XPC）经 `SecCode` 验签并强制 read-back 回读校验。
