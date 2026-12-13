> **言語**: [English](../INSTALL_GUIDE.md) · [简体中文](../zh-Hans/INSTALL_GUIDE.md) · [繁體中文](../zh-Hant/INSTALL_GUIDE.md) · **日本語** · [한국어](../ko/INSTALL_GUIDE.md)

# Torus インストール＆ローカル自己署名ガイド

Torus は個人・コミュニティによるオープンソースソフトウェアとして無償配布されており、有料の Apple Developer ID 署名・公証（年間 \$99）を付与していません。本ガイドでは初回起動の手順と、アップデート後も位置情報・Bluetooth・アクセシビリティ権限を維持する方法を案内します。

---

## 1. 30 秒クイックインストール

1. **DMG をダウンロード**：[GitHub Releases](https://github.com/LunvexAI/Torus/releases/latest) から最新の `Torus-*.dmg` をダウンロードして開きます。
2. **Applications へコピー**：**Torus.app** を **Applications** フォルダへドラッグします。
3. **初回起動ブロックの解除**：コミュニティビルドは Ad-hoc 署名のため、初回起動時に「開発元を確認できない」等の警告が表示される場合があります。いずれかの方法で許可してください：
   - **方法 1（GUI 操作）**：一度開いてキャンセル後、**システム設定 → プライバシーとセキュリティ** の下部にある **このまま開く** をクリック。
   - **方法 2（ターミナル・推奨）**：
     ```bash
     xattr -cr /Applications/Torus.app && open /Applications/Torus.app
     ```
4. **必要な権限のみ許可**：メニューバーにアイコンが表示されたら、Wi-Fi 名や Bluetooth 残量表示など必要な機能のみガイドに従って許可してください。

---

## 2. 上書きアップデート後に権限がリセットされる理由

有料 Developer ID がない Ad-hoc ビルドでは、macOS（TCC）がアプリのバイナリハッシュ（`cdhash`）のみを記憶するため、新バージョンでハッシュが変わると安全上の仕様として権限が再確認されます。**お使いの Mac のログインキーチェーンに自分専用の固定ローカル証明書を作成して署名**することで、以降のアップデートでも権限を引き継げます。

---

## 3. 方法 A：ワンクリック自己署名スクリプト（推奨）

DMG とリポジトリにはオープンソースの `Local-Sign-Torus.command`（[scripts/local-resign.sh](../../scripts/local-resign.sh)）が同梱されています。

1. **Torus.app** を `/Applications` へコピーした状態で以下を実行します：
   - **DMG をマウント中の場合**：
     ```bash
     bash /Volumes/Torus*/Local-Sign-Torus.command
     ```
   - **ソースリポジトリから実行する場合**：
     ```bash
     bash scripts/local-resign.sh
     ```
2. 初回のみログインキーチェーンへの `Torus Local Signer` 証明書（コード署名専用・`sudo` 不要）信頼プロンプトでパスワードまたは Touch ID を入力します。
3. 次回アップデート時は新版を `/Applications` に上書き後、同じコマンドを 1 回実行するだけで同一証明書が再利用され、位置情報・Bluetooth・アクセシビリティ権限が維持されます。
4. 不要になった場合は **キーチェーンアクセス** から `Torus Local Signer` を削除すれば完全に元に戻せます。

---

## 4. 方法 B：キーチェーンアクセスで手動署名する場合

**キーチェーンアクセス → 証明書アシスタント → 証明書を作成** で **名前**: `Torus Local Signer`、**固有名のタイプ**: `自己署名ルート`、**証明書のタイプ**: `コード署名` を作成し、「常に信頼」に設定した上でターミナルから内側（`Sparkle.framework` / `TorusPowerHelper`）から外側（`Torus.app`）の順に署名してください。

```bash
osascript -e 'tell application "Torus" to quit' >/dev/null 2>&1 || true
xattr -cr /Applications/Torus.app
CERT="Torus Local Signer"
SPARKLE="/Applications/Torus.app/Contents/Frameworks/Sparkle.framework"
if [ -d "$SPARKLE" ]; then
  find "$SPARKLE" -type d \( -name "*.xpc" -o -name "*.app" \) | sort -r | while read -r item; do
    codesign --force --sign "$CERT" "$item"
  done
  [ -f "$SPARKLE/Versions/B/Autoupdate" ] && codesign --force --sign "$CERT" "$SPARKLE/Versions/B/Autoupdate"
  codesign --force --sign "$CERT" "$SPARKLE"
fi
[ -f "/Applications/Torus.app/Contents/Library/LaunchServices/TorusPowerHelper" ] && \
  codesign --force --sign "$CERT" "/Applications/Torus.app/Contents/Library/LaunchServices/TorusPowerHelper"
codesign --force --preserve-metadata=entitlements --sign "$CERT" /Applications/Torus.app
codesign --verify --strict --deep /Applications/Torus.app
open /Applications/Torus.app
```

---

## 5. 注意事項

- ローカル自己署名証明書はその Mac 内でのみ有効です。
- 最新の macOS では `SMAppService` 特権デーモン（`TorusPowerHelper`）の登録に公式 Apple Developer ID 署名・公証が求められる場合がありますが、未導入時でもバッテリーカードからシステム設定へ遷移でき、他モジュールの動作には影響しません。
