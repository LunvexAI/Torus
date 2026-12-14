> **語言**: [English](../../PRIVACY.md) · [简体中文](../zh-Hans/PRIVACY.md) · **繁體中文** · [日本語](../ja/PRIVACY.md) · [한국어](../ko/PRIVACY.md)

# 隱私權政策 (Privacy Policy)

生效日期：2026 年 12 月 13 日

**Torus（環樞）** 是由 **LunvexAI / Torus contributors** 維護的開源 macOS 軟體（官網：`https://torus.lunvexai.com`，原始碼：`https://github.com/LunvexAI/Torus`）。我們堅持單一原則：**你的遙測資訊、硬體狀態與個人資料永遠只留在這部 Mac 本機。**

## 1. 零遙測與零資料收集
Torus 不含任何分析 SDK、當機回報伺服器、追蹤器或帳號系統，絕不收集、上傳或分享硬體序號、電池狀態、Wi-Fi SSID、地理座標、剪貼簿內容、OCR 文字或媒體播放紀錄。

## 2. macOS 系統權限用途
所有權限皆為**可選**：
- **藍牙**：僅本機查詢已連線裝置電量與降噪狀態（螢幕關閉後暫停）。
- **定位服務**：滿足 macOS 14+ 讀取 Wi-Fi 名稱（SSID）所需，不讀取也不儲存任何座標。
- **區域網路**：僅於網路卡片顯示區網 IPv4 與連線速率。
- **輔助使用**：僅在開啟剪貼簿自動貼上／貼上堆疊時送出 `⌘V`，無按鍵側錄。
- **自動化 (Apple Events)**：僅按需讀取執行中的音樂／瀏覽器媒體分頁資訊，不冷啟動未開啟之應用。
- **螢幕錄製**：僅在使用者手動觸發「區域截圖轉貼圖／OCR」時單次取樣。
- **特權電源助手 (`SMAppService`)**：需明確安裝並於系統「登入項目」核准；`SecCode` 驗簽，閒置 120 秒自動退出。

## 3. 本機儲存與離線處理
設定檔與 SQLite3 WAL 剪貼簿資料庫僅存於 `~/Library/Application Support/Torus/`；密碼管理器與系統機密類型預設過濾；Vision OCR 與 macOS 26+ `FoundationModels` 指令解析皆於裝置本機離線執行。

## 4. 網路連線與資料刪除
Torus 預設完全離線；僅在點擊「檢查更新…」、手動執行網路診斷或點擊外部連結時連線。刪除 `~/Library/Application Support/Torus/` 與 `~/Library/Preferences/com.torus.app.plist` 即可完整清除全部本機資料。

### 官方網站 (`torus.lunvexai.com`) 說明

Torus macOS 應用本體維持 **100% 零遙測**；配套官方網站（`website/`）使用自託管、無 Cookie 的 Umami 匿名造訪統計（`al.geekfunlab.com`），僅彙總頁面瀏覽次數而不追蹤個人身分或寫入廣告 Cookie；外觀與語系偏好僅儲存在瀏覽器本機 `localStorage`。聯絡方式：`torus@lunvexai.com`。
