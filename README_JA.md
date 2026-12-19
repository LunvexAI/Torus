<div align="center">

<a href="https://github.com/LunvexAI/Torus">
  <img src="docs/assets/torus-icon.png" alt="Torus App Icon" width="136" height="136" />
</a>

<h1>Torus</h1>

<p><strong>macOS ネイティブ メニューバー統合ステータス＆ハードウェア制御センター</strong><br />1 つの統合アイコンと Liquid Glass Bento コックピットで、スリープ抑止、AppleSMC 電力・充電上限、64bit 通信速度、オーディオ・Bluetooth、デスクトップ＆ブラウザ「再生中」、外付けディスプレイ DDC/CI、SQLite クリップボード＆OCR、エッジ自動化、オンデバイス Apple Intelligence を統合。</p>

<p>
  <a href="README.md">English</a> &nbsp;·&nbsp;
  <a href="README_ZH.md">简体中文</a> &nbsp;·&nbsp;
  <a href="README_ZH_TW.md">繁體中文</a> &nbsp;·&nbsp;
  <strong>日本語</strong> &nbsp;·&nbsp;
  <a href="README_KO.md">한국어</a>
</p>

<p>
  <a href="https://torus.lunvexai.com"><img src="https://img.shields.io/badge/Website-torus.lunvexai.com-0A84FF?style=flat-square" alt="公式サイト" /></a>
  <a href="https://github.com/LunvexAI/Torus/releases/latest"><img src="https://img.shields.io/github/v/release/LunvexAI/Torus?style=flat-square&label=Release&color=0284C7" alt="Latest Release" /></a>
  <a href="https://github.com/LunvexAI/Torus/actions/workflows/release.yml"><img src="https://img.shields.io/github/actions/workflow/status/LunvexAI/Torus/release.yml?branch=main&style=flat-square&label=CI%20Build" alt="CI Build" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20Sonoma-111827?style=flat-square" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-6.0%20Strict-0284C7?style=flat-square" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/Arch-Universal%202-1F2937?style=flat-square" alt="Universal 2" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-Apache%202.0-059669?style=flat-square" alt="Apache-2.0 License" /></a>
</p>

<p>
  <strong><a href="https://torus.lunvexai.com">公式サイト（ライブ体験）</a></strong> &nbsp;·&nbsp;
  <strong><a href="https://github.com/LunvexAI/Torus/releases/latest">v1.1.0 DMG をダウンロード</a></strong> &nbsp;·&nbsp;
  <a href="docs/ja/INSTALL_GUIDE.md">インストールガイド</a> &nbsp;·&nbsp;
  <a href="#スクリーンショット">スクリーンショット</a> &nbsp;·&nbsp;
  <a href="#11-コアモジュール--13-オプションカプセル">機能一覧</a> &nbsp;·&nbsp;
  <a href="#権限とプライバシー">権限</a> &nbsp;·&nbsp;
  <a href="docs/ja/PRIVACY.md">プライバシーポリシー</a> &nbsp;·&nbsp;
  <a href="docs/ja/TERMS.md">利用規約</a> &nbsp;·&nbsp;
  <a href="LICENSE">Apache 2.0</a>
</p>

</div>

---

**Torus** は Apple Silicon / Intel Mac 向けに **Swift 6、AppKit/SwiftUI、C/IOKit** で実装されたネイティブ制御ユーティリティです。単一の `NSStatusItem` と適応型 **Liquid Glass Bento コックピット** の中に、**11 の統合モジュール** と **13 の拡張メニューバーカプセル** をコンパクトに集約します。

---

## スクリーンショット

### ライブ Bento コックピット・クイックカスタム・再生中詳細

<table>
  <tr>
    <td width="31%" align="center" valign="bottom">
      <strong>ライブコックピット</strong><br />
      <sub>11 モジュール &amp; <code>⌘K</code></sub><br /><br />
      <img src="docs/assets/screenshots/en/console-cockpit.webp" alt="Torus Bento Cockpit" height="380" />
    </td>
    <td width="31%" align="center" valign="bottom">
      <strong>クイックカスタム</strong><br />
      <sub>アイコン・テーマ・ガラス</sub><br /><br />
      <img src="docs/assets/screenshots/en/console-quick-customize.webp" alt="Slots and Quick Customize" height="380" />
    </td>
    <td width="38%" align="center" valign="bottom">
      <strong>再生中詳細ビュー</strong><br />
      <sub>カバー・シーク・曲送り</sub><br /><br />
      <img src="docs/assets/screenshots/en/console-now-playing.webp" alt="Now Playing Drilldown" height="380" />
    </td>
  </tr>
</table>

### 新 8 チャンネル設定センター（ハイライト）

<table>
  <tr>
    <td width="50%" align="center">
      <strong>プライマリアイコン＆Dock 統合プレビュー</strong><br />
      <sub>Open Squircle (1:1) / Split Torus / Classic Ring と 4 種の Dock 背景</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-01-primary-icon.webp" alt="Primary Icon Settings" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>14 スロット・カプセル並べ替え＆ノッチ保護</strong><br />
      <sub>縦方向ドラッグで並べ替え、ノッチ画面での自動折りたたみに対応</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-02-multi-capsules.webp" alt="Multi-Capsule Settings" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>8 テーマ＆連続 Liquid Glass 透過スライダー</strong><br />
      <sub>Avionics Cobalt 標準アクセントと 0%–70% 調整・待機 GPU 負荷ゼロ</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-04-themes-glass.webp" alt="Themes and Liquid Glass" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>シーン・自動化＆オンデバイス Apple Intelligence</strong><br />
      <sub>デスクスナップショット、ゼロポーリングルール、FoundationModels、JSON プラグイン</sub><br /><br />
      <img src="docs/assets/screenshots/en/settings-10-scenes-automation.webp" alt="Scenes, Rules and AI" width="440" />
    </td>
  </tr>
</table>

<details>
<summary>残りのスクリーンショットをすべて表示（設定 7 画面、詳細 3 画面、クリップボード、アイコン図鑑 4 種）</summary>
<br />
<table>
  <tr>
    <td width="50%" align="center">
      <strong>ステージシミュレータ＆3 スタイル図鑑</strong><br /><br />
      <img src="docs/assets/screenshots/en/settings-03-palette-guide.webp" alt="Palette and Guide" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>モジュール順序・パネルサイズ＆誤操作防止</strong><br /><br />
      <img src="docs/assets/screenshots/en/settings-05-panel-layout.webp" alt="Panel Layout" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>電力フロー＆充電上限（TorusPowerHelper XPC v4）</strong><br /><br />
      <img src="docs/assets/screenshots/en/settings-06-power-awake.webp" alt="Power and Awake" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>Bluetooth 引継・再生中同期＆外付けディスプレイ DDC/CI</strong><br /><br />
      <img src="docs/assets/screenshots/en/settings-07-peripherals-audio.webp" alt="Peripherals and Display" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>テレメトリサンプリング＆通信速度単位</strong><br /><br />
      <img src="docs/assets/screenshots/en/settings-08-vitals-sensors.webp" alt="Vitals and Sensors" width="440" />
    </td>
    <td width="50%" align="center">
      <strong>SQLite WAL クリップボード＆プライバシーフィルタ</strong><br /><br />
      <img src="docs/assets/screenshots/en/settings-09-clipboard.webp" alt="Clipboard Settings" width="440" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center" valign="bottom">
      <strong>一般設定・グローバルショートカット・5 言語＆バックアップ</strong><br /><br />
      <img src="docs/assets/screenshots/en/settings-12-general-system.webp" alt="General Preferences" width="440" />
    </td>
    <td width="50%" align="center" valign="bottom">
      <strong>13 種オプションカプセル図鑑</strong><br /><br />
      <img src="docs/assets/screenshots/en/guide-capsules.webp" alt="Capsules Guide" height="392" />
    </td>
  </tr>
</table>
<br />
<table>
  <tr>
    <td width="50%" align="center">
      <strong>詳細 · CPU &amp; メモリ</strong><br /><br />
      <img src="docs/assets/screenshots/en/drill-vitals-cpu-memory.webp" alt="CPU and Memory Drilldown" height="380" />
    </td>
    <td width="50%" align="center">
      <strong>詳細 · GPU &amp; 温度・ファン</strong><br /><br />
      <img src="docs/assets/screenshots/en/drill-vitals-gpu-thermal.webp" alt="GPU and Thermal Drilldown" height="380" />
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <strong>詳細 · メモリ &amp; Swap</strong><br /><br />
      <img src="docs/assets/screenshots/en/drill-vitals-memory-gpu.webp" alt="Memory and Swap Drilldown" height="380" />
    </td>
    <td width="50%" align="center">
      <strong>独立クリップボードパネル</strong><br /><br />
      <img src="docs/assets/screenshots/en/console-clipboard-panel.webp" alt="Clipboard Panel" height="380" />
    </td>
  </tr>
</table>
<br />
<table>
  <tr>
    <td width="33%" align="center" valign="bottom">
      <strong>Open Squircle (1:1)</strong><br /><br />
      <img src="docs/assets/screenshots/en/guide-squircle.webp" alt="Open Squircle Guide" height="300" />
    </td>
    <td width="33%" align="center" valign="bottom">
      <strong>Split Torus</strong><br /><br />
      <img src="docs/assets/screenshots/en/guide-split-torus.webp" alt="Split Torus Guide" height="300" />
    </td>
    <td width="33%" align="center" valign="bottom">
      <strong>Classic 3-in-1 Ring</strong><br /><br />
      <img src="docs/assets/screenshots/en/guide-classic-ring.webp" alt="Classic 3-in-1 Ring Guide" height="300" />
    </td>
  </tr>
</table>
</details>

---

## 主な特長

| 純ネイティブ実装＆アイコン統一 | 3 主アイコン＆13 カプセル | 8 チャンネル設定＆Liquid Glass | 実ハードウェア検証＆待機負荷ゼロ |
| :--- | :--- | :--- | :--- |
| Electron や WebView を使わない Swift 6 + C/IOKit/Mach 設計。Finder 用アイコンと Dock タイルは彫刻風ブランドブルー背景＋**Avionics Cobalt** を標準採用。 | 対称設計の **Open Squircle (1:1)**、**Split Torus**、**Classic 3-in-1 Ring** を即時切替。14 スロット並べ替えとノッチ保護を搭載。 | `⌘F` 検索可能な 4 グループ 8 チャンネル設定、ライブプレビュー舞台、`0%–70%` Liquid Glass 調整、待機 GPU 消費ゼロのレンズ効果。 | 書き込み後の実値リードバック検証により偽装表示を排除。画面消灯時はポーリング停止、`FoundationModels` も完全オフライン実行。 |

---

## 11 コアモジュール & 13 オプションカプセル

- **11 コアモジュール**：`awake`（スリープ抑止・低バッテリー自動解除）、`battery`（AppleSMC 電力・XPC v4 充電上限）、`network`（64bit 通信量・Wi-Fi・ネットワーク診断）、`vpn`（VPN / `utun` / プロキシ検出）、`volume`（CoreAudio・デスクトップ＆ブラウザ再生中）、`audioInput`（マイクゲイン＆ミュート）、`bluetooth`（AirPods 個別残量・ANC 切替）、`inputSource`（入力ソース・Caps Lock）、`systemControls`（DDC/CI リードバック＆ソフトウェア Gamma）、`clipboard`（SQLite WAL・Vision OCR・画面ピン留め・スクリーンショット監視）、`systemVitals`（CPU・メモリ圧力・GPU・温度ファン・DCP FPS・起動項目監査）。
- **13 オプションカプセル**（初期状態はオフ）：`nowPlaying` · `clipboard` · `cpu` · `gpu` · `memory` · `network` · `temperature` · `fps` · `disk` · `power` · `focusMic` · `vitals` · `plugin`。

---

## ローカル JSON アイコンプラグイン

コードを書かずにメニューバーへ読み取り専用バッジを表示可能。`git-branch`、`docker-containers`、`pomodoro-focus`、`ci-build-status`、`ai-token-quota` の **5 種ワンクリックテンプレート** を同梱し、`~/Library/Application Support/Torus/IconPlugins/<plugin-id>/` から安全に読み込みます（1 ファイル最大 `64 KB`、シンボリックリンク・外部コマンド実行禁止）。

---

## クイックスタート

1. [GitHub Releases](https://github.com/LunvexAI/Torus/releases/latest) から `Torus-1.1.0.dmg` をダウンロードし、**Torus.app** を **Applications** へドラッグします。
2. コミュニティ配布版は Ad-hoc 署名のため、初回起動時はターミナルで以下を実行してください：
   ```bash
   xattr -cr /Applications/Torus.app && open /Applications/Torus.app
   ```
3. 上書きアップデート後も位置情報・Bluetooth・アクセシビリティ権限を維持したい場合は、DMG マウント中に `bash /Volumes/Torus*/Local-Sign-Torus.command` を一度実行できます（詳細：[docs/ja/INSTALL_GUIDE.md](docs/ja/INSTALL_GUIDE.md)）。
4. **ソースからのビルド＆テスト**：
   ```bash
   git clone https://github.com/LunvexAI/Torus.git && cd Torus
   bash scripts/verify-local.sh
   bash scripts/release-preflight.sh
   VERSION=1.1.0 REQUIRE_SIGNING=0 bash scripts/release.sh
   ```

---

## 権限とプライバシー

分析・テレメトリ送信は一切ありません。**Bluetooth**、**位置情報（macOS 14+ の Wi-Fi SSID 取得用・座標保存なし）**、**ローカルネットワーク**、**アクセシビリティ（クリップボード自動ペースト用）**、**オートメーション（起動中のメディアアプリ・ブラウザ専用）**、**画面収録（範囲キャプチャ実行時のみ）**、**特権ヘルパー（`SecCode` 検証・120 秒アイドル終了）** すべてが任意かつローカル完結です。

---

## ドキュメント・ライセンス・法的表記

| ドキュメント | 内容 | リンク |
| :--- | :--- | :--- |
| **開発ガイドライン** | 単方向依存ルール、誠実性ポリシー、5 言語テスト、リリースゲート | [docs/ja/AGENTS.md](docs/ja/AGENTS.md) |
| **インストールガイド** | 初回 Gatekeeper 許可およびローカル自己署名手順 | [docs/ja/INSTALL_GUIDE.md](docs/ja/INSTALL_GUIDE.md) |
| **アーキテクチャ設計** | レイヤー構造・ゼロポーリング・DDC/CI・Liquid Glass 仕様 | [docs/ja/ARCHITECTURE.md](docs/ja/ARCHITECTURE.md) |
| **ドメイン＆ADR 記録** | コアモデル用語集および ADR-001 〜 ADR-006 | [docs/ja/CONTEXT.md](docs/ja/CONTEXT.md) |
| **アイコン設計仕様** | `120×120` 座標系・2 レイヤーパイプライン・3 種のプライマリアイコン | [docs/ja/DATA_DRIVEN_ICON_SPEC.md](docs/ja/DATA_DRIVEN_ICON_SPEC.md) |
| **配布・Sparkle 仕様** | Universal 2・Sparkle 2.x ゲート・Homebrew Cask フロー | [docs/ja/SPARKLE_AND_DISTRIBUTION.md](docs/ja/SPARKLE_AND_DISTRIBUTION.md) |
| **コントリビューション** | 開発要件・コーディング規約・ローカル検証コマンド | [docs/ja/CONTRIBUTING.md](docs/ja/CONTRIBUTING.md) |
| **プライバシーポリシー** | データ収集ゼロ宣言・ローカル保存とデータ削除方法 | [docs/ja/PRIVACY.md](docs/ja/PRIVACY.md) |
| **利用規約＆免責事項** | Apache 2.0 無保証免責および AppleSMC・DDC/CI・クラムシェル安全注意事項 | [docs/ja/TERMS.md](docs/ja/TERMS.md) |
| **セキュリティポリシー** | 非サンドボックス構成の境界および脆弱性報告窓口 | [docs/ja/SECURITY.md](docs/ja/SECURITY.md) |
| **Apache 2.0 / NOTICE / 行動規範 / 更新履歴** | ライセンス全文・帰属表示・Contributor Covenant v2.1・変更履歴 | [LICENSE](LICENSE) · [NOTICE](NOTICE) · [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) · [CHANGELOG.md](CHANGELOG.md) |

- **商標について**：Torus は独立したオープンソースプロジェクトであり、Apple Inc. と提携・後援関係にはありません。お問い合わせ：`torus@lunvexai.com` · 公式サイト：[https://torus.lunvexai.com](https://torus.lunvexai.com)

---

## 謝辞

[LINUX DO](https://linux.do/) コミュニティのサポートとオープンソースの精神に感謝いたします。

---

<div align="center">
  <a href="LICENSE">Apache License 2.0</a> &nbsp;·&nbsp; Copyright &copy; 2026 LunvexAI / Torus contributors
</div>
