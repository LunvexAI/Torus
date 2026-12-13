import Foundation
import CoreGraphics
#if canImport(AppKit)
import AppKit
#endif

extension OmniWidgetRenderer {
    /// 决定运行期是否应保持系统原生静态 `AppIcon.icns`（不覆写 `NSApp.applicationIconImage`）。
    /// 当图标位置设为「仅菜单栏」（仅在打开设置/引导窗时临时现身 Dock）时，直接保留原生应用图标。
    public static func shouldUseNativeStaticAppIcon(for scene: OmniSceneState) -> Bool {
        scene.iconPlacement == .menuBar
    }

    #if canImport(AppKit)
    /// 渲染带品牌蓝/跟随系统/深色/浅色圆角底座的 Dock 瓷砖图标。
    public static func renderDockIcon(scene: OmniSceneState, pixelSize: CGFloat = 128.0) -> NSImage {
        let systemIsDark: Bool = {
            let match = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua])
            return match == .darkAqua
        }()
        let backdrop = scene.dockBackgroundStyle.backdrop(systemIsDark: systemIsDark)

        let size = CGSize(width: pixelSize, height: pixelSize)
        let img = NSImage(size: size, flipped: false) { bounds in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            // 与 scripts/generate-appicon.swift 保持完全一致的 macOS HIG 留白与超椭圆圆角比例 (84/1024, 192/856)
            let inset = pixelSize * 0.082
            let squircleRect = bounds.insetBy(dx: inset, dy: inset)
            let cornerRadius = squircleRect.width * 0.2243
            let path = CGPath(roundedRect: squircleRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
            let accentColor = dockAccentNSColor(for: scene.accentTheme, darkBase: backdrop.usesDarkBase)
            let isMonoTheme = (scene.accentTheme == .mono)

            if backdrop.isBrandBlue {
                drawBrandBlueSquircleBackdrop(
                    in: ctx,
                    path: path,
                    squircleRect: squircleRect,
                    pixelSize: pixelSize
                )
            } else if backdrop.usesDarkBase {
                ctx.setFillColor(NSColor(calibratedRed: 0.09, green: 0.09, blue: 0.11, alpha: 1.0).cgColor)
                ctx.addPath(path)
                ctx.fillPath()
                drawDockAccentRadialGlow(
                    in: ctx,
                    clipPath: path,
                    bounds: squircleRect,
                    accentColor: accentColor,
                    topAlpha: isMonoTheme ? 0.08 : 0.24
                )
                let strokeColor = isMonoTheme
                    ? NSColor(calibratedWhite: 0.28, alpha: 1.0)
                    : accentColor.withAlphaComponent(0.58)
                ctx.setStrokeColor(strokeColor.cgColor)
                ctx.setLineWidth(max(1.2, pixelSize * 0.014))
                ctx.addPath(path)
                ctx.strokePath()
            } else {
                ctx.setFillColor(NSColor.white.cgColor)
                ctx.addPath(path)
                ctx.fillPath()
                drawDockAccentRadialGlow(
                    in: ctx,
                    clipPath: path,
                    bounds: squircleRect,
                    accentColor: accentColor,
                    topAlpha: isMonoTheme ? 0.04 : 0.13
                )
                let strokeColor = isMonoTheme
                    ? NSColor(calibratedWhite: 0.80, alpha: 1.0)
                    : accentColor.withAlphaComponent(0.45)
                ctx.setStrokeColor(strokeColor.cgColor)
                ctx.setLineWidth(max(1.2, pixelSize * 0.013))
                ctx.addPath(path)
                ctx.strokePath()
            }

            let fgColor: NSColor = backdrop.isBrandBlue
                ? .white
                : (backdrop.usesDarkBase ? .white : NSColor(calibratedWhite: 0.12, alpha: 1.0))
            let glyphSize = CGSize(width: squircleRect.width * 0.86, height: squircleRect.height * 0.86)
            let (tpl, chrom, _) = renderAppKitLayers(
                size: glyphSize,
                scale: 2.0,
                scene: scene,
                // 品牌蓝底模式下前景固定纯白（异常告警态仍通过 chrom 保留，正常态不被蓝/青主题染淡）
                tintNormalIndicatorsWithAccentTheme: !backdrop.isBrandBlue,
                isDarkBackdrop: backdrop.usesDarkBase
            )
            let glyphRect = CGRect(
                x: (pixelSize - glyphSize.width) / 2.0,
                y: (pixelSize - glyphSize.height) / 2.0,
                width: glyphSize.width,
                height: glyphSize.height
            )

            if backdrop.isBrandBlue {
                // 为纯白主图标增添紧致深钴蓝投影，确保图底对比锐利（对齐 X1-C 图标质感）
                ctx.saveGState()
                ctx.setShadow(
                    offset: CGSize(width: 0, height: -pixelSize * 0.012),
                    blur: max(1.0, pixelSize * 0.022),
                    color: NSColor(srgbRed: 0.0, green: 0.08, blue: 0.44, alpha: 0.42).cgColor
                )
                if let cgTpl = tpl.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    ctx.saveGState()
                    ctx.clip(to: glyphRect, mask: cgTpl)
                    ctx.setFillColor(fgColor.cgColor)
                    ctx.fill(glyphRect)
                    ctx.restoreGState()
                }
                if let chrom {
                    chrom.draw(in: glyphRect)
                }
                ctx.restoreGState()
            } else {
                if let cgTpl = tpl.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    ctx.saveGState()
                    ctx.clip(to: glyphRect, mask: cgTpl)
                    ctx.setFillColor(fgColor.cgColor)
                    ctx.fill(glyphRect)
                    ctx.restoreGState()
                }
                if let chrom {
                    chrom.draw(in: glyphRect)
                }
            }
            return true
        }
        img.isTemplate = false
        return img
    }

    private static func drawBrandBlueSquircleBackdrop(
        in ctx: CGContext,
        path: CGPath,
        squircleRect: CGRect,
        pixelSize: CGFloat
    ) {
        // 1. 与 generate-appicon.swift 对齐的环境阴影
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -pixelSize * 18.0 / 1024.0),
            blur: max(1.0, pixelSize * 32.0 / 1024.0),
            color: NSColor(srgbRed: 0.01, green: 0.06, blue: 0.26, alpha: 0.30).cgColor
        )
        ctx.setFillColor(NSColor(srgbRed: 0.078, green: 0.557, blue: 1.0, alpha: 1.0).cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()

        // 2. 裁剪至超椭圆并绘制与 X1-C 正式 AppIcon 完全一致的苹果蓝垂直三色标渐变 (#00A9FF -> #148EFF -> #2672FF)
        let srgbSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()

        let topColor = NSColor(srgbRed: 0.000, green: 0.663, blue: 1.000, alpha: 1.0).cgColor
        let midColor = NSColor(srgbRed: 0.078, green: 0.557, blue: 1.000, alpha: 1.0).cgColor
        let bottomColor = NSColor(srgbRed: 0.149, green: 0.447, blue: 1.000, alpha: 1.0).cgColor
        if let baseGradient = CGGradient(
            colorsSpace: srgbSpace,
            colors: [topColor, midColor, bottomColor] as CFArray,
            locations: [0.0, 0.50, 1.0]
        ) {
            ctx.drawLinearGradient(
                baseGradient,
                start: CGPoint(x: squircleRect.midX, y: squircleRect.maxY),
                end: CGPoint(x: squircleRect.midX, y: squircleRect.minY),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }

        // 3. 克制的 X1-C 极坐标斜轴雷达弧底纹（2 圈同心信号环 + 两条 45° 对角线 + 中心温和退隐）
        let w = squircleRect.width
        let cx = squircleRect.midX
        let cy = squircleRect.midY
        let radarLineW = max(0.75, pixelSize * 0.0032)

        ctx.saveGState()
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        for (idx, radiusRatio) in [CGFloat(0.311), CGFloat(0.481)].enumerated() {
            let r = w * radiusRatio
            let alpha: CGFloat = idx == 0 ? 0.20 : 0.24
            ctx.setStrokeColor(NSColor(srgbRed: 0.72, green: 0.94, blue: 1.0, alpha: alpha).cgColor)
            ctx.setLineWidth(radarLineW)
            ctx.strokeEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        }
        ctx.setStrokeColor(NSColor(srgbRed: 0.72, green: 0.94, blue: 1.0, alpha: 0.20).cgColor)
        ctx.setLineWidth(radarLineW)
        ctx.move(to: CGPoint(x: squircleRect.minX, y: squircleRect.minY))
        ctx.addLine(to: CGPoint(x: squircleRect.maxX, y: squircleRect.maxY))
        ctx.move(to: CGPoint(x: squircleRect.minX, y: squircleRect.maxY))
        ctx.addLine(to: CGPoint(x: squircleRect.maxX, y: squircleRect.minY))
        ctx.strokePath()

        ctx.setBlendMode(.destinationOut)
        if let clearGrad = CGGradient(
            colorsSpace: srgbSpace,
            colors: [
                NSColor.white.withAlphaComponent(0.85).cgColor,
                NSColor.white.withAlphaComponent(0.0).cgColor
            ] as CFArray,
            locations: [0.0, 1.0]
        ) {
            let center = CGPoint(x: cx, y: cy)
            ctx.drawRadialGradient(
                clearGrad,
                startCenter: center,
                startRadius: 0.0,
                endCenter: center,
                endRadius: w * 0.22,
                options: []
            )
        }
        ctx.endTransparencyLayer()
        ctx.restoreGState()

        // 4. 顶部玻璃柔光漫反射高光
        let topHighlightStart = NSColor.white.withAlphaComponent(0.16).cgColor
        let topHighlightEnd = NSColor.white.withAlphaComponent(0.0).cgColor
        if let topGlow = CGGradient(
            colorsSpace: srgbSpace,
            colors: [topHighlightStart, topHighlightEnd] as CFArray,
            locations: [0.0, 1.0]
        ) {
            let topCenter = CGPoint(
                x: squircleRect.midX - w * 0.07,
                y: squircleRect.maxY - squircleRect.height * 0.05
            )
            ctx.drawRadialGradient(
                topGlow,
                startCenter: topCenter,
                startRadius: 0.0,
                endCenter: topCenter,
                endRadius: w * 0.65,
                options: [.drawsAfterEndLocation]
            )
        }
        ctx.restoreGState()

        // 5. 顶部高光渐隐玻璃内倒角描边
        let rimWidth = max(1.0, pixelSize * 0.008)
        let strokedRim = path.copy(strokingWithWidth: rimWidth, lineCap: .round, lineJoin: .round, miterLimit: 4)
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.addPath(strokedRim)
        ctx.clip()
        if let rimGrad = CGGradient(
            colorsSpace: srgbSpace,
            colors: [
                NSColor(srgbRed: 0.86, green: 0.98, blue: 1.0, alpha: 0.56).cgColor,
                NSColor.white.withAlphaComponent(0.18).cgColor
            ] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawLinearGradient(
                rimGrad,
                start: CGPoint(x: squircleRect.midX, y: squircleRect.maxY),
                end: CGPoint(x: squircleRect.midX, y: squircleRect.minY),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }
        ctx.restoreGState()
    }

    static func dockAccentNSColor(for theme: OmniAccentTheme, darkBase: Bool) -> NSColor {
        let rgba = OmniDockAccentPalette.rgba(for: theme, darkBase: darkBase)
        return NSColor(srgbRed: rgba.red, green: rgba.green, blue: rgba.blue, alpha: 1.0)
    }

    private static func drawDockAccentRadialGlow(
        in ctx: CGContext,
        clipPath: CGPath,
        bounds: CGRect,
        accentColor: NSColor,
        topAlpha: CGFloat
    ) {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let startColor = accentColor.withAlphaComponent(topAlpha).cgColor
        let endColor = accentColor.withAlphaComponent(0.0).cgColor
        guard let gradient = CGGradient(
            colorsSpace: colorSpace,
            colors: [startColor, endColor] as CFArray,
            locations: [0.0, 1.0]
        ) else { return }
        ctx.saveGState()
        ctx.addPath(clipPath)
        ctx.clip()
        let center = CGPoint(x: bounds.midX, y: bounds.maxY - bounds.height * 0.06)
        ctx.drawRadialGradient(
            gradient,
            startCenter: center,
            startRadius: 0.0,
            endCenter: center,
            endRadius: bounds.width * 0.72,
            options: [.drawsAfterEndLocation]
        )
        ctx.restoreGState()
    }
    #endif
}
