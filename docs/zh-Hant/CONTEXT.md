> **語言**: [English](../CONTEXT.md) · [简体中文](../zh-Hans/CONTEXT.md) · **繁體中文** · [日本語](../ja/CONTEXT.md) · [한국어](../ko/CONTEXT.md)

# Torus 領域模型詞典與架構決策記錄 (CONTEXT.md)

* **基準版本**：v1.0.0 Release Baseline
* **命名空間**：`Omni*`

---

## 1. 核心領域模型

* **`OmniSceneState`**：全局不可變純值狀態快照（`Sendable`、`Hashable`、`Equatable`），作為所有 UI 與圖示渲染的單一事實來源。
* **`OmniSlotMapping`**：將硬體指標宣告式對映至 `Slot 1 (外環)`、`Slot 2 (中心焦點)` 與 `Slot 3 (底部指示)`。
* **`OmniDemandCoordinator` & `OmniDemandToken`**：以引用計數控管採樣級別（`.idle` / `.backgroundTelemetry` / `.panelActive`），保證閉屏零輪詢。
* **`OmniAnchoredPanel`**：自研無邊框非啟用 `NSPanel`，緊貼選單列圖示下方。
* **`OmniDockRenderKey`**：剝離高頻相位欄位的 Dock 瓷貼離散快取鍵。
* **Template / Chromatic 雙圖層分離**：底層自動適配淺／深色壁紙，頂層保留充電綠、低電紅、防休眠琥珀金與藍牙藍語意色彩。

---

## 2. 架構決策記錄 (ADRs)

* **ADR-001**：以 `OmniAnchoredPanel` 取代系統 `NSPopover`，消除三角形箭頭與全螢幕裁切延遲，開啟延遲壓低至 35ms 以內。
* **ADR-002**：以 Darwin `sysctl NET_RT_IFLIST2`（`struct if_data64`）64 位元計數取代 `getifaddrs` 32 位元計數，根除 4 GiB 溢位反轉。
* **ADR-003**：菜單列圖示嚴格分離 Template 底座與 Chromatic 語意疊層。
* **ADR-004**：按需採樣與熄屏零輪詢不變量，將背景閒置喚醒率壓降至每秒 <= 2 次、CPU <= 0.05%。
* **ADR-005（XPC v4 已實作）**：可選 `TorusPowerHelper`（`SMAppService.daemon`，閒置 120 秒退出）經 `SecCode` 驗簽放行 `com.torus.app`，支援 `pmset` 功率模式、外接供電合蓋防休眠（拔電自動解除）與經 `TorusHardwareBridge` 回讀校驗的 AppleSMC 充電上限（50%–95%）。
* **ADR-006（已落地）**：14 槽位自由排序與瀏海自動收起（`OmniNotchOverflowGuard`）、多來源桌面與瀏覽器網頁「正在播放」同步，以及獨立持久化 `clipboard_snippets` 與手動重新執行離線 Vision OCR。
