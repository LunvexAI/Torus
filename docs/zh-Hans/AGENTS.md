> **语言**: [English](../../AGENTS.md) · **简体中文** · [繁體中文](../zh-Hant/AGENTS.md) · [日本語](../ja/AGENTS.md) · [한국어](../ko/AGENTS.md)

# AGENTS.md — Torus 工程护栏

> 本文件为 Torus 的**开发护栏（Guardrails）**：任何自动化代理或协作者在本仓库工作前都必须先读取并遵守。
> 目标：让“做了/没做”透明、可验证，杜绝“宣称实现却假成功/未落地”的诚信风险。

## 1. 项目定位
Torus（环枢状态台）是 **macOS 菜单栏全能状态与控制中枢**：将防休眠保活、电池与功耗流向、网络与实时测速、VPN 与系统代理、音频输出与主音量、麦克风音频输入、蓝牙外设、键盘输入法、外接显示器 DDC/CI（含软件 Gamma 降暗回退）与系统控制、持久化剪贴板工作台（含 OCR 与贴图），以及原生设备性能与传感器遥测共 **11 大模块** 融合为可按需扩展的多胶囊数据驱动图标与无箭头锚定控制台。

## 2. 构建与测试（必读）
本仓库使用 SwiftPM。常规命令：

```bash
# 本地全量验证（C 硬件桥接测试 + Swift 单元测试）
bash scripts/verify-local.sh

# 单独构建与测试（若本地受沙盒拦截 SwiftPM manifest 沙箱，需加 --disable-sandbox）
swift build --disable-sandbox
swift test  --disable-sandbox

# 构建发布通用二进制（Universal 2）并打包 .dmg（可选签名/公证见环境变量）
bash scripts/release.sh
```

> 注意：在 CI（GitHub Actions `macos-latest`）上 SwiftPM **无需** `--disable-sandbox`，runner 原生支持沙箱；该 flag 仅为本地受限环境兼容。

## 3. 模块地图（深模块，依赖单向）
```text
TorusHardwareBridge       C/IOKit/Mach 硬件桥（sysctl 64 位网速、AppleSMC 功耗/温控、IOHID 传感器、IOAccelerator GPU、statfs/IOBlockStorageDriver、多屏 AVService DDC/CI）
TorusPowerHelperProtocol  主程序与特权守护进程共享 XPC 协议（v4）与 pmset 纯解析契约
TorusPowerHelper          可选 SMAppService 特权电源守护进程（低电量/高功率模式、合盖防休眠、AppleSMC 充电上限写入回读，SecCode 验签与 120s 空闲退出）
TorusCore                 业务核心：Providers（含 SystemVitals / Clipboard / LocalIconPlugin / BetterDisplay / 多品牌蓝牙 / 特权助手 / GlobalHotKey）/ Coordinator / Models / Rendering
Torus                     主程序：App（OmniAppDelegate{,+Callbacks,+AppearanceCallbacks,+HardwareSync}）+ UI（Console{+Cards,+CommandPalette,+Drilldowns} / Settings+Panes+IconDesigner / Onboarding）+ Services（Sparkle 2 双源 OmniUpdaterController / AppIntents）
```
- 单元测试分布于 `Tests/TorusHardwareBridgeCTests/test_hardware_bridge.c` 与 `Tests/TorusCoreTests/*Tests.swift`。
- 约束：依赖只能 `Torus -> TorusCore -> TorusHardwareBridge`（以及共享契约 `TorusPowerHelperProtocol`），**禁止反向依赖**。

## 4. 诚信原则（最高优先级）
1. **不假成功**：硬件/系统调用必须返回真实结果。例：DDC 发送函数必须 `return sent`，严禁 `return sent || true`。
2. **不伪架构**：若声明某能力（如特权守护进程、全局快捷键、自动更新、端侧 AI），必须**真正接线并可在测试中验证**；否则要么实现它，要么从文档与 UI 中移除相关宣称。
3. **文档即事实**：`ARCHITECTURE.md` / `CONTEXT.md` / `TICKETS.md` 描述的状态必须与代码一致；决策撤销须显式标注（见 [CONTEXT.md](CONTEXT.md) ADR-005 记录）。

## 5. 新增功能工作流
1. 在 `TorusCore` 以深模块方式落地领域逻辑（厚实现、窄接口）。
2. 同步在 `Tests/TorusCoreTests` 增加单元测试（算法/边界/世代号/持久化）。
3. 若涉及用户可见文案：
   - 在 `Sources/Torus/Localization/{zh-Hans,zh-Hant,en,ja,ko}.lproj/Localizable.strings` 及对应 `Config/<lang>.lproj/InfoPlist.strings` 增加**相同键**；
   - 通过 `OmniL10n.tr("key")` / `OmniL10n.trFormat("key", ...)` 引用，禁止硬编码用户可见字符串；
   - `PreferencesAndLocalizationTests.testLocalizationKeyParity` 会自动校验全部 5 种语言键集合完全一致，缺键即失败。

## 6. 发布与分发
- **CI**：`.github/workflows/release.yml` 在 push/main 或打 `v*` tag 时自动运行 C 硬件桥接测试、`swift test` 与 `release.sh` 打包；只有 `v*` tag 才要求签名凭据并发布 GitHub Release。
- **发布预检与硬闸门**：提交或打 tag 前可运行 `bash scripts/release-preflight.sh` 核对 5 语言包、`Config/AppIcon.icns`（由 `scripts/generate-appicon.swift` 生成）、Cask/Sparkle 诚实状态与全量单测；`scripts/release.sh` 默认 `REQUIRE_SIGNING=1`，缺 `DEVELOPER_ID_APPLICATION` / `NOTARY_KEYCHAIN_PROFILE` 立即失败；完整链路含 Universal 切片校验、Hardened Runtime 签名、`codesign --verify --strict`、app 级公证 + staple/validate、`spctl --assess`、DMG 签名与公证、`shasum -a 256`，全部通过才写 `dist/.release-ready`。
- **调试与社区 Ad-hoc 包**：显式 `REQUIRE_SIGNING=0` 产出纯 Ad-hoc 包（不写 `.release-ready`），**对外不得宣称“已 Apple 公证”**。
- **自动更新（Sparkle 2 双源就绪）**：`Package.swift` 已链接 Sparkle `>= 2.6.0`，`OmniUpdaterController` 支持 GitHub / Gitee / 代理双源 `appcast.xml` 解析；`Config/Info.plist` 不内置假密钥，只有真实设置 `SUPublicEDKey`（32 字节 Base64 Ed25519 公钥）与 `SUFeedURL`（或打包时通过环境变量注入）后才激活 `SPUStandardUpdaterController`，否则诚实降级为 GitHub Releases API 版本比对。
- **Homebrew Cask**：`Cask/torus.rb` 只是模板（`sha256 :no_check`、`auto_updates false`）；`release.sh` 会生成带真实摘要的 `dist/torus.rb`。

## 7. 禁止项与分发边界
- 禁止向用户可见字符串注入 emoji 装饰（调试 `print` 亦禁止带 emoji）。
- 禁止启动即强制弹出主面板（仅首次启动显示引导页）。
- **分发路线边界**：`Config/Torus.entitlements` 配置 `com.apple.security.app-sandbox = false`，定位为**非沙盒直发应用**（因为 DDC/CI `IOAVService*`、AppleSMC 读数与网络诊断依赖直接硬件访问），不面向 Mac App Store 沙盒分发；严禁绕过 macOS TCC（定位 / 蓝牙 / 自动化 / 辅助功能 / 屏幕录制）权限弹窗，或以伪造成功替代真实系统授权校验。
