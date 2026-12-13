> **语言**: [English](../../CONTRIBUTING.md) · **简体中文** · [繁體中文](../zh-Hant/CONTRIBUTING.md) · [日本語](../ja/CONTRIBUTING.md) · [한국어](../ko/CONTRIBUTING.md)

# 贡献指南 (Contributing to Torus)

感谢关注并参与 **Torus（环枢）** 开源项目。提交代码或文档前，请先花 2 分钟了解本项目的工程护栏与本地验证流程（完整规范见 [AGENTS.md](AGENTS.md)）。

## 开发环境要求

- macOS 14.0 (Sonoma) 或更高版本（Apple Silicon 或 Intel）
- Xcode 16+ / Swift 6 工具链（启用 Swift 6 严格并发隔离）
- `cc` 与 `python3`（用于 C 硬件桥接单测及预检脚本）

## 架构与代码原则

1. **单向依赖红线**：
   - `Torus` → `TorusCore` → `TorusHardwareBridge`（以及共享契约 `TorusPowerHelperProtocol`）
   - 严禁反向依赖；领域逻辑尽量下沉在 `TorusCore`，C/IOKit/Mach/SMC 系统探测下沉在 `TorusHardwareBridge`。
2. **诚信工程原则**：
   - 硬件与系统调用（如 DDC/CI 读写、`pmset` 切换、AppleSMC 充电上限、蓝牙状态修改）**必须以真实系统返回与回读为准**，禁止伪造成功状态。
   - 遵循 ADR-004：禁止在锁屏/熄屏或无需数据时引入后台常驻轮询。
3. **5 语本地化键集强制一致**：
   - 任何用户可见文案禁止硬编码，必须通过 `OmniL10n.tr("key")` / `OmniL10n.trFormat(...)` 读取。
   - 修改或新增键时，必须同时覆盖 `Sources/Torus/Localization/{zh-Hans,zh-Hant,en,ja,ko}.lproj/Localizable.strings`（权限文案同步覆盖 `Config/*.lproj/InfoPlist.strings`），严禁注入 emoji。
   - 单元测试 `PreferencesAndLocalizationTests.testLocalizationKeyParity` 会自动校验 5 套语言键集合完全相等，缺键即失败。

## 本地验证流程

在发起 Pull Request 前，请确保本地全量预检无失败：

```bash
# 运行 C 硬件桥接测试 + Swift 单元测试
bash scripts/verify-local.sh

# 运行全量发布前预检（含 5 语校验与 TorusPowerHelper 自检）
bash scripts/release-preflight.sh
```

若本机处于受限终端沙盒环境，验证脚本内已默认启用 `--disable-sandbox` 完成 SwiftPM 编译与测试。

## 提交与 Pull Request 规范

- Commit Message 建议使用清晰的英文语义前缀（如 `feat:`、`fix:`、`perf:`、`docs:`、`refactor:`、`test:`）。
- 一次 PR 聚焦解决一个明确的问题或特性，并完整填写 PR 模板中的验证清单。
- 参与社区协作请遵守 [行为准则 (CODE_OF_CONDUCT.md)](../../CODE_OF_CONDUCT.md)。
