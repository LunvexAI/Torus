# Torus 发布分发、Sparkle 2.x 自动更新与特权助手规范

本文档规定 Torus 的发布分发流程，涵盖 **Universal 2 统一构建**、**硬化运行时签名与 Apple 公证**、**Sparkle 2.x 双源应用内更新（GitHub / Gitee）**、**可选特权电源守护进程 `TorusPowerHelper`**，以及 **Homebrew Cask 维护**。

---

## 1. 软件架构与契约概览

| 维度 | 规格与契约 | 说明 |
| :--- | :--- | :--- |
| **应用包结构** | `Torus.app/Contents` | 含 `MacOS/Torus`、`Frameworks/Sparkle.framework`、`Library/LaunchServices/TorusPowerHelper`、`Library/LaunchDaemons/com.torus.powerhelper.plist`、`Resources/AppIcon.icns`、`Resources/Torus_Torus.bundle`、5 语言 `InfoPlist.strings` |
| **架构切片** | Universal 2 (`arm64` + `x86_64`) | `swift build -c release --arch arm64 --arch x86_64`；`release.sh` 校验主程序与 `TorusPowerHelper` 双切片 |
| **最低系统** | macOS 14 Sonoma | `Package.swift .macOS(.v14)` / `Info.plist 14.0` / Cask `>= :sonoma` 三处一致 |
| **后台驻留** | `LSUIElement = true` | 默认纯菜单栏常驻；可通过偏好设置开启 Dock 磁贴或 2/3 号状态栏胶囊 |
| **自动更新** | **Sparkle 2.x 已集成（按需密钥门控）** | `Package.swift` 链接 Sparkle `>= 2.6.0`；仅当捆绑包内存在真实 32 字节 Base64 `SUPublicEDKey` 与 HTTPS `SUFeedURL` 时激活应用内自更新，支持 GitHub / Gitee / Proxy 线路；否则诚实回退至手动检查 GitHub Releases |
| **特权电源助手** | **可选 LaunchDaemon（XPC v3）** | 由用户显式通过 `SMAppService.daemon` 授权激活，仅执行 3 秒超时 `pmset`（低电量 / 高功率 / 合盖不休眠）并严格回读与校验主程序 `SecCode` 签名 |
| **分发渠道** | GitHub Releases + Gitee + Homebrew Cask | DMG + `dist/torus.rb` + 可选 `dist/appcast.xml` |
| **签名形态** | `dist/Torus.app` 本地调试包为 ad-hoc | `--sign -`，**不可分发**；正式包必须 Developer ID + 公证 |

---

## 2. 发布硬闸门（`scripts/release.sh`）

脚本默认 `REQUIRE_SIGNING=1`，缺任一凭据立即失败，**绝不静默降级成 ad-hoc 包冒充 Release**。

必需环境变量：
- `DEVELOPER_ID_APPLICATION`：Developer ID Application 证书名；
- `NOTARY_KEYCHAIN_PROFILE`：`notarytool store-credentials` 保存的钥匙串 profile。

可选正式 Sparkle EdDSA 发布环境变量（用于开启应用内自动更新与生成 `appcast.xml`）：
- `SPARKLE_PUBLIC_ED_KEY`：32 字节 Base64 Ed25519 公钥（由 Sparkle `generate_keys` 生成，私钥仅放 CI Secret，绝不进仓库）；
- `SPARKLE_FEED_URL`：正式 Appcast URL（默认 GitHub `https://github.com/LunvexAI/Torus/releases/latest/download/appcast.xml`）；
- `SPARKLE_ED_SIGNATURE`：由 `sign_update` 对最终签名 DMG 生成的 EdDSA 签名串；
- `SPARKLE_DOWNLOAD_URL`（可选）：覆写 `appcast.xml` 中的 DMG enclosure URL。

本地调试可显式 `REQUIRE_SIGNING=0 bash scripts/release.sh`，产出包含 Universal 2 双切片、`Sparkle.framework` 与 `TorusPowerHelper` 的 ad-hoc 调试包（不写 `.release-ready`）。

---

## 3. Homebrew Cask 维护流程

`Cask/torus.rb` 是**模板**（`sha256 :no_check`、`auto_updates false`）。
`release.sh` 在 DMG 生成并校验真实 `sha256` 后生成 `dist/torus.rb`；仅当注入真实 Sparkle 密钥并生成 `dist/appcast.xml` 时，成品 `dist/torus.rb` 的 `auto_updates` 才切换为 `true`。

---

## 4. 对外口径（不得越界）

- 系统要求：**macOS 14 Sonoma 或更高**；
- 签名：只有走完第 2 节硬闸门并产生成品 `dist/.release-ready` 才可宣称「Developer ID 签名并已公证」；本地 ad-hoc 调试包必须明确标注；
- 特权助手：`TorusPowerHelper` 完全可选且默认未启用，仅由用户在「设置 → 电池与功耗」主动注册并在系统「登录项」批准后方可执行电源写操作；笔记本拔电时自动停用合盖不休眠保护电池与散热安全。
