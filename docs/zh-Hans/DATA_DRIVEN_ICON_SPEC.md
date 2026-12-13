> **语言**: [English](../DATA_DRIVEN_ICON_SPEC.md) · **简体中文** · [繁體中文](../zh-Hant/DATA_DRIVEN_ICON_SPEC.md) · [日本語](../ja/DATA_DRIVEN_ICON_SPEC.md) · [한국어](../ko/DATA_DRIVEN_ICON_SPEC.md)

# Torus 数据驱动图标设计规范 (Data-Driven Icon Spec)

本规范依据 [OmniWidgetRenderer.swift](../../Sources/TorusCore/Rendering/OmniWidgetRenderer.swift) 与 `OmniWidgetRenderer+PrimaryStyles.swift` 当前实现，定义 Torus 菜单栏图标与 Dock 动态瓷贴的统一 `120×120` 几何坐标系、双图层渲染管线、三套对称主图标、颜色优先级及缓存契约。

---

## 1. 双图层解耦渲染管线 (Dual-Layer Separation)

```text
+-------------------------------------------------------------------+
|                        NSStatusBarButton                          |
|  +-------------------------------------------------------------+  |
|  | [底层] Template Layer (isTemplate = true)                   |  |
|  | - 由 AppKit 根据浅色/深色菜单栏与屏幕激活态自动着色/反色   |  |
|  | - 绘制：0.32 alpha 外环底轨、底部 4 圆点/弧、中心槽位、插头 |  |
|  +-------------------------------------------------------------+  |
|  | [顶层] Chromatic Layer (isTemplate = false, 可选)            |  |
|  | - 当 requiresChromaticOverlay == true 时叠加 CALayer        |  |
|  | - 绘制：防休眠琥珀金 / 低电量红 / 省电黄 / 充电绿弧、顶部   |  |
|  |         高亮充电闪电与蓝牙音频高亮蓝音量指示                |  |
|  +-------------------------------------------------------------+  |
+-------------------------------------------------------------------+
```

---

## 2. `120×120` 坐标系与 3 套四向对称主图标样式

所有几何均定义在圆心为 `(60, 60)` 的 `120 × 120` 逻辑画布上（菜单栏按 `16~26pt` 等比缩放，Dock 瓷贴保持 `128px` 高清）：

1. **`prismCapsule` — 双豁口方环 (1:1，默认)**：左右五段严格镜像对称圆角方括号（`left = 9, right = 111, top = 12, bottom = 108, cornerRadius = 14.5, halfGap = 28`），上下呼吸豁口居中对齐顶部充电闪电/插头与底部 4 颗音量圆点。
2. **`splitTorus` — 双弧环枢**：左右对称双弧（`r = 48`，`180° ± 52°p` 与 `0° ± 52°v`）包裹极简枢轴中心点。
3. **`classicRing` — 经典三合一微环**：沿顺时针方向由 `145°` 跨越顶部至 `35°`（`r = 50.5`，基准线宽 `7.6`），搭配底部 `[118.5°, 99.5°, 80.5°, 61.5°]` 4 颗音量圆点或弧线。
- **外环来源 (`outerRingSource`)**：支持系统电池、防休眠倒计时、CPU/系统负载及 AirPods 左/右耳分体双弧（单耳缺失不以充电盒替补）。
- **充电呼吸动画（默认关闭）**：开启后以 `1.2s` 节拍温和调制 Chromatic 层透明度（`[0.64, 1.0]`），且传入 `skipDockUpdate = true` 避免触发 Dock 频繁重绘。

---

## 3. 中心槽位决策与外环色彩优先级

1. **断连与非 Wi-Fi 符号**：`wifi.slash`、以太网 `network` 与个人热点 `personalhotspot` 绘制于 Template 层确保清晰可见；Wi-Fi 开启但无 RSSI 时以 `0.28` 透明度弱显。
2. **网络异常 vs 蓝牙接管**：`prefersNetworkIssueOverBluetoothIcon == true` 且网络中断时优先显示断网提示，否则按蓝牙接管策略显示耳机徽标，无读数时回落 `fallbackCenterFocal`。
3. **外环语义着色优先级（开启 `usesStatusBasedArcColor` 时）**：
   1. 防休眠开启 -> `.awakeAmber` (`#FF9F0A`)
   2. 未插电低电量 -> `.lowBatteryRed` (`#FF453A`)
   3. 低电量模式 -> `.lowPowerYellow` (`#FFD60A`)
   4. 正在充电 -> `.chargingGreen` (`#30D158`)

---

## 4. Dock 瓷贴缓存 (`OmniDockRenderKey`) 与 13 类可选胶囊

- Dock 支持 **品牌蓝底 (`.brand`) / 跟随系统 (`.system`) / 深色背景 (`.dark`) / 浅色背景 (`.light`)** 4 档背景；缓存键覆盖 5% 电量/音量/AirPods/DDC/CPU 桶与样式外观，严禁纳入 `bytesInPerSec`、`awakeRemainingSeconds`、`chargingAnimationPhase`。
- 全部 13 类可选胶囊（`nowPlaying`、`clipboard`、`cpu`、`gpu`、`memory`、`network`、`temperature`、`fps`、`disk`、`power`、`focusMic`、`vitals`、`plugin`）均复用同一 `120×120` 坐标与双图层管线，并可在 **设置 → 菜单栏与图标 → 多胶囊** 中拖拽排序。
