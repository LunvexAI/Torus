> **語言**: [English](../SPARKLE_AND_DISTRIBUTION.md) · [简体中文](../zh-Hans/SPARKLE_AND_DISTRIBUTION.md) · **繁體中文** · [日本語](../ja/SPARKLE_AND_DISTRIBUTION.md) · [한국어](../ko/SPARKLE_AND_DISTRIBUTION.md)

# Torus 發佈分發、Sparkle 2.x 更新與特權助手規範

本文件規範 **Universal 2（`arm64` + `x86_64`）統一建置**、**硬體認證簽名與 Apple 公證閘門**、**Sparkle 2.x 雙源更新**、**可選特權守護行程 `TorusPowerHelper`** 與 **Homebrew Cask** 產出流程。

---

## 1. 封裝規格總覽

| 項目 | 規格 | 說明 |
| :--- | :--- | :--- |
| **架構切片** | Universal 2 (`arm64` + `x86_64`) | 主程式與 `TorusPowerHelper` 皆驗證雙架構切片 |
| **最低系統** | macOS 14.0 Sonoma | 與 `Package.swift`、`Config/Info.plist` 及 Cask 一致 |
| **自動更新** | Sparkle 2.x（金鑰閘門控管） | 僅於注入真實 `SUPublicEDKey` 與 `SUFeedURL` 後啟用；否則誠實降級為 GitHub Releases API 比對 |
| **特權助手** | 可選 LaunchDaemon（XPC v4） | 經 `SecCode` 驗簽放行 `com.torus.app`，執行 `pmset` 與 AppleSMC 充電上限回讀寫控 |
| **簽名邊界** | 社群建置採顯式 `REQUIRE_SIGNING=0` | 產出純 Ad-hoc DMG（不寫 `.release-ready`）；正式公證發佈版須具備 `DEVELOPER_ID_APPLICATION` 與 `NOTARY_KEYCHAIN_PROFILE` |

## 2. Homebrew Cask

[Cask/torus.rb](../../Cask/torus.rb) 為範本檔；`scripts/release.sh` 會於計算實測 SHA-256 後產出可發佈的 `dist/torus.rb`。
