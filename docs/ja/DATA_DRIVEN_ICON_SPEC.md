> **言語**: [English](../DATA_DRIVEN_ICON_SPEC.md) · [简体中文](../zh-Hans/DATA_DRIVEN_ICON_SPEC.md) · [繁體中文](../zh-Hant/DATA_DRIVEN_ICON_SPEC.md) · **日本語** · [한국어](../ko/DATA_DRIVEN_ICON_SPEC.md)

# Torus データ駆動アイコン設計仕様

[OmniWidgetRenderer.swift](../../Sources/TorusCore/Rendering/OmniWidgetRenderer.swift) および `OmniWidgetRenderer+PrimaryStyles.swift` で実装されている `120×120` 座標系、2 レイヤーパイプライン、3 種の対称プライマリアイコンと Dock キャッシュ契約を定義します。

---

## 1. 2 レイヤー分離レンダリング

- **Base (`Template Layer`, `isTemplate = true`)**: メニューバー明暗・壁紙変化に自動追従する単色レイヤー（外周ガイド、下部音量ドット、中央スロット）。
- **Overlay (`Chromatic Layer`, `isTemplate = false`)**: 必要な状態のみ重ねる意味色レイヤー（スリープ抑止アンバー `#FF9F0A`、低バッテリーレッド `#FF453A`、省電力イエロー `#FFD60A`、充電グリーン `#30D158`、上部充電稲妻、Bluetooth ブルー `#0A84FF`）。

---

## 2. 3 種の対称プライマリアイコンとサイズ

すべて中心 `(60, 60)` の `120×120` 論理キャンバスに描画（メニューバー `16〜26pt`、Dock `128px`）：
1. **`prismCapsule` — Open Squircle (1:1・標準)**: 左右対称の 5 セグメント角丸ブラケット（`left=9, right=111, top=12, bottom=108, r=14.5, halfGap=28`）＋上部充電アイコン・下部 4 音量ドット。
2. **`splitTorus` — Split Torus**: 対称な左右分割アーク（`r=48`）＋中央ステータスドット。
3. **`classicRing` — Classic 3-in-1 Ring**: `145°〜395°` の時計回り外周リング（`r=50.5`）＋下部 `[118.5°, 99.5°, 80.5°, 61.5°]` ドット。

---

## 3. Dock タイルと 13 種の拡張カプセル

- Dock タイルは **ブランドブルー (`.brand`) / システム追従 (`.system`) / ダーク (`.dark`) / ライト (`.light`)** の 4 背景に対応し、高頻度アニメーション項目を除外して描画します。
- `nowPlaying`、`clipboard`、`cpu`、`gpu`、`memory`、`network`、`temperature`、`fps`、`disk`、`power`、`focusMic`、`vitals`、`plugin` の 13 カプセルは設定画面からドラッグで順序変更できます。
