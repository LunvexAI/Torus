> **言語**: [English](../../PRIVACY.md) · [简体中文](../zh-Hans/PRIVACY.md) · [繁體中文](../zh-Hant/PRIVACY.md) · **日本語** · [한국어](../ko/PRIVACY.md)

# プライバシーポリシー (Privacy Policy)

発効日：2026年12月13日

**Torus** は **LunvexAI / Torus contributors** により保守されるオープンソースソフトウェアです（公式サイト：`https://torus.lunvexai.com`、GitHub：`https://github.com/LunvexAI/Torus`）。**端末の計測値、設定、個人データが Mac の外部へ送信されることはありません。**

## 1. テレメトリ・データ収集ゼロ
解析 SDK、クラッシュ送信、トラッカー、アカウント機能は一切ありません。ハードウェアシリアル番号、バッテリー情報、Wi-Fi SSID、位置座標、クリップボード履歴、OCR テキストを収集・送信することはありません。

## 2. macOS 権限の利用目的（すべて任意）
- **Bluetooth**：接続機器のバッテリー残量および ANC 状態のローカル取得。
- **位置情報サービス**：macOS 14 以降で Wi-Fi SSID を表示するための OS 要件（位置座標の取得・保存・送信は一切行いません）。
- **ローカルネットワーク**：ネットワークカード内のローカル IPv4 表示用。
- **アクセシビリティ**：自動ペースト有効時にのみ `⌘V` を送信（キーロギングなし）。
- **オートメーション**：起動中の音楽アプリ・ブラウザタブの再生状態同期（未起動アプリを勝手に起動しません）。
- **画面収録**：手動で「範囲キャプチャ → ピン留め／OCR」を実行した瞬間のみ使用。
- **特権電源ヘルパー (`SMAppService`)**：明示的な登録とログイン項目承認後にのみ動作し、120 秒待機で終了。

## 3. ローカル保存と削除
設定と SQLite3 WAL クリップボード DB は `~/Library/Application Support/Torus/` のみに保存され、Vision OCR と `FoundationModels` 解析も完全オフラインで実行されます。`~/Library/Application Support/Torus/` と `~/Library/Preferences/com.torus.app.plist` を削除することでいつでも全データを消去できます。

### 公式サイト (`torus.lunvexai.com`) について

macOS アプリ本体は **100% テレメトリなし** を維持しています。公式サイト（`website/`）では、Cookie レス・セルフホストの Umami による匿名のページ閲覧集計（`al.geekfunlab.com`）のみを使用し、個人特定や広告トラッキング Cookie の保存は行いません。テーマおよび言語設定はブラウザの `localStorage` にのみ保存されます。お問い合わせ：`torus@lunvexai.com`。
