> **言語**: [English](../../CONTRIBUTING.md) · [简体中文](../zh-Hans/CONTRIBUTING.md) · [繁體中文](../zh-Hant/CONTRIBUTING.md) · **日本語** · [한국어](../ko/CONTRIBUTING.md)

# コントリビューションガイド (Contributing to Torus)

**Torus** へのご参加ありがとうございます。コードやドキュメントを投稿する前に、[AGENTS.md](AGENTS.md) のガードレールと以下の検証手順をご確認ください。

## 開発環境要件
- macOS 14.0 (Sonoma) 以降（Apple Silicon / Intel）
- Xcode 16+ / Swift 6 ツールチェーン
- `cc` および `python3`

## 基本ルール
1. **厳格な単方向依存**：`Torus -> TorusCore -> TorusHardwareBridge`（＋ `TorusPowerHelperProtocol`）。
2. **誠実性ルール**：ハードウェア／システム操作は実測・リードバックに基づき成否を返します。画面スリープ時のポーリングは禁止です。
3. **5 言語キー整合**：`Sources/Torus/Localization/{zh-Hans,zh-Hant,en,ja,ko}.lproj/Localizable.strings` と `InfoPlist.strings` のキーを完全一致させ、emoji は含めないでください。

## ローカル検証
```bash
bash scripts/verify-local.sh
bash scripts/release-preflight.sh
```

コミュニティ行動規範については [Code of Conduct](../../CODE_OF_CONDUCT.md) をご覧ください。
