> **Language**: **English** · [简体中文](zh-Hans/DATA_DRIVEN_ICON_SPEC.md) · [繁體中文](zh-Hant/DATA_DRIVEN_ICON_SPEC.md) · [日本語](ja/DATA_DRIVEN_ICON_SPEC.md) · [한국어](ko/DATA_DRIVEN_ICON_SPEC.md)

# Torus Data-Driven Icon Design Specification

This specification documents the unified `120×120` geometry coordinate system, dual-layer rendering pipeline, primary icon styles, semantic color priority chain, and Dock cache contract implemented in [OmniWidgetRenderer.swift](../Sources/TorusCore/Rendering/OmniWidgetRenderer.swift) and `OmniWidgetRenderer+PrimaryStyles.swift`.

---

## 1. Dual-Layer Separation Architecture

Because macOS automatically tints and inverts menu bar items based on desktop wallpaper brightness and Space focus, Torus generates two stacked `NSImage` layers inside `OmniStatusItemController`:

```text
+-------------------------------------------------------------------+
|                        NSStatusBarButton                          |
|  +-------------------------------------------------------------+  |
|  | [Base] Template Layer (isTemplate = true)                   |  |
|  | - Automatically tinted/inverted by AppKit for light/dark    |  |
|  | - Draws: 0.32 alpha outer track, bottom 4 dots / arc,       |  |
|  |          center slot (Wi-Fi arcs/SF Symbol/text), top gap   |  |
|  +-------------------------------------------------------------+  |
|  | [Overlay] Chromatic Layer (isTemplate = false, optional)    |  |
|  | - Composited on CALayer when requiresChromaticOverlay==true |  |
|  | - Draws: Awake Amber / Low-Battery Red / Low-Power Yellow / |  |
|  |          Charging Green arcs, top-gap bolt & Bluetooth blue |  |
|  +-------------------------------------------------------------+  |
+-------------------------------------------------------------------+
```

---

## 2. `120×120` Physical Coordinate System & 3 Primary Icon Styles

All primitives are authored on a `120 × 120` logical canvas centered at `(60, 60)` (`ctx.scaleBy(x: s, y: -s)` down to `16–26pt` in the menu bar and `128px` for Dock tiles):

- **Three Symmetric Primary Styles (`OmniPrimaryIconStyle`)**:
  1. **`prismCapsule` — Open Squircle (1:1, Default)**: Left and right five-segment mirrored rounded-square brackets (`left = 9, right = 111, top = 12, bottom = 108, cornerRadius = 14.5, halfGap = 28`) with balanced top/bottom breathing notches, top charging bolt or power plug, crisp center Wi-Fi/symbol, and 4 bottom volume dots.
  2. **`splitTorus` — Split Torus**: Symmetrical left and right half-arcs (`r = 48`, centered at `180° ± 52°p` and `0° ± 52°v`) surrounding a minimal pivot status dot/glyph.
  3. **`classicRing` — Classic 3-in-1 Ring**: Legacy circular outer ring (`145°..395°` clockwise across the top, `r = 50.5`, base width `7.6`), 4 circular bottom volume dots at `[118.5°, 99.5°, 80.5°, 61.5°]` (`r = 4.3`), and optional bottom linear arc.
- **Outer Ring Sources (`outerRingSource`)**:
  - `systemBattery` / `batteryOrAwakeCountdown` / `systemLoad` / `cpuLoad`: Single-ring progress (filling to `1.0` when plugged in at or above `fullRingThresholdPercent`, or full on battery-less desktop Macs).
  - `airPods` (`SplitOuterRing`): Left and right halves independently map `leftBudPercent` and `rightBudPercent`; a missing earbud remains empty and is never substituted by the charging case.
- **Charging Breathing Animation (Off by Default)**: When `showsChargingAnimation` is enabled while charging with status coloring active, updates gently modulate Chromatic alpha (`[0.64, 1.0]` at `1.2s` cadence) with `skipDockUpdate = true`.

---

## 3. Center Focal Routing & Semantic Priority

1. **Network Disconnected / Non-Wi-Fi Symbols**: `"wifi.slash"`, `"network"` (Ethernet), and `"personalhotspot"` render cleanly in the Template layer so disconnected states never appear blank.
2. **Centered Symmetric Wi-Fi Glyphs**: Drawn natively on the `120×120` grid with `0.28` alpha dimming when Wi-Fi is active without a valid RSSI reading.
3. **Adaptive Network vs. Bluetooth Priority**:
   - When `prefersNetworkIssueOverBluetoothIcon == true` and the network is down, network alerts take precedence over Bluetooth headset takeover;
   - Otherwise, active Bluetooth audio takeover displays the peripheral glyph;
   - When the primary slot lacks a live value, it falls back cleanly to `fallbackCenterFocal`.
4. **Outer Ring Color Priority (`usesStatusBasedArcColor == true`)**:
   1. Keep Awake active -> `.awakeAmber` (`#FF9F0A`)
   2. Unplugged below `lowBatteryRedThresholdPercent` (`5–40%`) -> `.lowBatteryRed` (`#FF453A`)
   3. macOS Low Power Mode active -> `.lowPowerYellow` (`#FFD60A`)
   4. Charging -> `.chargingGreen` (`#30D158`)
   - Disabling `usesStatusBasedArcColor` reverts cleanly to monochrome Template styling.

---

## 4. Dock Tile Cache Contract (`OmniDockRenderKey`)

Dock tiles render at `128×128` across 4 selectable backdrops (**Brand Blue Polar Radar `.brand`**, **Follow System `.system`**, **Dark `.dark`**, and **Light `.light`**). To protect WindowServer from redundant IPC redraws:
- **Included Keys**: 5% buckets for battery, volume, AirPods L/R, DDC brightness, CPU load (when mapped), power/awake/Bluetooth/Wi-Fi discrete states, primary icon style, accent theme, and layout thresholds.
- **Excluded High-Frequency Keys**: `bytesInPerSec`, `awakeRemainingSeconds`, and `chargingAnimationPhase` are strictly excluded from `OmniDockRenderKey`.

---

## 5. Optional Multi-Capsule Strip

Beyond `.primary`, `OmniStatusItemController` supports up to 13 optional capsules (`nowPlaying`, `clipboard`, `cpu`, `gpu`, `memory`, `network`, `temperature`, `fps`, `disk`, `power`, `focusMic`, `vitals`, `plugin`), all sharing the unified `120×120` flipped-canvas dual-layer renderer and drag-reorderable capsule list in **Settings -> Menu Bar & Icons -> Capsules**.
