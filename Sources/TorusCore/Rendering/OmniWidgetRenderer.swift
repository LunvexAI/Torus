import Foundation
import CoreGraphics
#if canImport(AppKit)
import AppKit
import CoreText
#endif

/// 菜单栏与 Dock 双图层渲染纯值描述契约（Template 底层 + 可选 Chromatic 状态叠层）
public struct OmniWidgetRenderPlan: Sendable, Equatable, Hashable {
    public enum ChromaticAccent: String, Sendable, Equatable, Hashable {
        case none               // 纯单色模板模式（进度弧绘入 Template 层）
        case awakeAmber         // 防休眠激活态（琥珀金 #FF9F0A）
        case lowBatteryRed      // 低电量告警态（红色 #FF453A）
        case chargingGreen      // 充电态（青绿 #30D158）
        case pluggedIn          // 已接电源未充独立色（仅当用户配置 pluggedInHex 时启用）
        case lowPowerYellow     // 低电量模式黄 (#FFD60A)
    }

    public let canvasSize: CGSize
    public let scaleFactor: CGFloat
    public let ringLineWidth: CGFloat
    public struct SplitOuterRing: Sendable, Equatable, Hashable {
        public let left: Double?
        public let right: Double?

        public init(left: Double?, right: Double?) {
            self.left = left
            self.right = right
        }
    }

    public let outerRingProgress: Double        // 0.02 ~ 1.0
    /// 非 nil 时外环拆成左右两段，分别表示左耳与右耳。nil 的一侧保持空槽，
    /// 不得用另一侧、综合电量或充电盒电量填补。
    public let splitOuterRingProgress: SplitOuterRing?
    public let baseIndicatorFraction: Double    // 0.0 ~ 1.0
    public let showsBaseIndicator: Bool
    public let isBaseMuted: Bool
    public let volumeIndicatorStyle: OmniVolumeIndicatorStyle
    public let usesBluetoothVolumeBlueTint: Bool
    public let bluetoothVolumeTintMode: OmniBluetoothVolumeTintMode
    public let accentTheme: OmniAccentTheme
    public let usesSplitArcForTopGap: Bool
    public let topGapPercentageText: String?
    public let showsTopChargingBolt: Bool
    public let showsTopPowerPlug: Bool
    public let centerText: String?
    public let centerSymbolName: String
    public let wifiLevel: Int                   // 0 ~ 3 格手绘矢量 Wi-Fi 信号
    public let isWifiWiredOrOther: Bool         // 是否非原生 Wi-Fi (如以太网、个人热点或不可用)
    public let chromaticAccent: ChromaticAccent
    /// 中心 glyph 缩放倍率 (1.0 ~ 1.8)，由网络/蓝牙各自的图标大小偏好决定。
    public let centerGlyphScale: CGFloat
    public let isBluetoothCenterGlyph: Bool
    public let usesSplitBudChromaticColors: Bool
    public let customIconColors: OmniIconCustomColors

    /// 是否需要开启顶层彩色 CALayer 叠加层
    public var requiresChromaticOverlay: Bool {
        return chromaticAccent != .none
            || usesSplitBudChromaticColors
            || (showsBaseIndicator && usesBluetoothVolumeBlueTint)
            || customIconColors.dischargingHex != nil
            || (isBluetoothCenterGlyph && customIconColors.bluetoothGlyphHex != nil)
    }

    /// 底层 NSImageView 永远保持 isTemplate = true，确保拖拽切换 Space 或多屏失焦时跟随系统变暗
    public var templateLayerIsTemplate: Bool {
        return true
    }
}

/// 状态栏 120 像素对称几何系统（OmniRing 对称微环：以正下方 90° 为严格左右镜像轴）
public enum OmniStatusIconGeometry {
    public static let canvasWidth: CGFloat = 120.0
    public static let canvasHeight: CGFloat = 120.0

    /// 对称画布正中心 (60, 60)
    public static let artworkCenterX: CGFloat = 60.0
    public static let batteryCenter = CGPoint(x: artworkCenterX, y: 60.0)
    public static let batteryRadius: CGFloat = 50.5

    /// 精确左右对称外环：145° (90°+55°) 顺时针经顶至 395°/35° (90°-55°)，总跨度 250°
    public static let batteryStartAngle: CGFloat = 145.0 * .pi / 180.0
    public static let batterySweepAngle: CGFloat = 250.0 * .pi / 180.0

    /// 顶部豁口宽度（闪电/插头与电量百分比分别适配紧凑与舒展间隙，默认开启显示）
    public static let batteryValueTopGapWidth: CGFloat = 58.0
    public static let batteryBoltTopGapWidth: CGFloat = 54.0

    /// 精致均衡的外环标准线宽 (7.6pt / 120pt)
    public static let baseRingLineWidth: CGFloat = 7.6

    /// 中心焦点符号锚点（居于画布正中心）
    public static let wifiSymbolCenter = CGPoint(x: artworkCenterX, y: 60.0)

    /// 中心留白舒展 Wi-Fi 几何参数 (225°...315° 左右严格对称，同步适度放大提升小尺寸菜单栏清晰度)
    private static let wifiOuterCenter = CGPoint(x: artworkCenterX, y: 79.5)
    private static let wifiOuterRadius: CGFloat = 37.5
    private static let wifiOuterStart: CGFloat = 225.0 * .pi / 180.0
    private static let wifiOuterEnd: CGFloat = 315.0 * .pi / 180.0

    /// 底部 4 颗镜像圆点角度：[118.5°, 99.5°, 80.5°, 61.5°]（相邻 19°，两端距弧尾均留 26.5°）
    public static let volumeDotAnglesDegrees: [CGFloat] = [118.5, 99.5, 80.5, 61.5]
    public static let volumeDots: [CGPoint] = volumeDotAnglesDegrees.map { deg in
        let rad = deg * .pi / 180.0
        return CGPoint(
            x: batteryCenter.x + batteryRadius * cos(rad),
            y: batteryCenter.y + batteryRadius * sin(rad)
        )
    }
    public static let volumeDotRadius: CGFloat = 4.3

    /// 底部连续音量/亮度指示弧起止角：123° -> 57°（以 90° 为对称轴，左右距外弧尾各留 22°）
    public static let volumeArcStartAngle: CGFloat = 123.0 * .pi / 180.0
    public static let volumeArcEndAngle: CGFloat = 57.0 * .pi / 180.0

    private static func topGapFractions(topGapWidth: CGFloat) -> (gapStart: Double, gapEnd: Double) {
        let arcLength = batteryRadius * batterySweepAngle
        let gapFraction = min(1.0, max(0.0, Double(topGapWidth / arcLength)))
        let gapStart = (1.0 - gapFraction) / 2.0
        let gapEnd = gapStart + gapFraction
        return (gapStart, gapEnd)
    }

    /// 计算左右分弧可用跨度（开启顶部豁口时扣除顶部留白比例，避免 76% 电量即提前打满）
    public static func splitBudSpans(hasTopGap: Bool, topGapWidth: CGFloat) -> (leftSpan: Double, rightSpan: Double) {
        guard hasTopGap else { return (0.5, 0.5) }
        let (gapStart, gapEnd) = topGapFractions(topGapWidth: topGapWidth)
        return (gapStart, 1.0 - gapEnd)
    }

    /// 生成带顶部豁口的外环轨迹或填充 Path（在 Y 轴向下的局部坐标系中以逆时针 clockwise = false 绘制）
    public static func batteryArc(
        from start: Double,
        to end: Double,
        hasTopGap: Bool,
        topGapWidth: CGFloat
    ) -> CGPath {
        let clampedStart = max(0.0, min(1.0, start))
        let clampedEnd = max(0.0, min(1.0, end))
        guard clampedEnd > clampedStart else { return CGMutablePath() }

        let path = CGMutablePath()
        guard hasTopGap else {
            let sAngle = batteryStartAngle + batterySweepAngle * CGFloat(clampedStart)
            let eAngle = batteryStartAngle + batterySweepAngle * CGFloat(clampedEnd)
            path.addArc(center: batteryCenter, radius: batteryRadius, startAngle: sAngle, endAngle: eAngle, clockwise: false)
            return path
        }

        let (gapStart, gapEnd) = topGapFractions(topGapWidth: topGapWidth)

        // 第一段（左侧）
        let firstEnd = min(clampedEnd, gapStart)
        if firstEnd > clampedStart {
            let sAngle = batteryStartAngle + batterySweepAngle * CGFloat(clampedStart)
            let eAngle = batteryStartAngle + batterySweepAngle * CGFloat(firstEnd)
            path.addArc(center: batteryCenter, radius: batteryRadius, startAngle: sAngle, endAngle: eAngle, clockwise: false)
        }

        // 第二段（右侧）：必须显式 move(to:) 断开子路径，严禁两段之间产生连线穿过顶部豁口！
        let secondStart = max(clampedStart, gapEnd)
        if clampedEnd > secondStart {
            let sAngle = batteryStartAngle + batterySweepAngle * CGFloat(secondStart)
            let eAngle = batteryStartAngle + batterySweepAngle * CGFloat(clampedEnd)
            let startPoint = CGPoint(
                x: batteryCenter.x + batteryRadius * cos(sAngle),
                y: batteryCenter.y + batteryRadius * sin(sAngle)
            )
            path.move(to: startPoint)
            path.addArc(center: batteryCenter, radius: batteryRadius, startAngle: sAngle, endAngle: eAngle, clockwise: false)
        }
        return path
    }

    /// 顶部豁口左右对称进度：左右两弧各自从弧段中点向顶底两端同步镜像扩展，确保任意电量下左右对称、上下弧端留白一致且绝不跨豁口连线。
    public static func splitTopGapProgressPath(
        progress: Double,
        topGapWidth: CGFloat
    ) -> CGPath {
        let p = max(0.0, min(1.0, progress))
        guard p > 0 else { return CGMutablePath() }
        let (gapStart, gapEnd) = topGapFractions(topGapWidth: topGapWidth)

        let path = CGMutablePath()
        let leftMid = gapStart * 0.5
        let leftHalf = leftMid * p
        if leftHalf > 0 {
            let sAngle = batteryStartAngle + batterySweepAngle * CGFloat(leftMid - leftHalf)
            let eAngle = batteryStartAngle + batterySweepAngle * CGFloat(leftMid + leftHalf)
            path.addArc(center: batteryCenter, radius: batteryRadius, startAngle: sAngle, endAngle: eAngle, clockwise: false)
        }

        let rightMid = (gapEnd + 1.0) * 0.5
        let rightHalf = (1.0 - gapEnd) * 0.5 * p
        if rightHalf > 0 {
            let sAngle = batteryStartAngle + batterySweepAngle * CGFloat(rightMid - rightHalf)
            let eAngle = batteryStartAngle + batterySweepAngle * CGFloat(rightMid + rightHalf)
            let startPoint = CGPoint(
                x: batteryCenter.x + batteryRadius * cos(sAngle),
                y: batteryCenter.y + batteryRadius * sin(sAngle)
            )
            path.move(to: startPoint)
            path.addArc(center: batteryCenter, radius: batteryRadius, startAngle: sAngle, endAngle: eAngle, clockwise: false)
        }
        return path
    }

    /// 单环自顶部向左右两侧镜像对称填充；AirPods 双环把开口两侧有效跨度分给左右耳（缺读数的一侧不画）。
    public static func outerRingProgressPath(
        plan: OmniWidgetRenderPlan,
        hasTopGap: Bool,
        topGapWidth: CGFloat
    ) -> CGPath {
        if let split = plan.splitOuterRingProgress {
            let (leftSpan, rightSpan) = splitBudSpans(hasTopGap: hasTopGap, topGapWidth: topGapWidth)
            let path = CGMutablePath()
            if let left = split.left {
                path.addPath(batteryArc(from: 0.0, to: leftSpan * left, hasTopGap: hasTopGap, topGapWidth: topGapWidth))
            }
            if let right = split.right {
                path.addPath(batteryArc(from: 1.0 - rightSpan * right, to: 1.0, hasTopGap: hasTopGap, topGapWidth: topGapWidth))
            }
            return path
        }
        if hasTopGap {
            return splitTopGapProgressPath(progress: plan.outerRingProgress, topGapWidth: topGapWidth)
        }
        let p = max(0.0, min(1.0, plan.outerRingProgress))
        return batteryArc(from: 0.5 * (1.0 - p), to: 0.5 * (1.0 + p), hasTopGap: false, topGapWidth: 0)
    }

    /// 连续音量弧底部填充
    public static func volumeArcTrack() -> CGPath {
        let path = CGMutablePath()
        path.addArc(center: batteryCenter, radius: batteryRadius, startAngle: volumeArcStartAngle, endAngle: volumeArcEndAngle, clockwise: true)
        return path
    }

    public static func volumeArcFill(progress: Double) -> CGPath {
        let clamped = max(0.0, min(1.0, progress))
        guard clamped > 0 else { return CGMutablePath() }
        let sweep = volumeArcStartAngle - volumeArcEndAngle
        let end = volumeArcStartAngle - sweep * CGFloat(clamped)
        let path = CGMutablePath()
        path.addArc(center: batteryCenter, radius: batteryRadius, startAngle: volumeArcStartAngle, endAngle: end, clockwise: true)
        return path
    }

    /// 充电闪电原生矢量 Path（放大饱满适配顶部豁口，中心对齐至 (60, 16.5)，不碰外环圆帽与 Wi-Fi 弧）
    public static func batteryChargingBoltPath(scale: CGFloat = 1.0) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 62.1, y: 2.2))
        path.addQuadCurve(to: CGPoint(x: 62.6, y: 3.3), control: CGPoint(x: 62.8, y: 2.5))
        path.addLine(to: CGPoint(x: 61.2, y: 7.8))
        path.addLine(to: CGPoint(x: 65.9, y: 7.8))
        path.addQuadCurve(to: CGPoint(x: 67.3, y: 8.6), control: CGPoint(x: 66.9, y: 7.8))
        path.addQuadCurve(to: CGPoint(x: 67.0, y: 10.0), control: CGPoint(x: 67.6, y: 9.3))
        path.addLine(to: CGPoint(x: 57.0, y: 21.3))
        path.addQuadCurve(to: CGPoint(x: 55.6, y: 21.6), control: CGPoint(x: 56.4, y: 22.0))
        path.addQuadCurve(to: CGPoint(x: 55.3, y: 20.5), control: CGPoint(x: 55.0, y: 21.3))
        path.addLine(to: CGPoint(x: 57.4, y: 14.1))
        path.addLine(to: CGPoint(x: 52.9, y: 14.1))
        path.addQuadCurve(to: CGPoint(x: 51.6, y: 13.3), control: CGPoint(x: 52.0, y: 14.1))
        path.addQuadCurve(to: CGPoint(x: 51.9, y: 12.0), control: CGPoint(x: 51.3, y: 12.6))
        path.addLine(to: CGPoint(x: 61.1, y: 2.7))
        path.addQuadCurve(to: CGPoint(x: 62.1, y: 2.2), control: CGPoint(x: 61.6, y: 2.1))
        path.closeSubpath()

        let effectiveScale = 1.48 * (scale.isFinite && scale > 0 ? scale : 1.0)
        let originalCenter = CGPoint(x: 59.45, y: 11.98)
        let targetCenter = CGPoint(x: artworkCenterX, y: 16.5)
        var transform = CGAffineTransform(
            a: effectiveScale,
            b: 0,
            c: 0,
            d: effectiveScale,
            tx: targetCenter.x - originalCenter.x * effectiveScale,
            ty: targetCenter.y - originalCenter.y * effectiveScale
        )
        return path.copy(using: &transform) ?? path
    }

    /// 电源插头原生矢量 Path（高对比饱满轮廓，居中于 (60, 16.0)，取代微小模糊 SF Symbol）
    public static func batteryPowerPlugPath(scale: CGFloat = 1.0) -> CGPath {
        let path = CGMutablePath()

        // 左侧电源线尾
        path.addRoundedRect(
            in: CGRect(x: 42.5, y: 13.2, width: 9.0, height: 5.6),
            cornerWidth: 2.8,
            cornerHeight: 2.8
        )

        // 中央 D 形圆顶插头本体（注意 Y 向下坐标系 clockwise: false 为左半圆弧递增方向）
        path.move(to: CGPoint(x: 59.5, y: 5.0))
        path.addLine(to: CGPoint(x: 65.5, y: 5.0))
        path.addQuadCurve(to: CGPoint(x: 67.5, y: 7.0), control: CGPoint(x: 67.5, y: 5.0))
        path.addLine(to: CGPoint(x: 67.5, y: 25.0))
        path.addQuadCurve(to: CGPoint(x: 65.5, y: 27.0), control: CGPoint(x: 67.5, y: 27.0))
        path.addLine(to: CGPoint(x: 59.5, y: 27.0))
        path.addArc(
            center: CGPoint(x: 59.5, y: 16.0),
            radius: 11.0,
            startAngle: .pi / 2.0,
            endAngle: 3.0 * .pi / 2.0,
            clockwise: false
        )
        path.closeSubpath()

        // 右侧双圆角插脚（上下间距 6.2pt，小尺寸 Retina 下清晰分明）
        path.addRoundedRect(
            in: CGRect(x: 66.0, y: 8.5, width: 11.5, height: 4.4),
            cornerWidth: 2.2,
            cornerHeight: 2.2
        )
        path.addRoundedRect(
            in: CGRect(x: 66.0, y: 19.1, width: 11.5, height: 4.4),
            cornerWidth: 2.2,
            cornerHeight: 2.2
        )

        guard scale.isFinite, scale > 0, scale != 1.0 else { return path }
        let pivot = CGPoint(x: artworkCenterX, y: 16.0)
        var transform = CGAffineTransform(
            a: scale,
            b: 0,
            c: 0,
            d: scale,
            tx: pivot.x * (1 - scale),
            ty: pivot.y * (1 - scale)
        )
        return path.copy(using: &transform) ?? path
    }

    /// 对称留白 Wi-Fi 矢量外圆弧与中间圆弧
    public static func wifiOuterArc() -> CGPath {
        let path = CGMutablePath()
        path.addArc(center: wifiOuterCenter, radius: wifiOuterRadius, startAngle: wifiOuterStart, endAngle: wifiOuterEnd, clockwise: false)
        return path
    }

    public static func wifiMiddleArc() -> CGPath {
        let path = CGMutablePath()
        path.addArc(center: wifiOuterCenter, radius: 24.0, startAngle: wifiOuterStart, endAngle: wifiOuterEnd, clockwise: false)
        return path
    }

    /// 居中圆润 Wi-Fi 核心圆滴 (与上两弧协调居中)
    public static func wifiDot() -> CGPath {
        let path = CGMutablePath()
        let dotCenter = CGPoint(x: artworkCenterX, y: 74.5)
        let r: CGFloat = 5.4
        path.addEllipse(in: CGRect(x: dotCenter.x - r, y: dotCenter.y - r, width: r * 2, height: r * 2))
        return path
    }

    /// 原生经典蓝牙符文矢量路径（居中于 (60, 60)，同步放大适配主图标视觉重心）
    public static func bluetoothRunePath() -> CGPath {
        let path = CGMutablePath()
        // 主竖脊
        path.move(to: CGPoint(x: 60.0, y: 34.0))
        path.addLine(to: CGPoint(x: 60.0, y: 86.0))
        // 上尖三角 -> 交叉至左下臂
        path.move(to: CGPoint(x: 60.0, y: 34.0))
        path.addLine(to: CGPoint(x: 75.0, y: 47.0))
        path.addLine(to: CGPoint(x: 45.0, y: 73.0))
        // 左上臂交叉 -> 下尖三角回主脊底
        path.move(to: CGPoint(x: 45.0, y: 47.0))
        path.addLine(to: CGPoint(x: 75.0, y: 73.0))
        path.addLine(to: CGPoint(x: 60.0, y: 86.0))
        return path
    }

    /// 根据字号线性插值计算顶部居中数字基线坐标 (`batteryValueBaseline`)
    public static func batteryValueBaseline(fontSize: CGFloat) -> CGPoint {
        let referenceFontSize: CGFloat = 20.0
        let referenceBaseline: CGFloat = 17.0
        let currentFontSize: CGFloat = 32.0
        let currentBaseline: CGFloat = 24.0
        let slope = (currentBaseline - referenceBaseline) / (currentFontSize - referenceFontSize)
        return CGPoint(
            x: artworkCenterX,
            y: referenceBaseline + (fontSize - referenceFontSize) * slope
        )
    }
}

public enum OmniWidgetRenderer {
    /// 四段音量圆点映射纯函数（按音量占比映射 0~4 颗状态点）：
    /// - 静音或音量 <= 0.0001 -> 0 颗点
    /// - (0.0001, 0.25] -> 1 颗点
    /// - (0.25, 0.50]   -> 2 颗点
    /// - (0.50, 0.75]   -> 3 颗点
    /// - (0.75, 1.00]   -> 4 颗点
    public static func volumeDotCount(fraction: Double, isMuted: Bool) -> Int {
        let clamped = max(0.0, min(1.0, fraction))
        guard !isMuted && clamped > 0.0001 else { return 0 }
        if clamped <= 0.25 { return 1 }
        if clamped <= 0.50 { return 2 }
        if clamped <= 0.75 { return 3 }
        return 4
    }

    /// 将物理像素坐标对齐至 Retina 网格
    public static func alignToPixelGrid(_ value: CGFloat, scale: CGFloat = 2.0) -> CGFloat {
        let effectiveScale = max(1.0, scale)
        return (value * effectiveScale).rounded(.toNearestOrEven) / effectiveScale
    }

    /// 计算与 NSStatusBarButton（`.imageOnly` + `.scaleNone`）严格对齐的叠层居中矩形（点坐标）
    public static func centeredOverlayFrame(imageSize: CGSize, in containerBounds: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        return CGRect(
            x: containerBounds.minX + (containerBounds.width - imageSize.width) / 2.0,
            y: containerBounds.minY + (containerBounds.height - imageSize.height) / 2.0,
            width: imageSize.width,
            height: imageSize.height
        )
    }

    /// 根据当前场景状态生成纯值双图层渲染计划
    static func resolvedOuterMetric(_ scene: OmniSceneState) -> OmniSlotMapping.OuterRingMetric {
        let primary = scene.slotMapping.outerRing
        guard !outerMetricIsAvailable(primary, scene: scene),
              let fallback = scene.slotMapping.fallbackOuterRing,
              outerMetricIsAvailable(fallback, scene: scene) else {
            return primary
        }
        return fallback
    }

    static func outerMetricIsAvailable(
        _ metric: OmniSlotMapping.OuterRingMetric,
        scene: OmniSceneState
    ) -> Bool {
        switch metric {
        case .batteryOrAwakeCountdown:
            return scene.isInternalBatteryPresent
                || (scene.isAwakeEngaged && (scene.awakeTotalSeconds ?? 0) > 0)
        case .batteryOnly:
            return scene.isInternalBatteryPresent
        case .systemLoad:
            return scene.wattage != nil
        case .cpuLoad:
            return scene.systemVitals.isSupported
        case .memoryUsage:
            return scene.systemVitals.isSupported && scene.systemVitals.memoryTotalBytes > 0
        case .memoryPressure:
            return scene.systemVitals.isSupported && scene.systemVitals.memoryPressure != .unknown
        case .gpuLoad:
            return scene.systemVitals.isSupported && scene.systemVitals.gpuUsagePercent != nil
        case .thermalLoad:
            return scene.systemVitals.isSupported && scene.systemVitals.primaryTemperatureCelsius != nil
        }
    }

    static func resolvedCenterMetric(_ scene: OmniSceneState) -> OmniSlotMapping.CenterFocalMetric {
        let primary = scene.slotMapping.centerFocal
        guard !centerMetricIsAvailable(primary, scene: scene),
              let fallback = scene.slotMapping.fallbackCenterFocal,
              centerMetricIsAvailable(fallback, scene: scene) else {
            return primary
        }
        return fallback
    }

    static func centerMetricIsAvailable(
        _ metric: OmniSlotMapping.CenterFocalMetric,
        scene: OmniSceneState
    ) -> Bool {
        switch metric {
        case .adaptiveNetworkOrAudioGlyph:
            return true
        case .inputSource:
            return !scene.currentInputSourceLabel.isEmpty
        case .batteryPercentage:
            return scene.isInternalBatteryPresent
        case .liveDownloadThroughput:
            return true
        case .liveSystemWatts:
            return scene.wattage != nil
        }
    }

    static func resolvedBaseMetric(_ scene: OmniSceneState) -> OmniSlotMapping.BaseIndicatorMetric {
        let primary = scene.slotMapping.baseIndicator
        guard !baseMetricIsAvailable(primary, scene: scene),
              let fallback = scene.slotMapping.fallbackBaseIndicator,
              baseMetricIsAvailable(fallback, scene: scene) else {
            return primary
        }
        return fallback
    }

    static func baseMetricIsAvailable(
        _ metric: OmniSlotMapping.BaseIndicatorMetric,
        scene: OmniSceneState
    ) -> Bool {
        switch metric {
        case .masterVolume:
            return true
        case .externalDisplayBrightness:
            let hidden = Set(scene.hiddenDisplayIDs)
            return scene.ddcDisplays.contains { $0.isControlSupported && !hidden.contains($0.id) }
                || scene.ddcDisplays.contains { $0.isControlSupported }
        case .wifiSignal:
            return true
        case .cpuLoad:
            return scene.systemVitals.isSupported
        case .memoryUsage:
            return scene.systemVitals.isSupported && scene.systemVitals.memoryTotalBytes > 0
        case .memoryPressure:
            return scene.systemVitals.isSupported && scene.systemVitals.memoryPressure != .unknown
        case .gpuLoad:
            return scene.systemVitals.isSupported && scene.systemVitals.gpuUsagePercent != nil
        case .thermalLoad:
            return scene.systemVitals.isSupported && scene.systemVitals.primaryTemperatureCelsius != nil
        case .networkDownload, .networkUpload:
            return scene.activeInterfaceType != .disconnected
        case .hidden:
            return true
        }
    }

    static func budRingProgress(_ percent: Int?) -> Double? {
        guard let percent else { return nil }
        return max(0.02, min(1.0, Double(percent) / 100.0))
    }

    static func connectedAirPods(in scene: OmniSceneState) -> OmniPeripheralInfo? {
        scene.connectedPeripherals.first {
            $0.isConnected && ($0.kind == .airPods || $0.name.lowercased().contains("airpods"))
                && ($0.leftBudPercent != nil || $0.rightBudPercent != nil || $0.batteryPercent != nil)
        }
    }

    public static func makeRenderPlan(
        size: CGSize = CGSize(width: 22.0, height: 22.0),
        scale: CGFloat = 2.0,
        scene: OmniSceneState
    ) -> OmniWidgetRenderPlan {
        let lineWidth = OmniStatusIconGeometry.baseRingLineWidth * CGFloat(scene.ringStrokeStyle.lineWidth / 1.5)

        // 1. 计算 Slot 1 外环进度
        // 满环阈值只在接电源时生效。用电池时按真实电量画，避免 80% 阈值把未充电的环画满。
        let fullThreshold = scene.isPluggedIn
            ? max(0.50, min(1.0, Double(scene.fullRingThresholdPercent) / 100.0))
            : 1.0
        let normalizedBattery = min(1.0, scene.batteryLevel / fullThreshold)

        let outerProgress: Double
        let splitOuterProgress: OmniWidgetRenderPlan.SplitOuterRing?
        let outerMetric = Self.resolvedOuterMetric(scene)
        let usesTelemetryOuterMetric = outerMetric == .systemLoad
            || outerMetric == .cpuLoad
            || outerMetric == .memoryUsage
            || outerMetric == .memoryPressure
            || outerMetric == .gpuLoad
            || outerMetric == .thermalLoad
        if scene.outerRingSource == .airPods, let airPods = Self.connectedAirPods(in: scene) {
            let left = Self.budRingProgress(airPods.leftBudPercent)
            let right = Self.budRingProgress(airPods.rightBudPercent)
            if left != nil || right != nil {
                let known = [left, right].compactMap { $0 }
                let avg = known.reduce(0, +) / Double(known.count)
                if scene.airPodsOuterRingDualSplit {
                    splitOuterProgress = .init(left: left, right: right)
                } else {
                    splitOuterProgress = nil
                }
                outerProgress = avg
            } else if let combined = airPods.batteryPercent {
                // 系统只给出综合电量时才画整环。充电盒电量不能顶替缺失的耳机电量。
                splitOuterProgress = nil
                outerProgress = max(0.02, min(1.0, Double(combined) / 100.0))
            } else {
                splitOuterProgress = nil
                outerProgress = max(0.02, min(1.0, normalizedBattery))
            }
        } else if !scene.isInternalBatteryPresent && !usesTelemetryOuterMetric {
            outerProgress = 1
            splitOuterProgress = nil
        } else if outerMetric == .batteryOrAwakeCountdown,
           scene.isAwakeEngaged,
           let remaining = scene.awakeRemainingSeconds,
           let total = scene.awakeTotalSeconds,
           total > 0 {
            splitOuterProgress = nil
            outerProgress = max(0.02, min(1.0, Double(remaining) / Double(total)))
        } else if outerMetric == .cpuLoad, scene.systemVitals.isSupported {
            splitOuterProgress = nil
            outerProgress = max(0.02, min(1.0, scene.systemVitals.cpuUsagePercent / 100.0))
        } else if outerMetric == .memoryUsage, scene.systemVitals.isSupported, scene.systemVitals.memoryTotalBytes > 0 {
            splitOuterProgress = nil
            outerProgress = max(0.02, min(1.0, scene.systemVitals.memoryUsedFraction))
        } else if outerMetric == .memoryPressure, scene.systemVitals.isSupported, scene.systemVitals.memoryPressure != .unknown {
            splitOuterProgress = nil
            if let pressurePct = scene.systemVitals.memoryPressurePercent {
                outerProgress = max(0.02, min(1.0, Double(pressurePct) / 100.0))
            } else {
                switch scene.systemVitals.memoryPressure {
                case .normal: outerProgress = 0.25
                case .warning: outerProgress = 0.65
                case .critical: outerProgress = 1.0
                case .unknown: outerProgress = 0.02
                }
            }
        } else if outerMetric == .gpuLoad, scene.systemVitals.isSupported, let gpu = scene.systemVitals.gpuUsagePercent {
            splitOuterProgress = nil
            outerProgress = max(0.02, min(1.0, gpu / 100.0))
        } else if outerMetric == .thermalLoad, scene.systemVitals.isSupported, let temp = scene.systemVitals.primaryTemperatureCelsius {
            splitOuterProgress = nil
            // 将 35°C ~ 95°C 线性映射至 0.02 ~ 1.0 热负载环形刻度
            outerProgress = max(0.02, min(1.0, (temp - 35.0) / 60.0))
        } else if outerMetric == .systemLoad, let watts = scene.wattage {
            splitOuterProgress = nil
            outerProgress = max(0.02, min(1.0, watts / 60.0))
        } else {
            splitOuterProgress = nil
            outerProgress = max(0.02, min(1.0, normalizedBattery))
        }

        let lowRedThreshold = Double(scene.lowBatteryRedThresholdPercent) / 100.0
        let isAirPodsOuterRing = (scene.outerRingSource == .airPods && Self.connectedAirPods(in: scene) != nil)
        let usesSplitBudChromatic = (splitOuterProgress != nil) && (
            scene.usesStatusBasedArcColor
                || scene.customIconColors.airPodsLeftHex != nil
                || scene.customIconColors.airPodsRightHex != nil
        )
        let accent: OmniWidgetRenderPlan.ChromaticAccent
        if !scene.usesStatusBasedArcColor {
            // 「按状态着色」关闭时，外环与中心保持单色模板绘图以完美适配系统壁纸与深浅模式。
            accent = .none
        } else if isAirPodsOuterRing {
            accent = .none
        } else if usesTelemetryOuterMetric {
            if outerProgress >= 0.80 {
                accent = .lowBatteryRed
            } else if outerProgress >= 0.60 {
                accent = .awakeAmber
            } else {
                accent = .none
            }
        } else if scene.isAwakeEngaged {
            accent = .awakeAmber
        } else if scene.batteryLevel <= lowRedThreshold && !scene.isPluggedIn {
            accent = .lowBatteryRed
        } else if scene.isLowPowerModeEnabled && !scene.isCharging {
            accent = .lowPowerYellow
        } else if scene.isCharging {
            // 充电态保持青绿色，若启用了充电呼吸动效则在 renderAppKitLayers 中做柔和透明度脉冲。
            accent = .chargingGreen
        } else if scene.isPluggedIn && scene.isInternalBatteryPresent && scene.customIconColors.pluggedInHex != nil {
            accent = .pluggedIn
        } else {
            accent = .none
        }

        // 顶部豁口状态：
        // - AirPods 外环模式保持对称弧隙，不显示 Mac 电源插头或电量；
        // - 遥测外环（CPU/内存/GPU/温度/功耗）显示对应遥测简值而非电源插头；
        // - 其余电池模式按充电闪电 / 电源插头 / 电量百分比显示。
        let showsBolt: Bool
        let showsPlug: Bool
        let topPercentText: String?
        if isAirPodsOuterRing {
            showsBolt = false
            showsPlug = false
            topPercentText = nil
        } else if usesTelemetryOuterMetric {
            showsBolt = false
            showsPlug = false
            if scene.showsBatteryPercentageInTopGap {
                switch outerMetric {
                case .cpuLoad where scene.systemVitals.isSupported:
                    topPercentText = "\(Int(min(100, max(0, scene.systemVitals.cpuUsagePercent)).rounded()))"
                case .memoryUsage where scene.systemVitals.isSupported && scene.systemVitals.memoryTotalBytes > 0:
                    topPercentText = "\(Int(min(100, max(0, scene.systemVitals.memoryUsedFraction * 100.0)).rounded()))"
                case .memoryPressure where scene.systemVitals.isSupported && scene.systemVitals.memoryPressure != .unknown:
                    if let pressurePct = scene.systemVitals.memoryPressurePercent {
                        topPercentText = "\(pressurePct)"
                    } else {
                        switch scene.systemVitals.memoryPressure {
                        case .normal: topPercentText = "25"
                        case .warning: topPercentText = "65"
                        case .critical: topPercentText = "100"
                        case .unknown: topPercentText = nil
                        }
                    }
                case .gpuLoad where scene.systemVitals.isSupported:
                    if let gpu = scene.systemVitals.gpuUsagePercent {
                        topPercentText = "\(Int(min(100, max(0, gpu)).rounded()))"
                    } else {
                        topPercentText = nil
                    }
                case .thermalLoad where scene.systemVitals.isSupported:
                    if let temp = scene.systemVitals.primaryTemperatureCelsius {
                        topPercentText = "\(Int(temp.rounded()))°"
                    } else {
                        topPercentText = nil
                    }
                case .systemLoad:
                    if let watts = scene.wattage {
                        topPercentText = "\(Int(watts.rounded()))"
                    } else {
                        topPercentText = nil
                    }
                default:
                    topPercentText = nil
                }
            } else {
                topPercentText = nil
            }
        } else {
            showsBolt = scene.showsChargingBoltInTopGap && scene.isCharging
            showsPlug = scene.showsChargingBoltInTopGap && !scene.isCharging && scene.isPluggedIn
            topPercentText = (scene.showsBatteryPercentageInTopGap
                && scene.isInternalBatteryPresent
                && !showsBolt
                && !showsPlug)
                ? "\(Int((scene.batteryLevel * 100).rounded()))"
                : nil
        }

        // 2. 计算 Slot 2 中心文本或 SF Symbol 名称及 Wi-Fi 信号级
        var centerText: String?
        var symbolName: String = "wifi"
        var wifiBars: Int = 3
        var isOtherNetwork: Bool = false
        var isBluetoothGlyph: Bool = false

        // 若用户开启「网络异常优先于蓝牙图标」，则断连或 Wi-Fi 关闭时优先提示网络状态。
        let networkIssueDetected = scene.activeInterfaceType == .disconnected
            || (scene.activeInterfaceType == .wifi && !scene.wifiPowerOn)
        let allowsBluetoothTakeover = scene.usesBluetoothAudioIconTakeover
            && scene.isBluetoothAudioOutputActive
            && !(scene.prefersNetworkIssueOverBluetoothIcon && networkIssueDetected)

        switch Self.resolvedCenterMetric(scene) {
        case .liveDownloadThroughput:
            centerText = OmniNetworkThroughput.formatHumanReadable(scene.bytesInPerSec)
            symbolName = "arrow.down.circle"
            isOtherNetwork = true
        case .liveSystemWatts:
            if let watts = scene.wattage {
                centerText = String(format: "%.0fW", watts)
            } else {
                centerText = "--"
            }
            symbolName = "bolt.fill"
            isOtherNetwork = true
        case .batteryPercentage:
            centerText = "\(Int((scene.batteryLevel * 100).rounded()))"
            symbolName = "battery.100"
            isOtherNetwork = true
        case .inputSource:
            centerText = scene.currentInputSourceLabel
            symbolName = "keyboard"
            isOtherNetwork = true
        case .adaptiveNetworkOrAudioGlyph:
            if allowsBluetoothTakeover {
                isBluetoothGlyph = true
                switch scene.bluetoothTakeoverGlyph {
                case .bluetooth:
                    symbolName = "omni.bluetooth"
                case .inEar:
                    symbolName = "airpodspro"
                case .overEar:
                    symbolName = "headphones"
                case .speaker:
                    symbolName = "hifispeaker.fill"
                case .auto:
                    let lowerOut = scene.currentOutputDeviceName.lowercased()
                    if lowerOut.contains("airpods") {
                        symbolName = "airpodspro"
                    } else if lowerOut.contains("edifier") || lowerOut.contains("speaker") {
                        symbolName = "hifispeaker.fill"
                    } else {
                        symbolName = "headphones"
                    }
                }
                isOtherNetwork = true
            } else {
                switch scene.activeInterfaceType {
                case .wifi:
                    if !scene.wifiPowerOn {
                        symbolName = "wifi.slash"
                        wifiBars = 0
                        isOtherNetwork = true
                    } else if let rssi = scene.rssi {
                        // 根据真实 RSSI 映射 1 ~ 3 格信号
                        if rssi >= -65 {
                            wifiBars = 3
                        } else if rssi >= -78 {
                            wifiBars = 2
                        } else {
                            wifiBars = 1
                        }
                        isOtherNetwork = false
                    } else {
                        // 拿不到有效 RSSI 时如实降级为无信号格，不伪造满格状态。
                        // 旧实现在这里硬编码 wifiBars = 3，属于伪造满格信号。
                        wifiBars = 0
                        isOtherNetwork = true
                    }
                case .ethernet:
                    symbolName = "network"
                    isOtherNetwork = true
                case .hotspot:
                    symbolName = "personalhotspot"
                    isOtherNetwork = true
                case .disconnected:
                    symbolName = "wifi.slash"
                    wifiBars = 0
                    isOtherNetwork = true
                }
            }
        }

        // 3. 计算 Slot 3 底部指示条标量
        let resolvedBase = Self.resolvedBaseMetric(scene)
        let baseFraction: Double
        var effectiveBaseMuted = false
        var showsBaseIndicator = true
        switch resolvedBase {
        case .masterVolume:
            baseFraction = scene.isMuted ? 0.0 : scene.masterVolume
            effectiveBaseMuted = scene.isMuted
        case .externalDisplayBrightness:
            let hidden = Set(scene.hiddenDisplayIDs)
            let targetDisplay = scene.ddcDisplays.first(where: { $0.isControlSupported && !hidden.contains($0.id) })
                ?? scene.ddcDisplays.first(where: \.isControlSupported)
            if let brightness = targetDisplay?.brightness {
                baseFraction = brightness
            } else {
                // 主来源和备用都没有可用显示器时保持空槽，不用音量冒充亮度。
                baseFraction = 0
            }
        case .wifiSignal:
            switch scene.activeInterfaceType {
            case .ethernet, .hotspot:
                baseFraction = 1.0
            case .disconnected:
                baseFraction = 0.0
            case .wifi:
                if !scene.wifiPowerOn {
                    baseFraction = 0.0
                } else if let rssi = scene.rssi {
                    if rssi >= -55 {
                        baseFraction = 1.0
                    } else if rssi >= -67 {
                        baseFraction = 0.75
                    } else if rssi >= -78 {
                        baseFraction = 0.50
                    } else {
                        baseFraction = 0.25
                    }
                } else {
                    baseFraction = 0.0
                }
            }
        case .cpuLoad:
            baseFraction = scene.systemVitals.isSupported ? (scene.systemVitals.cpuUsagePercent / 100.0) : 0.0
        case .memoryUsage:
            baseFraction = (scene.systemVitals.isSupported && scene.systemVitals.memoryTotalBytes > 0)
                ? scene.systemVitals.memoryUsedFraction
                : 0.0
        case .memoryPressure:
            if let pressurePct = scene.systemVitals.memoryPressurePercent {
                baseFraction = max(0.0, min(1.0, Double(pressurePct) / 100.0))
            } else {
                switch scene.systemVitals.memoryPressure {
                case .normal: baseFraction = 0.25
                case .warning: baseFraction = 0.65
                case .critical: baseFraction = 1.0
                case .unknown: baseFraction = 0.0
                }
            }
        case .gpuLoad:
            baseFraction = (scene.systemVitals.isSupported ? (scene.systemVitals.gpuUsagePercent ?? 0.0) / 100.0 : 0.0)
        case .thermalLoad:
            if scene.systemVitals.isSupported, let temp = scene.systemVitals.primaryTemperatureCelsius {
                baseFraction = max(0.0, min(1.0, (temp - 35.0) / 60.0))
            } else {
                baseFraction = 0.0
            }
        case .networkDownload:
            let mbps = Double(scene.bytesInPerSec) * 8.0 / 1_000_000.0
            baseFraction = max(0.0, min(1.0, mbps / max(10.0, scene.networkIndicatorCapMbps)))
        case .networkUpload:
            let mbps = Double(scene.bytesOutPerSec) * 8.0 / 1_000_000.0
            baseFraction = max(0.0, min(1.0, mbps / max(10.0, scene.networkIndicatorCapMbps)))
        case .hidden:
            showsBaseIndicator = false
            baseFraction = 0.0
        }

        let btBlueTint = showsBaseIndicator
            && resolvedBase == .masterVolume
            && scene.usesBluetoothVolumeBlueTint
            && scene.bluetoothVolumeTintMode != .monochrome
            && scene.isBluetoothAudioOutputActive
            && !effectiveBaseMuted
            && baseFraction > 0.0001

        // 按用户配置分别应用 Wi-Fi 或蓝牙中心图标 100%~180% 缩放倍率：
        // 蓝牙接管时用蓝牙倍率，原生矢量 Wi-Fi 用网络倍率，其余 SF Symbol / 文本保持 1.0。
        let centerGlyphScale: CGFloat
        if isBluetoothGlyph {
            centerGlyphScale = CGFloat(scene.bluetoothIconScalePercent) / 100.0
        } else if !isOtherNetwork || symbolName == "wifi" || symbolName == "wifi.slash" {
            centerGlyphScale = CGFloat(scene.wifiIconScalePercent) / 100.0
        } else {
            centerGlyphScale = 1.0
        }

        return OmniWidgetRenderPlan(
            canvasSize: size,
            scaleFactor: scale,
            ringLineWidth: lineWidth,
            outerRingProgress: outerProgress,
            splitOuterRingProgress: splitOuterProgress,
            baseIndicatorFraction: max(0.0, min(1.0, baseFraction)),
            showsBaseIndicator: showsBaseIndicator,
            isBaseMuted: effectiveBaseMuted,
            volumeIndicatorStyle: scene.volumeIndicatorStyle,
            usesBluetoothVolumeBlueTint: btBlueTint,
            bluetoothVolumeTintMode: scene.bluetoothVolumeTintMode,
            accentTheme: scene.accentTheme,
            usesSplitArcForTopGap: scene.usesSplitArcForTopGap,
            topGapPercentageText: topPercentText,
            showsTopChargingBolt: showsBolt,
            showsTopPowerPlug: showsPlug,
            centerText: centerText,
            centerSymbolName: symbolName,
            wifiLevel: wifiBars,
            isWifiWiredOrOther: isOtherNetwork,
            chromaticAccent: accent,
            centerGlyphScale: centerGlyphScale,
            isBluetoothCenterGlyph: isBluetoothGlyph,
            usesSplitBudChromaticColors: usesSplitBudChromatic,
            customIconColors: scene.customIconColors
        )
    }

    #if canImport(AppKit)
    /// 构造 Apple 系统圆角无衬线体 (.rounded) 用于图标内部数字标识
    static func roundedFont(size: CGFloat, weight: NSFont.Weight = .bold) -> NSFont {
        let fallback = NSFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = fallback.fontDescriptor.withDesign(.rounded) else {
            return fallback
        }
        return NSFont(descriptor: descriptor, size: size) ?? fallback
    }

    /// 在 macOS AppKit 环境下生成底层 Template 图像与顶层 Chromatic 图像（支持 Retina 像素对齐）
    public static func renderAppKitLayers(
        size: CGSize = CGSize(width: 22.0, height: 22.0),
        scale: CGFloat = 2.0,
        scene: OmniSceneState,
        tintNormalIndicatorsWithAccentTheme: Bool = false,
        isDarkBackdrop: Bool = true
    ) -> (templateImage: NSImage, chromaticImage: NSImage?, plan: OmniWidgetRenderPlan) {
        let plan = makeRenderPlan(size: size, scale: scale, scene: scene)
        switch scene.primaryIconStyle {
        case .prismCapsule:
            return renderPrismCapsuleLayers(
                size: size,
                scene: scene,
                plan: plan,
                tintNormalIndicatorsWithAccentTheme: tintNormalIndicatorsWithAccentTheme,
                isDarkBackdrop: isDarkBackdrop
            )
        case .splitTorus:
            return renderSplitTorusLayers(
                size: size,
                scene: scene,
                plan: plan,
                tintNormalIndicatorsWithAccentTheme: tintNormalIndicatorsWithAccentTheme,
                isDarkBackdrop: isDarkBackdrop
            )
        case .classicRing:
            break
        }
        let customDischargingColor: NSColor? = (plan.chromaticAccent == .none && scene.usesStatusBasedArcColor)
            ? Self.nsColor(fromHex: plan.customIconColors.dischargingHex)
            : nil
        let dockThemeTintColor: NSColor = Self.dockAccentNSColor(for: scene.accentTheme, darkBase: isDarkBackdrop)
        let hasCustomSplitBudColors = plan.usesSplitBudChromaticColors
        let usesAccentOuterRing = tintNormalIndicatorsWithAccentTheme
            && scene.accentTheme != .mono
            && plan.chromaticAccent == .none
            && customDischargingColor == nil
            && !hasCustomSplitBudColors
        let usesAccentBaseIndicator = tintNormalIndicatorsWithAccentTheme
            && scene.accentTheme != .mono
            && plan.showsBaseIndicator
            && !plan.usesBluetoothVolumeBlueTint
            && !plan.isBaseMuted
            && plan.baseIndicatorFraction > 0.0001

        let hasTopGap = plan.topGapPercentageText != nil || plan.showsTopChargingBolt || plan.showsTopPowerPlug
        let topGapWidth = (plan.showsTopChargingBolt || plan.showsTopPowerPlug)
            ? OmniStatusIconGeometry.batteryBoltTopGapWidth
            : OmniStatusIconGeometry.batteryValueTopGapWidth

        let templateImage = NSImage(size: size, flipped: false) { bounds in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            ctx.saveGState()
            defer { ctx.restoreGState() }

            // 将 CGContext 从 AppKit 左下角坐标系映射至 120×120 统一逻辑画幅 (translate y: size, scale (s, -s))
            let s = bounds.height / OmniStatusIconGeometry.canvasHeight
            let drawnWidth = OmniStatusIconGeometry.canvasWidth * s
            let offsetX = (bounds.width - drawnWidth) / 2.0
            ctx.translateBy(x: offsetX, y: bounds.height)
            ctx.scaleBy(x: s, y: -s)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)

            // 1. 绘制清晰对称底环槽轨 (Alpha 0.40，与双豁口方环统一视觉力度并防止未满电时两端弧看似丢失)
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.40).cgColor)
            ctx.setLineWidth(plan.ringLineWidth)
            let trackPath = OmniStatusIconGeometry.batteryArc(from: 0.0, to: 1.0, hasTopGap: hasTopGap, topGapWidth: topGapWidth)
            ctx.addPath(trackPath)
            ctx.strokePath()

            let customBluetoothGlyphColor: NSColor? = plan.isBluetoothCenterGlyph
                ? Self.nsColor(fromHex: plan.customIconColors.bluetoothGlyphHex)
                : nil

            // 2. 若外环无彩色状态（含 Dock 方案 A 常规主题弧），外环进度直接画在 Template 层 (纯黑)
            if plan.chromaticAccent == .none && customDischargingColor == nil && !usesAccentOuterRing && !hasCustomSplitBudColors {
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.setLineWidth(plan.ringLineWidth)
                let fillPath = OmniStatusIconGeometry.outerRingProgressPath(plan: plan, hasTopGap: hasTopGap, topGapWidth: topGapWidth)
                ctx.addPath(fillPath)
                ctx.strokePath()
            }

            // 2b. 未开启顶部豁口闪电但正在充电且关闭状态着色时，在右上外缘绘制微圆点标记
            if scene.isCharging && !hasTopGap && !scene.usesStatusBasedArcColor {
                ctx.setFillColor(NSColor.black.cgColor)
                ctx.fillEllipse(in: CGRect(x: 95.5, y: 13.5, width: 9.0, height: 9.0))
            }

            // 3. 顶部豁口元素（电量百分比 / 放大矢量闪电 / 放大矢量电源插头）
            drawTopGapElement(in: ctx, plan: plan)

            // 4. 中心焦点符号：高呼吸留白矢量 Wi-Fi / 断网 / 蓝牙符文 / SF Symbol
            drawCenterFocusSymbol(
                in: ctx,
                plan: plan,
                suppressesBluetoothWhenCustomColored: true,
                customBluetoothColor: customBluetoothGlyphColor
            )

            // 5. 底部音量/亮度指示器 (0.40 底轨对比度；蓝牙蓝/主题色改由 Chromatic 层独立绘色，Template 层不再画灰底避免重影)
            drawFooterIndicator(
                in: ctx,
                plan: plan,
                activeColor: (plan.usesBluetoothVolumeBlueTint || usesAccentBaseIndicator) ? .clear : NSColor.black,
                inactiveColor: NSColor.black.withAlphaComponent(0.40)
            )
            return true
        }
        templateImage.isTemplate = true

        let customBluetoothGlyphOverlayColor: NSColor? = plan.isBluetoothCenterGlyph
            ? Self.nsColor(fromHex: plan.customIconColors.bluetoothGlyphHex)
            : nil
        let showsCornerChargingDot = scene.isCharging && !hasTopGap && scene.usesStatusBasedArcColor
        let needsChromatic = plan.requiresChromaticOverlay
            || showsCornerChargingDot
            || customDischargingColor != nil
            || customBluetoothGlyphOverlayColor != nil
            || usesAccentOuterRing
            || usesAccentBaseIndicator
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

            if plan.chromaticAccent != .none {
                let pulseAlpha: CGFloat = (scene.isCharging && scene.showsChargingAnimation && plan.chromaticAccent == .chargingGreen)
                    ? CGFloat(0.55 + 0.45 * abs(cos(scene.chargingAnimationPhase * .pi)))
                    : 1.0
                let color: NSColor = {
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
                        return .labelColor
                    }
                }()
                drawOuterRingProgress(in: ctx, plan: plan, defaultColor: color, hasTopGap: hasTopGap, topGapWidth: topGapWidth)
            } else if let customDischargingColor {
                drawOuterRingProgress(in: ctx, plan: plan, defaultColor: customDischargingColor, hasTopGap: hasTopGap, topGapWidth: topGapWidth)
            } else if usesAccentOuterRing {
                drawOuterRingProgress(in: ctx, plan: plan, defaultColor: dockThemeTintColor, hasTopGap: hasTopGap, topGapWidth: topGapWidth)
            } else if hasCustomSplitBudColors {
                let fallbackColor: NSColor = tintNormalIndicatorsWithAccentTheme ? dockThemeTintColor : .labelColor
                drawOuterRingProgress(in: ctx, plan: plan, defaultColor: fallbackColor, hasTopGap: hasTopGap, topGapWidth: topGapWidth)
            }

            if showsCornerChargingDot {
                let dotColor = Self.nsColor(fromHex: plan.customIconColors.chargingHex) ?? .systemGreen
                ctx.setFillColor(dotColor.cgColor)
                ctx.fillEllipse(in: CGRect(x: 95.5, y: 13.5, width: 9.0, height: 9.0))
            }

            if let customBluetoothGlyphOverlayColor {
                if plan.centerSymbolName == "omni.bluetooth" {
                    drawVectorBluetoothRune(in: ctx, color: customBluetoothGlyphOverlayColor, scale: plan.centerGlyphScale)
                } else if let rawSymbol = NSImage(systemSymbolName: plan.centerSymbolName, accessibilityDescription: nil) {
                    let config = NSImage.SymbolConfiguration(pointSize: 42, weight: .semibold)
                        .applying(NSImage.SymbolConfiguration(paletteColors: [customBluetoothGlyphOverlayColor]))
                    let symbol = rawSymbol.withSymbolConfiguration(config) ?? rawSymbol
                    let sSize: CGFloat = 46.0 * plan.centerGlyphScale
                    drawSymbolFlipped(symbol, in: ctx, center: OmniStatusIconGeometry.wifiSymbolCenter, size: CGSize(width: sSize, height: sSize))
                }
            }

            // 蓝牙音箱激活时高亮底部音量指示器（优先自定义颜色，否则按品牌主题色或系统蓝）；Dock 方案 A 常规态使用主题色
            if plan.showsBaseIndicator && plan.usesBluetoothVolumeBlueTint && !plan.isBaseMuted && plan.baseIndicatorFraction > 0.0001 {
                let resolvedBTVolColor = Self.nsColor(fromHex: plan.customIconColors.bluetoothVolumeHex)
                    ?? Self.bluetoothIndicatorColor(for: plan.bluetoothVolumeTintMode, theme: plan.accentTheme)
                drawFooterIndicator(
                    in: ctx,
                    plan: plan,
                    activeColor: resolvedBTVolColor,
                    inactiveColor: .clear
                )
            } else if usesAccentBaseIndicator {
                drawFooterIndicator(
                    in: ctx,
                    plan: plan,
                    activeColor: dockThemeTintColor,
                    inactiveColor: .clear
                )
            }
            return true
        }
        chromaticImage.isTemplate = false
        return (templateImage, chromaticImage, plan)
    }

    private static func drawOuterRingProgress(
        in ctx: CGContext,
        plan: OmniWidgetRenderPlan,
        defaultColor: NSColor,
        hasTopGap: Bool,
        topGapWidth: CGFloat
    ) {
        ctx.setLineWidth(plan.ringLineWidth)
        if let split = plan.splitOuterRingProgress, plan.usesSplitBudChromaticColors {
            let (leftSpan, rightSpan) = OmniStatusIconGeometry.splitBudSpans(hasTopGap: hasTopGap, topGapWidth: topGapWidth)
            if let left = split.left {
                let leftColor = Self.nsColor(fromHex: plan.customIconColors.airPodsLeftHex) ?? .systemBlue
                ctx.setStrokeColor(leftColor.cgColor)
                ctx.addPath(OmniStatusIconGeometry.batteryArc(from: 0.0, to: leftSpan * left, hasTopGap: hasTopGap, topGapWidth: topGapWidth))
                ctx.strokePath()
            }
            if let right = split.right {
                let rightColor = Self.nsColor(fromHex: plan.customIconColors.airPodsRightHex) ?? .systemOrange
                ctx.setStrokeColor(rightColor.cgColor)
                ctx.addPath(OmniStatusIconGeometry.batteryArc(from: 1.0 - rightSpan * right, to: 1.0, hasTopGap: hasTopGap, topGapWidth: topGapWidth))
                ctx.strokePath()
            }
            return
        }
        ctx.setStrokeColor(defaultColor.cgColor)
        let fillPath = OmniStatusIconGeometry.outerRingProgressPath(plan: plan, hasTopGap: hasTopGap, topGapWidth: topGapWidth)
        ctx.addPath(fillPath)
        ctx.strokePath()
    }

    /// 绘制外环顶部缺口元素（百分比 / 充电闪电 / 电源插头）
    static func drawTopGapElement(in ctx: CGContext, plan: OmniWidgetRenderPlan) {
        if let text = plan.topGapPercentageText {
            let fontSize: CGFloat = text.count >= 3 ? 29.0 : 32.0
            let baseline = OmniStatusIconGeometry.batteryValueBaseline(fontSize: fontSize)
            let alignedBaseline = CGPoint(x: baseline.x, y: baseline.y + 2.0)
            drawCenteredCanvasText(text, in: ctx, baseline: alignedBaseline, fontSize: fontSize, color: .black)
        } else if plan.showsTopChargingBolt {
            let boltPath = OmniStatusIconGeometry.batteryChargingBoltPath(scale: 1.0)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.addPath(boltPath)
            ctx.fillPath()
        } else if plan.showsTopPowerPlug {
            let plugPath = OmniStatusIconGeometry.batteryPowerPlugPath(scale: 1.0)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.addPath(plugPath)
            ctx.fillPath()
        }
    }

    /// 绘制中心焦点符号（矢量 Wi-Fi / 断网 / 蓝牙 / 输入法 / 实时数值 / SF Symbol）
    static func drawCenterFocusSymbol(
        in ctx: CGContext,
        plan: OmniWidgetRenderPlan,
        suppressesBluetoothWhenCustomColored: Bool,
        customBluetoothColor: NSColor?
    ) {
        if let text = plan.centerText {
            let fontSize: CGFloat = text.count <= 2 ? 40.0 : 31.0
            let baseline = CGPoint(x: OmniStatusIconGeometry.wifiSymbolCenter.x, y: OmniStatusIconGeometry.wifiSymbolCenter.y + 12.5)
            drawCenteredCanvasText(text, in: ctx, baseline: baseline, fontSize: fontSize, color: .black)
        } else if plan.centerSymbolName == "wifi.slash" {
            drawVectorWifiSlash(in: ctx, color: .black, scale: plan.centerGlyphScale)
        } else if plan.centerSymbolName == "omni.bluetooth" {
            if !suppressesBluetoothWhenCustomColored || customBluetoothColor == nil {
                drawVectorBluetoothRune(in: ctx, color: customBluetoothColor ?? .black, scale: plan.centerGlyphScale)
            }
        } else if !plan.isWifiWiredOrOther && plan.wifiLevel > 0 {
            drawVectorWifi(in: ctx, level: plan.wifiLevel, color: .black, scale: plan.centerGlyphScale)
        } else if plan.centerSymbolName == "wifi" && plan.wifiLevel == 0 {
            drawVectorWifi(in: ctx, level: 3, color: NSColor.black.withAlphaComponent(0.32), scale: plan.centerGlyphScale)
        } else if (!suppressesBluetoothWhenCustomColored || customBluetoothColor == nil),
                  let rawSymbol = NSImage(systemSymbolName: plan.centerSymbolName, accessibilityDescription: nil) {
            let config = NSImage.SymbolConfiguration(pointSize: 42, weight: .semibold)
            let finalSymbol: NSImage
            if let customColor = customBluetoothColor {
                finalSymbol = rawSymbol.withSymbolConfiguration(
                    config.applying(NSImage.SymbolConfiguration(paletteColors: [customColor]))
                ) ?? rawSymbol
            } else {
                finalSymbol = rawSymbol.withSymbolConfiguration(config) ?? rawSymbol
            }
            let sSize: CGFloat = 46.0 * plan.centerGlyphScale
            drawSymbolFlipped(finalSymbol, in: ctx, center: OmniStatusIconGeometry.wifiSymbolCenter, size: CGSize(width: sSize, height: sSize))
        }
    }

    /// 绘制高清晰度矢量同心弧 Wi-Fi 信号图标（包含外环、中弧与核心圆点）
    static func drawVectorWifi(in ctx: CGContext, level: Int, color: NSColor, scale: CGFloat = 1.0) {
        ctx.saveGState()
        defer { ctx.restoreGState() }

        if scale > 1.0001 {
            // 以中景艺术中心为锚点等比缩放；100% 时完全走原始几何，零回归。
            let anchor = OmniStatusIconGeometry.wifiSymbolCenter
            ctx.translateBy(x: anchor.x, y: anchor.y)
            ctx.scaleBy(x: scale, y: scale)
            ctx.translateBy(x: -anchor.x, y: -anchor.y)
        }

        // 线宽 7.6pt，与对称外环及放大后中心 Wi-Fi 体量和谐统一
        let wifiLineWidth: CGFloat = 7.6
        ctx.setLineWidth(wifiLineWidth)
        ctx.setLineCap(.round)

        // 外层弧 (Level 3)
        if level >= 3 {
            ctx.setStrokeColor(color.cgColor)
            ctx.addPath(OmniStatusIconGeometry.wifiOuterArc())
            ctx.strokePath()
        }

        // 中间弧 (Level >= 2)
        if level >= 2 {
            ctx.setStrokeColor(color.cgColor)
            ctx.addPath(OmniStatusIconGeometry.wifiMiddleArc())
            ctx.strokePath()
        }

        // 底部水滴圆点 (Level >= 1)
        if level >= 1 {
            ctx.setFillColor(color.cgColor)
            ctx.addPath(OmniStatusIconGeometry.wifiDot())
            ctx.fillPath()
        }
    }

    /// 绘制与正常 Wi-Fi 等大的高清矢量断网斜杠图标（先按等比尺寸绘满 Wi-Fi 弧，再切出干净斜槽与斜线）
    static func drawVectorWifiSlash(in ctx: CGContext, color: NSColor, scale: CGFloat = 1.0) {
        drawVectorWifi(in: ctx, level: 3, color: color, scale: scale)

        ctx.saveGState()
        defer { ctx.restoreGState() }

        if scale > 1.0001 {
            let anchor = OmniStatusIconGeometry.wifiSymbolCenter
            ctx.translateBy(x: anchor.x, y: anchor.y)
            ctx.scaleBy(x: scale, y: scale)
            ctx.translateBy(x: -anchor.x, y: -anchor.y)
        }

        let startPt = CGPoint(x: 34.0, y: 34.0)
        let endPt = CGPoint(x: 86.0, y: 82.0)
        ctx.setLineCap(.round)

        // 先以透明混合模式沿斜线切出干净断口，确保交叉处不粘连
        ctx.setBlendMode(.clear)
        ctx.setLineWidth(11.6)
        ctx.beginPath()
        ctx.move(to: startPt)
        ctx.addLine(to: endPt)
        ctx.strokePath()

        // 再绘制饱满对称斜线
        ctx.setBlendMode(.normal)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(6.2)
        ctx.beginPath()
        ctx.move(to: startPt)
        ctx.addLine(to: endPt)
        ctx.strokePath()
    }

    /// 绘制高清矢量经典蓝牙符文图标
    static func drawVectorBluetoothRune(in ctx: CGContext, color: NSColor, scale: CGFloat = 1.0) {
        ctx.saveGState()
        defer { ctx.restoreGState() }

        if scale > 1.0001 {
            let anchor = OmniStatusIconGeometry.wifiSymbolCenter
            ctx.translateBy(x: anchor.x, y: anchor.y)
            ctx.scaleBy(x: scale, y: scale)
            ctx.translateBy(x: -anchor.x, y: -anchor.y)
        }

        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(6.0)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.addPath(OmniStatusIconGeometry.bluetoothRunePath())
        ctx.strokePath()
    }

    /// 使用 CoreText CTLine 在 120×120 画幅指定基线居中绘制状态字符与数值
    static func drawCenteredCanvasText(
        _ text: String,
        in ctx: CGContext,
        baseline: CGPoint,
        fontSize: CGFloat,
        color: NSColor
    ) {
        let font = roundedFont(size: fontSize, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .kern: -fontSize * 0.04,
            .foregroundColor: color
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))

        ctx.saveGState()
        defer { ctx.restoreGState() }

        // CoreText 在 flipped 坐标系下需要应用矩阵翻转
        ctx.setFillColor(color.cgColor)
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = CGPoint(x: baseline.x - width / 2.0, y: baseline.y)
        CTLineDraw(line, ctx)
    }

    /// 在 flipped 坐标系下绘制 SF Symbol 图像
    static func drawSymbolFlipped(
        _ image: NSImage,
        in ctx: CGContext,
        center: CGPoint,
        size: CGSize
    ) {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }

        let rect = CGRect(
            x: center.x - size.width / 2.0,
            y: center.y - size.height / 2.0,
            width: size.width,
            height: size.height
        )
        // 翻转回正确朝向
        ctx.translateBy(x: rect.midX, y: rect.midY)
        ctx.scaleBy(x: 1.0, y: -1.0)
        ctx.draw(cgImage, in: CGRect(x: -size.width / 2.0, y: -size.height / 2.0, width: size.width, height: size.height))
    }

    static func nsColor(fromHex hex: String?) -> NSColor? {
        guard let c = OmniHexColor.components(from: hex) else { return nil }
        return NSColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: 1.0)
    }

    static func bluetoothIndicatorColor(
        for mode: OmniBluetoothVolumeTintMode,
        theme: OmniAccentTheme
    ) -> NSColor {
        switch mode {
        case .systemBlue:
            return .systemBlue
        case .monochrome:
            return .labelColor
        case .accentTheme:
            switch theme {
            case .pine:
                return NSColor(srgbRed: 0.063, green: 0.725, blue: 0.506, alpha: 1.0)
            case .teal:
                return .systemTeal
            case .mono:
                return .labelColor
            case .cobalt:
                return .systemBlue
            case .amber:
                return .systemOrange
            }
        }
    }

    static func drawFooterIndicator(
        in ctx: CGContext,
        plan: OmniWidgetRenderPlan,
        activeColor: NSColor,
        inactiveColor: NSColor
    ) {
        guard plan.showsBaseIndicator else { return }
        let effectiveFraction = plan.isBaseMuted ? 0.0 : plan.baseIndicatorFraction
        switch plan.volumeIndicatorStyle {
        case .dots:
            let activeDots = Self.volumeDotCount(fraction: effectiveFraction, isMuted: plan.isBaseMuted)
            let radius = OmniStatusIconGeometry.volumeDotRadius

            for (i, pt) in OmniStatusIconGeometry.volumeDots.enumerated() {
                let rect = CGRect(x: pt.x - radius, y: pt.y - radius, width: radius * 2.0, height: radius * 2.0)
                let color = i < activeDots ? activeColor : inactiveColor
                if color != .clear {
                    ctx.setFillColor(color.cgColor)
                    ctx.fillEllipse(in: rect)
                }
            }

        case .arc:
            if inactiveColor != .clear {
                ctx.setStrokeColor(inactiveColor.cgColor)
                ctx.setLineWidth(plan.ringLineWidth * 0.85)
                ctx.setLineCap(.round)
                ctx.addPath(OmniStatusIconGeometry.volumeArcTrack())
                ctx.strokePath()
            }

            if !plan.isBaseMuted && effectiveFraction > 0.0001 && activeColor != .clear {
                let fillPath = OmniStatusIconGeometry.volumeArcFill(progress: effectiveFraction)
                ctx.setStrokeColor(activeColor.cgColor)
                ctx.setLineWidth(plan.ringLineWidth * 0.85)
                ctx.setLineCap(.round)
                ctx.addPath(fillPath)
                ctx.strokePath()
            }
        }
    }

    static func makeFlippedCanvasImage(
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
            let s = bounds.height / OmniStatusIconGeometry.canvasHeight
            let drawnWidth = OmniStatusIconGeometry.canvasWidth * s
            let offsetX = (bounds.width - drawnWidth) / 2.0
            ctx.translateBy(x: offsetX, y: bounds.height)
            ctx.scaleBy(x: s, y: -s)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            draw(ctx)
            return true
        }
        image.isTemplate = isTemplate
        return image
    }

    /// 按显式倍率离屏光栅化彩色叠加层图像，避免混屏或跨屏切换时 AppKit 返回错配 `CGImage` 分辨率导致图标放大
    public static func rasterizeChromaticCGImage(
        _ image: NSImage,
        preferredScale: CGFloat
    ) -> (cgImage: CGImage, contentsScale: CGFloat)? {
        let pointSize = image.size
        guard pointSize.width > 0, pointSize.height > 0 else { return nil }

        let safeScale = max(2.0, min(4.0, (preferredScale.isFinite && preferredScale > 0) ? preferredScale : 2.0))
        let pixelWidth = max(1, Int((pointSize.width * safeScale).rounded()))
        let pixelHeight = max(1, Int((pointSize.height * safeScale).rounded()))
        let scaleX = CGFloat(pixelWidth) / pointSize.width
        let scaleY = CGFloat(pixelHeight) / pointSize.height

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: pixelWidth,
                  height: pixelHeight,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }

        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.interpolationQuality = .high
        ctx.scaleBy(x: scaleX, y: scaleY)

        let prevContext = NSGraphicsContext.current
        let nsContext = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.current = nsContext
        image.draw(
            in: CGRect(origin: .zero, size: pointSize),
            from: .zero,
            operation: .sourceOver,
            fraction: 1.0
        )
        nsContext.flushGraphics()
        NSGraphicsContext.current = prevContext

        guard let cgImage = ctx.makeImage() else { return nil }
        return (cgImage, scaleX)
    }
    #endif
}
