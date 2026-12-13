> **語言**: [English](../../CONTRIBUTING.md) · [简体中文](../zh-Hans/CONTRIBUTING.md) · **繁體中文** · [日本語](../ja/CONTRIBUTING.md) · [한국어](../ko/CONTRIBUTING.md)

# 貢獻指南 (Contributing to Torus)

感謝關注並參與 **Torus（環樞）** 開源專案。提交程式碼或文件前，請先閱讀工程護欄 [AGENTS.md](AGENTS.md) 與下方驗證規範。

## 開發環境需求

- macOS 14.0 (Sonoma) 或以上（Apple Silicon / Intel）
- Xcode 16+ / Swift 6 工具鏈（啟用 Swift 6 嚴格併發）
- `cc` 與 `python3`

## 架構與工程守則

1. **單向依賴**：`Torus -> TorusCore -> TorusHardwareBridge`（搭配共享契約 `TorusPowerHelperProtocol`），禁止反向依賴。
2. **誠信原則**：硬體與系統寫入（DDC/CI、`pmset`、AppleSMC、藍牙）必須驗證真實回傳值與回讀狀態，禁止假成功與熄屏輪詢。
3. **5 語本地化完全對等**：所有使用者可見文字皆透過 `OmniL10n.tr(...)` 讀取，並同步維護 `{zh-Hans,zh-Hant,en,ja,ko}.lproj/Localizable.strings` 與 `InfoPlist.strings`（嚴禁加入 emoji），且必須通過 `PreferencesAndLocalizationTests.testLocalizationKeyParity`。

## 本機驗證指令

```bash
bash scripts/verify-local.sh
bash scripts/release-preflight.sh
```

## Pull Request 與行為準則

- Commit 建議使用英文語意前綴（如 `feat:`、`fix:`、`docs:`、`refactor:`、`test:`）。
- 參與社群互動請遵守 [行為準則 (CODE_OF_CONDUCT.md)](../../CODE_OF_CONDUCT.md)。
