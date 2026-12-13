> **言語**: [English](../CONTEXT.md) · [简体中文](../zh-Hans/CONTEXT.md) · [繁體中文](../zh-Hant/CONTEXT.md) · **日本語** · [한국어](../ko/CONTEXT.md)

# Torus ドメイン用語集＆アーキテクチャ決定記録 (CONTEXT.md)

* **ベースライン**: v1.0.0 Release Baseline
* **名前空間**: `Omni*`

---

## 1. ドメインモデル

* **`OmniSceneState`**: バッテリー・電力・通信速度・オーディオ・スリープ抑止・Bluetooth・DDC トポロジ・センサー・外観設定を束ねる不変 `Sendable` スナップショット。
* **`OmniSlotMapping`**: `Slot 1 (外周リング)` / `Slot 2 (中央アイコン)` / `Slot 3 (下部インジケータ)` の宣言的マッピング。
* **`OmniDemandCoordinator` / `OmniDemandToken`**: 参照カウントにより待機中および画面消灯時のゼロポーリングを強制。
* **`OmniAnchoredPanel`**: 矢印枠のない独自非アクティブ `NSPanel`（35ms 未満の高速表示、フルスクリーン空間でも安定）。
* **`OmniDockRenderKey`**: 秒単位の高頻度アニメーション位相を除外し Dock 再描画を抑えるキャッシュキー。

---

## 2. アーキテクチャ決定記録 (ADRs)

* **ADR-001**: `NSPopover` を独自 `OmniAnchoredPanel` に置換し矢印ノイズと表示遅延を解消。
* **ADR-002**: `getifaddrs`（32bit 4GiB ラップ問題）を Darwin `sysctl NET_RT_IFLIST2`（`struct if_data64` 64bit カウンタ）へ置換。
* **ADR-003**: `Template Base` と `Chromatic Overlay` の 2 レイヤー合成により壁紙反転対応と意味色表示を両立。
* **ADR-004**: 画面消灯時ポーリング完全停止により待機時 CPU 使用率 <= 0.05%、タイマー起床 <= 2 回/秒を維持。
* **ADR-005（XPC v4 実装済）**: 任意 `TorusPowerHelper`（`SMAppService.daemon`、120 秒アイドル終了）で `SecCode` 検証のうえ `pmset` 電力モード・AC クラムシェル抑止・AppleSMC 充電上限リードバック書き込みを実行。
* **ADR-006（実装済）**: 14 スロット自由並べ替えとノッチ保護（`OmniNotchOverflowGuard`）、デスクトップ／Web ブラウザ両対応の「再生中」同期、SQLite `clipboard_snippets` 永続化および手動 Vision OCR 再実行に対応。
