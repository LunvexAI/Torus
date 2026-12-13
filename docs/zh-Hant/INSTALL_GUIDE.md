> **語言**: [English](../INSTALL_GUIDE.md) · [简体中文](../zh-Hans/INSTALL_GUIDE.md) · **繁體中文** · [日本語](../ja/INSTALL_GUIDE.md) · [한국어](../ko/INSTALL_GUIDE.md)

# Torus（環樞）安裝與本機固定簽名指南

由於 Torus 目前作為社群開源專案免費發佈，尚未接入付費的 Apple Developer ID 簽名與公證服務，本指南將協助你順利完成首次安裝，並解決覆蓋升級新版後「定位、藍牙與輔助使用權限失效」的問題。

---

## 一、30 秒快速安裝（適合大多數首次體驗使用者）

1. **下載安裝檔**：前往 [GitHub Releases](https://github.com/LunvexAI/Torus/releases/latest) 下載最新的 `Torus-*.dmg` 並雙擊掛載。
2. **拖入應用程式**：將視窗內的 **Torus.app** 拖入 **Applications（應用程式）** 資料夾。
3. **解除首次啟動 Gatekeeper 攔截**：社群版本採用純 Ad-hoc 簽名而無 Apple 公證，首次開啟時 macOS 可能會顯示「無法驗證開發者」或「已損壞，無法開啟」。請任選以下一種方式放行：
   - **方法 1（圖形介面操作）**：
     1. 先雙擊開啟一次「應用程式」中的 **Torus**，於提示窗點擊 **取消／完成**。
     2. 開啟 **系統設定 → 隱私權與安全性**，捲動至底部的 **安全性** 區塊，點擊 **仍要打開** 並以密碼或 Touch ID 驗證。
   - **方法 2（終端機一行指令，推薦）**：
     ```bash
     xattr -cr /Applications/Torus.app && open /Applications/Torus.app
     ```
4. **依需求開啟權限**：啟動後頂部選單列會顯示環樞圖示；若需顯示 Wi-Fi 名稱或藍牙耳機電量，依應用內提示授權即可。

---

## 二、為何升級新版後先前授權的定位與藍牙會重設？

這並非程式錯誤，而是 macOS 隱私保護機制（TCC）的標準行為：
- 沒有付費 Developer ID 憑證的建置採用臨時（Ad-hoc）簽名，沒有固定開發者身分，系統只能記錄二進位檔的雜湊指紋（`cdhash`）。
- 每次更新重新打包後雜湊值改變，macOS 會為了安全自動撤銷先前的 TCC 授權。

**解決方式**：在你的這部 Mac 上，以專屬的本機固定憑證為 Torus 簽署一次，日後每次更新皆重複使用同一張憑證即可保留全部授權。

---

## 三、方案 A：一鍵本機固定簽名腳本（推薦）

DMG 與原始碼均內附透明開源腳本 `Local-Sign-Torus.command`（對應 [scripts/local-resign.sh](../../scripts/local-resign.sh)）：

1. 確認已將 **Torus.app** 拖入 `/Applications`。
2. 在終端機執行對應指令：
   - **由 DMG 安裝（保持 DMG 掛載）**：
     ```bash
     bash /Volumes/Torus*/Local-Sign-Torus.command
     ```
   - **由原始碼目錄執行**：
     ```bash
     bash scripts/local-resign.sh
     ```
3. 首次執行時依系統提示輸入登入密碼或 Touch ID 信任 `Torus Local Signer` 憑證（僅限程式碼簽章 `codeSigning`，無需 `sudo`，不影響任何網頁憑證）。
4. 未來下載新版覆蓋 `/Applications/Torus.app` 後，再執行一次上述指令即可自動複用同一張憑證，**定位、藍牙與輔助使用權限完整保留**。
5. 若日後想移除憑證，開啟 **鑰匙圈存取（Keychain Access）** 搜尋 `Torus Local Signer` 刪除憑證與私鑰即可。

---

## 四、方案 B：透過「鑰匙圈存取」純手動建立憑證並簽署

1. 開啟 **鑰匙圈存取 → 憑證輔助程式 → 建立憑證…**。
2. 嚴格設定：**名稱** `Torus Local Signer`、**身分識別類型** `自簽名根憑證`、**憑證類型** **`程式碼簽章`**。
3. 於「登入 → 我的憑證」雙擊該憑證，展開 **信任**，將 **程式碼簽章** 設為 **永遠信任**。
4. 在終端機執行由內向外的簽署流程：

```bash
osascript -e 'tell application "Torus" to quit' >/dev/null 2>&1 || true
xattr -cr /Applications/Torus.app

CERT="Torus Local Signer"
SPARKLE="/Applications/Torus.app/Contents/Frameworks/Sparkle.framework"
if [ -d "$SPARKLE" ]; then
  find "$SPARKLE" -type d \( -name "*.xpc" -o -name "*.app" \) | sort -r | while read -r item; do
    codesign --force --sign "$CERT" "$item"
  done
  [ -f "$SPARKLE/Versions/B/Autoupdate" ] && codesign --force --sign "$CERT" "$SPARKLE/Versions/B/Autoupdate"
  codesign --force --sign "$CERT" "$SPARKLE"
fi
[ -f "/Applications/Torus.app/Contents/Library/LaunchServices/TorusPowerHelper" ] && \
  codesign --force --sign "$CERT" "/Applications/Torus.app/Contents/Library/LaunchServices/TorusPowerHelper"

codesign --force --preserve-metadata=entitlements --sign "$CERT" /Applications/Torus.app
codesign --verify --strict --deep /Applications/Torus.app
open /Applications/Torus.app
```

---

## 五、常見問題與限制

1. **系統設定已開啟權限但應用仍顯示未授權？** 請至 **系統設定 → 隱私權與安全性** 先關閉再重開 Torus 開關（輔助使用請先移除再重新加入 `/Applications/Torus.app`），並重啟應用。
2. **本機自簽限制**：本機憑證僅在建立該憑證的 Mac 上有效；此外在較新版本的 macOS 上，可選的 `SMAppService` 特權助手 `TorusPowerHelper` 通常仍需正式 Apple Developer ID 簽名與公證才可由系統登入項目放行，不啟用時仍可直接使用所有控制台模組。
