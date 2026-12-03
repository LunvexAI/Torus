<div align="center">

<img src="docs/assets/torus-icon.png" alt="Torus App Icon" width="120" height="120" />

<h1>Torus（环枢）</h1>

<p><strong>原生 macOS 菜单栏状态感知与硬件控制中枢</strong><br />将防休眠、AppleSMC 功耗、网络测速、音频蓝牙、外接屏 DDC/CI、SQLite 剪贴板与性能遥测融合为一体</p>

<p>
  <a href="README.md">English</a> &nbsp;·&nbsp; <strong>简体中文</strong>
</p>

<p>
  <a href="https://github.com/LunvexAI/Torus/releases/latest"><img src="https://img.shields.io/github/v/release/LunvexAI/Torus?style=flat-square&label=Release&color=059669" alt="Latest Release" /></a>
  <a href="https://github.com/LunvexAI/Torus/actions/workflows/release.yml"><img src="https://img.shields.io/github/actions/workflow/status/LunvexAI/Torus/release.yml?branch=main&style=flat-square&label=CI%20Build" alt="CI Build" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20Sonoma-111827?style=flat-square" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-6.0%20Strict-059669?style=flat-square" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/Arch-Universal%202-1F2937?style=flat-square" alt="Universal 2" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-0284C7?style=flat-square" alt="MIT License" /></a>
</p>

<p>
  <a href="#核心优势">核心优势</a> &nbsp;·&nbsp;
  <a href="#实机预览">实机预览</a> &nbsp;·&nbsp;
  <a href="#11-大模块与-12-类可选胶囊">功能矩阵</a> &nbsp;·&nbsp;
  <a href="#本地-json-图标插件">图标插件</a> &nbsp;·&nbsp;
  <a href="#快速开始">快速开始</a> &nbsp;·&nbsp;
  <a href="#安装与常见问题处理">常见问题</a> &nbsp;·&nbsp;
  <a href="#系统权限与隐私透明说明">权限说明</a> &nbsp;·&nbsp;
  <a href="#架构与工程规范">工程架构</a>
</p>

</div>

---

**Torus（环枢）** 是专为现代 Mac（Apple Silicon & Intel）打造的全能菜单栏状态台与硬件控制中枢。应用主体基于 **Swift 6 + AppKit / SwiftUI + C/IOKit** 原生构建，在单一 `NSStatusItem` 合体多胶囊图标与 **Liquid Glass Bento 驾驶舱** 之中，统一承载 **11 大核心模块** 与 **12 类按需扩展状态胶囊**。

---

## 核心优势

| 原生极简架构 | 单载体合体多胶囊 | 真实硬件直读与零轮询 | 工程透明与隐私克制 |
| :--- | :--- | :--- | :--- |
| 纯原生 Swift 6 + C/IOKit/Mach 实现，无 Electron/WebView 驻留开销，macOS 26 原生承载 `NSGlassEffectView` 并向下兼容 macOS 14+。 | 默认仅展示单枚 `OmniRing` 对称微环以节约刘海屏空间；按需开启额外胶囊并统一合体绘制，彻底消除系统 16–24pt 多图标冗余留白。 | 硬件控制先写后回读校验、绝不伪造成功态；严格遵循 ADR-004，熄屏零轮询、仅在展开或开启对应胶囊时按需采样传感器。 | 零埋点、零远程遥测；支持本地只读 JSON 胶囊插件（64 KB 限制与软链隔离）；提供 5 套语言包与完整中/英文文档体系。 |

---

## 实机预览

<table>
  <tr>
    <td width="50%" align="center">
      <strong>Liquid Glass Bento 实时驾驶舱</strong><br />
      <sub>支持紧凑 / 全景（500×840）/ 宽屏双栏三档尺寸与手势拖拽排序</sub><br /><br />
      <img src="docs/assets/screenshots/zh/console-cockpit.png" alt="Torus Bento 实时控制台" width="380" />
    </td>
    <td width="50%" align="center">
      <strong>OmniRing 微环解析与 12 类多胶囊图鉴</strong><br />
      <sub>外环、中心槽位与底部指示即时映射电量、网络、音量与硬件状态</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-icon-guide.png" alt="OmniRing 状态与多胶囊图鉴" width="460" />
    </td>
  </tr>
</table>

<table>
  <tr>
    <td width="50%" align="center">
      <strong>布局、多胶囊开关与刘海屏宽度预警</strong><br />
      <img src="docs/assets/screenshots/zh/settings-icons-capsules.png" alt="图标与多胶囊开关设置" width="460" />
    </td>
    <td width="50%" align="center">
      <strong>音频外设、蓝牙接管与 DDC/CI 显示器调光</strong><br />
      <img src="docs/assets/screenshots/zh/settings-hardware-display.png" alt="硬件与显示器控制设置" width="460" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>11 大模块拖拽重排、显隐控制与双材质切换</strong><br />
      <img src="docs/assets/screenshots/zh/settings-panels-layout.png" alt="面板布局与显示设置" width="460" />
    </td>
    <td width="50%" align="center">
      <strong>独立 SQLite 剪贴板工作台与粘贴栈规则</strong><br />
      <img src="docs/assets/screenshots/zh/settings-clipboard.png" alt="剪贴板工作台设置" width="460" />
    </td>
  </tr>
</table>

<details>
<summary>展开查看更多界面截图（槽位快速定制与电池功耗设置）</summary>
<br />
<table>
  <tr>
    <td width="42%" align="center">
      <strong>控制台内「槽位与设置」快捷页</strong><br />
      <sub>快速切换 5 套强调色、控制台尺寸与 Dock 瓷贴风格</sub><br /><br />
      <img src="docs/assets/screenshots/zh/console-quick-customize.png" alt="控制台槽位与快速定制" width="340" />
    </td>
    <td width="58%" align="center">
      <strong>电池告警阈值、功耗流向与特权助手</strong><br />
      <sub>诚实校验硬件充电上限与 SMAppService 守护进程状态</sub><br /><br />
      <img src="docs/assets/screenshots/zh/settings-battery-power.png" alt="电池与功耗设置" width="460" />
    </td>
  </tr>
</table>
</details>

---

## 11 大模块与 12 类可选胶囊

### 控制台 11 大核心模块

| 模块 | 底层技术栈 | 核心能力摘要 |
| :--- | :--- | :--- |
| **防休眠保活 (`awake`)** | `IOPMAssertion` | 锁屏保活 / 屏幕常亮切换、预设倒计时、低电量阈值自动熔断（5%–50%） |
| **电池与功耗流向 (`battery`)** | `IOKit` + `AppleSMC` + `SMAppService` | 适配器输入 / 电池充放 / 整机 (`PSTR`) / 背光 / USB-C 功率流向、双源协同视图、1 分钟 CPU+GPU 能耗排行、可选特权电源助手 (`TorusPowerHelper`) |
| **网络与实时测速 (`network`)** | `sysctl` 64 位计数 + `CoreWLAN` + `NWPathMonitor` | 避免 32 位溢出的实时吞吐曲线、Wi-Fi 三段列表、定位授权透明引导、「互联网共享」入口、局域网 IPv4 复制 |
| **VPN 与代理 (`vpn`)** | `SystemConfiguration` + Darwin `proc_name` | 识别系统 VPN、活跃 `utun` 接口、HTTP/HTTPS/SOCKS5/PAC 代理及常见 TUN 客户端进程 |
| **主音量与音频输出 (`volume`)** | `CoreAudio` + `AudioToolbox` | 菜单栏悬停滚轮步进调音（支持反转）、设备隐藏排序、蓝牙三态音量着色 |
| **音频输入与麦克风 (`audioInput`)** | `CoreAudio` | 增益调节、一键静音、真实占用「使用中」检测及输入设备整理 |
| **蓝牙外设 (`bluetooth`)** | `IOBluetooth` + `pmset` | 多品牌耳机与键鼠实时电量、AirPods 左耳/右耳/充电盒独立电量及充电徽标、降噪切换、低电量防抖提醒 |
| **键盘与输入法 (`inputSource`)** | `Carbon` TIS | 实时监听输入法与 Caps Lock 状态、快速切换及拼音中心字标 |
| **系统控制与显示器 (`systemControls`)** | `AVService` DDC/CI + `DisplayServices` + `ColorSync` | 内建屏亮度调节、多台外接屏按 Vendor/Model/Serial 定向读写 `VCP 0x10` / `0x62`、软件 Gamma 降暗回退、BetterDisplay 防冲突检测与全局热键 |
| **剪贴板工作台 (`clipboard`)** | `SQLite3` (WAL) + `Vision` OCR | 1–999 条多 UTI 原始数据持久化、后台图像 OCR、多选顺序粘贴栈（`⌘V` 依次出栈）、混合/精确/模糊/正则检索与三维隐私过滤 |
| **设备性能与传感器 (`systemVitals`)** | `Mach` + `IOAccelerator` + `IOHID` + `IOReport` | CPU/均载、内存四分项与 `kern.memorystatus_level` 压力百分比、GPU、温度/风扇、磁盘吞吐、Apple Silicon DCP 帧率、5 分钟缓存预填与 4 维 Top 进程 |

### 菜单栏 12 类按需扩展胶囊

默认仅显示主图标；可在「新手引导」或「设置 → 图标与胶囊」中按需开启以下任意组合（内置 **极简 / 开发者 / 全量遥测** 预设及 14"/16" 刘海屏总宽预警）：

- `clipboard`（剪贴板浮窗入口） · `cpu` · `gpu` · `memory`（RAM） · `network`（上下行双行网速） · `temperature`（TEMP） · `fps`（DCP 硬件帧率） · `disk`（SSD） · `power`（PWR / BAT） · `focusMic`（麦克风守卫） · `vitals`（综合性能微环） · `plugin`（自定义只读 JSON 徽标）

### 交互体验与深度定制能力

- **状态栏与 Dock 精细交互**：支持状态栏图标尺寸调节（`16–26pt`）与 3 档外环粗细、鼠标悬停 `0.2s` 预览展开控制台、悬停滚轮快速调音（支持步进与方向反转）、右键 7 项快捷菜单，以及 4 种背景风格（跟随系统 / 深色 / 浅色 / 透明玻璃）且随主题色自动联动的 Dock 瓷贴模式。
- **驾驶舱与视觉设计器**：提供紧凑（`472×640`）/ 全景（`500×840`）/ 宽屏双栏（`660×780`）三档尺寸、毛玻璃与高对比纯色双材质、5 套主题强调色、10 种零 I/O 状态模拟器，以及包含待机外接电源和 AirPods 左右耳独立色彩在内的 11 项精细配色设计器。
- **全局热键、配置迁移与免打扰更新**：集成基于 Carbon `RegisterEventHotKey` 的全局快捷键（呼出面板 / 剪贴板 / 防休眠 / 麦克风静音）与冲突检测、偏好设置 JSON 导出/导入（`Torus-Settings.json`），以及全屏应用独占时的更新检查/重启自动顺延。

---

## 本地 JSON 图标插件

第 12 枚插件胶囊允许用户通过纯静态 JSON 文件自定义菜单栏微标，无需编译代码或执行外部脚本：

- **默认读取目录**：`~/Library/Application Support/Torus/IconPlugins/<plugin-id>/`
- **安全边界**：强制只读，单文件上限 `64 KB`，自动拦截符号链接与 `..` 路径穿越，绝不派生任何子进程。

<details>
<summary>查看最小化 plugin 示例（<code>manifest.json</code> + <code>data.json</code>）</summary>

`manifest.json`：

```json
{
  "id": "ping-monitor",
  "name": "Gateway Latency",
  "version": "1.0.0",
  "label": "PING",
  "unit": "ms",
  "maxLength": 16
}
```

`data.json`：

```json
{
  "value": "12ms",
  "tone": "good",
  "tooltip": "Gateway RTT 12ms"
}
```

</details>

---

## 快速开始

### 环境要求

- **操作系统**：macOS 14.0（Sonoma）或更高版本（Apple Silicon / Intel）
- **源码构建工具**：Xcode 16+ / Swift 6 工具链、`cc` 与 `python3`

### 1. 直接下载 DMG 安装包

1. 前往 [GitHub Releases](https://github.com/LunvexAI/Torus/releases/latest) 下载 `Torus-1.0.0.dmg`（以及可选的 `Torus-1.0.0.dmg.sha256` 校验文件）。
2. 如需核验安装包完整性，可在终端运行：

   ```bash
   shasum -a 256 -c Torus-1.0.0.dmg.sha256
   ```

3. 双击挂载 `.dmg` 镜像，将 **Torus.app** 拖拽至 **Applications** 快捷方式文件夹。
4. 从「应用程序」启动 **Torus** 即可在顶部菜单栏激活环枢控制台。

> [!IMPORTANT]
> **签名与公证状态说明**
> - 当前社区版 `v1.0.0` 安装包为 **Universal 2（`arm64` + `x86_64`）通用架构**，采用 **ad-hoc 签名**（暂未经过 Apple Developer ID 签名与公证）。
> - 首次下载打开时，macOS Gatekeeper 安全机制会拦截或提示未验证开发者，请按下方 [安装与常见问题处理](#安装与常见问题处理) 指引放行后即可正常使用。

### 2. 本地全量测试与发布前预检

```bash
git clone https://github.com/LunvexAI/Torus.git
cd Torus

# 运行 C 硬件桥接测试 + Swift 单元测试（9 个测试套，182 项断言）
bash scripts/verify-local.sh

# 运行全量发布前预检（校验 5 语键一致性、AppIcon、Sparkle/Cask 配置、单测与 TorusPowerHelper 自检）
bash scripts/release-preflight.sh
```

> 若本地处于受限终端沙盒环境，命令中保留 `--disable-sandbox` 即可正常通过 SwiftPM manifest 编译；在 CI 环境中无需附加该参数。

### 3. 本地打包运行与正式签名公证发布

```bash
# 本地生成未公证的 ad-hoc 调试版 .app 与 .dmg（仅用于本地调试，不写入 .release-ready，不可对外发布）
VERSION=1.0.0 REQUIRE_SIGNING=0 bash scripts/release.sh
open -n dist/Torus.app

# 正式签名 + Apple Notary 公证 Universal 2 发布（需配置真实 Developer ID 证书与 notarytool 凭据）
DEVELOPER_ID_APPLICATION="Developer ID Application: <Your Name> (<TEAMID>)" \
NOTARY_KEYCHAIN_PROFILE="<keychain-profile>" \
bash scripts/release.sh
```

> [!NOTE]
> **分发路线与 Homebrew Cask 状态说明**
> - Torus 需要直接读取 `IOAVService`、`AppleSMC` 与网络底层接口，采用 **非沙盒 Developer ID 公证直发架构**（[Config/Torus.entitlements](Config/Torus.entitlements) 配置 `com.apple.security.app-sandbox = false`），不面向 Mac App Store 沙盒分发。
> - 仓库内的 [Cask/torus.rb](Cask/torus.rb) 为模板文件；执行 `scripts/release.sh` 后会生成填入真实 DMG SHA-256 的 `dist/torus.rb`。
> - `Package.swift` 已集成 Sparkle `>= 2.6.0`；仓内不预置假公钥，仅在正式打包注入 `SPARKLE_PUBLIC_ED_KEY` 与 `SPARKLE_FEED_URL` 后激活应用内自动更新，未注入时自动降级为仅由用户主动触发的 GitHub Releases API 版本比对。完整说明见 [docs/SPARKLE_AND_DISTRIBUTION.md](docs/SPARKLE_AND_DISTRIBUTION.md)。

---

## 安装与常见问题处理

如果在安装或日常使用过程中遇到系统安全拦截、权限未生效或硬件兼容问题，可按下列排查方案处理：

<details open>
<summary><strong>1. 打开时提示「无法验证开发者」或「Torus 已损坏，无法打开」（Gatekeeper 拦截）</strong></summary>

由于当前社区发布包尚未配置 Apple Developer ID 公证，从浏览器下载的 DMG 会被 macOS 自动附加隔离属性（`com.apple.quarantine`）：

- **方法 A（终端命令一步放行，推荐）**：将 `Torus.app` 拖入 `/Applications` 后，在终端执行：

  ```bash
  xattr -cr /Applications/Torus.app
  open /Applications/Torus.app
  ```

- **方法 B（系统设置图形化放行）**：先双击打开一次 `Torus.app` 并点击弹窗中的「取消/完成」，随后进入 **系统设置 → 隐私与安全性**，向下滚动至 **安全性** 区域，点击 **仍要打开** 即可。

</details>

<details>
<summary><strong>2. Wi-Fi 网络名称（SSID）显示隐藏或为空</strong></summary>

自 macOS 14（Sonoma）起，Apple 将当前 Wi-Fi 名称及周边网络扫描归类为定位隐私保护数据：

- 前往 **系统设置 → 隐私与安全性 → 定位服务**，打开 **Torus** 的开关。
- Torus 仅将此权限用于展示网络名称，绝不记录、存储或上传任何位置坐标。

</details>

<details>
<summary><strong>3. 蓝牙外设列表或耳机电量未显示</strong></summary>

- 前往 **系统设置 → 隐私与安全性 → 蓝牙**，确认已允许 **Torus** 访问蓝牙。
- 部分第三方非标协议外设系统自身未上报电量特征时，Torus 会如实留空而不猜测显示假电量。

</details>

<details>
<summary><strong>4. 剪贴板「选中后自动粘贴」或顺序粘贴栈（`⌘V`）无效</strong></summary>

- 模拟键盘自动粘贴依赖系统辅助功能权限：前往 **系统设置 → 隐私与安全性 → 辅助功能**，勾选启用 **Torus**。
- **未公证版升级特别提示**：若重新打包或升级了 ad-hoc 签名版本，macOS 辅助功能列表会记住旧版签名哈希导致权限看似勾选实则失效。请先在辅助功能列表中选中 **Torus** 点击 **`-`** 删除，再点击 **`+`** 重新添加 `/Applications/Torus.app`。

</details>

<details>
<summary><strong>5. 外接显示器无法使用 DDC/CI 调节亮度或音量</strong></summary>

- 部分 MacBook 自带 HDMI 口、DisplayLink 扩展坞或非标准 USB-C 转接线在硬件层面屏蔽了 I2C DDC/CI 信号。
- 当硬件 DDC/CI 回读不可用时，Torus 会自动启用 **软件 Gamma 降暗回退**（安全限幅 `>= 0.25`，热插拔或退出应用时自动恢复 ColorSync 曲线）。
- 如果你同时安装了 **BetterDisplay**，可在 **设置 → 硬件与控制 → 外接屏控制后端** 选择 **自动协同** 或 **BetterDisplay** 以防总线控制冲突。

</details>

<details>
<summary><strong>6. 可选特权电源助手（`TorusPowerHelper`）提示「未打包」或无法启用</strong></summary>

- `SMAppService` 守护进程只能从完整 `.app` 包运行（请确保是从 `/Applications/Torus.app` 启动，而非裸终端 `swift run`）。
- 在部分高版本 macOS 上，ad-hoc 签名应用可能无法通过 `SMAppService` 特权守护进程审批；此时相关低电量/高功率快捷开关会如实保持禁用，可通过卡片内的快捷按钮直达 **系统设置 → 电池** 进行切换。

</details>

---

## 系统权限与隐私透明说明

Torus 不收集任何分析数据，所有硬件状态仅在本地采样渲染：

| 系统权限 / 能力 | 真实用途 | 是否必需 | 隐私说明 |
| :--- | :--- | :--- | :--- |
| **蓝牙** (`NSBluetoothAlwaysUsageDescription`) | 读取已连接外设（耳机、键鼠、音箱）电量与充电状态，切换音频输出 | 可选 | 仅本地读取 HID/IOBluetooth 电量特征 |
| **定位服务** (`NSLocationWhenInUseUsageDescription`) | macOS 14+ 将 Wi-Fi SSID 归为位置保护数据，仅用于显示当前与附近网络名 | 可选 | 绝不记录、存储或上传任何位置坐标 |
| **本地网络** (`NSLocalNetworkUsageDescription`) | 采集本机活跃网卡局域网 IPv4 地址与物理链路参数 | 可选 | 仅在控制台网络卡片展示 |
| **辅助功能** (Accessibility) | 仅在剪贴板浮窗开启「自动粘贴到前台应用」或顺序粘贴栈出栈时发送 `⌘V` | 可选 | 不记录键击；三维度过滤密码管理器敏感剪贴板内容 |
| **特权电源助手** (`SMAppService` LaunchDaemon) | 提供跨机型高/低功率模式与合盖防休眠控制 | 可选 | 需用户在「系统设置 → 登录项」显式批准，通过 `SecCode` 验签并 120s 空闲自动退出 |

---

## 架构与工程规范

本项目遵循严格的 **单向依赖深模块架构**（严禁反向依赖）：

```mermaid
flowchart TB
    App["Torus (AppKit / SwiftUI 控制台 / 设置 / Sparkle 2 更新器)"]
    Core["TorusCore (Providers / Coordinator / Models / OmniWidgetRenderer)"]
    Proto["TorusPowerHelperProtocol (XPC v3 契约 / pmset 纯解析器)"]
    Bridge["TorusHardwareBridge (C / Mach / IOKit / AppleSMC / IOHID / DDC-CI)"]
    Helper["TorusPowerHelper (可选 SMAppService 特权守护进程)"]

    App --> Core
    App --> Proto
    App --> Bridge
    Core --> Bridge
    Core --> Proto
    Helper --> Proto
```

### 仓库文件索引

| 文档 / 目录 | 说明 |
| :--- | :--- |
| [AGENTS.md](AGENTS.md) | 工程护栏、诚信原则、本地化一致性校验与分发红线 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | 单向模块边界、按需调度策略与渲染分层架构说明 |
| [docs/CONTEXT.md](docs/CONTEXT.md) | 架构决策记录（ADR-001 ~ ADR-006，含历史决策撤销说明） |
| [docs/DATA_DRIVEN_ICON_SPEC.md](docs/DATA_DRIVEN_ICON_SPEC.md) | `OmniRing` 几何规范与菜单栏双图层渲染设计规范 |
| [docs/SPARKLE_AND_DISTRIBUTION.md](docs/SPARKLE_AND_DISTRIBUTION.md) | Universal 2、Hardened Runtime 签名、公证与 Sparkle 密钥注入指南 |
| [CHANGELOG.md](CHANGELOG.md) | 版本演进记录 |
| [CONTRIBUTING.md](CONTRIBUTING.md) | 开源贡献指南、代码规范与 PR 验收要求 |
| [SECURITY.md](SECURITY.md) | 安全策略、漏洞私密报告与沙盒边界声明 |

---

## 多语言支持与参与贡献

- **完整内置 5 套语言包**：简体中文（`zh-Hans`）、繁體中文（`zh-Hant`）、English（`en`）、日本語（`ja`）、한국어（`ko`），覆盖应用主界面与系统权限弹窗文案，并由 `PreferencesAndLocalizationTests.testLocalizationKeyParity` 强制保证键集 100% 一致。
- 欢迎通过 [Issues](https://github.com/LunvexAI/Torus/issues) 提交缺陷报告或功能建议，提交 Pull Request 前请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md) 并确保 `bash scripts/release-preflight.sh` 全部通过。

---

<div align="center">
  基于 <a href="LICENSE">MIT License</a> 开源发布 &nbsp;·&nbsp; Copyright &copy; 2026 LunvexAI / Torus contributors
</div>
