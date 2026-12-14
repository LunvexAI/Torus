import Foundation
import CoreGraphics
#if canImport(AppKit)
import AppKit
import CoreText
#endif

extension OmniWidgetRenderer {
    /// 紧凑菜单栏网速格式化（0K / 84K / 3.2M / 1.4G），适配双行微胶囊窄宽显示
    public static func compactMenuBarThroughput(_ bytesPerSec: UInt64) -> String {
        if bytesPerSec == 0 {
            return "0K"
        }
        let kb = Double(bytesPerSec) / 1024.0
        if kb < 1000.0 {
            return "\(max(1, Int(kb.rounded())))K"
        }
        let mb = Double(bytesPerSec) / (1024.0 * 1024.0)
        if mb < 10.0 {
            return String(format: "%.1fM", mb)
        }
        if mb < 1000.0 {
            return "\(Int(mb.rounded()))M"
        }
        let gb = Double(bytesPerSec) / (1024.0 * 1024.0 * 1024.0)
        return gb < 10.0 ? String(format: "%.1fG", gb) : "\(Int(gb.rounded()))G"
    }

    #if canImport(AppKit)
    /// 设备性能与存储融合图标（外环 = CPU 利用率，中心 = 实时温度或 CPU%，底部 = 根卷已用占比）
    public static func renderVitalsCapsuleLayers(
        size: CGSize = CGSize(width: 22.0, height: 22.0),
        scene: OmniSceneState
    ) -> (templateImage: NSImage, chromaticImage: NSImage?) {
        let lineWidth = OmniStatusIconGeometry.baseRingLineWidth * CGFloat(scene.ringStrokeStyle.lineWidth / 1.5)
        let vitals = scene.systemVitals
        let cpuProgress = max(0.03, min(1.0, vitals.cpuUsagePercent / 100.0))
        let diskUsed = vitals.diskUsedFraction
        let ringColor: NSColor? = {
            guard scene.usesStatusBasedArcColor else { return nil }
            if vitals.cpuUsagePercent >= 80.0 || vitals.memoryPressure == .critical {
                return .systemRed
            }
            if vitals.cpuUsagePercent >= 55.0 || vitals.memoryPressure == .warning {
                return .systemOrange
            }
            return .systemTeal
        }()
        let diskAlertColor: NSColor? = (scene.usesStatusBasedArcColor && diskUsed >= 0.85) ? .systemRed : nil

        let centerText: String = {
            if let temp = vitals.primaryTemperatureCelsius {
                return "\(Int(temp.rounded()))°"
            }
            if vitals.isSupported {
                return "\(Int(vitals.cpuUsagePercent.rounded()))%"
            }
            return "--"
        }()

        let templateImage = makeFlippedCanvasImage(size: size, isTemplate: true) { ctx in
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.32).cgColor)
            ctx.setLineWidth(lineWidth)
            ctx.addPath(OmniStatusIconGeometry.batteryArc(from: 0.0, to: 1.0, hasTopGap: false, topGapWidth: 0))
            ctx.strokePath()

            if ringColor == nil {
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.setLineWidth(lineWidth)
                ctx.addPath(OmniStatusIconGeometry.batteryArc(from: 0.0, to: cpuProgress, hasTopGap: false, topGapWidth: 0))
                ctx.strokePath()
            }

            drawCenteredCanvasText(
                centerText,
                in: ctx,
                baseline: CGPoint(x: OmniStatusIconGeometry.artworkCenterX, y: OmniStatusIconGeometry.wifiSymbolCenter.y + 9.0),
                fontSize: centerText.count >= 4 ? 25.0 : 30.0,
                color: .black
            )

            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.32).cgColor)
            ctx.setLineWidth(lineWidth * 0.85)
            ctx.addPath(OmniStatusIconGeometry.volumeArcTrack())
            ctx.strokePath()

            if diskUsed > 0.005 && diskAlertColor == nil {
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.setLineWidth(lineWidth * 0.85)
                ctx.addPath(OmniStatusIconGeometry.volumeArcFill(progress: diskUsed))
                ctx.strokePath()
            }
        }

        guard ringColor != nil || diskAlertColor != nil else {
            return (templateImage, nil)
        }

        let chromaticImage = makeFlippedCanvasImage(size: size, isTemplate: false) { ctx in
            if let ringColor {
                ctx.setStrokeColor(ringColor.cgColor)
                ctx.setLineWidth(lineWidth)
                ctx.addPath(OmniStatusIconGeometry.batteryArc(from: 0.0, to: cpuProgress, hasTopGap: false, topGapWidth: 0))
                ctx.strokePath()
            }
            if let diskAlertColor, diskUsed > 0.005 {
                ctx.setStrokeColor(diskAlertColor.cgColor)
                ctx.setLineWidth(lineWidth * 0.85)
                ctx.addPath(OmniStatusIconGeometry.volumeArcFill(progress: diskUsed))
                ctx.strokePath()
            }
        }
        return (templateImage, chromaticImage)
    }

    /// 会议麦克风与防休眠守护图标（外环 = 防休眠常驻/倒计时，中心 = mic / 红色 mic.slash，底部 = 输入增益）
    public static func renderFocusMicCapsuleLayers(
        size: CGSize = CGSize(width: 22.0, height: 22.0),
        scene: OmniSceneState
    ) -> (templateImage: NSImage, chromaticImage: NSImage?) {
        let lineWidth = OmniStatusIconGeometry.baseRingLineWidth * CGFloat(scene.ringStrokeStyle.lineWidth / 1.5)
        let awakeProgress: Double = {
            guard scene.isAwakeEngaged else { return 0.0 }
            if let rem = scene.awakeRemainingSeconds, let total = scene.awakeTotalSeconds, total > 0 {
                return max(0.05, min(1.0, Double(rem) / Double(total)))
            }
            return 1.0
        }()
        let showsAwakeAmber = scene.isAwakeEngaged && scene.usesStatusBasedArcColor
        let showsRedMuted = scene.isInputMuted
        let showsActiveMicDot = scene.isMicrophoneInUse && !scene.isInputMuted

        let templateImage = makeFlippedCanvasImage(size: size, isTemplate: true) { ctx in
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.32).cgColor)
            ctx.setLineWidth(lineWidth)
            ctx.addPath(OmniStatusIconGeometry.batteryArc(from: 0.0, to: 1.0, hasTopGap: false, topGapWidth: 0))
            ctx.strokePath()

            if scene.isAwakeEngaged && !showsAwakeAmber {
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.setLineWidth(lineWidth)
                ctx.addPath(OmniStatusIconGeometry.batteryArc(from: 0.0, to: awakeProgress, hasTopGap: false, topGapWidth: 0))
                ctx.strokePath()
            }

            if !showsRedMuted, let micImg = NSImage(systemSymbolName: "mic.fill", accessibilityDescription: nil) {
                let cfg = NSImage.SymbolConfiguration(pointSize: 34, weight: .semibold)
                let configured = micImg.withSymbolConfiguration(cfg) ?? micImg
                drawSymbolFlipped(configured, in: ctx, center: OmniStatusIconGeometry.wifiSymbolCenter, size: CGSize(width: 36, height: 36))
            }

            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.32).cgColor)
            ctx.setLineWidth(lineWidth * 0.85)
            ctx.addPath(OmniStatusIconGeometry.volumeArcTrack())
            ctx.strokePath()

            if !scene.isInputMuted && scene.inputVolume > 0.005 {
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.setLineWidth(lineWidth * 0.85)
                ctx.addPath(OmniStatusIconGeometry.volumeArcFill(progress: scene.inputVolume))
                ctx.strokePath()
            }
        }

        guard showsAwakeAmber || showsRedMuted || showsActiveMicDot else {
            return (templateImage, nil)
        }

        let chromaticImage = makeFlippedCanvasImage(size: size, isTemplate: false) { ctx in
            if showsAwakeAmber {
                ctx.setStrokeColor(NSColor.systemOrange.cgColor)
                ctx.setLineWidth(lineWidth)
                ctx.addPath(OmniStatusIconGeometry.batteryArc(from: 0.0, to: awakeProgress, hasTopGap: false, topGapWidth: 0))
                ctx.strokePath()
            }
            if showsActiveMicDot {
                ctx.setFillColor(NSColor.systemOrange.cgColor)
                ctx.fillEllipse(in: CGRect(x: 98.0, y: 10.0, width: 12.0, height: 12.0))
            }
            if showsRedMuted, let slashImg = NSImage(systemSymbolName: "mic.slash.fill", accessibilityDescription: nil) {
                let cfg = NSImage.SymbolConfiguration(pointSize: 34, weight: .semibold)
                let configured = slashImg.withSymbolConfiguration(cfg) ?? slashImg
                if let cgSlash = configured.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    let sSize: CGFloat = 36.0
                    let rect = CGRect(
                        x: OmniStatusIconGeometry.wifiSymbolCenter.x - sSize / 2.0,
                        y: OmniStatusIconGeometry.wifiSymbolCenter.y - sSize / 2.0,
                        width: sSize,
                        height: sSize
                    )
                    ctx.saveGState()
                    ctx.translateBy(x: rect.midX, y: rect.midY)
                    ctx.scaleBy(x: 1.0, y: -1.0)
                    let drawRect = CGRect(x: -sSize / 2.0, y: -sSize / 2.0, width: sSize, height: sSize)
                    ctx.clip(to: drawRect, mask: cgSlash)
                    ctx.setFillColor(NSColor.systemRed.cgColor)
                    ctx.fill(drawRect)
                    ctx.restoreGState()
                }
            }
        }
        return (templateImage, chromaticImage)
    }

    /// 测量「正在播放」胶囊文字视口宽度及溢出量（供轻量跑马灯定时器按需启停与偏移计算）
    public static func nowPlayingMarqueeMetrics(
        size: CGSize,
        scene: OmniSceneState
    ) -> (textWidth: CGFloat, viewportWidth: CGFloat, overflow: CGFloat) {
        let w = max(16.0, size.width)
        let h = max(16.0, size.height)
        guard scene.nowPlaying.hasMetadata, w > h * 1.45 else {
            return (0, 0, 0)
        }
        let scale = max(0.75, min(1.16, h / 22.0))
        let iconSize = 9.5 * scale
        let iconCenterX = 6.0 * scale
        let textStartX = iconCenterX + iconSize / 2.0 + 2.2 * scale
        let maxTextW = max(12.0, w - textStartX - 2.6 * scale)
        let font = NSFont.systemFont(ofSize: 9.0 * scale, weight: .semibold)
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: scene.nowPlaying.marqueeMenuBarLabel, attributes: [.font: font])
        )
        let measuredWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        return (measuredWidth, maxTextW, max(0.0, measuredWidth - maxTextW))
    }

    /// 正在播放媒体胶囊（空闲时自动收缩为 1:1 音符徽标；播放时显示紧凑胶囊 + 音符/视频符号 + 平滑跑马灯标题）
    public static func renderNowPlayingCapsuleLayers(
        size: CGSize,
        scene: OmniSceneState,
        marqueeOffsetPt: CGFloat = 0
    ) -> (templateImage: NSImage, chromaticImage: NSImage?) {
        let w = max(16.0, size.width)
        let h = max(16.0, size.height)
        let scale = max(0.75, min(1.16, h / 22.0))
        let isCompactIconOnly = !scene.nowPlaying.hasMetadata && w <= h * 1.45
        let labelText = scene.nowPlaying.marqueeMenuBarLabel
        let hasPlayingColor = scene.nowPlaying.isPlaying && scene.usesStatusBasedArcColor
        let symbolName = scene.nowPlaying.isVideoPlatform ? "play.circle.fill" : "music.note"
        let iconSize = isCompactIconOnly ? (11.5 * scale) : (9.5 * scale)
        let iconCenterX = isCompactIconOnly ? (w / 2.0) : (6.0 * scale)
        let iconCenterY = h * 0.50

        let templateImage = makeFlippedMetricCanvasImage(size: CGSize(width: w, height: h), isTemplate: true) { ctx in
            let pillRect = CGRect(x: 0.25, y: 0.8, width: max(4.0, w - 0.5), height: max(4.0, h - 1.6))
            let corner = min(5.0 * scale, pillRect.height * 0.25)
            let pillPath = CGPath(roundedRect: pillRect, cornerWidth: corner, cornerHeight: corner, transform: nil)
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.065).cgColor)
            ctx.addPath(pillPath)
            ctx.fillPath()
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.12).cgColor)
            ctx.setLineWidth(0.75)
            ctx.addPath(pillPath)
            ctx.strokePath()

            if !hasPlayingColor,
               let sym = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
                let cfg = NSImage.SymbolConfiguration(pointSize: iconSize, weight: .semibold)
                let configured = sym.withSymbolConfiguration(cfg) ?? sym
                if let cgSym = configured.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    ctx.saveGState()
                    ctx.translateBy(x: iconCenterX, y: iconCenterY)
                    ctx.scaleBy(x: 1.0, y: -1.0)
                    let drawRect = CGRect(x: -iconSize / 2.0, y: -iconSize / 2.0, width: iconSize, height: iconSize)
                    ctx.clip(to: drawRect, mask: cgSym)
                    ctx.setFillColor(NSColor.black.cgColor)
                    ctx.fill(drawRect)
                    ctx.restoreGState()
                }
            }

            if !isCompactIconOnly {
                let textStartX = iconCenterX + iconSize / 2.0 + 2.2 * scale
                let maxTextW = max(12.0, w - textStartX - 2.6 * scale)
                let font = NSFont.systemFont(ofSize: 9.0 * scale, weight: .semibold)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: NSColor.black
                ]
                let attr = NSAttributedString(string: labelText, attributes: attrs)
                let line = CTLineCreateWithAttributedString(attr)
                let measuredWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
                let overflow = max(0.0, measuredWidth - maxTextW)
                let clampedOffset = min(overflow, max(0.0, marqueeOffsetPt))
                let drawX: CGFloat = overflow > 1.0
                    ? (textStartX - clampedOffset)
                    : (textStartX + (maxTextW - measuredWidth) * 0.20)
                ctx.saveGState()
                if overflow > 1.0 {
                    ctx.clip(to: CGRect(x: textStartX, y: 0, width: maxTextW, height: h))
                }
                ctx.setFillColor(NSColor.black.cgColor)
                ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
                ctx.textPosition = CGPoint(x: drawX, y: h * 0.67)
                CTLineDraw(line, ctx)
                ctx.restoreGState()
            }
        }

        guard hasPlayingColor else {
            return (templateImage, nil)
        }

        let chromaticImage = makeFlippedMetricCanvasImage(size: CGSize(width: w, height: h), isTemplate: false) { ctx in
            if let sym = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
                let cfg = NSImage.SymbolConfiguration(pointSize: iconSize, weight: .semibold)
                let configured = sym.withSymbolConfiguration(cfg) ?? sym
                if let cgSym = configured.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    ctx.saveGState()
                    ctx.translateBy(x: iconCenterX, y: iconCenterY)
                    ctx.scaleBy(x: 1.0, y: -1.0)
                    let drawRect = CGRect(x: -iconSize / 2.0, y: -iconSize / 2.0, width: iconSize, height: iconSize)
                    ctx.clip(to: drawRect, mask: cgSym)
                    ctx.setFillColor(NSColor.systemGreen.cgColor)
                    ctx.fill(drawRect)
                    ctx.restoreGState()
                }
            }
        }
        return (templateImage, chromaticImage)
    }

    /// 计算菜单栏最近一条剪贴板摘要文字所需附加宽度（0 表示隐藏）
    public static func clipboardTrailingTextWidth(for recentText: String?) -> CGFloat {
        guard let text = recentText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return 0
        }
        let clipped = String(text.prefix(18))
        let font = NSFont.menuBarFont(ofSize: 11.5)
        let width = (clipped as NSString).size(withAttributes: [.font: font]).width
        return min(92.0, max(18.0, ceil(width) + 6.0))
    }

    /// 独立剪贴板历史图标（支持板夹 / 剪刀 / 回形针样式 + 暂停实心点 / 单次忽略空心环）
    public static func renderClipboardCapsuleLayers(
        size: CGSize = CGSize(width: 22.0, height: 22.0),
        scene: OmniSceneState,
        isPaused: Bool = false,
        ignoresNextOnly: Bool = false
    ) -> (templateImage: NSImage, chromaticImage: NSImage?) {
        let strokeScale = CGFloat(scene.ringStrokeStyle.lineWidth / 1.5)
        let boardLineWidth = max(6.0, 6.8 * strokeScale)
        let textLineWidth = max(5.6, 6.2 * strokeScale)
        let showsPausedAmber = (isPaused || ignoresNextOnly) && scene.usesStatusBasedArcColor
        let iconStyle = scene.clipboardPreferences.menuIconStyle

        let templateImage = makeFlippedCanvasImage(size: size, isTemplate: true) { ctx in
            // 当宽度略窄于高度时保持 120×120 正方形坐标系水平居中，避免板夹或图标被压扁
            if size.width > 1.0 && size.height > 1.0 && abs(size.width - size.height) > 0.5 {
                let minSide = min(size.width, size.height)
                let scaleX = size.width / minSide
                let scaleY = size.height / minSide
                let targetScale = min(scaleX, scaleY)
                let offsetX = (120.0 * (scaleX - targetScale)) / (2.0 * scaleX)
                let offsetY = (120.0 * (scaleY - targetScale)) / (2.0 * scaleY)
                ctx.translateBy(x: offsetX, y: offsetY)
                ctx.scaleBy(x: targetScale / scaleX, y: targetScale / scaleY)
            }
            switch iconStyle {
            case .board:
                let boardRect = CGRect(x: 24.0, y: 22.0, width: 72.0, height: 84.0)
                let boardPath = CGPath(
                    roundedRect: boardRect,
                    cornerWidth: 13.0,
                    cornerHeight: 13.0,
                    transform: nil
                )
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.setLineWidth(boardLineWidth)
                ctx.addPath(boardPath)
                ctx.strokePath()

                let clipCutout = CGRect(x: 38.0, y: 10.0, width: 44.0, height: 20.0)
                ctx.clear(clipCutout)
                let clipRect = CGRect(x: 42.0, y: 12.0, width: 36.0, height: 15.0)
                let clipPath = CGPath(roundedRect: clipRect, cornerWidth: 6.5, cornerHeight: 6.5, transform: nil)
                ctx.setFillColor(NSColor.black.cgColor)
                ctx.addPath(clipPath)
                ctx.fillPath()

                ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.88).cgColor)
                ctx.setLineWidth(textLineWidth)
                ctx.setLineCap(.round)
                for (y, endX) in [(50.0, 80.0), (68.0, 80.0), (86.0, 66.0)] {
                    ctx.move(to: CGPoint(x: 40.0, y: y))
                    ctx.addLine(to: CGPoint(x: endX, y: y))
                    ctx.strokePath()
                }
            case .scissors, .paperclip:
                let symbolName = (iconStyle == .scissors) ? "scissors" : "paperclip"
                if let symImg = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
                    let cfg = NSImage.SymbolConfiguration(pointSize: 70.0, weight: .medium)
                    let configured = symImg.withSymbolConfiguration(cfg) ?? symImg
                    drawSymbolFlipped(
                        configured,
                        in: ctx,
                        center: CGPoint(x: 60.0, y: 60.0),
                        size: CGSize(width: 78.0, height: 78.0)
                    )
                }
            }

            if (isPaused || ignoresNextOnly) && !showsPausedAmber {
                let badgeRect = CGRect(x: 88.0, y: 12.0, width: 20.0, height: 20.0)
                if ignoresNextOnly {
                    ctx.setStrokeColor(NSColor.black.cgColor)
                    ctx.setLineWidth(5.5)
                    ctx.strokeEllipse(in: badgeRect)
                } else {
                    ctx.setFillColor(NSColor.black.cgColor)
                    ctx.fillEllipse(in: badgeRect)
                }
            }
        }

        guard showsPausedAmber else {
            return (templateImage, nil)
        }

        let chromaticImage = makeFlippedCanvasImage(size: size, isTemplate: false) { ctx in
            if size.width > 1.0 && size.height > 1.0 && abs(size.width - size.height) > 0.5 {
                let minSide = min(size.width, size.height)
                let scaleX = size.width / minSide
                let scaleY = size.height / minSide
                let targetScale = min(scaleX, scaleY)
                let offsetX = (120.0 * (scaleX - targetScale)) / (2.0 * scaleX)
                let offsetY = (120.0 * (scaleY - targetScale)) / (2.0 * scaleY)
                ctx.translateBy(x: offsetX, y: offsetY)
                ctx.scaleBy(x: targetScale / scaleX, y: targetScale / scaleY)
            }
            let badgeRect = CGRect(x: 86.0, y: 10.0, width: 24.0, height: 24.0)
            if ignoresNextOnly {
                ctx.setStrokeColor(NSColor.systemOrange.cgColor)
                ctx.setLineWidth(6.0)
                ctx.strokeEllipse(in: badgeRect)
            } else {
                ctx.setFillColor(NSColor.systemOrange.cgColor)
                ctx.fillEllipse(in: badgeRect)
            }
        }
        return (templateImage, chromaticImage)
    }

    /// 双行指标胶囊（CPU / GPU / RAM / NET / TEMP / FPS / SSD / PWR / 本地插件）：上行紧凑标签，下行等宽实时读数
    public static func renderLabeledMetricCapsuleLayers(
        kind: OmniMenuBarCapsuleKind,
        size: CGSize,
        scene: OmniSceneState
    ) -> (templateImage: NSImage, chromaticImage: NSImage?) {
        let content = labeledMetricContent(for: kind, scene: scene)
        let w = max(24.0, size.width)
        let h = max(16.0, size.height)
        let scale = max(0.75, min(1.16, h / 22.0))
        let topBaselineY = h * 0.41
        let bottomBaselineY = h * 0.85

        let isEqualTwoLine = (kind == .network)
        let topFontSize: CGFloat = (isEqualTwoLine ? 7.8 : 6.6) * scale
        let bottomFontSize: CGFloat = (isEqualTwoLine ? 7.8 : 9.3) * scale
        let topFont = isEqualTwoLine
            ? NSFont.monospacedDigitSystemFont(ofSize: topFontSize, weight: .semibold)
            : roundedFont(size: topFontSize, weight: .bold)
        let bottomFont = NSFont.monospacedDigitSystemFont(ofSize: bottomFontSize, weight: .bold)

        let topAlertColor = (scene.usesStatusBasedArcColor ? content.topAlertColor : nil)
        let bottomAlertColor = (scene.usesStatusBasedArcColor ? content.bottomAlertColor : nil)

        let templateImage = makeFlippedMetricCanvasImage(size: CGSize(width: w, height: h), isTemplate: true) { ctx in
            let pillRect = CGRect(x: 0.25, y: 0.8, width: max(4.0, w - 0.5), height: max(4.0, h - 1.6))
            let corner = min(5.0 * scale, pillRect.height * 0.25)
            let pillPath = CGPath(roundedRect: pillRect, cornerWidth: corner, cornerHeight: corner, transform: nil)
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.065).cgColor)
            ctx.addPath(pillPath)
            ctx.fillPath()
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.12).cgColor)
            ctx.setLineWidth(0.75)
            ctx.addPath(pillPath)
            ctx.strokePath()

            if topAlertColor == nil {
                drawMetricFittedText(
                    content.topText,
                    in: ctx,
                    centerX: w / 2.0,
                    maxWidth: w - 2.4,
                    baselineY: topBaselineY,
                    font: topFont,
                    color: NSColor.black.withAlphaComponent(isEqualTwoLine ? 0.90 : 0.72)
                )
            }
            if bottomAlertColor == nil {
                drawMetricFittedText(
                    content.bottomText,
                    in: ctx,
                    centerX: w / 2.0,
                    maxWidth: w - 2.4,
                    baselineY: bottomBaselineY,
                    font: bottomFont,
                    color: .black
                )
            }
        }

        guard topAlertColor != nil || bottomAlertColor != nil else {
            return (templateImage, nil)
        }

        let chromaticImage = makeFlippedMetricCanvasImage(size: CGSize(width: w, height: h), isTemplate: false) { ctx in
            if let topAlertColor {
                drawMetricFittedText(
                    content.topText,
                    in: ctx,
                    centerX: w / 2.0,
                    maxWidth: w - 2.4,
                    baselineY: topBaselineY,
                    font: topFont,
                    color: topAlertColor
                )
            }
            if let bottomAlertColor {
                drawMetricFittedText(
                    content.bottomText,
                    in: ctx,
                    centerX: w / 2.0,
                    maxWidth: w - 2.4,
                    baselineY: bottomBaselineY,
                    font: bottomFont,
                    color: bottomAlertColor
                )
            }
        }
        return (templateImage, chromaticImage)
    }

    private struct LabeledMetricContent {
        let topText: String
        let bottomText: String
        let topAlertColor: NSColor?
        let bottomAlertColor: NSColor?
    }

    private static func labeledMetricContent(
        for kind: OmniMenuBarCapsuleKind,
        scene: OmniSceneState
    ) -> LabeledMetricContent {
        let vitals = scene.systemVitals
        switch kind {
        case .cpu:
            let valText = vitals.isSupported ? "\(Int(vitals.cpuUsagePercent.rounded()))%" : "--"
            let alert: NSColor? = vitals.cpuUsagePercent >= 92.0 ? .systemRed : (vitals.cpuUsagePercent >= 80.0 ? .systemOrange : nil)
            return LabeledMetricContent(topText: "CPU", bottomText: valText, topAlertColor: nil, bottomAlertColor: alert)
        case .gpu:
            let valText = vitals.gpuUsagePercent.map { "\(Int($0.rounded()))%" } ?? "--"
            let gpuVal = vitals.gpuUsagePercent ?? 0
            let alert: NSColor? = gpuVal >= 92.0 ? .systemRed : (gpuVal >= 80.0 ? .systemOrange : nil)
            return LabeledMetricContent(topText: "GPU", bottomText: valText, topAlertColor: nil, bottomAlertColor: alert)
        case .memory:
            let pct = Int((vitals.memoryUsedFraction * 100.0).rounded())
            let valText = vitals.memoryTotalBytes > 0 ? "\(pct)%" : "--"
            let pressurePct = vitals.memoryPressurePercent ?? 0
            let alert: NSColor? = (vitals.memoryPressure == .critical || pressurePct >= 85 || pct >= 92)
                ? .systemRed
                : ((vitals.memoryPressure == .warning || pressurePct >= 65 || pct >= 84) ? .systemOrange : nil)
            return LabeledMetricContent(topText: "RAM", bottomText: valText, topAlertColor: nil, bottomAlertColor: alert)
        case .network:
            // 菜单栏双行胶囊采用紧致去 /s 后缀的简洁格式（如 ↑1K / ↓68K / ↓3.2M）
            let upText = "↑" + compactMenuBarThroughput(scene.bytesOutPerSec)
            let downText = "↓" + compactMenuBarThroughput(scene.bytesInPerSec)
            return LabeledMetricContent(topText: upText, bottomText: downText, topAlertColor: nil, bottomAlertColor: nil)
        case .temperature:
            let temp = vitals.primaryTemperatureCelsius
            let valText = temp.map { "\(Int($0.rounded()))°" } ?? "--"
            let t = temp ?? 0
            let alert: NSColor? = t >= 90.0 ? .systemRed : (t >= 75.0 ? .systemOrange : nil)
            return LabeledMetricContent(topText: "TEMP", bottomText: valText, topAlertColor: nil, bottomAlertColor: alert)
        case .fps:
            let valText = vitals.displayFPS.map { "\(Int($0.rounded()))" } ?? "--"
            return LabeledMetricContent(topText: "FPS", bottomText: valText, topAlertColor: nil, bottomAlertColor: nil)
        case .disk:
            let pct = Int((vitals.diskUsedFraction * 100.0).rounded())
            let valText = vitals.diskTotalBytes > 0 ? "\(pct)%" : "--"
            let alert: NSColor? = pct >= 92 ? .systemRed : (pct >= 85 ? .systemOrange : nil)
            return LabeledMetricContent(topText: "SSD", bottomText: valText, topAlertColor: nil, bottomAlertColor: alert)
        case .power:
            let pctInt = Int((scene.batteryLevel * 100.0).rounded())
            let label = scene.wattage != nil ? "PWR" : (scene.isInternalBatteryPresent ? "BAT" : "PWR")
            let valText: String = {
                if let watts = scene.wattage {
                    return "\(Int(watts.rounded()))W"
                }
                if scene.isInternalBatteryPresent {
                    return "\(pctInt)%"
                }
                return "AC"
            }()
            let alert: NSColor? = {
                if scene.isCharging { return .systemGreen }
                if scene.isInternalBatteryPresent && pctInt <= scene.lowBatteryRedThresholdPercent { return .systemRed }
                return nil
            }()
            return LabeledMetricContent(topText: label, bottomText: valText, topAlertColor: nil, bottomAlertColor: alert)
        case .plugin:
            if let snap = scene.localPluginSnapshot {
                let alertColor = Self.nsColor(fromHex: snap.accentHex)
                return LabeledMetricContent(
                    topText: snap.topLabel,
                    bottomText: snap.bottomValue,
                    topAlertColor: nil,
                    bottomAlertColor: alertColor
                )
            }
            return LabeledMetricContent(topText: "PLG", bottomText: "--", topAlertColor: nil, bottomAlertColor: nil)
        case .clipboard, .focusMic, .vitals, .nowPlaying, .primary:
            return LabeledMetricContent(topText: "", bottomText: "", topAlertColor: nil, bottomAlertColor: nil)
        }
    }

    private static func makeFlippedMetricCanvasImage(
        size: CGSize,
        isTemplate: Bool,
        draw: @escaping (CGContext) -> Void
    ) -> NSImage {
        let image = NSImage(size: size, flipped: false) { bounds in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)
            ctx.saveGState()
            defer { ctx.restoreGState() }
            ctx.translateBy(x: 0, y: bounds.height)
            ctx.scaleBy(x: 1.0, y: -1.0)
            draw(ctx)
            return true
        }
        image.isTemplate = isTemplate
        return image
    }

    private static func drawMetricFittedText(
        _ text: String,
        in ctx: CGContext,
        centerX: CGFloat,
        maxWidth: CGFloat,
        baselineY: CGFloat,
        font: NSFont,
        color: NSColor
    ) {
        guard !text.isEmpty else { return }
        func buildLine(sizePt: CGFloat) -> (CTLine, CGFloat) {
            let scaledFont = NSFont(descriptor: font.fontDescriptor, size: sizePt) ?? font
            let attrs: [NSAttributedString.Key: Any] = [
                .font: scaledFont,
                .kern: -sizePt * 0.025,
                .foregroundColor: color
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
            let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            return (line, width)
        }

        var (line, measuredWidth) = buildLine(sizePt: font.pointSize)
        if measuredWidth > maxWidth && maxWidth > 4.0 {
            let ratio = max(0.68, maxWidth / measuredWidth)
            (line, measuredWidth) = buildLine(sizePt: font.pointSize * ratio)
        }

        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setFillColor(color.cgColor)
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = CGPoint(x: centerX - measuredWidth / 2.0, y: baselineY)
        CTLineDraw(line, ctx)
    }

    /// 将多个启用胶囊按紧凑布局合成到单张 Template 图像与按需 Chromatic 叠层图像中
    public static func composeUnifiedMenuBarStrip(
        layout: OmniStatusBarStripLayout,
        iconPt: CGFloat,
        scale: CGFloat = 2.0,
        scene: OmniSceneState,
        isClipboardPaused: Bool = false,
        clipboardIgnoresNextOnly: Bool = false,
        clipboardRecentCopyText: String? = nil,
        nowPlayingMarqueeOffsetPt: CGFloat = 0
    ) -> (templateImage: NSImage, chromaticImage: NSImage?) {
        let stripSize = CGSize(width: layout.totalWidth, height: layout.barHeight)
        let slotSize = CGSize(width: iconPt, height: iconPt)

        var slotLayers: [(rect: CGRect, template: NSImage, chromatic: NSImage?)] = []
        slotLayers.reserveCapacity(layout.slots.count)
        var hasChromatic = false
        var clipboardSlotRect: CGRect? = nil

        for slot in layout.slots {
            let layers: (templateImage: NSImage, chromaticImage: NSImage?)
            switch slot.kind {
            case .clipboard:
                clipboardSlotRect = slot.frame
                let iconRectWidth = min(slot.frame.width, iconPt)
                layers = renderClipboardCapsuleLayers(
                    size: CGSize(width: iconRectWidth, height: iconPt),
                    scene: scene,
                    isPaused: isClipboardPaused,
                    ignoresNextOnly: clipboardIgnoresNextOnly
                )
                let iconOnlyRect = CGRect(x: slot.frame.minX, y: slot.frame.minY, width: iconRectWidth, height: iconPt)
                if layers.chromaticImage != nil { hasChromatic = true }
                slotLayers.append((iconOnlyRect, layers.templateImage, layers.chromaticImage))
                continue
            case .focusMic:
                layers = renderFocusMicCapsuleLayers(size: slotSize, scene: scene)
            case .vitals:
                layers = renderVitalsCapsuleLayers(size: slotSize, scene: scene)
            case .nowPlaying:
                layers = renderNowPlayingCapsuleLayers(
                    size: slot.frame.size,
                    scene: scene,
                    marqueeOffsetPt: nowPlayingMarqueeOffsetPt
                )
            case .cpu, .gpu, .memory, .network, .temperature, .fps, .disk, .power, .plugin:
                layers = renderLabeledMetricCapsuleLayers(kind: slot.kind, size: slot.frame.size, scene: scene)
            case .primary:
                let primary = renderAppKitLayers(size: slot.frame.size, scale: scale, scene: scene)
                layers = (primary.templateImage, primary.chromaticImage)
            }
            if layers.chromaticImage != nil {
                hasChromatic = true
            }
            slotLayers.append((slot.frame, layers.templateImage, layers.chromaticImage))
        }

        let trimmedRecent = clipboardRecentCopyText?.trimmingCharacters(in: .whitespacesAndNewlines)

        let templateImage = NSImage(size: stripSize, flipped: false) { _ in
            for item in slotLayers {
                let drawRect = CGRect(
                    x: item.rect.minX,
                    y: layout.barHeight - item.rect.maxY,
                    width: item.rect.width,
                    height: item.rect.height
                )
                item.template.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
            }
            if let clipRect = clipboardSlotRect,
               let recent = trimmedRecent, !recent.isEmpty,
               clipRect.width > iconPt + 6.0 {
                let font = NSFont.menuBarFont(ofSize: 11.5)
                let style = NSMutableParagraphStyle()
                style.lineBreakMode = .byTruncatingTail
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: NSColor.black,
                    .paragraphStyle: style
                ]
                let textHeight = ceil(font.ascender - font.descender + 2.0)
                let textRect = CGRect(
                    x: clipRect.minX + iconPt + 2.0,
                    y: ((layout.barHeight - textHeight) / 2.0).rounded(.toNearestOrEven),
                    width: clipRect.width - iconPt - 4.0,
                    height: textHeight
                )
                (recent as NSString).draw(in: textRect, withAttributes: attrs)
            }
            return true
        }
        templateImage.isTemplate = true

        guard hasChromatic else {
            return (templateImage, nil)
        }

        let chromaticImage = NSImage(size: stripSize, flipped: false) { _ in
            for item in slotLayers {
                guard let chrom = item.chromatic else { continue }
                let drawRect = CGRect(
                    x: item.rect.minX,
                    y: layout.barHeight - item.rect.maxY,
                    width: item.rect.width,
                    height: item.rect.height
                )
                chrom.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
            }
            return true
        }
        chromaticImage.isTemplate = false
        return (templateImage, chromaticImage)
    }
    #endif
}
