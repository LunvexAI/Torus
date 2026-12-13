> **语言**: [English](../CONTEXT.md) · **简体中文** · [繁體中文](../zh-Hant/CONTEXT.md) · [日本語](../ja/CONTEXT.md) · [한국어](../ko/CONTEXT.md)

# Torus 领域模型专有词典与架构决策记录 (CONTEXT.md)

* **产品版本**：v1.0.0 Release Baseline
* **命名空间**：`Omni*`（杜绝任何非自有命名空间侵染）
* **定位**：面向全生命周期研发与测试的领域模型规范及核心 ADR 存档。

---

## 1. 领域模型专有词典 (Domain Model Glossary)

* **`OmniSceneState`**
  * Torus 的全局聚合不可变纯值状态快照（`Sendable`、`Hashable`、`Equatable`），包含电量、充放电功耗、上下行速率、音频设备与音量、防休眠状态、蓝牙外设、显示器 DDC 拓扑、系统性能与外观偏好，作为全部 UI 与图标渲染的单一事实源。
* **`OmniSlotMapping`**
  * 微件动态槽位声明式配置模型，将硬件指标映射至 `Slot 1 (Outer Ring)`、`Slot 2 (Center Focal)`、`Slot 3 (Base Indicator)`。
* **`OmniStateProvider`**
  * 硬件遥测协议抽象，通过强类型 `AsyncStream<StatePayload>` 推流，具备 `start()`/`stop()` 生命周期与世代号（Generation Counter）校验。
* **`OmniDemandCoordinator` & `OmniDemandToken`**
  * 基于引用计数令牌的按需调度器，在无可见表面或熄屏时将采集链路降为事件驱动（`.idle` 零轮询不变量）。
* **`OmniAnchoredPanel`**
  * 继承 `NSPanel`（`[.borderless, .nonactivatingPanel]`）的无箭头锚定悬浮面板，Eliminate 原生 `NSPopover` 尖角与全屏切窗卡顿。
* **`OmniDockRenderKey`**
  * Dock 瓷贴离散缓存键，剔除 `bytesInPerSec`、`awakeRemainingSeconds` 与 `chargingAnimationPhase` 等高频字段，避免 WindowServer 频繁重绘。
* **Template / Chromatic 双图层分离**
  * `Layer 0` 负责随壁纸自动反色的单色底座，`Layer 1` 负责叠加充电绿、低电红、防休眠琥珀金与蓝牙蓝语义彩色层。

---

## 2. 核心架构决策记录 (ADRs)

### ADR-001：采用自研 `OmniAnchoredPanel` (`NSPanel`) 替代原生 `NSPopover`
* **状态**：已批准（2026-11-01）
* **决策与收益**：使用无边框非激活面板像素级贴合菜单栏图标下方，消除三角形尖角割裂感，将弹出延迟从 >120ms 降至 <35ms，并在全屏应用空间下保持稳定不裁剪。

### ADR-002：采用 Darwin 内核 `sysctl NET_RT_IFLIST2` 64 位计数替代 `getifaddrs` 32 位计数
* **状态**：已批准（2026-11-01）
* **决策与收益**：通过 `sysctl [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]` 读取 `struct if_data64` 原生 64 位计数并过滤环回与非活跃接口，彻底根除千兆/雷雳传输 4 GiB 溢出翻转，单次内存读取耗时 < 0.1ms。

### ADR-003：菜单栏矢量图元分离 Template 与 Chromatic 双图层
* **状态**：已批准（2026-11-01）
* **决策与收益**：保留原生浅/深壁纸自适应能力的同时，确保告警与活动状态色彩清晰可辨。

### ADR-004：按需采样架构与零轮询契约
* **状态**：已批准（2026-11-01）
* **决策与收益**：划分 `.idle` / `.backgroundTelemetry` / `.panelActive` 三级，闭屏瞬间全面冻结定时采集，将静默唤醒率压降至 <= 2 次/秒、后台空闲 CPU <= 0.05%。

### ADR-005：特权守护进程 (`TorusPowerHelper`) 与 SMAppService XPC v4 架构
* **状态**：已端到端落地（v4，2026-12-06；原于 2026-11-02 撤销旧空壳方案后重构实现）
* **决策与收益**：通过 `SMAppService.daemon(plistName: "com.torus.powerhelper.plist")` 注册可选守护进程（空闲 120s 自动退出），经 `SecCode` 验签仅放行 `com.torus.app`，真实支持 `pmset` 高/低功率与合盖防休眠（拔电自动撤销），以及经 `TorusHardwareBridge` 回读校验的 AppleSMC 充电上限（50%–95% + 2% 迟滞与临时充至 100%）。

### ADR-006：多胶囊自由排序、刘海屏守护、多源媒体桥接与常用片段持久化
* **状态**：已接受并落地（2026-12-06）
* **关键决策**：
  1. `OmniMenuBarCapsuleOrder` 维护含 `.primary` 在内的 14 项全序，`OmniNotchOverflowGuard` 依据 `auxiliaryTopRightArea` 在空间不足时末尾收敛并永不隐藏主图标；
  2. `OmniNowPlayingProvider` 聚合 Music/Spotify 原生脚本、网易云/QQ/汽水/酷狗窗口标题及 Chrome/Arc/Edge/Brave/Safari 网页媒体标签（绝不冷启动未运行应用）；
  3. `OmniClipboardSQLiteStore` 独立维护 `clipboard_snippets` 表并支持图片离线 Vision OCR 手动重识别（`forceReRunOCR`）。
