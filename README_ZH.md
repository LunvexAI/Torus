<div align="center">

<a href="https://github.com/LunvexAI/Torus">
  <img src="docs/assets/torus-icon.png" alt="Torus 环枢应用图标" width="136" height="136" />
</a>

<h1>Torus（环枢）</h1>

<p><strong>原生 macOS 菜单栏状态感知与硬件控制中枢</strong><br />一枚合体图标与 Liquid Glass Bento 驾驶舱，统一掌控防休眠保活、AppleSMC 功耗与充电上限、64 位实时网速、音频蓝牙、桌面与网页「正在播放」、外接屏 DDC/CI、SQLite 剪贴板与 OCR、边沿自动化及端侧 Apple Intelligence。</p>

<p>
  <a href="README.md">English</a> &nbsp;·&nbsp;
  <strong>简体中文</strong> &nbsp;·&nbsp;
  <a href="README_ZH_TW.md">繁體中文</a> &nbsp;·&nbsp;
  <a href="README_JA.md">日本語</a> &nbsp;·&nbsp;
  <a href="README_KO.md">한국어</a>
</p>

<p>
  <a href="https://torus.lunvexai.com"><img src="https://img.shields.io/badge/Website-torus.lunvexai.com-0A84FF?style=flat-square" alt="官方网站" /></a>
  <a href="https://github.com/LunvexAI/Torus/releases/latest"><img src="https://img.shields.io/github/v/release/LunvexAI/Torus?style=flat-square&label=Release&color=0284C7" alt="Latest Release" /></a>
  <a href="https://github.com/LunvexAI/Torus/actions/workflows/release.yml"><img src="https://img.shields.io/github/actions/workflow/status/LunvexAI/Torus/release.yml?branch=main&style=flat-square&label=CI%20Build" alt="CI Build" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20Sonoma-111827?style=flat-square" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-6.0%20Strict-0284C7?style=flat-square" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/Arch-Universal%202-1F2937?style=flat-square" alt="Universal 2" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-Apache%202.0-059669?style=flat-square" alt="Apache-2.0 License" /></a>
</p>

<p>
  <strong><a href="https://torus.lunvexai.com">官方网站（在线交互演示）</a></strong> &nbsp;·&nbsp;
  <strong><a href="https://github.com/LunvexAI/Torus/releases/latest">下载 v1.1.0 DMG 安装包</a></strong> &nbsp;·&nbsp;
  <a href="docs/zh-Hans/INSTALL_GUIDE.md">安装与自签名指南</a> &nbsp;·&nbsp;
  <a href="#实机预览">实机预览</a> &nbsp;·&nbsp;
  <a href="#11-大模块与-13-类可选胶囊">功能矩阵</a> &nbsp;·&nbsp;
  <a href="#系统权限与隐私透明说明">权限说明</a> &nbsp;·&nbsp;
  <a href="docs/zh-Hans/PRIVACY.md">隐私政策</a> &nbsp;·&nbsp;
  <a href="docs/zh-Hans/TERMS.md">服务条款</a> &nbsp;·&nbsp;
  <a href="LICENSE">Apache 2.0 协议</a>
</p>

</div>

---

**Torus（环枢）** 是专为 Apple Silicon 与 Intel Mac 打造的纯原生状态感知与硬件控制中枢。底层基于 **Swift 6 + AppKit / SwiftUI + C/IOKit** 实现，在单一 `NSStatusItem` 合体载体与 **路由自适应 Liquid Glass Bento 驾驶舱** 之中，统一承载 **11 大硬件与效率模块** 和 **13 类按需扩展状态胶囊**。

---

## 实机预览

### 主控制台、快速定制与正在播放

<table>
  <tr>
    <td width="31%" align="center" valign="bottom">
      <strong>实时驾驶舱</strong><br />
      <sub>11 模块与 <code>⌘K</code> 命令栏</sub><br /><br />
      <img src="docs/assets/screenshots/zh/console-cockpit.webp" alt="Torus Bento 实时控制台" height="380" />
    </td>
    <td width="31%" align="center" valign="bottom">
      <strong>槽位与快速定制</strong><br />
      <sub>主图标、主题与玻璃</sub><br /><br />
      <img src="docs/assets/screenshots/zh/console-quick-customize.webp" alt="菜单栏下拉快速定制" height="380" />
    </td>
    <td width="38%" align="center" valign="bottom">
      <strong>正在播放详情</strong><br />
      <sub>封面、进度与精准切歌</sub><br /><br />
      <img src="docs/assets/screenshots/zh/console-now-playing.webp" alt="正在播放紧凑曲目详情页" height="380" />
    </td>
  </tr>
</table>

### 全新 8 频道设置中心（核心界面精选）

<table>
  <tr>
    <td width="50%" align="center">
      <strong>菜单栏与图标 · 主图标与双端预览</strong><br />
      <sub>双豁口方环 (1:1) / 双弧环枢 / 经典三合一微环与 4 种程序坞底色</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-01-primary-icon.webp" alt="菜单栏与图标 - 主图标设置" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>菜单栏与图标 · 多胶囊排序与刘海防护</strong><br />
      <sub>14 枚胶囊纵向顺滑拖拽排序、刘海屏自动收起与独立悬停预览开关</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-02-multi-capsules.webp" alt="菜单栏与图标 - 多胶囊管理" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>主题与控制台 · 8 套主题与连续液态玻璃</strong><br />
      <sub>航电冷蓝默认强调色、0%–70% 清晰通透滑块与零常驻 GPU 滑动透镜</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-04-themes-glass.webp" alt="主题与控制台 - 视觉主题与液态玻璃" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>场景与智能 · 自动化规则与端侧 Apple Intelligence</strong><br />
      <sub>多屏快照、边沿规则引擎、FoundationModels 体检与 JSON 插件</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-10-scenes-automation.webp" alt="场景、自动化与智能设置" width="440" />
    </td>
  </tr>
</table>

<details>
<summary>展开查看其余全部截图（7 张设置界面、3 张性能钻取页、剪贴板浮窗与 4 套图鉴）</summary>
<br />
<table>
  <tr>
    <td width="50%" align="center">
      <strong>色板、状态模拟器与三套主图标图鉴</strong><br />
      <sub>无副作用实时舞台、槽位命中诊断、语义色板与三套编码解析</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-03-palette-guide.webp" alt="色板与图鉴" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>面板模块排序、布局尺寸与滚轮防误触</strong><br />
      <sub>11 大模块拖拽重排、紧凑/全景/宽屏布局及菜单栏滚轮音量锁</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-05-panel-layout.webp" alt="控制台与面板设置" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>电源与防休眠 · AppleSMC 与特权助手</strong><br />
      <sub>低电量熔断、50%–95% 硬件充电上限及 TorusPowerHelper XPC v4</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-06-power-awake.webp" alt="电源与防休眠设置" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>外设、显示与网络 · 蓝牙接管与多屏 DDC/CI</strong><br />
      <sub>AirPods 分体电量、浏览器媒体同步与回读校验 DDC/CI 亮度调节</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-07-peripherals-audio.webp" alt="外设显示与网络设置" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>性能与传感器 · 双频率采集与网速单位</strong><br />
      <sub>省电/均衡/灵敏预设、SMC 温度风扇采样与拼音角标开关</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-08-vitals-sensors.webp" alt="性能与传感器设置" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>剪贴板工作台 · SQLite WAL、悬停预览与隐私过滤</strong><br />
      <sub>1–999 条历史、自定义片段、贴图钉选、截图监听与 3D 忽略规则</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-09-clipboard.webp" alt="剪贴板设置" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center" valign="bottom">
      <strong>通用、快捷键、5 语言切换与备份恢复</strong><br />
      <sub>开机自启、6 组全局 Carbon 快捷键与差异预览配置导入导出</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-12-general-system.webp" alt="通用与快捷键设置" width="440" />
    </td>
    <td width="50%" align="center" valign="bottom">
      <strong>13 类可选菜单栏胶囊图鉴</strong><br />
      <sub>正在播放、CPU、GPU、内存、网速、温度、磁盘、功耗与插件速查</sub><br /><br />
      <img src="docs/assets/screenshots/zh/guide-capsules.webp" alt="菜单栏胶囊图鉴" width="440" />
    </td>
  </tr>
</table>
<br />
<table>
  <tr>
    <td width="50%" align="center">
      <strong>性能钻取 · CPU 与内存</strong><br /><br />
      <img src="docs/assets/screenshots/zh/drill-vitals-cpu-memory.webp" alt="CPU 与内存钻取" height="380" />
    </td>
    <td width="50%" align="center">
      <strong>性能钻取 · GPU 与温度风扇</strong><br /><br />
      <img src="docs/assets/screenshots/zh/drill-vitals-gpu-thermal.webp" alt="GPU 与温度钻取" height="380" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>性能钻取 · 内存与磁盘 I/O</strong><br /><br />
      <img src="docs/assets/screenshots/zh/drill-vitals-memory-gpu.webp" alt="内存与磁盘钻取" height="380" />
    </td>
    <td width="50%" align="center">
      <strong>独立剪贴板浮窗</strong><br /><br />
      <img src="docs/assets/screenshots/zh/console-clipboard-panel.webp" alt="独立剪贴板浮窗" height="380" />
    </td>
  </tr>
</table>
<br />
<table>
  <tr>
    <td width="33%" align="center" valign="bottom">
      <strong>双豁口方环 (1:1)</strong><br /><br />
      <img src="docs/assets/screenshots/zh/guide-squircle.webp" alt="双豁口方环图鉴" height="300" />
    </td>
    <td width="33%" align="center" valign="bottom">
      <strong>双弧环枢</strong><br /><br />
      <img src="docs/assets/screenshots/zh/guide-split-torus.webp" alt="双弧环枢图鉴" height="300" />
    </td>
    <td width="33%" align="center" valign="bottom">
      <strong>经典三合一微环</strong><br /><br />
      <img src="docs/assets/screenshots/zh/guide-classic-ring.webp" alt="经典三合一微环图鉴" height="300" />
    </td>
  </tr>
</table>
</details>

---

## 核心优势

| 原生工艺与双端图标统一 | 3 套主图标与 13 类可选胶囊 | 8 频道设置与 Liquid Glass | 真实硬件回读与零闲置轮询 |
| :--- | :--- | :--- | :--- |
| 纯原生 Swift 6 + C/IOKit/Mach 实现，无 Electron/WebView 开销。访达静态图标与运行时 Dock 磁贴统一采用雕塑玻璃极坐标雷达蓝底，默认搭配 **航电冷蓝** 强调色。 | 默认四向对称 **「双豁口方环 (1:1)」**，可随时切回 **「双弧环枢」** 与 **「经典三合一微环」**；单载体合体 14 枚槽位，支持顺滑拖拽排序与刘海防溢出。 | **4 分组 8 频道** 侧边栏，支持 `⌘F` 实时搜索、动态舞台实时预览、`0%–70%` 液态玻璃连续滑块以及零常驻 GPU 开销瞬态滑动透镜。 | 硬件写入先读后验、绝不假成功；熄屏零轮询，场景规则采用边沿事件驱动；端侧 `FoundationModels` 严格本地执行、零数据上传。 |

---

## 11 大模块与 13 类可选胶囊

### 11 大控制与感知模块

| 模块 | 底层技术栈 | 核心能力 |
| :--- | :--- | :--- |
| **防休眠保活 (`awake`)** | `IOPMAssertion` | 屏幕常亮与锁屏后台保活、快捷倒计时，以及可配低电量自动熔断（`5%–50%`） |
| **电池与实时功耗 (`battery`)** | `IOKit` + `AppleSMC` + `SMAppService` | 适配器输入、充放电、系统总功耗 (`PSTR`) 与近 1 分钟高耗能应用；搭配 `TorusPowerHelper`（XPC v4）调节高/低电量模式与硬件充电上限 |
| **网络与 64 位测速 (`network`)** | 64 位 `sysctl` + `CoreWLAN` + `NWPathMonitor` | 规避 4 GiB 溢出回绕的 64 位计数、实时吞吐波形、Wi-Fi 三区列表、延迟/公网 IP/DNS 刷新诊断与局域网 IPv4 一键复制 |
| **VPN 与代理 (`vpn`)** | `SystemConfiguration` + Darwin `proc_name` | 识别系统 VPN 隧道、活跃 `utun` 网卡、HTTP/HTTPS/SOCKS5/PAC 系统代理与活跃 TUN 客户端 |
| **音频输出与正在播放 (`volume`)** | `CoreAudio` + `AudioToolbox` + AppleScript | 菜单栏悬停滚轮调音（默认关闭防误触）、输出设备隐藏排序、蓝牙音量三态着色，以及支持 Music/Spotify/网易云/QQ/汽水/酷狗与主流网页音视频的 **「正在播放」** 控制 |
| **麦克风输入 (`audioInput`)** | `CoreAudio` | 输入增益调节、一键静音、活跃通话占用徽标与麦克风设备快捷切换 |
| **蓝牙外设 (`bluetooth`)** | `IOBluetooth` + `pmset` | AirPods 左/右耳/充电盒独立电量与充电角标、降噪/通透模式切换与防抖低电量提醒 |
| **键盘与输入法 (`inputSource`)** | `Carbon` TIS | 实时输入法切换、大写锁定指示灯与可选中心槽位拼音徽标 |
| **系统控制与显示器 (`systemControls`)** | `AVService` DDC/CI + `DisplayServices` + `ColorSync` | 内建屏亮度滑块、外接屏精准 `VCP 0x10` / `0x62` 回读控制、软件 Gamma 降暗回退、BetterDisplay 自动共存及全局快捷键 |
| **剪贴板与贴图工作台 (`clipboard`)** | `SQLite3` (WAL) + `Vision` OCR + `DispatchSource` | 1–999 条多格式历史、永久片段、本地 Vision OCR 文字识别、队列粘贴 (`⌘V` 弹栈)、**屏幕贴图钉选**、**区域截图转贴图/OCR**、零轮询截图收集及 3D 隐私滤镜 |
| **设备性能与启动项 (`systemVitals`)** | `Mach` + `IOAccelerator` + `IOHID` + `IOReport` | CPU/负载、4 段式内存压力、GPU 利用率、SMC/IOHID 温度风扇、磁盘读写、Apple Silicon DCP 帧率、高耗进程及 `LaunchAgents`/`LaunchDaemons` 签名审计 |

### 13 类按需扩展状态胶囊

默认仅保留主图标以保持菜单栏极简，可在 **新手引导** 或 **设置 → 菜单栏与图标 → 多胶囊管理** 按需开启：

- `nowPlaying`（空闲自动缩回 1:1 的滚动曲目胶囊） · `clipboard` · `cpu` · `gpu` · `memory`（`RAM`） · `network`（双行 `↑`/`↓` 网速） · `temperature`（`TEMP`） · `fps`（Apple Silicon 帧率） · `disk`（`SSD`） · `power`（`PWR`/`BAT`） · `focusMic`（会议麦守护） · `vitals`（紧凑性能环） · `plugin`（本地只读 JSON 胶囊）

---

## 本地 JSON 图标插件

无需写代码或运行常驻进程，即可直接在菜单栏展示任意 Shell 钩子或工具状态。内置 **5 套一键模板**（`git-branch`、`docker-containers`、`pomodoro-focus`、`ci-build-status`、`ai-token-quota`）：

- **加载目录**：`~/Library/Application Support/Torus/IconPlugins/<plugin-id>/`
- **安全边界**：只读 JSON 解析、单文件 `64 KB` 上限、拦截符号链接与 `..` 路径穿越、绝不执行外部命令。

<details>
<summary>最简插件结构示例（<code>manifest.json</code> + <code>data.json</code>）</summary>

`manifest.json`：

```json
{
  "id": "git-branch",
  "name": "Git Active Branch",
  "label": "GIT",
  "refreshIntervalSeconds": 3,
  "dataFile": "data.json"
}
```

`data.json`：

```json
{
  "title": "GIT",
  "value": "main",
  "accentHex": "#0A84FF",
  "tooltip": "Git: main"
}
```

</details>

---

## 快速开始

### 系统与构建要求

- **运行环境**：macOS 14.0（Sonoma）及以上，原生支持 Apple Silicon 与 Intel
- **源码构建**：Xcode 16+ / Swift 6 工具链、`cc` 与 `python3`

### 1. 下载 DMG 安装

1. 前往 [GitHub Releases](https://github.com/LunvexAI/Torus/releases/latest) 下载 `Torus-1.1.0.dmg`（及可选 `Torus-1.1.0.dmg.sha256`）。
2. 双击挂载 `.dmg`，将 **Torus.app** 拖入 **Applications（应用程序）**。
3. **首次打开放行 Gatekeeper**：开源社区版采用 Ad-hoc 签名，未购买付费 Apple 公证服务。拖拽后打开「终端」执行一次（或在 **系统设置 → 隐私与安全性** 点击 **仍要打开**）：

   ```bash
   xattr -cr /Applications/Torus.app && open /Applications/Torus.app
   ```

> [!TIP]
> **可选推荐：保留定位、蓝牙与辅助功能授权 across 覆盖升级**
> 每次纯 Ad-hoc 打包的二进制哈希不同，覆盖升级后 macOS TCC 会重新要求授权。挂载 DMG 并把 `Torus.app` 拖入 `/Applications` 后，可在终端运行一次内置脚本绑定本机可复用签名证书（`"Torus Local Signer"`）：
> ```bash
> bash /Volumes/Torus*/Local-Sign-Torus.command
> ```
> 详细图文步骤见 **[安装与本机固定签名完整指南](docs/zh-Hans/INSTALL_GUIDE.md)**。

### 2. 从源码构建、测试与打包

```bash
git clone https://github.com/LunvexAI/Torus.git
cd Torus

# 运行 C 硬件桥接测试 + Swift 6 全量单元测试
bash scripts/verify-local.sh

# 运行发布前全量预检（5 语键值对齐、图标、Sparkle/Cask 校验、单测、PowerHelper 自检）
bash scripts/release-preflight.sh

# 本地打通用二进制 .app 与 .dmg（默认纯 Ad-hoc 签名，不捕获本机开发证书）
VERSION=1.1.0 REQUIRE_SIGNING=0 bash scripts/release.sh
```

> [!NOTE]
> **非沙盒分发与 Sparkle 状态透明声明**
> - 由于 `IOAVService`（DDC/CI）、`AppleSMC` 与网络诊断接口需要直接硬件访问，[Config/Torus.entitlements](Config/Torus.entitlements) 配置 `com.apple.security.app-sandbox = false`，定位为非沙盒直发应用。
> - 仓库内的 [Cask/torus.rb](Cask/torus.rb) 仅为模板；执行 `scripts/release.sh` 后才会产出带真实 SHA-256 的 `dist/torus.rb`。
> - 仓内不内置占位 Sparkle 公钥；仅当打包传入 `SPARKLE_PUBLIC_ED_KEY` 与 `SPARKLE_FEED_URL` 时激活 Sparkle，否则自动使用 GitHub Releases 检查与本地安装流程。详见 [docs/zh-Hans/SPARKLE_AND_DISTRIBUTION.md](docs/zh-Hans/SPARKLE_AND_DISTRIBUTION.md)。

---

## 常见问题排查

<details>
<summary><strong>1. 双击提示“无法验证开发者”或“应用已损坏”</strong></summary>

开源发行版采用 Ad-hoc 签名，请先将 `Torus.app` 拖入 `/Applications` 后在终端执行：

```bash
xattr -cr /Applications/Torus.app && open /Applications/Torus.app
```

</details>

<details>
<summary><strong>2. 覆盖更新后定位、蓝牙或辅助功能失效</strong></summary>

前往 **系统设置 → 隐私与安全性** 关闭再重开对应开关；或在覆盖升级后运行一次 DMG 内的 `Local-Sign-Torus.command` 复用本机固定证书签名。

</details>

<details>
<summary><strong>3. Wi-Fi 名称显示为隐藏或无法读取</strong></summary>

自 macOS 14 起系统限制必须授予 **定位服务** 权限才能读取 Wi-Fi SSID，请在 **系统设置 → 隐私与安全性 → 定位服务** 中勾选 **Torus**。

</details>

<details>
<summary><strong>4. 外接显示器无法调节 DDC/CI 或电源助手显示未捆绑</strong></summary>

若扩展坞或线材阻断 I2C 通信，Torus 会自动启用 **软件 Gamma 调暗回退**；`TorusPowerHelper` 需从完整 `.app` 包（例如 `/Applications/Torus.app`）启动并在 **系统设置 → 登录项** 允许。

</details>

---

## 系统权限与隐私透明说明

零遥测、零云端上传、零静默唤醒。所有系统探针全部在你的 Mac 本地运行：

| 权限 / 能力 | 用途说明 | 是否必需 | 隐私与安全边界 |
| :--- | :--- | :--- | :--- |
| **蓝牙** | 读取已连接外设分体电量与切换音频输出 | 可选 | 仅本地 HID / IOBluetooth 查询 |
| **定位服务** | 满足 macOS 14+ 系统要求以读取当前及周边 Wi-Fi 名称 | 可选 | 不记录、不存储、不上传任何经纬度坐标 |
| **本地网络** | 读取活跃网卡局域网 IPv4 地址与链路参数 | 可选 | 仅在网络卡片本地展示，绝不外发 |
| **辅助功能** | 启用剪贴板自动粘贴或队列粘贴时向焦点窗口发送 `⌘V` | 可选 | 零按键记录，自动过滤密码管理器隐私字段 |
| **自动化 (Apple Events)** | 读取正在运行的 Music / Spotify / 浏览器音视频曲目 | 可选 | 默认关闭，绝不冷启动未运行的软件 |
| **屏幕录制** | 仅用户手动触发 **区域截图转贴图 / OCR** 时调用 | 可选 | 零后台截图与录制行为 |
| **特权电源助手** | `SMAppService` 守护进程，用于调节高低电量模式与充电上限 | 可选 | 需登录项显式授权，严格 `SecCode` 验签，空闲 120s 自动退出 |

---

## 工程架构与开源贡献

```mermaid
flowchart TB
    App["Torus (AppKit / SwiftUI 驾驶舱 / 8 频道设置 / 三阶段与 Sparkle 2 更新器)"]
    Core["TorusCore (Providers / Coordinator / Models / OmniWidgetRenderer)"]
    Proto["TorusPowerHelperProtocol (XPC v4 契约 / pmset 纯解析器)"]
    Bridge["TorusHardwareBridge (C / Mach / IOKit / AppleSMC / IOHID / DDC-CI)"]
    Helper["TorusPowerHelper (可选 SMAppService 特权电源守护进程)"]

    App --> Core
    App --> Proto
    App --> Bridge
    Core --> Bridge
    Core --> Proto
    Helper --> Proto
```

| 文档 | 内容说明 |
| :--- | :--- |
| [docs/zh-Hans/AGENTS.md](docs/zh-Hans/AGENTS.md) | 工程诚实守则、5 语言一致性校验与发布硬闸门规范 |
| [docs/zh-Hans/INSTALL_GUIDE.md](docs/zh-Hans/INSTALL_GUIDE.md) | 下载放行与本机固定签名完整图文指南 |
| [docs/zh-Hans/ARCHITECTURE.md](docs/zh-Hans/ARCHITECTURE.md) | 单向深模块划分、按需调度策略与双图层图标管线 |
| [docs/zh-Hans/CONTEXT.md](docs/zh-Hans/CONTEXT.md) | 架构演进决策记录（ADR-001 ~ ADR-006） |
| [docs/zh-Hans/DATA_DRIVEN_ICON_SPEC.md](docs/zh-Hans/DATA_DRIVEN_ICON_SPEC.md) | 主图标几何参数、色彩编码与品牌蓝程序坞图标规范 |
| [docs/zh-Hans/SPARKLE_AND_DISTRIBUTION.md](docs/zh-Hans/SPARKLE_AND_DISTRIBUTION.md) | Universal 2 打包、Sparkle 2.x 门控与 Homebrew Cask 流程 |
| [docs/zh-Hans/CONTRIBUTING.md](docs/zh-Hans/CONTRIBUTING.md) | 开发流程、代码规范与提测自查清单 |
| [docs/zh-Hans/SECURITY.md](docs/zh-Hans/SECURITY.md) | 漏洞披露渠道及硬件接口与插件安全边界 |

- **5 语言完整同步**：内置 `zh-Hans`、`zh-Hant`、`en`、`ja`、`ko` 完整文案，并由 `PreferencesAndLocalizationTests.testLocalizationKeyParity` 自动守卫键位一致，配套 5 语文档体系（[English](README.md)、[简体中文](README_ZH.md)、[繁體中文](README_ZH_TW.md)、[日本語](README_JA.md)、[한국어](README_KO.md)）。
- 欢迎通过 [GitHub Issues](https://github.com/LunvexAI/Torus/issues) 反馈建议，或参考 [贡献指南](docs/zh-Hans/CONTRIBUTING.md) 提交 PR。

---

## 开源协议、法律声明与社区合规

| 文档 / 协议 | 内容摘要 | 链接 |
| :--- | :--- | :--- |
| **Apache License 2.0** | 宽松开源协议：允许商用、修改与分发，明确包含专利授权与反制、不授予商标权、修改留痕及 `NOTICE` 声明要求 | [LICENSE](LICENSE) · [NOTICE](NOTICE) |
| **隐私政策** | 零遥测、零数据分析、100% 本机处理，逐项披露 7 项 macOS 权限边界与本地数据清理方式 | [docs/zh-Hans/PRIVACY.md](docs/zh-Hans/PRIVACY.md) |
| **服务条款与硬件免责声明** | Apache 2.0「按现状」免责声明，以及 AppleSMC 充电上限、DDC/CI、合盖防休眠与本机自签名提示 | [docs/zh-Hans/TERMS.md](docs/zh-Hans/TERMS.md) |
| **安全策略** | 非沙盒架构安全红线、特权助手 `SecCode` 校验规则及漏洞私密报告入口（`torus@lunvexai.com`） | [docs/zh-Hans/SECURITY.md](docs/zh-Hans/SECURITY.md) |
| **行为准则** | Contributor Covenant v2.1 开源社区协作与行为规范 | [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) |
| **版本更新日志** | 中英文双语版本发布记录（`v1.1.0`） | [CHANGELOG.md](CHANGELOG.md) |

- **第三方商标声明**：Torus 为独立开源软件项目，与 Apple Inc. 不存在隶属、赞助或官方合作关系；文中提及的 `macOS`、`Apple Silicon`、`AirPods` 等名称均归各自权利人所有。
- **联系我们**：`torus@lunvexai.com` · 官方网站：[https://torus.lunvexai.com](https://torus.lunvexai.com)

---

## 致谢

感谢 [LINUX DO](https://linux.do/) 社区的支持与开源分享精神。

---

<div align="center">
  基于 <a href="LICENSE">Apache License 2.0</a> 开源发布 &nbsp;·&nbsp; Copyright &copy; 2026 LunvexAI / Torus contributors
</div>
