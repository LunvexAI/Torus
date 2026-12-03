# CHANGELOG

本文档记录 **Torus（环枢）** 的版本发布与主要能力演进，遵循 Keep a Changelog 规范。

## [1.0.0] - 2026-12-03

正式发布 **Torus（环枢）v1.0.0** 首个开源版本（版本号 `1.0.0`，构建号 `100`）。

### 核心功能

- **对称 OmniRing 菜单栏图标与合体多胶囊条**
  - 单一 `NSStatusItem` 统一绘制主状态图标与按需扩展的 **12 项可选胶囊**（`clipboard`、`cpu`、`gpu`、`memory`、`network`、`temperature`、`fps`、`disk`、`power`、`focusMic`、`vitals`、`plugin`），消除系统多余留白，支持紧凑度调节、三档预设（极简 / 开发者 / 全量遥测）及刘海屏总宽风险预警。
  - 主图标实时编码电池/CPU/GPU/内存/温度负载、Wi-Fi 与多级网络状态、实时吞吐或主音量，支持鼠标悬停滚轮快速调音。
- **macOS 26 Liquid Glass Bento 控制台**
  - 支持紧凑（`472×640`）、全景（`500×840`）与宽屏双栏（`660×780`）三档尺寸、手势拖拽重排 11 个模块、5 套主题强调色（含 Dock 瓷贴联动）与无障碍高对比纯色模式。
- **11 大系统状态与硬件控制模块**
  - **防休眠保活**：系统电源断言（含屏幕常亮/锁屏保活）、预设倒计时与低电量自动熔断。
  - **电池与功耗流向**：`IOKit` 实时状态、AppleSMC 适配器/电池/整机功耗（`PSTR`）/背光/USB-C 供电拓扑、双源协同供电视图、1 分钟滑动窗口 CPU + GPU Top 10 应用能耗排行，以及可选 `SMAppService` 特权电源助手（跨版本高/低功率模式与合盖防休眠）。
  - **网络与实时测速**：`sysctl` 64 位字节计数器测速、实时波形、CoreWLAN 三段分区 Wi-Fi 列表、定位授权透明引导、「互联网共享」入口与局域网 IPv4 复制。
  - **VPN 与系统代理**：系统 VPN 隧道、`utun` 活跃接口、系统 HTTP/HTTPS/SOCKS5/PAC 代理及常见 TUN 客户端进程识别。
  - **音频输出与麦克风输入**：CoreAudio 音量/增益调节、静音控制、麦克风「使用中」占用检测、设备隐藏与自定义排序。
  - **蓝牙外设**：多品牌耳机与键鼠分部件电量与充电状态（AirPods 左耳 / 右耳 / 充电盒独立电量及充电徽标）、降噪模式切换与低电量防抖提醒。
  - **键盘与输入法**：系统输入法快速切换与 Caps Lock 状态实时感知。
  - **系统控制与显示器调光**：MacBook 内建屏亮度调节与多台外接屏按 Vendor / Model / Serial 定向读写 DDC/CI 亮度（`VCP 0x10`）与音量（`VCP 0x62`），支持软件 Gamma 降暗回退及 BetterDisplay 只读防冲突检测。
  - **独立剪贴板工作台**：基于 SQLite3（WAL 模式）持久化 1~999 条多 UTI 原始数据，支持 `Vision` 后台图片 OCR、多选顺序粘贴栈（`⌘V` 依次出栈）、混合/精确/模糊/正则搜索与三维隐私过滤规则。
  - **原生设备性能与传感器监控**：CPU/内存（含 `kern.memorystatus_level` 连续内存压力）/GPU/AppleSMC 与 `IOHIDEventSystemClient` 温度风扇/磁盘 I/O/Apple Silicon DCP 硬件帧率（`libIOReport`），遵循熄屏零轮询与快/慢分离调度策略，配备 5 分钟快照缓存与 4 维 Top 进程管理。
  - **本地只读 JSON 图标插件**：支持从 `~/Library/Application Support/Torus/IconPlugins/` 安全加载 64 KB 上限内的 `manifest.json` 与 `data.json` 自定义状态栏胶囊，带目录巡检诊断与一键示例安装。
- **工程化、多语言与发布流水线**
  - 原生支持 **简体中文、繁體中文、English、日本語、한국어** 5 套完整本地化。
  - 内建 Sparkle 2 双源检查与全屏免打扰抑制（未注入发布公钥时诚实降级为 GitHub Releases API 版本比对）、Universal 2（`arm64` + `x86_64`）打包脚本、`Cask/torus.rb` 模板与 GitHub Actions CI。
