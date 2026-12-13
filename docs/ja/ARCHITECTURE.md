> **言語**: [English](../ARCHITECTURE.md) · [简体中文](../zh-Hans/ARCHITECTURE.md) · [繁體中文](../zh-Hant/ARCHITECTURE.md) · **日本語** · [한국어](../ko/ARCHITECTURE.md)

# Torus アーキテクチャ設計 (ARCHITECTURE.md)

> **実装コードの単一事実源 (Single Source of Truth)**。設計判断履歴は [CONTEXT.md](CONTEXT.md) を参照してください。

---

## 1. レイヤー境界（厳格な単方向依存）

```text
Torus (AppKit / SwiftUI コックピット・8チャンネル設定・クリップボードパネル・Sparkle 2・AppIntents)
  └──> TorusCore (Swift 6 Strict Concurrency: Providers, OmniDemandCoordinator, Models, OmniWidgetRenderer)
         └──> TorusHardwareBridge (C / Mach / IOKit / AppleSMC / IOHID / DDC-CI) & TorusPowerHelperProtocol / TorusPowerHelper (XPC v4)
```

---

## 2. データフロー

```mermaid
flowchart LR
    HW["ハードウェア & OS API\n(Mach / IOKit / AppleSMC / IOHID / sysctl / CoreAudio / IOAVService / CGDisplay)"]
    C["TorusHardwareBridge (C)"]
    P["TorusCore Providers & Gates"]
    D["OmniDemandCoordinator + OmniCoalescer (150ms)\n(.idle / .backgroundTelemetry / .panelActive)"]
    S["MainActor Scene State (OmniSceneState)"]
    R["OmniWidgetRenderer (Dual-Layer NSImage / Dock Tile)"]
    UI["NSStatusItem (1-14 スロット) + OmniAnchoredPanel + 8 チャンネル設定"]

    HW --> C --> P
    HW --> P
    P --> D --> S
    S --> R --> UI
    UI -- ユーザー操作 / DDC リードバック & Gamma フォールバック --> P
```

---

## 3. イベント駆動・ゼロポーリング・DDC/CI・Liquid Glass

- **Swift 6 厳格並行性と分離**：ブロッキングなシステムコール（`ps`、`system_profiler`、`pmset`、CoreAudio 等）は `@MainActor` から切り離し、`OmniHardwareIOGate` のシリアルキュー＋タイムアウト保護と `OmniBoundedProcessRunner` で安全に実行します。
- **需要駆動スケジューリング (ADR-004)**：`OmniDemandCoordinator` が `.idle` / `.backgroundTelemetry` / `.panelActive` を管理し、画面スリープ通知（`screensDidSleepNotification`）で即座にポーリングを停止します。
- **正確な外付けディスプレイ DDC/CI**：`VendorNumber` / `ModelNumber` / `SerialNumber` で対象を特定し、VCP `0x10` / `0x62` 書き込み後の実測リードバックを検証します。非対応モニタ向けにはソフトウェア Gamma 調光（下限 `0.25`）を提供し、終了時に ColorSync 設定を復元します。
- **macOS 26 Liquid Glass と後方互換性**：ナビゲーション／操作層には `NSGlassEffectView` / `GlassEffectContainer` と待機 GPU 負荷ゼロのスライドレンズを採用し、カード面は高可読な中立サーフェスを維持します。macOS 14–15 や「透明度を下げる」設定では自動的にネイティブ代替表現へフォールバックします。
- **非サンドボックス構成＆5 言語一致**：[Config/Torus.entitlements](../../Config/Torus.entitlements) は `app-sandbox = false`・`automation.apple-events = true` を指定し、`PreferencesAndLocalizationTests.testLocalizationKeyParity` により 5 言語のキー整合性を自動保証しています。
