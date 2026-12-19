/* Torus Liquid Glass 光学引擎（与 Swift Sources/TorusCore/Models/OmniBentoLayout.swift 1:1 同源公式）
 * 浏览器无法直接调用 AppKit/Metal .glassEffect，本模块镜像 OmniLiquidGlassProfile 与
 * OmniPanelAppearancePolicy 的全部常量、档位阈值与等亮度柔雾曲线，作为网页端单一光学真值源。
 */
(function (root, factory) {
  const api = factory();
  if (typeof module === "object" && module.exports) {
    module.exports = api;
  }
  if (root) {
    root.TorusGlassEngine = api;
  }
})(typeof globalThis !== "undefined" ? globalThis : window, function () {
  "use strict";

  const MAX_GLASS_TRANSPARENCY = 0.70;
  const DEFAULT_GLASS_TRANSPARENCY = 0.65;

  function usesSmokedDarkGlass(backdropStyle, reduceTransparency) {
    return backdropStyle === "glass" && !reduceTransparency;
  }

  function resolveProfile(options) {
    const opts = options || {};
    const backdropStyle = opts.backdropStyle === "solid" ? "solid" : "glass";
    const isClassicTheme = opts.isClassicTheme !== false;
    const reduceTransparency = Boolean(opts.reduceTransparency);
    const rawIntensity = typeof opts.intensity === "number" && Number.isFinite(opts.intensity)
      ? opts.intensity
      : DEFAULT_GLASS_TRANSPARENCY;

    const clamped = Math.max(0.0, Math.min(MAX_GLASS_TRANSPARENCY, rawIntensity));
    const effectiveIntensity = (backdropStyle === "solid" || reduceTransparency) ? 0.0 : clamped;
    const usesNativeGlass = effectiveIntensity > 0.005;
    // 严格锁定在单层原生 Glass.regular 清晰度上限内，永不进入 raw .clear 穿透模式
    const prefersClearGlassStyle = false;
    const normalized = usesNativeGlass ? Math.min(1.0, effectiveIntensity / MAX_GLASS_TRANSPARENCY) : 0.0;

    let tier = "solid";
    if (effectiveIntensity <= 0.005) {
      tier = "solid";
    } else if (effectiveIntensity <= 0.35) {
      tier = "frosted";
    } else if (effectiveIntensity <= 0.66) {
      tier = "balanced";
    } else {
      tier = "crystal";
    }

    const atmosphereBaseOpacity = !usesNativeGlass
      ? 1.0
      : (isClassicTheme
        ? Math.max(0.0, 0.14 * (1.0 - normalized))
        : Math.max(0.06, 0.42 - normalized * 0.34));
    const atmosphereGlowOpacity = 1.0 - normalized * 0.18;
    const nativeTintAlphaMultiplier = 0.45 + normalized * 0.65;

    const cardFillOpacityLightClassic = 0.54 - normalized * 0.32;
    const cardFillOpacityLightThemed = 0.50 - normalized * 0.30;
    const cardFillOpacityDarkClassic = 0.14 - normalized * 0.04;
    const cardFillOpacityDarkThemed = 0.38 - normalized * 0.22;
    const specularHighlightOpacity = usesNativeGlass ? (0.14 + normalized * 0.14) : 0.0;
    const darkSmokedGlassTintAlpha = usesNativeGlass ? Math.max(0.0, 0.14 - normalized * 0.08) : 0.0;
    // 全区间零黑纱：仅通过等亮度中性柔雾垫层调节通透感，明暗度始终恒定
    const darkSmokedScrimOpacity = 0.0;
    const darkClassicCardScrimOpacity = usesNativeGlass ? 0.12 : 0.0;
    // 70% 上限时仍保留 0.22 基准柔雾柔化壁纸细节，向左拖动平滑递增至 0.78
    const frostedOverlayOpacity = usesNativeGlass
      ? (0.22 + Math.pow(Math.max(0.0, 1.0 - normalized), 1.15) * 0.56)
      : 0.0;

    // 映射到浏览器 CSS backdrop-filter 与多层光学复合变量
    const blurPx = usesNativeGlass ? Math.round(18 + frostedOverlayOpacity * 24) : 0;
    const tintAlpha = usesNativeGlass ? (0.12 + frostedOverlayOpacity * 0.20) : 1.0;
    const rimTopAlpha = usesNativeGlass ? (0.36 + specularHighlightOpacity * 0.55) : 0.0;

    return {
      effectiveIntensity,
      tier,
      usesNativeGlass,
      prefersClearGlassStyle,
      atmosphereBaseOpacity,
      atmosphereGlowOpacity,
      nativeTintAlphaMultiplier,
      cardFillOpacityLightClassic,
      cardFillOpacityLightThemed,
      cardFillOpacityDarkClassic,
      cardFillOpacityDarkThemed,
      specularHighlightOpacity,
      darkSmokedGlassTintAlpha,
      darkSmokedScrimOpacity,
      darkClassicCardScrimOpacity,
      frostedOverlayOpacity,
      cssVars: {
        "--glass-blur": `${blurPx}px`,
        "--glass-frost-alpha": (usesNativeGlass ? frostedOverlayOpacity * 0.28 : 0.0).toFixed(3),
        "--glass-tint-alpha": tintAlpha.toFixed(3),
        "--glass-specular": specularHighlightOpacity.toFixed(3),
        "--glass-card-scrim": (usesNativeGlass ? darkClassicCardScrimOpacity : 0.0).toFixed(3),
        "--glass-rim-top": rimTopAlpha.toFixed(3),
      },
    };
  }

  return {
    MAX_GLASS_TRANSPARENCY,
    DEFAULT_GLASS_TRANSPARENCY,
    usesSmokedDarkGlass,
    resolveProfile,
  };
});
