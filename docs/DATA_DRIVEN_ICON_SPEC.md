# Torus 数据驱动三合一图标设计规范 (Data-Driven Icon Spec)

本规范依据 `OmniStatusIconGeometry` 与 `OmniWidgetRenderer` 当前实现，定义 Torus 菜单栏多合一状态图标与 Dock 动态瓷贴（`renderDockIcon`）的统一几何系统、双图层渲染管线、颜色优先级链及判重缓存契约。

---

## 1. 核心设计哲学：双图层解耦架构 (Dual-Layer Separation)

macOS 菜单栏会根据墙纸亮度和 Space 焦点状态自动切换反色与失焦变暗效果。Torus 通过 [OmniWidgetRenderer.swift](Sources/TorusCore/Rendering/OmniWidgetRenderer.swift) 产出上下两层 `NSImage` 并交由 `OmniStatusItemController` 叠放渲染：

```text
+-------------------------------------------------------------------+
|                        NSStatusBarButton                          |
|  +-------------------------------------------------------------+  |
|  | [底层] Template Layer (isTemplate = true)                   |  |
|  | - 由 AppKit 根据浅色/深色菜单栏与屏幕激活态自动着色/反色   |  |
|  | - 绘制：外环 0.32 alpha 底轨、底部对称音量弧/4 圆点、      |  |
|  |         中心 slot（Wi-Fi 弧/SF Symbol/字符）、顶部插头/文本 |  |
|  +-------------------------------------------------------------+  |
|  | [顶层] Chromatic Layer (isTemplate = false, 可选)            |  |
|  | - 当 requiresChromaticOverlay == true 时叠加 CALayer        |  |
|  | - 绘制：防休眠琥珀金 / 低电量红 / 省电模式黄 / 充电青绿弧、  |  |
|  |         顶部高亮充电闪电，以及蓝牙音频高亮蓝音量指示        |  |
|  +-------------------------------------------------------------+  |
+-------------------------------------------------------------------+
```

---

## 2. 120×120 物理几何坐标系与尺度系统

所有坐标均定义在 `OmniStatusIconGeometry` 的 **120 × 120 逻辑物理坐标系** 上（渲染时通过 `s = bounds.width / 120.0` 并沿 Y 轴翻转 `ctx.scaleBy(x: s, y: -s)` 缩放至菜单栏渲染尺寸 `16~26pt` —— 设置侧及 `OmniStatusItemController` 对菜单栏图标直径显式限幅 `16...26pt` 避免撑高菜单栏，Dock 瓷贴保持 `128px` 高清画幅）：

- **画布尺寸**：`canvasWidth = 120.0`，`canvasHeight = 120.0`，圆心 `(60, 60)`。
- **对称 OmniRing 外环（电量 / 防休眠 / AirPods / CPU 负载）**：
  - 环心半径：`batteryRadius = 50.5`；基准细环线宽 `baseRingLineWidth = 7.6`（`.thin / .regular / .thick` 由 `OmniRingStrokeStyle` 按比例缩放）。
  - 环角起止：沿顺时针方向由 `145°` 跨越顶部 `270°` 至 `35°`（跨度 `250°`），左右以垂直中心轴 `x = 60` 严格镜像对称，默认保持顶部连续无缺口（`showsBatteryPercentageInTopGap = false`、`showsChargingBoltInTopGap = false`）；无缺口且处于充电态时于右上角 `(100, 18)` 呈现小型充电状态点。
  - 底部对称音量圆点与弧线：`volumeDotAnglesDegrees = [118.5, 99.5, 80.5, 61.5]`（`volumeDotRadius = 4.3`），底部弧线对称跨越 `123°~57°`；与顶环双端保持约 `26.5°` 均衡留白。
  - 顶部缺口弦宽（仅用户主动开启顶部数字或闪电时启用）：闪电模式 `batteryBoltTopGapWidth = 36.0`；数值或插头模式 `batteryValueTopGapWidth = 52.0`。
  - 外环来源与分体模式（`outerRingSource` / `slotMapping.outerRing`）：
    - `systemBattery` / `batteryOrAwakeCountdown` / `systemLoad` / `cpuLoad`：按单环绘制；其中 `.cpuLoad` 直接映射 `systemVitals.cpuUsagePercent`；电池类接通外接电源且电量达到 `fullRingThresholdPercent`（50~100%）时按满环 `1.0` 绘制，台式 Mac 无内置电池时按满环绘制。
    - `airPods`（分体双弧模式 `SplitOuterRing`）：左、右半环独立映射 `leftBudPercent` 与 `rightBudPercent`；任意一侧读数缺失保持对应弧槽为空，不使用充电盒电量替代。
  - **充电呼吸动画（默认关闭）**：`showsChargingAnimation` 默认为 `false`；开启后在充电且允许状态着色时以 `1.2s` 节拍驱动顶层 Chromatic 弧的温和透明度呼吸（`alpha ∈ [0.64, 1.0]`，不再采用刺眼闪烁 `.none` 跳变），且状态栏刷新传入 `skipDockUpdate = true` 避免触发 Dock 重绘。
- **底部音量 / 外接屏亮度指示（`baseIndicatorMetric`）**：
  - `.fourDots` 样式：在底部弧区内沿圆周分布 4 颗状态圆点，依据 `OmniWidgetRenderer.volumeDotCount`（0 / ≤25% / ≤50% / ≤75% / >75%）映射实心/暗轨点阶数；静音时显示斜杠警示。
  - `.bottomArc` 样式：在底部区间按归一化比例 `[0.0, 1.0]` 绘制线性进度弧。
  - 当蓝牙音频输出生效且启用 `usesBluetoothVolumeBlueTint` 时，指示器以声学蓝 `#0A84FF` 绘制至 Chromatic 层。

---

## 3. 中心槽位渲染规则与优先级链

中心槽位支持 **100% ~ 180%** 缩放倍率（分别由 `wifiIconScalePercent` 与 `bluetoothIconScalePercent` 控制），渲染分流如下：

1. **网络断连 / 非原生 Wi-Fi 符号分流**：
   - `centerSymbolName` 为 `"wifi.slash"`（断开或 Wi-Fi 关闭）、`"network"`（活跃以太网）或 `"personalhotspot"`（个人热点）时，按 `pointSize = 36`、`.semibold` 绘制至 Template 层（确保无网络态清晰可见，不出现中心空白）。
2. **原生 Wi-Fi 居中舒朗 3 弧矢量**：
   - `centerSymbolName == "wifi"` 时绘制左右严格对称的居中 Wi-Fi（外弧半径 `30.0`、内弧半径 `19.0`，张角 `225°~315°`，线宽 `wifiLineWidth = 6.8`，底部圆点位于 `(60, 69.5)`、`r = 4.3`）；
   - 若 Wi-Fi 已开启且非断连态但未能读取到 `rssi`（`rssi == nil`），3 级弧以 `0.28` 透明度统一弱显，提示信号强度未知。
3. **自适应优先级决策链（`centerFocal == .adaptiveNetworkOrAudioGlyph`）**：
   - 若 `prefersNetworkIssueOverBluetoothIcon == true` 且网络断连或 Wi-Fi 关闭，**网络异常提示优先于蓝牙耳机图标接管**；
   - 否则在开启 `usesBluetoothAudioIconTakeover` 且蓝牙耳机/AirPods 活跃输出音频时切换为蓝牙外设图标；
   - 否则按网络链路呈现以太网 / 个人热点 / Wi-Fi / 断连图标；当主来源缺失有效读数时，按 `fallbackCenterFocal` 降级（且当任一选中或备用中心槽位为 `.liveDownloadThroughput` 时自动开启后台 1s 网速采样）。
4. **外环语义着色优先级（仅当 `usesStatusBasedArcColor == true`）**：
   - 1. 防休眠已开启 -> `.awakeAmber` (`#FF9F0A`)
   - 2. 未插电且电量低于 `lowBatteryRedThresholdPercent`（5~40%） -> `.lowBatteryRed` (`#FF453A`)
   - 3. 系统低电量模式开启 -> `.lowPowerYellow` (`#FFD60A`)
   - 4. 正在充电 -> `.chargingGreen` (`#30D158`)
   - 关闭 `usesStatusBasedArcColor` 后强制回落 `.none`（纯单色模板风格）。

---

## 4. Dock 瓷贴缓存判重契约（`OmniDockRenderKey`）

128×128 Dock 图标由 `OmniWidgetRenderer.renderDockIcon` 绘制（支持 `.system` / `.light` / `.dark` / `.clear` 四种背景样式）。为避免每秒重绘引发 CoreAnimation 与 WindowServer 功耗上升，`OmniDockRenderKey` 的判等规则满足：
- **必须触发重绘的关键状态**：电池 5% 分桶、音量 5% 分桶与 4 阶音量点数、充/插电与低电量模式状态、内置电池存在性、防休眠开关、蓝牙输出状态、外设低电量警示、当前接口类型、Wi-Fi 开关与 0~3 级信号桶、AirPods 左右耳 5% 分桶、支持 DDC 的首个外接屏亮度 5% 分桶、`outerRing == .cpuLoad` 时的 CPU 利用率 5% 分桶（`cpuLoadBucket`），以及所有外观布局开关（`slotMapping` 含主/备用槽位、`outerRingSource`、`ringStrokeStyle`、`dockBackgroundStyle`、阈值、缩放比例等）。
- **明确剥离的高频字段**：`bytesInPerSec`、`awakeRemainingSeconds` 与 `chargingAnimationPhase` 永不参与 `OmniDockRenderKey` 判重。

---

## 5. 可选多胶囊状态栏扩展 (Multi-Capsule Extension)

`OmniStatusItemController` 默认仅渲染主状态胶囊；用户可在控制台或设置窗口按需开启第 2、3 枚附属胶囊（均复用 `120×120` 几何坐标系及 `makeFlippedCanvasImage` 双图层分离管线）：

1. **2 号胶囊：设备性能与存储（`renderVitalsCapsuleLayers`）**
   - **左键动作**：直接展开主控制台并跳转到 `.systemVitalsDetails` 性能与传感器详情页。
   - **外环**：映射 `systemVitals.cpuUsagePercent`；开启 `usesStatusBasedArcColor` 时按负载/压力三级着色（CPU ≥ 80% 或内核压力 `.critical` -> `.systemRed`；CPU ≥ 55% 或 `.warning` -> `.systemOrange`；其余 -> `.systemTeal`），关闭后回落单色模板弧。
   - **中心槽位**：优先显示 `primaryTemperatureCelsius`（`"<度>°"`，例如 `54°`），传感器缺失则显示 `cpuUsagePercent`（`"42%"`），不受支持时显示 `"--"`。
   - **底部弧**：映射根目录已用空间比 `diskUsedFraction`；启用状态着色且磁盘已用 ≥ 85% 时切换为 `.systemRed` 警示弧。
2. **3 号胶囊：会议麦克风与专注守护（`renderFocusMicCapsuleLayers`）**
   - **左键动作**：一键切换当前音频输入静音状态（并保持主面板可从右键或主胶囊打开）。
   - **外环**：反映防休眠激活态与倒计时剩余比例；开启 `usesStatusBasedArcColor` 且防休眠激活时以 `.systemOrange` 绘制至 Chromatic 层。
   - **中心槽位**：输入未静音时在 Template 层绘制 `mic.fill`；输入已静音（`isInputMuted == true`）时改用 CGContext `clip(to:mask:)` 将单色 `mic.slash.fill` 在 Chromatic 层精确着色为 `.systemRed`，避免黑底或反色异常。
   - **底部弧**：映射实时麦克风输入增益 `inputVolume`（静音时不填充活动弧）。

> 可通过浏览器打开 [icon-demo.html](docs/icon-demo.html) 交互预览上述三枚胶囊在不同负载与配色下的渲染效果。
