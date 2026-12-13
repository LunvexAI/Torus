> **語言**: [English](../DATA_DRIVEN_ICON_SPEC.md) · [简体中文](../zh-Hans/DATA_DRIVEN_ICON_SPEC.md) · **繁體中文** · [日本語](../ja/DATA_DRIVEN_ICON_SPEC.md) · [한국어](../ko/DATA_DRIVEN_ICON_SPEC.md)

# Torus 資料驅動圖示設計規範 (Data-Driven Icon Spec)

本規範對應 [OmniWidgetRenderer.swift](../../Sources/TorusCore/Rendering/OmniWidgetRenderer.swift) 與 `OmniWidgetRenderer+PrimaryStyles.swift`，定義 `120×120` 座標系、雙圖層渲染管線、3 套主圖示、語意色彩優先權與 Dock 快取契約。

---

## 1. 雙圖層解耦管線

- **底層 (`Template Layer`, `isTemplate = true`)**：交由 AppKit 隨選單列明暗與聚焦狀態自動反色，繪製 `0.32 alpha` 底軌、底部 4 圓點或弧線、中心符號與插頭。
- **頂層 (`Chromatic Layer`, `isTemplate = false`)**：僅於需要語意色彩時疊加，繪製防休眠琥珀金 (`#FF9F0A`)、低電量紅 (`#FF453A`)、低耗電黃 (`#FFD60A`)、充電綠 (`#30D158`)、頂部充電閃電與藍牙聲學藍 (`#0A84FF`)。

---

## 2. 三套四向對稱主圖示與渲染尺寸

統一繪製於圓心 `(60, 60)` 的 `120 × 120` 畫布（選單列縮放 `16~26pt`，Dock 維持 `128px`）：
1. **`prismCapsule` — 雙豁口方環 (1:1，預設)**：嚴格左右鏡像五段圓角方括號（`left = 9, right = 111, top = 12, bottom = 108, cornerRadius = 14.5, halfGap = 28`），搭配頂部閃電／插頭與底部 4 顆音量圓點。
2. **`splitTorus` — 雙弧環樞**：對稱左右雙弧（`r = 48`）搭配極簡中心狀態點。
3. **`classicRing` — 經典三合一微環**：`145°..395°` 順時針外環（`r = 50.5`）搭配底部 `[118.5°, 99.5°, 80.5°, 61.5°]` 四顆圓點或底部弧線。

---

## 3. Dock 瓷貼與 13 類按需膠囊

- Dock 支援 **品牌藍底 (`.brand`) / 跟隨系統 (`.system`) / 深色背景 (`.dark`) / 淺色背景 (`.light`)** 4 種背景樣式；`OmniDockRenderKey` 排除高頻秒級變動欄位。
- 13 類可選膠囊（`nowPlaying`、`clipboard`、`cpu`、`gpu`、`memory`、`network`、`temperature`、`fps`、`disk`、`power`、`focusMic`、`vitals`、`plugin`）共用 `120×120` 座標與雙圖層管線。
