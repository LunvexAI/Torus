> **語言**: [English](../../TERMS.md) · [简体中文](../zh-Hans/TERMS.md) · **繁體中文** · [日本語](../ja/TERMS.md) · [한국어](../ko/TERMS.md)

# 服務條款與硬體免責聲明 (Terms of Use)

生效日期：2026 年 12 月 13 日

下載、編譯、安裝或使用 **Torus（環樞）** 或造訪 `https://torus.lunvexai.com`，即表示你同意除 [Apache License 2.0](../../LICENSE) 外的以下條款。

## 1. 授權與「依現狀」免責聲明
本軟體依 **Apache License, Version 2.0**（[LICENSE](../../LICENSE)）釋出（附 [NOTICE](../../NOTICE) 歸屬聲明），修改檔案須標註變更並遵守專利反制與非商標授權條款；且本軟體**「依現狀」（"AS IS"）提供，不附帶任何明示或默示保證**，貢獻者不對因使用本軟體所生之任何損害負責。

## 2. 底層硬體控制風險說明
- **AppleSMC 充電上限 (`TorusPowerHelper`)**：寫入 SMC 鍵（`CH0B` / `CH0C` / `BCLM`）會改變電池充電行為。雖具備遲滯保護、結束還原與回讀校驗，啟用與相關風險仍由使用者自行承擔。
- **防休眠與闔蓋不休眠**：接電闔蓋不休眠若置於密閉包袋中可能產生高溫，請注意散熱安全。
- **DDC/CI 與軟體 Gamma**：並非所有轉接器或顯示器韌體皆完整相容 I2C DDC/CI；如遇異常請改用軟體 Gamma 降暗或重啟螢幕電源。
- **本地 JSON 外掛**：Torus 僅以唯讀方式解析上限 `64 KB` 的 JSON 檔，使用者自行執行以產生資料的外部腳本由使用者自負責任。

## 3. 分發與第三方商標
社群發佈檔採純 **Ad-hoc 簽名**（無付費 Apple 公證），首次啟動可執行 `xattr -cr /Applications/Torus.app` 或由「系統設定 → 隱私權與安全性」放行；本機自簽腳本 ([scripts/local-resign.sh](../../scripts/local-resign.sh)) 僅於本機登入鑰匙圈建立憑證。`macOS`、`Apple Silicon`、`AirPods`、`Spotify` 等商標均屬各原權利人所有，本專案與 Apple Inc. 無隸屬或贊助關係。聯絡信箱：`torus@lunvexai.com`。
