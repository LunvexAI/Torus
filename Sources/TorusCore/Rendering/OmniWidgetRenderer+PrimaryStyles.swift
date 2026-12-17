import Foundation
import CoreGraphics
#if canImport(AppKit)
import AppKit
#endif

extension OmniWidgetRenderer {
    #if canImport(AppKit)
    struct PrimaryStylePalette {
        let outerRingColor: NSColor?
        let baseTrackColor: NSColor?
        let pivotDotColor: NSColor?
        let isDisconnected: Bool
    }

    static func resolvePrimaryStylePalette(
        scene: OmniSceneState,
        plan: OmniWidgetRenderPlan,
        tintNormalIndicatorsWithAccentTheme: Bool,
        isDarkBackdrop: Bool
    ) -> PrimaryStylePalette {
        let dockThemeTintColor = Self.dockAccentNSColor(for: scene.accentTheme, darkBase: isDarkBackdrop)
        let customDischargingColor: NSColor? = (plan.chromaticAccent == .none && scene.usesStatusBasedArcColor)
            ? Self.nsColor(fromHex: plan.customIconColors.dischargingHex)
            : nil

        let pulseAlpha: CGFloat = (scene.isCharging && scene.showsChargingAnimation && plan.chromaticAccent == .chargingGreen)
            ? CGFloat(0.55 + 0.45 * abs(cos(scene.chargingAnimationPhase * .pi)))
            : 1.0

        let chromaticOuterColor: NSColor? = {
            switch plan.chromaticAccent {
            case .awakeAmber:
                return Self.nsColor(fromHex: plan.customIconColors.awakeHex) ?? .systemOrange
            case .lowBatteryRed:
                return Self.nsColor(fromHex: plan.customIconColors.lowBatteryHex) ?? .systemRed
            case .chargingGreen:
                return (Self.nsColor(fromHex: plan.customIconColors.chargingHex) ?? .systemGreen).withAlphaComponent(pulseAlpha)
            case .pluggedIn:
                return Self.nsColor(fromHex: plan.customIconColors.pluggedInHex)
                    ?? Self.nsColor(fromHex: plan.customIconColors.chargingHex)
                    ?? .systemTeal
            case .lowPowerYellow:
                return Self.nsColor(fromHex: plan.customIconColors.lowPowerHex) ?? .systemYellow
            case .none:
                return nil
            }
        }()

        let resolvedOuter: NSColor? = chromaticOuterColor
            ?? customDischargingColor
            ?? (tintNormalIndicatorsWithAccentTheme && scene.accentTheme != .mono ? dockThemeTintColor : nil)

        let resolvedBase: NSColor? = {
            if plan.showsBaseIndicator && plan.usesBluetoothVolumeBlueTint && !plan.isBaseMuted && plan.baseIndicatorFraction > 0.0001 {
                return Self.nsColor(fromHex: plan.customIconColors.bluetoothVolumeHex)
                    ?? Self.bluetoothIndicatorColor(for: plan.bluetoothVolumeTintMode, theme: plan.accentTheme)
            }
            if tintNormalIndicatorsWithAccentTheme && scene.accentTheme != .mono && plan.showsBaseIndicator && !plan.isBaseMuted && plan.baseIndicatorFraction > 0.0001 {
                return dockThemeTintColor
            }
            return nil
        }()

        let isDisconnected = (!scene.wifiPowerOn || scene.activeInterfaceType == .disconnected)
        let resolvedPivot: NSColor? = {
            if plan.isBaseMuted {
                return .systemRed
            }
            if let chromaticOuterColor {
                return chromaticOuterColor
            }
            if plan.isBluetoothCenterGlyph {
                return Self.nsColor(fromHex: plan.customIconColors.bluetoothGlyphHex)
                    ?? Self.bluetoothIndicatorColor(for: plan.bluetoothVolumeTintMode, theme: plan.accentTheme)
            }
            if tintNormalIndicatorsWithAccentTheme && scene.accentTheme != .mono {
                return dockThemeTintColor
            }
            return nil
        }()

        return PrimaryStylePalette(
            outerRingColor: resolvedOuter,
            baseTrackColor: resolvedBase,
            pivotDotColor: resolvedPivot,
            isDisconnected: isDisconnected
        )
    }

    /// 1:1 等宽正方形「双豁口超椭圆方环（Open Squircle Brackets）」主图标：
    /// 顶部与底部强制常驻对称豁口构成左右 [ ] 双括弧，中心保留高清硬件焦点符号，底部嵌 4 颗圆点或精密音量微条。
    static func renderPrismCapsuleLayers(
        size: CGSize,
        scene: OmniSceneState,
        plan: OmniWidgetRenderPlan,
        tintNormalIndicatorsWithAccentTheme: Bool,
        isDarkBackdrop: Bool
    ) -> (templateImage: NSImage, chromaticImage: NSImage?, plan: OmniWidgetRenderPlan) {
        let palette = resolvePrimaryStylePalette(
            scene: scene,
            plan: plan,
            tintNormalIndicatorsWithAccentTheme: tintNormalIndicatorsWithAccentTheme,
            isDarkBackdrop: isDarkBackdrop
        )

        let dockThemeTintColor = Self.dockAccentNSColor(for: scene.accentTheme, darkBase: isDarkBackdrop)
        let customBluetoothGlyphColor: NSColor? = plan.isBluetoothCenterGlyph
            ? Self.nsColor(fromHex: plan.customIconColors.bluetoothGlyphHex)
            : nil
        let usesAccentBaseIndicator = tintNormalIndicatorsWithAccentTheme
            && scene.accentTheme != .mono
            && plan.showsBaseIndicator
            && !plan.usesBluetoothVolumeBlueTint
            && !plan.isBaseMuted
            && plan.baseIndicatorFraction > 0.0001

        let left: CGFloat = 9.0
        let right: CGFloat = 111.0
        let top: CGFloat = 12.0
        let bottom: CGFloat = 108.0
        let cornerRadius: CGFloat = 14.5

        let rawTopHalfGap: CGFloat = {
            if let text = plan.topGapPercentageText {
                return text.count >= 3 ? 27.5 : 24.0
            }
            if plan.showsTopPowerPlug {
                return 25.0
            }
            if plan.showsTopChargingBolt {
                return 21.0
            }
            return 16.5
        }()
        let symmetricHalfGap = min(28.0, max(rawTopHalfGap, plan.showsBaseIndicator ? 28.0 : 16.5))
        let topHalfGap = symmetricHalfGap
        let bottomHalfGap = symmetricHalfGap

        enum SquircleSegment {
            case line(start: CGPoint, end: CGPoint)
            case arc(center: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat)

            var length: CGFloat {
                switch self {
                case .line(let s, let e):
                    return hypot(e.x - s.x, e.y - s.y)
                case .arc(_, let r, let startA, let endA):
                    return abs(endA - startA) * r
                }
            }

            func append(to path: CGMutablePath, fromFraction f0: CGFloat, toFraction f1: CGFloat) {
                let t0 = max(0.0, min(1.0, f0))
                let t1 = max(0.0, min(1.0, f1))
                guard t1 - t0 > 0.0005 else { return }
                switch self {
                case .line(let s, let e):
                    let p0 = CGPoint(x: s.x + (e.x - s.x) * t0, y: s.y + (e.y - s.y) * t0)
                    let p1 = CGPoint(x: s.x + (e.x - s.x) * t1, y: s.y + (e.y - s.y) * t1)
                    path.move(to: p0)
                    path.addLine(to: p1)
                case .arc(let center, let r, let startA, let endA):
                    let a0 = startA + (endA - startA) * t0
                    let a1 = startA + (endA - startA) * t1
                    let startPt = CGPoint(x: center.x + cos(a0) * r, y: center.y + sin(a0) * r)
                    path.move(to: startPt)
                    path.addArc(center: center, radius: r, startAngle: a0, endAngle: a1, clockwise: a1 < a0)
                }
            }
        }

        // 左括弧 [：自左下底翼顺时针向上绕至左上顶翼（四角半径与上下翼长严格四向对称）
        let leftBracketSegments: [SquircleSegment] = [
            .line(start: CGPoint(x: 60.0 - bottomHalfGap, y: bottom), end: CGPoint(x: left + cornerRadius, y: bottom)),
            .arc(center: CGPoint(x: left + cornerRadius, y: bottom - cornerRadius), radius: cornerRadius, startAngle: .pi / 2.0, endAngle: .pi),
            .line(start: CGPoint(x: left, y: bottom - cornerRadius), end: CGPoint(x: left, y: top + cornerRadius)),
            .arc(center: CGPoint(x: left + cornerRadius, y: top + cornerRadius), radius: cornerRadius, startAngle: .pi, endAngle: 1.5 * .pi),
            .line(start: CGPoint(x: left + cornerRadius, y: top), end: CGPoint(x: 60.0 - topHalfGap, y: top))
        ]

        // 右括弧 ]：自右上顶翼顺时针向下绕至右下底翼
        let rightBracketSegments: [SquircleSegment] = [
            .line(start: CGPoint(x: 60.0 + topHalfGap, y: top), end: CGPoint(x: right - cornerRadius, y: top)),
            .arc(center: CGPoint(x: right - cornerRadius, y: top + cornerRadius), radius: cornerRadius, startAngle: 1.5 * .pi, endAngle: 2.0 * .pi),
            .line(start: CGPoint(x: right, y: top + cornerRadius), end: CGPoint(x: right, y: bottom - cornerRadius)),
            .arc(center: CGPoint(x: right - cornerRadius, y: bottom - cornerRadius), radius: cornerRadius, startAngle: 0.0, endAngle: .pi / 2.0),
            .line(start: CGPoint(x: right - cornerRadius, y: bottom), end: CGPoint(x: 60.0 + bottomHalfGap, y: bottom))
        ]

        func bracketPath(segments: [SquircleSegment], from startFrac: Double, to endFrac: Double) -> CGPath {
            let fStart = max(0.0, min(1.0, startFrac))
            let fEnd = max(fStart, min(1.0, endFrac))
            guard fEnd - fStart > 0.0005 else { return CGMutablePath() }

            let totalLen = segments.reduce(CGFloat(0)) { $0 + $1.length }
            guard totalLen > 0 else { return CGMutablePath() }
            let targetStart = CGFloat(fStart) * totalLen
            let targetEnd = CGFloat(fEnd) * totalLen

            let path = CGMutablePath()
            var acc: CGFloat = 0
            for seg in segments {
                let segLen = seg.length
                let segEnd = acc + segLen
                if segLen > 0, segEnd > targetStart, acc < targetEnd {
                    let localStart = max(0.0, (targetStart - acc) / segLen)
                    let localEnd = min(1.0, (targetEnd - acc) / segLen)
                    seg.append(to: path, fromFraction: localStart, toFraction: localEnd)
                }
                acc = segEnd
            }
            return path
        }

        func fullBracketsTrackPath() -> CGPath {
            let path = CGMutablePath()
            path.addPath(bracketPath(segments: leftBracketSegments, from: 0.0, to: 1.0))
            path.addPath(bracketPath(segments: rightBracketSegments, from: 0.0, to: 1.0))
            return path
        }

        func drawOuterSquircleProgress(in ctx: CGContext, color: NSColor) {
            ctx.setLineWidth(plan.ringLineWidth)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            if let split = plan.splitOuterRingProgress {
                if let leftValue = split.left {
                    let leftColor = plan.usesSplitBudChromaticColors
                        ? (Self.nsColor(fromHex: plan.customIconColors.airPodsLeftHex) ?? .systemBlue)
                        : color
                    ctx.setStrokeColor(leftColor.cgColor)
                    ctx.addPath(bracketPath(segments: leftBracketSegments, from: 0.0, to: leftValue))
                    ctx.strokePath()
                }
                if let rightValue = split.right {
                    let clampedRight = max(0.0, min(1.0, rightValue))
                    let rightColor = plan.usesSplitBudChromaticColors
                        ? (Self.nsColor(fromHex: plan.customIconColors.airPodsRightHex) ?? .systemOrange)
                        : color
                    ctx.setStrokeColor(rightColor.cgColor)
                    ctx.addPath(bracketPath(segments: rightBracketSegments, from: 1.0 - clampedRight, to: 1.0))
                    ctx.strokePath()
                }
                return
            }

            let progress = max(0.0, min(1.0, plan.outerRingProgress))
            let halfSpan = 0.5 * progress
            ctx.setStrokeColor(color.cgColor)
            // 左右双括弧由竖边中点向顶底两端同步镜像扩展：任意电量下左右严格对称、上下亦严格对称，绝不出现单侧或底角整块缺失
            ctx.addPath(bracketPath(segments: leftBracketSegments, from: 0.5 - halfSpan, to: 0.5 + halfSpan))
            ctx.addPath(bracketPath(segments: rightBracketSegments, from: 0.5 - halfSpan, to: 0.5 + halfSpan))
            ctx.strokePath()
        }

        func drawBottomGaugeBar(in ctx: CGContext, activeColor: NSColor, inactiveColor: NSColor) {
            guard plan.showsBaseIndicator else { return }
            let barY: CGFloat = bottom

            if plan.volumeIndicatorStyle == .dots {
                let dotCentersX: [CGFloat] = [43.2, 54.4, 65.6, 76.8]
                let dotRadius: CGFloat = 3.7
                let filledCount = Self.volumeDotCount(
                    fraction: plan.baseIndicatorFraction,
                    isMuted: plan.isBaseMuted
                )

                for (index, cx) in dotCentersX.enumerated() {
                    let isFilled = index < filledCount
                    let resolvedColor: NSColor? = isFilled
                        ? (activeColor != .clear ? activeColor : nil)
                        : (inactiveColor != .clear ? inactiveColor : nil)
                    guard let color = resolvedColor else { continue }
                    ctx.setFillColor(color.cgColor)
                    ctx.fillEllipse(in: CGRect(
                        x: cx - dotRadius,
                        y: barY - dotRadius,
                        width: dotRadius * 2.0,
                        height: dotRadius * 2.0
                    ))
                }

                // 静音态仅在 Chromatic 层 (inactiveColor == .clear) 在中心绘实心红点，避免 Template 层黑圆遮挡
                if plan.isBaseMuted && inactiveColor == .clear && activeColor != .clear {
                    let muteRadius: CGFloat = 4.1
                    ctx.setFillColor(activeColor.cgColor)
                    ctx.fillEllipse(in: CGRect(
                        x: 60.0 - muteRadius,
                        y: barY - muteRadius,
                        width: muteRadius * 2.0,
                        height: muteRadius * 2.0
                    ))
                }
                return
            }

            let barStartX: CGFloat = 42.5
            let barEndX: CGFloat = 77.5
            let barWidth: CGFloat = 6.4
            ctx.setLineCap(.round)
            ctx.setLineWidth(barWidth)

            if inactiveColor != .clear {
                ctx.setStrokeColor(inactiveColor.cgColor)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: barStartX, y: barY))
                ctx.addLine(to: CGPoint(x: barEndX, y: barY))
                ctx.strokePath()
            }
            guard !plan.isBaseMuted, plan.baseIndicatorFraction > 0.001, activeColor != .clear else {
                if plan.isBaseMuted && inactiveColor == .clear && activeColor != .clear {
                    ctx.setFillColor(activeColor.cgColor)
                    ctx.fillEllipse(in: CGRect(x: 56.5, y: barY - 3.5, width: 7.0, height: 7.0))
                }
                return
            }
            let clamped = max(0.08, min(1.0, CGFloat(plan.baseIndicatorFraction)))
            let fillEndX = barStartX + (barEndX - barStartX) * clamped
            ctx.setStrokeColor(activeColor.cgColor)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: barStartX, y: barY))
            ctx.addLine(to: CGPoint(x: fillEndX, y: barY))
            ctx.strokePath()
        }

        func drawSquircleTopGapElement(in ctx: CGContext) {
            if let text = plan.topGapPercentageText {
                let fontSize: CGFloat = text.count >= 3 ? 24.0 : 27.0
                let baseline = CGPoint(x: OmniStatusIconGeometry.artworkCenterX, y: top + fontSize * 0.34)
                drawCenteredCanvasText(text, in: ctx, baseline: baseline, fontSize: fontSize, color: .black)
            } else if plan.showsTopChargingBolt {
                ctx.saveGState()
                ctx.translateBy(x: 0, y: top - 16.5)
                let boltPath = OmniStatusIconGeometry.batteryChargingBoltPath(scale: 0.90)
                ctx.setFillColor(NSColor.black.cgColor)
                ctx.addPath(boltPath)
                ctx.fillPath()
                ctx.restoreGState()
            } else if plan.showsTopPowerPlug {
                ctx.saveGState()
                ctx.translateBy(x: 0, y: top - 16.0)
                let plugPath = OmniStatusIconGeometry.batteryPowerPlugPath(scale: 0.78)
                ctx.setFillColor(NSColor.black.cgColor)
                ctx.addPath(plugPath)
                ctx.fillPath()
                ctx.restoreGState()
            }
        }

        let templateImage = NSImage(size: size, flipped: false) { bounds in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            ctx.saveGState()
            defer { ctx.restoreGState() }

            let s = bounds.height / OmniStatusIconGeometry.canvasHeight
            let drawnWidth = OmniStatusIconGeometry.canvasWidth * s
            let offsetX = (bounds.width - drawnWidth) / 2.0
            ctx.translateBy(x: offsetX, y: bounds.height)
            ctx.scaleBy(x: s, y: -s)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)

            // 1. 双括弧底槽 (0.40 对比度，顶底常驻开放豁口，保证未填满弧段在深浅背景均清晰可读)
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.40).cgColor)
            ctx.setLineWidth(plan.ringLineWidth)
            ctx.addPath(fullBracketsTrackPath())
            ctx.strokePath()

            // 2. 若外环不使用彩色叠加，则在 Template 层直接绘制进度弧
            if palette.outerRingColor == nil && !plan.usesSplitBudChromaticColors {
                drawOuterSquircleProgress(in: ctx, color: .black)
            }

            // 3. 顶部缺口数值/闪电/插头（严格居中于 top 且保证与左右括弧留有净空隙）
            drawSquircleTopGapElement(in: ctx)

            // 4. 中心清晰硬件焦点符号（Wi-Fi 信号 / 断网 / 蓝牙 / 输入法 / 数值）
            drawCenterFocusSymbol(
                in: ctx,
                plan: plan,
                suppressesBluetoothWhenCustomColored: true,
                customBluetoothColor: customBluetoothGlyphColor
            )

            // 5. 底部内嵌音量/底标指示（默认 4 颗圆点，支持切换为连续微条）
            let usesChromaticBottomOverlay = plan.usesBluetoothVolumeBlueTint || usesAccentBaseIndicator || plan.isBaseMuted
            let inactiveBottomAlpha: CGFloat = (plan.volumeIndicatorStyle == .dots) ? 0.38 : 0.28
            drawBottomGaugeBar(
                in: ctx,
                activeColor: usesChromaticBottomOverlay ? .clear : .black,
                inactiveColor: NSColor.black.withAlphaComponent(inactiveBottomAlpha)
            )
            return true
        }
        templateImage.isTemplate = true

        let needsChromatic = (palette.outerRingColor != nil)
            || plan.usesSplitBudChromaticColors
            || customBluetoothGlyphColor != nil
            || (plan.showsBaseIndicator && (palette.baseTrackColor != nil || plan.isBaseMuted || usesAccentBaseIndicator))
        guard needsChromatic else {
            return (templateImage, nil, plan)
        }

        let chromaticImage = NSImage(size: size, flipped: false) { bounds in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            ctx.saveGState()
            defer { ctx.restoreGState() }

            let s = bounds.height / OmniStatusIconGeometry.canvasHeight
            let drawnWidth = OmniStatusIconGeometry.canvasWidth * s
            let offsetX = (bounds.width - drawnWidth) / 2.0
            ctx.translateBy(x: offsetX, y: bounds.height)
            ctx.scaleBy(x: s, y: -s)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)

            if let outerColor = palette.outerRingColor {
                drawOuterSquircleProgress(in: ctx, color: outerColor)
            } else if plan.usesSplitBudChromaticColors {
                drawOuterSquircleProgress(
                    in: ctx,
                    color: tintNormalIndicatorsWithAccentTheme ? dockThemeTintColor : .labelColor
                )
            }

            if let customBluetoothGlyphColor {
                drawCenterFocusSymbol(
                    in: ctx,
                    plan: plan,
                    suppressesBluetoothWhenCustomColored: false,
                    customBluetoothColor: customBluetoothGlyphColor
                )
            }

            if let baseColor = palette.baseTrackColor {
                drawBottomGaugeBar(in: ctx, activeColor: baseColor, inactiveColor: .clear)
            } else if plan.isBaseMuted {
                drawBottomGaugeBar(in: ctx, activeColor: .systemRed, inactiveColor: .clear)
            } else if usesAccentBaseIndicator {
                drawBottomGaugeBar(in: ctx, activeColor: dockThemeTintColor, inactiveColor: .clear)
            }
            return true
        }
        chromaticImage.isTemplate = false
        return (templateImage, chromaticImage, plan)
    }

    /// 原创对称样式「双弧环枢」双图层绘制：
    /// 左右对称双半弧（左弧电量/外环指标，右弧音量/底标）+ 中心极简枢轴状态点，彻底去除 Wi-Fi 扇形与底部圆点。
    static func renderSplitTorusLayers(
        size: CGSize,
        scene: OmniSceneState,
        plan: OmniWidgetRenderPlan,
        tintNormalIndicatorsWithAccentTheme: Bool,
        isDarkBackdrop: Bool
    ) -> (templateImage: NSImage, chromaticImage: NSImage?, plan: OmniWidgetRenderPlan) {
        let palette = resolvePrimaryStylePalette(
            scene: scene,
            plan: plan,
            tintNormalIndicatorsWithAccentTheme: tintNormalIndicatorsWithAccentTheme,
            isDarkBackdrop: isDarkBackdrop
        )
        let center = OmniStatusIconGeometry.batteryCenter
        let radius: CGFloat = 48.0
        let lineWidth = max(6.4, plan.ringLineWidth * 1.12)
        let leftStartDeg: CGFloat = 128.0
        let spanDeg: CGFloat = 104.0
        let halfSpanDeg: CGFloat = 52.0
        let rightStartDeg: CGFloat = 52.0

        let leftProgress = max(0.05, min(1.0, plan.outerRingProgress))
        let rightProgress = plan.isBaseMuted ? 0.0 : max(0.0, min(1.0, plan.baseIndicatorFraction))
        let pivotRadius: CGFloat = 14.5

        func addSideArc(in ctx: CGContext, startDeg: CGFloat, endDeg: CGFloat, clockwise: Bool) {
            ctx.beginPath()
            ctx.addArc(
                center: center,
                radius: radius,
                startAngle: startDeg * .pi / 180.0,
                endAngle: endDeg * .pi / 180.0,
                clockwise: clockwise
            )
            ctx.strokePath()
        }

        func drawCenterPivot(in ctx: CGContext, color: NSColor) {
            let dotRect = CGRect(
                x: center.x - pivotRadius,
                y: center.y - pivotRadius,
                width: pivotRadius * 2.0,
                height: pivotRadius * 2.0
            )
            if palette.isDisconnected && !plan.isBaseMuted {
                ctx.setStrokeColor(color.cgColor)
                ctx.setLineWidth(max(5.5, lineWidth * 0.72))
                ctx.strokeEllipse(in: dotRect)
            } else {
                ctx.setFillColor(color.cgColor)
                ctx.fillEllipse(in: dotRect)
            }
            if plan.isBaseMuted {
                let slashOffset: CGFloat = 18.0
                ctx.setStrokeColor(color.cgColor)
                ctx.setLineWidth(6.2)
                ctx.setLineCap(.round)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: center.x - slashOffset, y: center.y + slashOffset))
                ctx.addLine(to: CGPoint(x: center.x + slashOffset, y: center.y - slashOffset))
                ctx.strokePath()
            }
        }

        let templateImage = makeFlippedCanvasImage(size: size, isTemplate: true) { ctx in
            // 左右对称底槽 (0.36 对比度，与双豁口方环和经典微环统一清晰度)
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.36).cgColor)
            ctx.setLineWidth(lineWidth)
            ctx.setLineCap(.round)
            addSideArc(in: ctx, startDeg: leftStartDeg, endDeg: leftStartDeg + spanDeg, clockwise: false)
            addSideArc(in: ctx, startDeg: rightStartDeg, endDeg: rightStartDeg - spanDeg, clockwise: true)

            if palette.outerRingColor == nil {
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.setLineWidth(lineWidth)
                let delta = halfSpanDeg * CGFloat(leftProgress)
                addSideArc(in: ctx, startDeg: 180.0 - delta, endDeg: 180.0 + delta, clockwise: false)
            }
            if palette.baseTrackColor == nil && rightProgress > 0.005 {
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.setLineWidth(lineWidth)
                let delta = halfSpanDeg * CGFloat(rightProgress)
                addSideArc(in: ctx, startDeg: delta, endDeg: -delta, clockwise: true)
            }
            if palette.pivotDotColor == nil {
                drawCenterPivot(in: ctx, color: .black)
            }
        }

        let needsChromatic = (palette.outerRingColor != nil)
            || (palette.baseTrackColor != nil && rightProgress > 0.005)
            || (palette.pivotDotColor != nil)
        guard needsChromatic else {
            return (templateImage, nil, plan)
        }

        let chromaticImage = makeFlippedCanvasImage(size: size, isTemplate: false) { ctx in
            ctx.setLineWidth(lineWidth)
            ctx.setLineCap(.round)
            if let outerColor = palette.outerRingColor {
                ctx.setStrokeColor(outerColor.cgColor)
                let delta = halfSpanDeg * CGFloat(leftProgress)
                addSideArc(in: ctx, startDeg: 180.0 - delta, endDeg: 180.0 + delta, clockwise: false)
            }
            if let baseColor = palette.baseTrackColor, rightProgress > 0.005 {
                ctx.setStrokeColor(baseColor.cgColor)
                let delta = halfSpanDeg * CGFloat(rightProgress)
                addSideArc(in: ctx, startDeg: delta, endDeg: -delta, clockwise: true)
            }
            if let pivotColor = palette.pivotDotColor {
                drawCenterPivot(in: ctx, color: pivotColor)
            }
        }
        return (templateImage, chromaticImage, plan)
    }
    #endif
}
