import Foundation
import CoreGraphics
#if canImport(AppKit)
import AppKit
#endif

extension OmniWidgetRenderer {
    #if canImport(AppKit)
    /// 渲染带深色/浅色/透明圆角底座的 Dock 瓷砖图标（方案 A：主题微光与描边联动）
    public static func renderDockIcon(scene: OmniSceneState, pixelSize: CGFloat = 128.0) -> NSImage {
        let size = CGSize(width: pixelSize, height: pixelSize)
        let img = NSImage(size: size, flipped: false) { bounds in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            let systemIsDark: Bool = {
                let match = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua])
                return match == .darkAqua
            }()
            let backdrop = scene.dockBackgroundStyle.backdrop(systemIsDark: systemIsDark)

            let cornerRadius = pixelSize * 0.2237
            let inset = pixelSize * 0.04
            let squircleRect = bounds.insetBy(dx: inset, dy: inset)
            let path = CGPath(roundedRect: squircleRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
            let accentColor = dockAccentNSColor(for: scene.accentTheme, darkBase: backdrop.usesDarkBase)
            let isMonoTheme = (scene.accentTheme == .mono)

            if backdrop.isTransparent {
                let borderColor = isMonoTheme
                    ? NSColor(calibratedWhite: backdrop.usesDarkBase ? 0.55 : 0.60, alpha: 0.55)
                    : accentColor.withAlphaComponent(0.72)
                ctx.setStrokeColor(borderColor.cgColor)
                ctx.setLineWidth(1.35)
                ctx.addPath(path)
                ctx.strokePath()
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

            let fgColor: NSColor = backdrop.usesDarkBase ? .white : NSColor(calibratedWhite: 0.12, alpha: 1.0)
            let glyphSize = CGSize(width: pixelSize * 0.68, height: pixelSize * 0.68)
            let (tpl, chrom, _) = renderAppKitLayers(
                size: glyphSize,
                scale: 2.0,
                scene: scene,
                tintNormalIndicatorsWithAccentTheme: true,
                isDarkBackdrop: backdrop.usesDarkBase
            )
            let glyphRect = CGRect(
                x: (pixelSize - glyphSize.width) / 2.0,
                y: (pixelSize - glyphSize.height) / 2.0,
                width: glyphSize.width,
                height: glyphSize.height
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
            return true
        }
        img.isTemplate = false
        return img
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
