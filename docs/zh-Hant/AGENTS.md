> **語言**: [English](../../AGENTS.md) · [简体中文](../zh-Hans/AGENTS.md) · **繁體中文** · [日本語](../ja/AGENTS.md) · [한국어](../ko/AGENTS.md)

# AGENTS.md — Torus 工程護欄

> 本文件為 Torus 的**開發護欄（Guardrails）**：任何自動化代理或協作者在本儲存庫工作前都必須先讀取並遵守。
> 目標：讓「做了／沒做」透明、可驗證，杜絕宣稱實作卻假成功或未落地的誠信風險。

## 1. 專案定位
Torus（環樞狀態台）是 **macOS 選單列全能狀態與控制中樞**：將防休眠保活、電池與功耗流向、網路與即時測速、VPN 與系統代理、音訊輸出與主音量、麥克風音訊輸入、藍牙周邊、鍵盤輸入法、外接顯示器 DDC/CI（含軟體 Gamma 降暗回退）與系統控制、持久化剪貼簿工作台（含 OCR 與螢幕釘選），以及原生裝置效能與感測器遙測共 **11 大模組** 融合為可按需擴充的多膠囊資料驅動圖示與無箭頭錨定控制台。

## 2. 建置與測試（必讀）
本儲存庫使用 SwiftPM，常用指令如下：

```bash
# 本機全量驗證（C 硬體橋接測試 + Swift 單元測試）
bash scripts/verify-local.sh

# 單獨建置與測試（若本機受限沙盒攔截 SwiftPM manifest，請加 --disable-sandbox）
swift build --disable-sandbox
swift test  --disable-sandbox

# 建置通用二進位檔（Universal 2）並打包 .dmg（簽名／公證環境變數詳見規範）
bash scripts/release.sh
```

> 注意：GitHub Actions（`macos-latest`）原生支援 SwiftPM 沙盒，無需 `--disable-sandbox`。

## 3. 模組地圖（深模組，單向依賴）
```text
TorusHardwareBridge       C/IOKit/Mach 硬體橋（64 位元 sysctl 網速、AppleSMC 功耗與溫控、IOHID 感測器、IOAccelerator GPU、statfs/IOBlockStorageDriver、多螢幕 AVService DDC/CI）
TorusPowerHelperProtocol  主程式與特權守護行程共享 XPC 契約（v4）與 pmset 解析器
TorusPowerHelper          可選 SMAppService 特權電源守護行程（低電量／高功率模式、合蓋防休眠、AppleSMC 充電上限寫入與回讀，SecCode 驗簽與 120 秒閒置退出）
TorusCore                 核心領域層：Providers（SystemVitals / Clipboard / LocalIconPlugin / BetterDisplay / 多品牌藍牙 / 特權助手 / GlobalHotKey）/ Coordinator / Models / Rendering
Torus                     主應用程式：App（OmniAppDelegate）/ UI（Console / Settings / IconDesigner / Onboarding）/ Services（Sparkle 2 雙源更新 / AppIntents）
```
- 單元測試位於 `Tests/TorusHardwareBridgeCTests/test_hardware_bridge.c` 與 `Tests/TorusCoreTests/*Tests.swift`。
- 依賴只能單向 `Torus -> TorusCore -> TorusHardwareBridge`（以及共享契約 `TorusPowerHelperProtocol`），**嚴禁反向依賴**。

## 4. 誠信原則（最高優先級）
1. **不假成功**：硬體與系統呼叫必須回傳真實結果。例如 DDC 寫入函式必須 `return sent`，嚴禁 `return sent || true`。
2. **不偽架構**：凡是宣稱的能力（特權守護行程、全域快捷鍵、自動更新、端側 AI），都必須**端對端接線並具備測試覆蓋**；否則應將該宣稱自程式碼、介面與文件中移除。
3. **文件即事實**：`ARCHITECTURE.md` / `CONTEXT.md` / `TICKETS.md` 必須與現行程式碼完全一致；撤銷決策須明確標註（參閱 [CONTEXT.md](CONTEXT.md) ADR-005）。

## 5. 新增功能工作流程
1. 於 `TorusCore` 以深模組形式實作領域邏輯。
2. 同步於 `Tests/TorusCoreTests` 補齊單元測試。
3. 凡涉及使用者可見文案：
   - 必須同時更新 `Sources/Torus/Localization/{zh-Hans,zh-Hant,en,ja,ko}.lproj/Localizable.strings` 與對應 `Config/<lang>.lproj/InfoPlist.strings`；
   - 一律透過 `OmniL10n.tr("key")` / `OmniL10n.trFormat(...)` 取詞，嚴禁硬編碼；
   - `PreferencesAndLocalizationTests.testLocalizationKeyParity` 會自動檢查 5 種語言鍵集合完全一致。

## 6. 發佈與分發閘門
- **CI**：`.github/workflows/release.yml` 於 push `main` 或 `v*` tag 時執行 C 與 Swift 測試及 `release.sh`；僅 `v*` tag 啟用正式簽名與發佈流程。
- **預檢與閘門**：執行 `bash scripts/release-preflight.sh` 檢查 5 語鍵對齊、`Config/AppIcon.icns`、Cask/Sparkle 狀態與 `TorusPowerHelper --self-test`；`scripts/release.sh` 預設 `REQUIRE_SIGNING=1`，缺乏憑證即中止，不允許假冒已公證發佈版。
- **社群 Ad-hoc 版本**：顯式設定 `REQUIRE_SIGNING=0` 才會產出純 Ad-hoc 建置，不寫入 `dist/.release-ready`。
- **Sparkle 2 與 Homebrew Cask**：倉內不留置假金鑰；僅在打包注入真實 `SUPublicEDKey` 與 `SUFeedURL` 後才會啟用應用內自動更新並將 `dist/torus.rb` 的 `auto_updates` 設為 `true`。

## 7. 禁止事項與分發邊界
- 嚴禁於使用者可見字串或除錯日誌中加入 emoji 裝飾。
- 嚴禁每次啟動都強制彈出主控制台（僅首次啟動顯示引導頁）。
- **分發邊界**：[Config/Torus.entitlements](../../Config/Torus.entitlements) 設定 `com.apple.security.app-sandbox = false`（因 DDC/CI 與 AppleSMC 需直接硬體存取），採非沙盒直接分發，並嚴格遵守 macOS TCC 權限規範。
