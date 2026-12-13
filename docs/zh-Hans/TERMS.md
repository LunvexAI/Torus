> **语言**: [English](../../TERMS.md) · **简体中文** · [繁體中文](../zh-Hant/TERMS.md) · [日本語](../ja/TERMS.md) · [한국어](../ko/TERMS.md)

# 服务条款与硬件免责声明 (Terms of Use)

生效日期：2026 年 12 月 13 日

当你下载、编译、安装、使用 **Torus（环枢）**（以下简称“本软件”）或访问 `https://torus.lunvexai.com` 时，即视为你已阅读、理解并同意除 [Apache License 2.0](../../LICENSE) 之外的以下条款。

---

## 一、开源许可协议 (Apache License 2.0)

本软件依据 **Apache License, Version 2.0**（[LICENSE](../../LICENSE)）发布。你可以自由使用、复制、修改、分发本软件，前提是保留原始版权与许可文本、在衍生作品中保留 [NOTICE](../../NOTICE) 归属声明、在修改过的源文件中显著标注改动说明，并遵守 Apache 2.0 第 3 节（专利授权与反制）及第 6 节（不授予商标使用权）的规定。

---

## 二、“按现状”免责声明

如 Apache 2.0 协议第 7 条与第 8 条所规定，本软件**“按现状”（"AS IS"）提供，不附带任何明示或暗示的担保或条件**，包括但不限于所有权、不侵权、适销性或特定用途适用性担保。任何贡献者均不对因使用或无法使用本软件而产生的直接、间接、特殊、附带或后果性损害承担责任。

---

## 三、底层硬件与系统控制风险提示

Torus 直接调用 macOS 底层硬件与电源接口（`IOKit`、`AppleSMC`、`IOAVService` DDC/CI、`CoreAudio`、`ColorSync` 及可选 `SMAppService` `pmset` 控制）。由于不同机型、系统版本、扩展坞及显示器固件存在客观差异：

- **AppleSMC 硬件充电上限（`TorusPowerHelper`）**：通过可选特权守护进程写入 SMC 键（`CH0B` / `CH0C` / `BCLM`）会调整系统充电行为直至恢复。尽管 Torus 内置了迟滞保护、退出/关闭自动恢复与 read-back 回读校验机制，**是否启用特权电源写控及其风险仍由你自行评估并承担**。
- **防休眠保活与合盖不休眠**：开启常亮防休眠尤其是外接电源合盖不休眠后，若在密闭内胆包或散热受限环境下持续高负载运行，可能导致设备显著升温。请留意设备散热与通风。
- **外接显示器 DDC/CI 与软件 Gamma 回退**：并非所有扩展坞、视频线缆与显示器固件都完整遵守 I2C DDC/CI 协议。若显示器固件对标准 VCP 指令存在异常或卡顿，请改用软件 Gamma 调暗回退，必要时重新插拔显示器电源以复位 OSD。
- **本地 JSON 图标插件**：Torus 仅以只读方式解析 `data.json`（上限 `64 KB`）且绝不派生外部命令；如果你自行在本机运行外部脚本生成该 JSON 数据文件，相关脚本的安全与合法性由你自行负责。

---

## 四、分发、签名与本机自签名说明

- 官方源码唯一托管仓库为 `https://github.com/LunvexAI/Torus`。
- 社区开源版本采用纯 **Ad-hoc 签名**（未购买付费 Apple Developer ID 签名与公证服务），首次运行需由用户在系统提示后手动放行（如 `xattr -cr /Applications/Torus.app` 或前往「系统设置 → 隐私与安全性」点击「仍要打开」）。
- 使用 [scripts/local-resign.sh](../../scripts/local-resign.sh) 生成的 `Torus Local Signer` 证书仅保存在**你本机的登录钥匙串中**，仅用于在本地跨版本升级时保留 TCC 授权，随时可通过「钥匙串访问」删除撤销。

---

## 五、第三方商标声明

Torus 为独立开源软件项目，**与 Apple Inc. 或任何硬件/流媒体厂商不存在隶属、赞助或官方合作关系**。

文档或集成说明中提及的 `macOS`、`Apple Silicon`、`AirPods`、`Apple Music`、`Apple Intelligence`、`AppKit`、`SwiftUI`、`Spotify`、`YouTube`、`Bilibili` 等名称与商标均归各自权利人所有，仅用于客观描述兼容能力。

---

## 六、联系方式

关于开源授权、条款或版权归属的咨询，请联系：`torus@lunvexai.com`。
