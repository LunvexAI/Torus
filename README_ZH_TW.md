<div align="center">

<a href="https://github.com/LunvexAI/Torus">
  <img src="docs/assets/torus-icon.png" alt="Torus 環樞應用圖示" width="136" height="136" />
</a>

<h1>Torus（環樞）</h1>

<p><strong>原生 macOS 選單列狀態感知與硬體控制中樞</strong><br />單一合體圖示與 Liquid Glass Bento 駕駛艙，統一掌控防休眠保活、AppleSMC 功耗與充電上限、64 位元即時網速、音訊藍牙、桌面與瀏覽器「正在播放」、外接螢幕 DDC/CI、SQLite 剪貼簿與 OCR、邊緣自動化及端側 Apple Intelligence。</p>

<p>
  <a href="README.md">English</a> &nbsp;·&nbsp;
  <a href="README_ZH.md">简体中文</a> &nbsp;·&nbsp;
  <strong>繁體中文</strong> &nbsp;·&nbsp;
  <a href="README_JA.md">日本語</a> &nbsp;·&nbsp;
  <a href="README_KO.md">한국어</a>
</p>

<p>
  <a href="https://torus.lunvexai.com"><img src="https://img.shields.io/badge/Website-torus.lunvexai.com-0A84FF?style=flat-square" alt="官方網站" /></a>
  <a href="https://github.com/LunvexAI/Torus/releases/latest"><img src="https://img.shields.io/github/v/release/LunvexAI/Torus?style=flat-square&label=Release&color=0284C7" alt="Latest Release" /></a>
  <a href="https://github.com/LunvexAI/Torus/actions/workflows/release.yml"><img src="https://img.shields.io/github/actions/workflow/status/LunvexAI/Torus/release.yml?branch=main&style=flat-square&label=CI%20Build" alt="CI Build" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20Sonoma-111827?style=flat-square" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-6.0%20Strict-0284C7?style=flat-square" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/Arch-Universal%202-1F2937?style=flat-square" alt="Universal 2" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-Apache%202.0-059669?style=flat-square" alt="Apache-2.0 License" /></a>
</p>

<p>
  <strong><a href="https://torus.lunvexai.com">官方網站（線上實驗室）</a></strong> &nbsp;·&nbsp;
  <strong><a href="https://github.com/LunvexAI/Torus/releases/latest">下載 v1.1.0 DMG 安裝檔</a></strong> &nbsp;·&nbsp;
  <a href="docs/zh-Hant/INSTALL_GUIDE.md">安裝與自簽名指南</a> &nbsp;·&nbsp;
  <a href="#實機預覽">實機預覽</a> &nbsp;·&nbsp;
  <a href="#11-大模組與-13-類可選膠囊">功能矩陣</a> &nbsp;·&nbsp;
  <a href="#系統權限與隱私透明說明">權限與隱私</a> &nbsp;·&nbsp;
  <a href="docs/zh-Hant/PRIVACY.md">隱私權政策</a> &nbsp;·&nbsp;
  <a href="docs/zh-Hant/TERMS.md">服務條款</a> &nbsp;·&nbsp;
  <a href="LICENSE">Apache 2.0 條款</a>
</p>

</div>

---

**Torus（環樞）** 是專為 Apple Silicon 與 Intel Mac 打造的純原生狀態感知與硬體控制中樞。底層基於 **Swift 6 + AppKit / SwiftUI + C/IOKit** 實作，在單一 `NSStatusItem` 合體載體與 **路由自適應 Liquid Glass Bento 駕駛艙** 之中，統一承載 **11 大硬體與效率模組** 和 **13 類按需擴充狀態膠囊**。

---

## 實機預覽

### 主控制台、快速自訂與正在播放

<table>
  <tr>
    <td width="31%" align="center" valign="bottom">
      <strong>即時駕駛艙</strong><br />
      <sub>11 模組與 <code>⌘K</code> 指令列</sub><br /><br />
      <img src="docs/assets/screenshots/zh/console-cockpit.webp" alt="Torus Bento 即時控制台" height="380" />
    </td>
    <td width="31%" align="center" valign="bottom">
      <strong>槽位與快速自訂</strong><br />
      <sub>主圖示、主題與玻璃</sub><br /><br />
      <img src="docs/assets/screenshots/zh/console-quick-customize.webp" alt="選單列下拉快速自訂" height="380" />
    </td>
    <td width="38%" align="center" valign="bottom">
      <strong>正在播放詳情</strong><br />
      <sub>封面、進度與精準切歌</sub><br /><br />
      <img src="docs/assets/screenshots/zh/console-now-playing.webp" alt="正在播放緊湊曲目詳情頁" height="380" />
    </td>
  </tr>
</table>

### 全新 8 頻道設定中心（核心介面精選）

<table>
  <tr>
    <td width="50%" align="center">
      <strong>選單列與圖示 · 主圖示與雙端預覽</strong><br />
      <sub>雙豁口方環 (1:1) / 雙弧環樞 / 經典三合一微環與 4 種 Dock 底色</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-01-primary-icon.webp" alt="選單列與圖示 - 主圖示設定" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>選單列與圖示 · 多膠囊排序與瀏海防護</strong><br />
      <sub>14 枚膠囊縱向順滑拖曳排序、瀏海螢幕自動收起與獨立懸停預覽</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-02-multi-capsules.webp" alt="選單列與圖示 - 多膠囊管理" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>主題與控制台 · 8 套主題與連續液態玻璃</strong><br />
      <sub>航電冷藍預設強調色、0%–70% 清晰滑桿與零常駐 GPU 滑動透鏡</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-04-themes-glass.webp" alt="主題與控制台 - 視覺主題與液態玻璃" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>場景與智慧 · 自動化規則與端側 Apple Intelligence</strong><br />
      <sub>多螢幕快照、邊緣規則引擎、FoundationModels 檢測與 JSON 外掛</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-10-scenes-automation.webp" alt="場景、自動化與智慧設定" width="440" />
    </td>
  </tr>
</table>

<details>
<summary>展開檢視其餘全部截圖（7 張設定介面、3 張效能鑽取頁、剪貼簿浮窗與 4 套圖鑑）</summary>
<br />
<table>
  <tr>
    <td width="50%" align="center">
      <strong>色板、狀態模擬器與三套主圖示圖鑑</strong><br />
      <sub>無副作用即時舞台、槽位診斷、語意色板與三套編碼解析</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-03-palette-guide.webp" alt="色板與圖鑑" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>面板模組排序、佈局尺寸與滾輪防誤觸</strong><br />
      <sub>11 大模組拖曳重排、緊湊/全景/寬螢幕佈局及選單列滾輪音量鎖</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-05-panel-layout.webp" alt="控制台與面板設定" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>電源與防休眠 · AppleSMC 與特權助手</strong><br />
      <sub>低電量熔斷、50%–95% 硬體充電上限及 TorusPowerHelper XPC v4</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-06-power-awake.webp" alt="電源與防休眠設定" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>周邊、顯示與網路 · 藍牙接管與多螢幕 DDC/CI</strong><br />
      <sub>AirPods 分體電量、瀏覽器媒體同步與回讀校驗 DDC/CI 亮度控制</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-07-peripherals-audio.webp" alt="周邊顯示與網路設定" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>效能與感測器 · 雙頻率採樣與網速單位</strong><br />
      <sub>省電/均衡/靈敏預設、SMC 溫度風扇與拼音角標開關</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-08-vitals-sensors.webp" alt="效能與感測器設定" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>剪貼簿工作台 · SQLite WAL、懸停預覽與隱私過濾</strong><br />
      <sub>1–999 筆歷史、永久片段、螢幕貼圖與 3D 忽略規則</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-09-clipboard.webp" alt="剪貼簿設定" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center" valign="bottom">
      <strong>一般、快捷鍵、5 語言切換與備份還原</strong><br />
      <sub>原生開機自啟、6 組全域 Carbon 快捷鍵與差異預覽備份</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-12-general-system.webp" alt="一般與快捷鍵設定" width="440" />
    </td>
    <td width="50%" align="center" valign="bottom">
      <strong>13 類可選選單列膠囊圖鑑</strong><br />
      <sub>正在播放、CPU、GPU、記憶體、網速、溫度、磁碟、功耗與外掛速查</sub><br /><br />
      <img src="docs/assets/screenshots/zh/guide-capsules.webp" alt="選單列膠囊圖鑑" width="440" />
    </td>
  </tr>
</table>
<br />
<table>
  <tr>
    <td width="50%" align="center">
      <strong>效能鑽取 · CPU 與記憶體</strong><br /><br />
      <img src="docs/assets/screenshots/zh/drill-vitals-cpu-memory.webp" alt="CPU 與記憶體鑽取" height="380" />
    </td>
    <td width="50%" align="center">
      <strong>效能鑽取 · GPU 與溫度風扇</strong><br /><br />
      <img src="docs/assets/screenshots/zh/drill-vitals-gpu-thermal.webp" alt="GPU 與溫度鑽取" height="380" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>效能鑽取 · 記憶體與磁碟 I/O</strong><br /><br />
      <img src="docs/assets/screenshots/zh/drill-vitals-memory-gpu.webp" alt="記憶體與磁碟鑽取" height="380" />
    </td>
    <td width="50%" align="center">
      <strong>獨立剪貼簿浮窗</strong><br /><br />
      <img src="docs/assets/screenshots/zh/console-clipboard-panel.webp" alt="獨立剪貼簿浮窗" height="380" />
    </td>
  </tr>
</table>
<br />
<table>
  <tr>
    <td width="33%" align="center" valign="bottom">
      <strong>雙豁口方環 (1:1)</strong><br /><br />
      <img src="docs/assets/screenshots/zh/guide-squircle.webp" alt="雙豁口方環圖鑑" height="300" />
    </td>
    <td width="33%" align="center" valign="bottom">
      <strong>雙弧環樞</strong><br /><br />
      <img src="docs/assets/screenshots/zh/guide-split-torus.webp" alt="雙弧環樞圖鑑" height="300" />
    </td>
    <td width="33%" align="center" valign="bottom">
      <strong>經典三合一微環</strong><br /><br />
      <img src="docs/assets/screenshots/zh/guide-classic-ring.webp" alt="經典三合一微環圖鑑" height="300" />
    </td>
  </tr>
</table>
</details>

---

## 核心優勢

| 原生工藝與雙端圖示統一 | 3 套主圖示與 13 類可選膠囊 | 8 頻道設定與 Liquid Glass | 真實硬體回讀與零閒置輪詢 |
| :--- | :--- | :--- | :--- |
| 純原生 Swift 6 + C/IOKit/Mach 實作，無 Electron/WebView 開銷。Finder 靜態圖示與執行期 Dock 磚統一採用極座標雷達藍底，預設搭配 **航電冷藍** 強調色。 | 預設四向對稱 **「雙豁口方環 (1:1)」**，亦可隨時切回 **「雙弧環樞」** 與 **「經典三合一微環」**；單一載體合體 14 枚槽位與瀏海防溢出。 | **4 分組 8 頻道** 側邊欄，支援 `⌘F` 即時搜尋、動態舞台預覽、`0%–70%` 液態玻璃連續滑桿與零常駐 GPU 耗損透鏡。 | 硬體寫入先讀後驗、絕不假成功；熄屏零輪詢，場景規則採邊緣事件觸發；端側 `FoundationModels` 嚴格本機運行、零資料上傳。 |

---

## 11 大模組與 13 類可選膠囊

- **11 大控制模組**：`awake`（螢幕/鎖屏防休眠 + 低電量熔斷）、`battery`（AppleSMC 功率流向 + `TorusPowerHelper` 充電上限）、`network`（64 位元網速 + Wi-Fi 三區 + 診斷工具）、`vpn`（TUN / 系统 VPN / 代理偵測）、`volume`（CoreAudio + 滾輪鎖 + 桌面/瀏覽器正在播放）、`audioInput`（麥克風增益/靜音）、`bluetooth`（AirPods 分體電量與降噪切換）、`inputSource`（輸入法與大寫狀態）、`systemControls`（DDC/CI 多螢幕回讀 + 軟體 Gamma 回退）、`clipboard`（SQLite WAL + Vision OCR + 螢幕貼圖 + 截圖收集）、`systemVitals`（CPU / 4 段記憶體壓力 / GPU / 溫度風扇 / DCP FPS / 啟動項審計）。
- **13 類按需膠囊**（預設關閉）：`nowPlaying` · `clipboard` · `cpu` · `gpu` · `memory` · `network` · `temperature` · `fps` · `disk` · `power` · `focusMic` · `vitals` · `plugin`。

---

## 本地 JSON 圖示外掛

無需編寫程式或背景常駐程式，即可於選單列顯示唯讀狀態膠囊；內建 **5 套範本**（`git-branch`、`docker-containers`、`pomodoro-focus`、`ci-build-status`、`ai-token-quota`），路徑位於 `~/Library/Application Support/Torus/IconPlugins/<plugin-id>/`，單檔上限 `64 KB`，封鎖符號連結與外部指令執行。

---

## 快速開始與常見問題

1. 自 [GitHub Releases](https://github.com/LunvexAI/Torus/releases/latest) 下載 `Torus-1.1.0.dmg` 並將 **Torus.app** 拖入 **Applications**。
2. 首次開啟因社群版採用純 Ad-hoc 簽名，請於終端機執行一次：
   ```bash
   xattr -cr /Applications/Torus.app && open /Applications/Torus.app
   ```
3. **進階保留權限（可選）**：掛載 DMG 且將 `Torus.app` 放入 `/Applications` 後，執行 `bash /Volumes/Torus*/Local-Sign-Torus.command` 綁定本機可複用憑證（`"Torus Local Signer"`），詳細教學見 **[安裝與自簽名指南](docs/zh-Hant/INSTALL_GUIDE.md)**。
4. **從原始碼建置與驗證**：
   ```bash
   git clone https://github.com/LunvexAI/Torus.git && cd Torus
   bash scripts/verify-local.sh
   bash scripts/release-preflight.sh
   VERSION=1.1.0 REQUIRE_SIGNING=0 bash scripts/release.sh
   ```

---

## 系統權限與隱私透明說明

零分析統計、零遙測伺服器、零背景錄製。可選權限包含 **藍牙**、**定位服務（macOS 14+ 顯示 Wi-Fi 名稱所需，不儲存不上傳座標）**、**區域網路**、**輔助使用（僅剪貼簿自動貼上）**、**自動化（僅讀取執行中播放器曲目）**、**螢幕錄製（僅手動截圖貼圖/OCR 時觸發）** 與 **特權電源助手（`SecCode` 驗簽、閒置 120 秒退出）**。

---

## 架構與授權

```mermaid
flowchart TB
    App["Torus (AppKit / SwiftUI 駕駛艙 / 8 頻道設定 / 三階段與 Sparkle 2 更新器)"]
    Core["TorusCore (Providers / Coordinator / Models / OmniWidgetRenderer)"]
    Proto["TorusPowerHelperProtocol (XPC v4 契約 / pmset 解析器)"]
    Bridge["TorusHardwareBridge (C / Mach / IOKit / AppleSMC / IOHID / DDC-CI)"]
    Helper["TorusPowerHelper (可選 SMAppService 特權守護行程)"]

    App --> Core
    App --> Proto
    App --> Bridge
    Core --> Bridge
    Core --> Proto
    Helper --> Proto
```

| 文件 | 內容說明 |
| :--- | :--- |
| [docs/zh-Hant/AGENTS.md](docs/zh-Hant/AGENTS.md) | 工程誠信守則、5 語言一致性校驗與發佈閘門規範 |
| [docs/zh-Hant/INSTALL_GUIDE.md](docs/zh-Hant/INSTALL_GUIDE.md) | 下載放行與本機固定簽名完整指南 |
| [docs/zh-Hant/ARCHITECTURE.md](docs/zh-Hant/ARCHITECTURE.md) | 單向深模組邊界、按需調度與雙圖層管線 |
| [docs/zh-Hant/CONTEXT.md](docs/zh-Hant/CONTEXT.md) | 架構演進決策紀錄（ADR-001 ~ ADR-006） |
| [docs/zh-Hant/DATA_DRIVEN_ICON_SPEC.md](docs/zh-Hant/DATA_DRIVEN_ICON_SPEC.md) | 主圖示幾何與品牌藍 Dock 規範 |
| [docs/zh-Hant/SPARKLE_AND_DISTRIBUTION.md](docs/zh-Hant/SPARKLE_AND_DISTRIBUTION.md) | Universal 2 封裝、Sparkle 2.x 金鑰閘門與 Homebrew Cask |
| [docs/zh-Hant/CONTRIBUTING.md](docs/zh-Hant/CONTRIBUTING.md) | 開發流程與提測規範 |
| [docs/zh-Hant/SECURITY.md](docs/zh-Hant/SECURITY.md) | 漏洞回報管道與安全邊界 |

---

## 開源授權、法律聲明與社群規範

| 文件 / 條款 | 內容摘要 | 連結 |
| :--- | :--- | :--- |
| **Apache License 2.0** | 寬鬆開源條款，包含專利授權與反制、不授予商標權、修改標註與 `NOTICE` 歸屬聲明 | [LICENSE](LICENSE) · [NOTICE](NOTICE) |
| **隱私權政策** | 零遙測、零資料收集，100% 本機執行與系統權限邊界說明 | [docs/zh-Hant/PRIVACY.md](docs/zh-Hant/PRIVACY.md) |
| **服務條款與硬體免責** | Apache 2.0「依現狀」免責聲明及 AppleSMC、DDC/CI 與防休眠硬體控制風險提示 | [docs/zh-Hant/TERMS.md](docs/zh-Hant/TERMS.md) |
| **安全性政策** | 非沙盒權限邊界與私密漏洞通報信箱（`torus@lunvexai.com`） | [docs/zh-Hant/SECURITY.md](docs/zh-Hant/SECURITY.md) |
| **行為準則** | Contributor Covenant v2.1 社群參與規範 | [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) |
| **版本紀錄** | 中英文雙語發佈紀錄 | [CHANGELOG.md](CHANGELOG.md) |

- **第三方商標聲明**：Torus 為獨立開源軟體，與 Apple Inc. 無任何隸屬或贊助關係；聯繫方式：`torus@lunvexai.com` · 官網：[https://torus.lunvexai.com](https://torus.lunvexai.com)

---

## 致謝

感謝 [LINUX DO](https://linux.do/) 社群的支持與開源分享精神。

---

<div align="center">
  依 <a href="LICENSE">Apache License 2.0</a> 授權釋出 &nbsp;·&nbsp; Copyright &copy; 2026 LunvexAI / Torus contributors
</div>
