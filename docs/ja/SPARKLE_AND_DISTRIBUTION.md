> **言語**: [English](../SPARKLE_AND_DISTRIBUTION.md) · [简体中文](../zh-Hans/SPARKLE_AND_DISTRIBUTION.md) · [繁體中文](../zh-Hant/SPARKLE_AND_DISTRIBUTION.md) · **日本語** · [한국어](../ko/SPARKLE_AND_DISTRIBUTION.md)

# Torus 配布・Sparkle 2.x 自動更新・特権ヘルパー仕様

**Universal 2 (`arm64` + `x86_64`)** ビルド、署名＆公証ゲート、Sparkle 2.x デュアルソース更新、任意特権デーモン `TorusPowerHelper`、および Homebrew Cask 生成フローを定義します。

| 項目 | 仕様 | 詳細 |
| :--- | :--- | :--- |
| **アーキテクチャ** | Universal 2 (`arm64` + `x86_64`) | 本体・`TorusPowerHelper` 双方を検証 |
| **対応 OS** | macOS 14.0 Sonoma 以降 | `Package.swift` / `Config/Info.plist` / Cask で統一 |
| **自動更新** | Sparkle 2.x（鍵ゲート制御） | 有効な `SUPublicEDKey` と `SUFeedURL` のビルド時注入時のみ有効化；未設定時は GitHub Releases チェックへ安全フォールバック |
| **特権ヘルパー** | 任意 LaunchDaemon (XPC v4) | `SecCode` 検証のうえ `pmset`・AppleSMC 充電上限を実行 |
| **署名境界** | `REQUIRE_SIGNING=0` で純 Ad-hoc | 本番リリースには Developer ID + `notarytool` が必須（[Cask/torus.rb](../../Cask/torus.rb) はテンプレート） |
