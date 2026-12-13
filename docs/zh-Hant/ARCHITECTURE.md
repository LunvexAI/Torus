> **語言**: [English](../ARCHITECTURE.md) · [简体中文](../zh-Hans/ARCHITECTURE.md) · **繁體中文** · [日本語](../ja/ARCHITECTURE.md) · [한국어](../ko/ARCHITECTURE.md)

# Torus 系統架構與深模組設計 (ARCHITECTURE.md)

> 文件定位：**現行程式碼狀態的單一事實來源（Single Source of Truth）**。歷史架構決策請見 [CONTEXT.md](CONTEXT.md)。

---

## 1. 模組邊界與 SwiftPM 分層架構

Torus 採用 **嚴格單向分層架構**（禁止任何反向依賴）：

```text
Torus (AppKit / SwiftUI 主程式：8 頻道設定、Bento 駕駛艙、剪貼簿浮窗、Sparkle 2 更新器、AppIntents)
  └── 單向依賴 ──> TorusCore (Swift 6 嚴格併發領域層：Providers、OmniDemandCoordinator、Models、OmniWidgetRenderer)
                     └── 單向依賴 ──> TorusHardwareBridge (C/IOKit/Mach 硬體橋) & TorusPowerHelperProtocol / TorusPowerHelper (XPC v4)
```

---

## 2. 核心資料流

```mermaid
flowchart LR
    HW["底層硬體與系統 API\n(Mach / IOKit / AppleSMC / IOHID / sysctl / CoreAudio / IOAVService / CGDisplay)"]
    C["TorusHardwareBridge (C)"]
    P["TorusCore Providers & I/O Gates"]
    D["OmniDemandCoordinator + OmniCoalescer (150ms)\n(.idle / .backgroundTelemetry / .panelActive)"]
    S["MainActor Scene State (OmniSceneState)"]
    R["OmniWidgetRenderer (Dual-Layer NSImage / Dock Tile)"]
    UI["NSStatusItem (1~14 膠囊) + OmniAnchoredPanel + 8 頻道設定視窗"]

    HW --> C --> P
    HW --> P
    P --> D --> S
    S --> R --> UI
    UI -- 使用者操作 / DDC 回讀與 Gamma 回退 --> P
```

---

## 3. Swift 6 嚴格併發、事件驅動與按需調度 (ADR-004)

- **`@MainActor` 與背景 `actor` 隔離**：所有耗時系統呼叫透過 `OmniHardwareIOGate` 序列化排程與逾時隔離，外部行程一律由 `OmniBoundedProcessRunner` 控制管線排空與強制終止，絕不阻塞主執行緒。
- **事件驅動 + 150ms 摺疊 (`OmniCoalescer`)**：電源插拔透過 `IOPSNotificationCreateRunLoopSource` 即時推播，顯示器熱插拔透過 `CGDisplayRegisterReconfigurationCallback` 防抖重探，網路變更透過 `NWPathMonitor` 摺疊通知。
- **熄屏零輪詢**：收到 `screensDidSleepNotification` 後立即切換為 `.idle`，停止效能定時器與 JSON 外掛輪詢，並在系統喚醒時單次重新整理；`OmniSystemVitalsProvider` 保留 5 分鐘最近快照消除面板冷開啟空白。

---

## 4. 多外接螢幕 DDC/CI 與雙圖層液態玻璃系統

- **身分精準比對**：`OmniHardwareBridge_DDC.c` 依 `VendorNumber`、`ModelNumber`、`SerialNumber` 比對 `IOAVService` 並跳過內建面板；寫入亮度 (`VCP 0x10`) 與音量 (`VCP 0x62`) 後強制回讀驗證，不支援硬體調光的螢幕可啟用軟體 Gamma 降暗（最低安全限幅 `0.25`）並於熱插拔或結束時自動還原 ColorSync 曲線。
- **14 枚可自由排序膠囊 & Liquid Glass**：單一 `NSStatusItem` 合體呈現主圖示與 13 類可選膠囊，支援拖曳排序與瀏海自動收起；控制層於 macOS 26+ 使用原生 `NSGlassEffectView` / `GlassEffectContainer` 與零常駐 GPU 耗損滑動透鏡，內容卡片維持高可讀中性表面並在舊版系統或「減少透明度」模式下平滑回退。
- **8 頻道設定與本地化一致**：[Config/Torus.entitlements](../../Config/Torus.entitlements) 設定 `app-sandbox = false` 與 `automation.apple-events = true`，全面通過 5 語（`zh-Hans` / `zh-Hant` / `en` / `ja` / `ko`）鍵集合對等驗證。
