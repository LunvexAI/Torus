> **言語**: [English](../../AGENTS.md) · [简体中文](../zh-Hans/AGENTS.md) · [繁體中文](../zh-Hant/AGENTS.md) · **日本語** · [한국어](../ko/AGENTS.md)

# AGENTS.md — Torus 開発ガイドライン

> 本ドキュメントは Torus リポジトリにおける**エンジニアリング・ガードレール**を定義します。すべてのコントリビューターおよび自動化エージェントは作業前に必ず確認・遵守してください。

## 1. プロジェクト概要
Torus は **macOS ネイティブのメニューバー統合ステータス＆ハードウェア制御ハブ** です。スリープ抑止、バッテリーと電力フロー、64bit ネットワーク通信量、VPN／プロキシ、オーディオ出力・再生中、マイク入力、Bluetooth 周辺機器、キーボード入力ソース、外付けディスプレイ DDC/CI（ソフトウェア Gamma フォールバック含む）、SQLite クリップボード／OCR／画面ピン留め、システムパフォーマンス・センサー計測の **11 モジュール** を、拡張可能なマルチカプセルアイコンとボーダレス・コックピットに統合します。

## 2. ビルドとテスト（必須）
```bash
# ローカル全体検証（C ハードウェアブリッジテスト + Swift ユニットテスト）
bash scripts/verify-local.sh

# 個別ビルド・テスト（ローカルの制限付きサンドボックス環境では --disable-sandbox を付与）
swift build --disable-sandbox
swift test  --disable-sandbox

# Universal 2 リリースバイナリと .dmg パッケージの作成
bash scripts/release.sh
```

## 3. モジュール構成（単方向依存のみ）
```text
TorusHardwareBridge       C/IOKit/Mach ハードウェアブリッジ（sysctl 64bit / AppleSMC / IOHID / IOAccelerator / DDC-CI）
TorusPowerHelperProtocol  メインアプリと特権ヘルパー間の XPC 契約（v4）および pmset パーサー
TorusPowerHelper          任意の SMAppService 特権電源デーモン（高低電力モード、クラムシェル抑止、AppleSMC 充電上限、SecCode 検証、120秒アイドル終了）
TorusCore                 ドメイン層（Providers / Coordinator / Models / Rendering）
Torus                     アプリケーション本体（App / UI / Services）
```
- 依存方向は `Torus -> TorusCore -> TorusHardwareBridge`（および共通契約 `TorusPowerHelperProtocol`）の厳格な単方向のみとし、**逆依存は禁止**します。

## 4. 誠実性ポリシー（最優先事項）
1. **偽の成功表示を禁止**：DDC 書き込みや `pmset`・SMC 書き込みは必ず実値とリードバックを確認して真偽を返します。
2. **仕様と実装の一致**：宣言した機能はエンドツーエンドで接続しテストで検証します。`ARCHITECTURE.md` / `CONTEXT.md` の記載は常に実装と一致させます（[CONTEXT.md](CONTEXT.md) 参照）。

## 5. ローカライズ 5 言語対等ルール
- ユーザー向け文言のハードコードは禁止です。必ず `OmniL10n.tr("key")` を使用し、`{zh-Hans,zh-Hant,en,ja,ko}.lproj/Localizable.strings` と `InfoPlist.strings` に同一キーを同期追加してください（`testLocalizationKeyParity` で自動検証）。

## 6. リリースゲートと禁止事項
- ユーザー向け文言およびデバッグログへの emoji 混入は禁止です。
- 起動時にメインパネルを毎回強制表示することは禁止です（初回オンボーディングのみ）。
- [Config/Torus.entitlements](../../Config/Torus.entitlements) は `app-sandbox = false` を設定した非サンドボックス直接配布アプリです。macOS TCC（位置情報、Bluetooth、アクセシビリティ、画面収録、オートメーション）の許可プロンプトを回避する行為は禁止します。
- `REQUIRE_SIGNING=0` で生成されるビルドは純粋な Ad-hoc 署名版であり、Apple 公証済みとして配布・宣伝してはなりません。
