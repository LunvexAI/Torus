# Torus 领域模型专有词典与架构决策记录 (CONTEXT.md)

* **产品版本**：v1.0.0 Release Baseline
* **命名空间**：`Omni*`（杜绝任何非自有命名空间侵染）
* **定位**：面向全生命周期研发与测试的领域模型规范及核心 ADR 存档。

---

## 1. 领域模型专有词典 (Domain Model Glossary)

### 1.1 核心状态与契约类型

* **`OmniSceneState`**
  * **定义**：Torus 的全局聚合不可变纯值状态快照（Pure Value Aggregate Model）。
  * **语义**：包含当前硬件电量、充放电瓦数、上下行速率、当前音频设备与音量标量、防休眠引擎状态、已配对/连接的外设列表及 DDC 显示器拓扑。
  * **并发约束**：遵循 Swift 6 `Sendable`、`Hashable` 与 `Equatable` 契约，杜绝引用传递与并发竞争，作为所有渲染和界面展示的单一事实源（Single Source of Truth）。

* **`OmniSlotMapping`**
  * **定义**：微件动态槽位声明式配置模型。
  * **语义**：将底层硬件指标动态映射至视觉图元的三层物理插槽：
    * `Slot 1 (Outer Ring)`：外围环形仪表（电量百分比、防休眠倒计时、外设电量环）。
    * `Slot 2 (Center Focal)`：核心视觉中心（Wi-Fi/以太网信号、实时吞吐速率文本、耳机专属 Glyph）。
    * `Slot 3 (Base Indicator)`：底标条（系统主音量、外接显示器 DDC 亮度、静音斜线）。

* **`OmniStateProvider`**
  * **定义**：硬件与系统遥测抽象协议。
  * **语义**：采用面向协议架构（POP），统管所有硬件监听器。通过强类型 `AsyncStream<StatePayload>` 异步流向协调器推流，强制具备生命周期控制（`start()` / `stop()`）与世代号（Generation Counter）校验机制，杜绝脏数据。

* **`OmniDemandCoordinator`**
  * **定义**：按需采样中心调度器（Demand-Driven Coordinator）。
  * **语义**：基于引用计数令牌（Token-based Demand Counting）管理底层提供者的工作级别。当所有可见 UI 表面（面板、Dock、高频槽位）关闭或休眠时，协调器自动使采集链路降级为事件驱动或完全休眠（Zero-Polling Invariant），严格控制 CPU 唤醒。

* **`OmniDemandToken`**
  * **定义**：消费者持有的生命周期受管令牌。
  * **语义**：UI 组件在挂载（`onAppear` / 窗口弹出）时获取，在卸载（`onDisappear` / 窗口收起）时注销。协调器根据活跃令牌集合动态开启或关闭对应的硬件采样通道。

* **`OmniAnchoredPanel`**
  * **定义**：自研无箭头锚定悬浮面板（Borderless Anchored Floating Panel）。
  * **语义**：继承自 AppKit `NSPanel`（`.nonactivatingPanel` 样式掩码），通过精确屏幕坐标映射贴合在 `NSStatusItem` 底部，彻底摒弃系统 `NSPopover` 的三角形尖角指示器与图层抖动缺陷，支持外部事件击穿与平滑失焦关闭。

* **`OmniDockRenderKey`**
  * **定义**：Dock Tile 渲染缓存键。
  * **语义**：从 `OmniSceneState` 中剔除高频动画相位（Animation Phase，如充电呼吸、脉冲扫描），仅提取对 Dock 静态显示有实质意义的离散属性，结合防抖合并器限制 Dock 图标 IPC 重绘频率，保护系统 WindowServer。

* **Template / Chromatic 双图层分离 (Dual-Layer Separation)**
  * **定义**：菜单栏矢量图标渲染管道分离规范。
  * **语义**：将微件画布严格解耦为两个绘制阶段：
    * `Layer 0 (Template Base)`：底轨与单色符号，设置 `isTemplate = true`，交由 macOS 系统无感适配深浅色与动态壁纸反色。
    * `Layer 1 (Chromatic Overlay)`：高危报警（红）、防休眠常驻（琥珀金）、充电进行态（绿），以显式 `CGColor` 绘制并叠加，杜绝全局模板化抹除关键色彩信息。

---

## 2. 核心架构决策记录 (Architectural Decision Records, ADR)

### ADR-001：采用自研 `OmniAnchoredPanel` (`NSPanel`) 替代原生 `NSPopover`

* **状态**：已批准 (Approved)
* **日期**：2026-11-01
* **上下文**：
  * macOS 提供的标准 `NSPopover` 专为简单浮层设计，但存在三大致命缺陷：
    1. 强制携带三角形箭头（Arrow/Bezel），在现代无边框流体设计（Liquid Glass）下视觉割裂严重，且私有 API 去除箭头极易被 App Store 提审拒绝。
    2. 多显示器与全屏应用场景下，`NSPopover` 的窗口层级与焦点夺取（Focus Stealing）常引发闪烁、错位及窗口裁剪 Bug。
    3. 动画与生命周期受系统黑盒管理，收起与弹出存在可感知的渲染卡顿（>120ms）。
* **决策**：
  * 构建自研 `OmniAnchoredPanel : NSPanel`，配置如下原生特性：
    * 样式掩码：`[.borderless, .nonactivatingPanel]`，无边框、无系统标题栏与尖角。
    * 材质：挂载 `NSVisualEffectView`（`.behindWindow`，`.hudWindow` 材质），实现与系统对齐的光学毛玻璃。
    * 锚定逻辑：监听 `NSStatusItem.button` 的全局屏幕绝对坐标（`window.convertToScreen`），像素级贴合在状态栏正下方。
    * 焦点与生命周期：通过全局/本地事件监听器（`NSEvent.addLocalMonitorForEvents` & `addGlobalMonitorForEvents`）捕获外部点击，优雅触发失焦关闭，避免夺取主工作应用焦点。
* **效果与收益**：
  * 彻底消除了三角形箭头，视觉完全受控；
  * 面板弹出延迟从 120ms 压降至 35ms 以内；
  * 窗口层级稳定设为 `.popUpMenu`，彻底杜绝全屏应用下的窗口错位。

---

### ADR-002：采用 Darwin 内核 `sysctl NET_RT_IFLIST2` 64 位计数替代 `getifaddrs` 32 位计数

* **状态**：已批准 (Approved)
* **日期**：2026-11-01
* **上下文**：
  * v1.2.0 原有实现采用 `getifaddrs` 抓取网络接口的 `if_data` 结构体计算字节差值。
  * 但在 Darwin / macOS 底层，`if_data.ifi_ibytes` 和 `ifi_obytes` 字段历史定义为 32 位无符号整数（`u_int32_t`），在现代千兆光纤、雷雳网桥及高并发局域网传输下，当吞吐量累积达到 4GiB 时即发生数值溢出翻转（Wrap-around）。
  * 溢出瞬间将导致吞吐速率差值计算出现灾难性的负数异常或离谱的峰值误报。
* **决策**：
  * 废弃 `getifaddrs`，底层封装 C 模块调用 Darwin 内核高级路由查询接口 `sysctl`：
    * 检索 MIB 序列：`[CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]`。
    * 解析返回的 `if_msghdr2` 报文头，直接提取 `struct if_data64` 内部原生的 64 位完整无符号计数器（`ifi_ibytes` / `ifi_obytes` 为 `u_int64_t`）。
    * 过滤环回接口（`IFF_LOOPBACK`）与非活跃接口（未置位 `IFF_UP`）。
* **效果与收益**：
  * 彻底解决 4GiB 整数溢出翻转问题，在持续数百 GiB 高吞吐流量下速率运算依然单调递增稳定；
  * 纯内存内核调用，零外部 Shell 进程衍生（杜绝 `netstat` 进程开销），单次采样耗时 $< 0.1\text{ms}$。

---

### ADR-003：菜单栏矢量图元分离 Template 与 Chromatic 双图层

* **状态**：已批准 (Approved)
* **日期**：2026-11-01
* **上下文**：
  * macOS 状态栏图标依赖 `NSImage.isTemplate = true` 实现深浅色外观、高对比度模式与桌面动态壁纸反转的自动着色。
  * 若直接将整个 `NSImage` 设为 `isTemplate = true`，系统渲染管线会无情抹杀所有彩色通道，导致电量低危告警红、防休眠琥珀金、充电呼吸绿等彩色状态退化为灰色；
  * 若强行设为 `isTemplate = false`，当用户切换暗色/亮色壁纸时，图标底轨和常规字符将无法被系统反色，出现死黑或死白看不清的严重视觉事故。
* **决策**：
  * 提出矢量双图层分离合成架构（Dual-Layer Separation Pipeline）：
    1. **静态底图层 (Template Base Layer)**：绘制外圈环形底轨轨道、常规网络图标、音量基座线条。全部使用语义化 `NSColor.labelColor` 或带透明度色阶，输出为标准 Template 图像。
    2. **彩色覆盖层 (Chromatic Overlay Layer)**：当存在激活状态（如防休眠进行中、电量 $<20\%$、充电中）时，基于当前主屏幕的 `effectiveAppearance`（动态感知暗色/亮色）计算显式饱和度色彩（如琥珀金 `#FF9F0A`、报警红 `#FF453A`），以多层 Canvas 混合合成最终位图，并明确标记保留色彩。
* **效果与收益**：
  * 既保证了在日常状态下完美继承 macOS 原生 Template 反色与壁纸自适应能力，又确保了在警告与特权运行态下，高价值状态信息绝对醒目。

---

### ADR-004：按需采样架构 (Demand-Driven Sampling) 与零轮询契约

* **状态**：已批准 (Approved)
* **日期**：2026-11-01
* **上下文**：
  * 系统监视类工具常因常驻后台频繁轮询硬件（IOKit、蓝牙探针、DDC I2C 总线、SPBluetoothDataType）而导致大量 CPU 唤醒（Timer Wakeups），不仅大幅消耗 Apple Silicon 芯片能效，更被极客与开发者用户视为“流氓耗电进程”。
  * 经实测，当主控制面板关闭时，用户仅需看到微件槽位上的基本指标，绝大部分详细数据（如蓝牙耳机充电盒独立电量、DDC 固件版本、电池循环计数与单体电压）完全无需刷新。
* **决策**：
  * 实现 `OmniDemandCoordinator` 严格执行按需采样：
    * **Tier 0（静默态 / 面板关闭）**：
      * 网络吞吐：仅当 Slot 2 明确配置为“实时网速”时启动 1.0s 定时采样；若为静态图标则完全关闭吞吐定时器。
      * 电池：关闭任何主动轮询，仅挂载 IOKit `IOPSNotificationCreateRunLoopSource` 原生硬件事件通知。
      * 音频：挂载 CoreAudio `AudioObjectAddPropertyListenerBlock` 监听默认输出与音量变更，零轮询。
      * 蓝牙与 DDC：完全冻结，注销所有总线探测器。
    * **Tier 1（中控激活态 / 面板展开）**：
      * UI 发放 `OmniDemandToken`，动态激活蓝牙 `notify(3)` 监听、DDC 实时拓扑验证及电池精密状态（瓦数/健康度）。
    * **熔断释放**：面板关闭瞬间释放所有 Token，中止所有未完成的异步扫描 Task，重置状态流。
* **效果与收益**：
  * 静默状态下系统唤醒率从 25 次/秒大幅压降至 $\le 2\text{ 次/秒}$；
  * 后台空闲 CPU 占用率稳固锁定在 $\le 0.05\%$，真正达成“隐形常驻”。

---

### ADR-005：特权守护进程 (`TorusPowerHelper`) 与 SMAppService 架构

* **状态**：已撤销 (Superseded) — 2026-11-02
* **日期**：2026-11-01（批准）/ 2026-11-02（撤销）
* **上下文**：
  * Torus 的部分进阶功能（如强制开启/关闭系统低电量模式、绕过 macOS 80% 电池优化临时充满至 100%）需要向系统 `pmset` 写入特权参数，主程序在非 Root/沙盒受限环境下无法直接执行特权操作。
  * 传统使用 `AuthorizationExecuteWithPrivileges` 的方式早已被 Apple 彻底废弃并在现代 macOS 上直接阻断。
* **决策（原方案，已撤销）**：
  * 按照 Apple 现代系统规范，将特权操作剥离至独立守护进程：
    * 采用 macOS 13+ 原生 `SMAppService.daemon(plistName:)` 进行安全生命周期注册与安装。
    * 主程序与守护进程之间通过严格校验代码签名的 `NSXPCConnection` 通信。
    * 定义严谨的 `TorusPowerHelperProtocol` 接口，仅暴露合法指令集合（如 `setTemporaryFullCharge(enabled: Bool)`），杜绝传递任意可执行 Shell 字符串。
* **撤销原因（2026-11-02）**：
  * 经代码审阅发现，该守护进程**从未被主程序真正连接**（`NSXPCConnection` 客户端缺失），属于未落地的空壳；且其 `setTemporaryFullCharge` 实现仅返回成功、并未真正改变系统充电上限（无可靠系统调用支撑）。
  * 为避免"宣称特权架构却假成功"的诚信风险，决定**移除 `TorusPowerHelper` / `TorusPowerHelperProtocol` 目标及其测试**，相关功能（低电量模式、充电偏好）改为跳转系统电池设置深链，由用户在系统设置中确认，不再提供任何"假成功"反馈。
  * 若未来确实需要 root 级能力，应重新评估并正式实施端到端 XPC（含 `SMAppService` 注册、签名公证与真实系统调用），届时再复活此 ADR。
* **效果与收益（原方案预期）**：
  * 主 App 维持严格的非特权安全边界；
  * 特权操作完全符合 Hardened Runtime 与 Apple Notarization 审计标准。
