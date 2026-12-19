import Foundation
import TorusCore
#if canImport(SwiftUI)
import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

// MARK: - Torus 自有视觉语言「冷杉 Bento 驾驶舱 (Alpine Pine Cockpit)」
// 设计原则：摒弃高饱和霓虹光晕与冗余嵌套卡片，以冷杉翠绿作为默认品牌锚点，
// 配合中性深石墨 / 暖陶瓷白精密磁贴边框与自绘工业刻度推子，保留红色/琥珀/蓝色硬件语义纯洁。

public extension Color {
    /// 主品牌强调色兼容锚点：映射为冷杉翠绿（深/浅双调校通用高对比主绿）
    static let omniIndigo = Color(red: 0.02, green: 0.59, blue: 0.41)
    /// 品牌辅色：松林薄荷青
    static let omniCyan = Color(red: 0.20, green: 0.83, blue: 0.60)
    /// 琥珀金：防休眠与性能预警强调
    static let omniAmber = Color(red: 0.95, green: 0.61, blue: 0.14)
    /// 深石墨底
    static let omniInk = Color(red: 0.08, green: 0.09, blue: 0.11)

    /// 已连接网络的语义标记色：取自 OmniWiFiMarkerPalette 单一真值源。
    static func omniWiFiConnectedMarker(dark: Bool) -> Color {
        let ink = OmniWiFiMarkerPalette.resolved(dark: dark)
        return Color(.sRGB, red: ink.red, green: ink.green, blue: ink.blue, opacity: 1.0)
    }
}

private struct OmniVisualThemeEnvironmentKey: EnvironmentKey {
    static let defaultValue: OmniVisualTheme = .classic
}

private struct OmniLiquidGlassIntensityEnvironmentKey: EnvironmentKey {
    static let defaultValue: Double = 0.65
}

private struct OmniPanelBackdropStyleEnvironmentKey: EnvironmentKey {
    static let defaultValue: OmniPanelBackdropStyle = .glass
}

public extension EnvironmentValues {
    var omniVisualTheme: OmniVisualTheme {
        get { self[OmniVisualThemeEnvironmentKey.self] }
        set { self[OmniVisualThemeEnvironmentKey.self] = newValue }
    }

    var omniLiquidGlassIntensity: Double {
        get { self[OmniLiquidGlassIntensityEnvironmentKey.self] }
        set { self[OmniLiquidGlassIntensityEnvironmentKey.self] = newValue }
    }

    var omniPanelBackdropStyle: OmniPanelBackdropStyle {
        get { self[OmniPanelBackdropStyleEnvironmentKey.self] }
        set { self[OmniPanelBackdropStyleEnvironmentKey.self] = newValue }
    }
}

public enum OmniDesign {
    public static let panelCornerRadius: CGFloat = 22
    public static let cardCornerRadius: CGFloat = 14
    public static let compactCornerRadius: CGFloat = 8
    public static let cardSpacing: CGFloat = 8
    public static let sidebarCornerRadius: CGFloat = 14
    public static let sidebarInset: CGFloat = 10

    /// Bento Cockpit 默认全景尺寸真值源（默认全景 500 × 840；可在 3 档预设间实时切换）
    /// 与 OmniAnchoredPanel contentRect、NSHostingView bounds 及 OmniConsoleView.body .frame 严格 1:1 一致。
    public static let panelWidth: CGFloat = CGFloat(OmniPanelSizePreset.panoramic.designWidth)
    public static let panelHeight: CGFloat = CGFloat(OmniPanelSizePreset.panoramic.designHeight)

    /// 按当前外观（浅色/深色）与 8 套氛围主题解析品牌强调色
    public static func accent(
        for theme: OmniAccentTheme,
        visualTheme: OmniVisualTheme,
        colorScheme: ColorScheme
    ) -> Color {
        let dark = (colorScheme == .dark)
        switch visualTheme {
        case .classic:
            return accent(for: theme, colorScheme: colorScheme)
        case .intelligence:
            return dark
                ? Color(red: 0.753, green: 0.518, blue: 0.988) // #C084FC
                : Color(red: 0.545, green: 0.239, blue: 1.000) // #8B3DFF
        case .neon:
            return dark
                ? Color(red: 0.133, green: 0.827, blue: 0.933) // #22D3EE
                : Color(red: 0.031, green: 0.569, blue: 0.698) // #0891B2
        case .nightSky:
            return dark
                ? Color(red: 0.455, green: 0.561, blue: 0.988) // #748FFC
                : Color(red: 0.231, green: 0.357, blue: 0.859) // #3B5BDB
        case .aurora:
            return dark
                ? Color(red: 0.176, green: 0.831, blue: 0.749) // #2DD4BF
                : Color(red: 0.051, green: 0.580, blue: 0.533) // #0D9488
        case .synthwave:
            return dark
                ? Color(red: 0.957, green: 0.447, blue: 0.714) // #F472B6
                : Color(red: 0.859, green: 0.153, blue: 0.467) // #DB2777
        case .ember:
            return dark
                ? Color(red: 0.984, green: 0.573, blue: 0.235) // #FB923C
                : Color(red: 0.918, green: 0.345, blue: 0.047) // #EA580C
        case .abyss:
            return dark
                ? Color(red: 0.220, green: 0.741, blue: 0.973) // #38BDF8
                : Color(red: 0.008, green: 0.518, blue: 0.780) // #0284C7
        }
    }

    /// 强调色实心按钮前景反色（适配 8 套氛围主题与 Classic Mono）
    public static func accentContrast(
        for theme: OmniAccentTheme,
        visualTheme: OmniVisualTheme,
        colorScheme: ColorScheme
    ) -> Color {
        if colorScheme != .dark { return .white }
        switch visualTheme {
        case .classic:
            return accentContrast(for: theme, colorScheme: colorScheme)
        case .intelligence, .neon, .nightSky, .aurora, .synthwave, .ember, .abyss:
            return Color(red: 0.055, green: 0.065, blue: 0.090)
        }
    }

    /// 7 套非 Classic 主题用于卡片底色、侧边栏与玻璃折射的专属色温着色
    public static func themeSurfaceTint(
        for visualTheme: OmniVisualTheme,
        colorScheme: ColorScheme
    ) -> Color {
        let dark = (colorScheme == .dark)
        switch visualTheme {
        case .classic:
            return .clear
        case .intelligence:
            return dark ? Color(red: 0.68, green: 0.42, blue: 1.00) : Color(red: 0.58, green: 0.32, blue: 0.98)
        case .neon:
            return dark ? Color(red: 0.28, green: 0.78, blue: 0.98) : Color(red: 0.06, green: 0.72, blue: 0.94)
        case .nightSky:
            return dark ? Color(red: 0.36, green: 0.52, blue: 0.98) : Color(red: 0.28, green: 0.46, blue: 0.94)
        case .aurora:
            return dark ? Color(red: 0.14, green: 0.84, blue: 0.74) : Color(red: 0.06, green: 0.76, blue: 0.66)
        case .synthwave:
            return dark ? Color(red: 0.96, green: 0.36, blue: 0.70) : Color(red: 0.92, green: 0.24, blue: 0.64)
        case .ember:
            return dark ? Color(red: 0.98, green: 0.48, blue: 0.16) : Color(red: 0.96, green: 0.42, blue: 0.12)
        case .abyss:
            return dark ? Color(red: 0.12, green: 0.74, blue: 0.92) : Color(red: 0.04, green: 0.64, blue: 0.86)
        }
    }

    #if canImport(AppKit)
    /// 供 macOS 26 原生 NSGlassEffectView 折射上色的专属 NSColor（Classic 返回 nil 保持纯净玻璃）
    public static func themeGlassNSColor(
        for visualTheme: OmniVisualTheme,
        colorScheme: ColorScheme,
        intensityMultiplier: Double = 1.0
    ) -> NSColor? {
        let dark = (colorScheme == .dark)
        let baseAlpha: CGFloat = dark ? 0.13 : 0.14
        let alpha: CGFloat = max(0.02, min(0.28, baseAlpha * CGFloat(intensityMultiplier)))
        switch visualTheme {
        case .classic:
            return nil
        case .intelligence:
            return dark
                ? NSColor(srgbRed: 0.68, green: 0.42, blue: 1.00, alpha: alpha)
                : NSColor(srgbRed: 0.58, green: 0.32, blue: 0.98, alpha: alpha)
        case .neon:
            return dark
                ? NSColor(srgbRed: 0.28, green: 0.78, blue: 0.98, alpha: alpha)
                : NSColor(srgbRed: 0.06, green: 0.72, blue: 0.94, alpha: alpha)
        case .nightSky:
            return dark
                ? NSColor(srgbRed: 0.36, green: 0.52, blue: 0.98, alpha: alpha)
                : NSColor(srgbRed: 0.28, green: 0.46, blue: 0.94, alpha: alpha)
        case .aurora:
            return dark
                ? NSColor(srgbRed: 0.14, green: 0.84, blue: 0.74, alpha: alpha)
                : NSColor(srgbRed: 0.06, green: 0.76, blue: 0.66, alpha: alpha)
        case .synthwave:
            return dark
                ? NSColor(srgbRed: 0.96, green: 0.36, blue: 0.70, alpha: alpha)
                : NSColor(srgbRed: 0.92, green: 0.24, blue: 0.64, alpha: alpha)
        case .ember:
            return dark
                ? NSColor(srgbRed: 0.98, green: 0.48, blue: 0.16, alpha: alpha)
                : NSColor(srgbRed: 0.96, green: 0.42, blue: 0.12, alpha: alpha)
        case .abyss:
            return dark
                ? NSColor(srgbRed: 0.12, green: 0.74, blue: 0.92, alpha: alpha)
                : NSColor(srgbRed: 0.04, green: 0.64, blue: 0.86, alpha: alpha)
        }
    }
    #endif

    /// 面板外框与主题预览卡片的专属边框流光渐变
    public static func themeRimGradient(
        for visualTheme: OmniVisualTheme,
        colorScheme: ColorScheme
    ) -> LinearGradient {
        let dark = (colorScheme == .dark)
        switch visualTheme {
        case .classic:
            return LinearGradient(
                colors: [
                    Color.white.opacity(dark ? 0.22 : 0.65),
                    Color.white.opacity(dark ? 0.04 : 0.14)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .intelligence:
            return LinearGradient(
                colors: [
                    Color(red: 0.545, green: 0.361, blue: 0.965).opacity(dark ? 0.90 : 0.78),
                    Color(red: 0.925, green: 0.282, blue: 0.600).opacity(dark ? 0.86 : 0.74),
                    Color(red: 0.976, green: 0.451, blue: 0.086).opacity(dark ? 0.84 : 0.70),
                    Color(red: 0.220, green: 0.741, blue: 0.973).opacity(dark ? 0.82 : 0.68)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .neon:
            return LinearGradient(
                colors: [
                    Color(red: 0.659, green: 0.333, blue: 0.969).opacity(dark ? 0.90 : 0.78),
                    Color(red: 0.024, green: 0.714, blue: 0.831).opacity(dark ? 0.92 : 0.82),
                    Color(red: 0.925, green: 0.282, blue: 0.600).opacity(dark ? 0.86 : 0.72)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .nightSky:
            return LinearGradient(
                colors: [
                    Color(red: 0.388, green: 0.510, blue: 1.000).opacity(dark ? 0.88 : 0.76),
                    Color(red: 0.231, green: 0.357, blue: 0.859).opacity(dark ? 0.78 : 0.64),
                    Color(red: 0.506, green: 0.549, blue: 0.973).opacity(dark ? 0.82 : 0.68)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .aurora:
            return LinearGradient(
                colors: [
                    Color(red: 0.078, green: 0.878, blue: 0.722).opacity(dark ? 0.90 : 0.78),
                    Color(red: 0.220, green: 0.741, blue: 0.973).opacity(dark ? 0.84 : 0.72),
                    Color(red: 0.545, green: 0.361, blue: 0.965).opacity(dark ? 0.82 : 0.66)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .synthwave:
            return LinearGradient(
                colors: [
                    Color(red: 0.957, green: 0.247, blue: 0.620).opacity(dark ? 0.92 : 0.80),
                    Color(red: 0.984, green: 0.573, blue: 0.235).opacity(dark ? 0.86 : 0.72),
                    Color(red: 0.659, green: 0.333, blue: 0.969).opacity(dark ? 0.84 : 0.68)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .ember:
            return LinearGradient(
                colors: [
                    Color(red: 0.984, green: 0.573, blue: 0.235).opacity(dark ? 0.90 : 0.78),
                    Color(red: 0.937, green: 0.267, blue: 0.267).opacity(dark ? 0.86 : 0.72),
                    Color(red: 0.961, green: 0.620, blue: 0.043).opacity(dark ? 0.80 : 0.64)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .abyss:
            return LinearGradient(
                colors: [
                    Color(red: 0.133, green: 0.827, blue: 0.933).opacity(dark ? 0.90 : 0.78),
                    Color(red: 0.008, green: 0.518, blue: 0.780).opacity(dark ? 0.82 : 0.68),
                    Color(red: 0.176, green: 0.831, blue: 0.749).opacity(dark ? 0.80 : 0.64)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    /// 按当前外观（浅色/深色）解析品牌强调色
    public static func accent(for theme: OmniAccentTheme, colorScheme: ColorScheme) -> Color {
        let dark = (colorScheme == .dark)
        switch theme {
        case .pine:
            return dark
                ? Color(red: 0.204, green: 0.827, blue: 0.600) // #34D399
                : Color(red: 0.020, green: 0.588, blue: 0.412) // #059669
        case .teal:
            return dark
                ? Color(red: 0.176, green: 0.831, blue: 0.749) // #2DD4BF
                : Color(red: 0.051, green: 0.580, blue: 0.533) // #0D9488
        case .mono:
            return dark
                ? Color(red: 0.898, green: 0.906, blue: 0.922) // #E5E7EB
                : Color(red: 0.122, green: 0.161, blue: 0.216) // #1F2937
        case .cobalt:
            return dark
                ? Color(red: 0.478, green: 0.769, blue: 1.00) // #7AC4FF 高对比冰蓝（对齐 Liquid Glass 可读性）
                : Color(red: 0.145, green: 0.388, blue: 0.922) // #2563EB
        case .amber:
            return dark
                ? Color(red: 0.984, green: 0.749, blue: 0.141) // #FBBF24
                : Color(red: 0.788, green: 0.427, blue: 0.071) // #C96D12
        }
    }

    /// 强调色实心按钮的前景反色（确保深浅外观与 Mono 白底黑字可读性）
    public static func accentContrast(for theme: OmniAccentTheme, colorScheme: ColorScheme) -> Color {
        let dark = (colorScheme == .dark)
        if !dark { return .white }
        switch theme {
        case .pine: return Color(red: 0.043, green: 0.098, blue: 0.078)
        case .teal: return Color(red: 0.059, green: 0.090, blue: 0.165)
        case .mono: return Color(red: 0.067, green: 0.075, blue: 0.094)
        case .cobalt: return Color(red: 0.047, green: 0.075, blue: 0.133)
        case .amber: return Color(red: 0.078, green: 0.063, blue: 0.031)
        }
    }

    public static let brandGradient = LinearGradient(
        colors: [.omniCyan, .omniIndigo],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    public static let brandStroke = LinearGradient(
        colors: [Color.white.opacity(0.24), Color.primary.opacity(0.10)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    public static let cardStroke = LinearGradient(
        colors: [Color.white.opacity(0.16), Color.primary.opacity(0.08)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// 方向性 Liquid Glass 镜面高光描边（增强浅色与深色背景下的边缘厚度与立体倒角感）
    public static func liquidGlassRimGradient(
        colorScheme: ColorScheme,
        tint: Color? = nil,
        emphasized: Bool = false
    ) -> LinearGradient {
        let dark = (colorScheme == .dark)
        let topColor = Color.white.opacity(
            dark ? (emphasized ? 0.48 : 0.36) : (emphasized ? 0.96 : 0.88)
        )
        let bottomColor = dark
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.11)
        if let tint {
            return LinearGradient(
                colors: [
                    topColor,
                    tint.opacity(dark ? 0.28 : 0.22),
                    bottomColor
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
            colors: [
                topColor,
                dark ? Color.white.opacity(0.16) : Color.white.opacity(0.35),
                bottomColor
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// 轻量级顶部镜面反光渐变（仅用于卡片缎面层与 .listRow 光学胶囊，禁止用于原生 .glassEffect 内部）
    public static func liquidGlassSheenGradient(
        colorScheme: ColorScheme,
        prominent: Bool = false
    ) -> LinearGradient {
        let dark = (colorScheme == .dark)
        let topAlpha: Double = {
            if prominent {
                return dark ? 0.12 : 0.18
            }
            return dark ? 0.08 : 0.16
        }()
        return LinearGradient(
            colors: [
                Color.white.opacity(topAlpha),
                Color.white.opacity(topAlpha * 0.15),
                Color.clear
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// 液态玻璃模式下的高对比纯净主墨色（对齐官方桌面小组件清晰纯白文字）
    public static func glassPrimaryInk(usesLiquidGlass: Bool) -> Color {
        usesLiquidGlass ? Color.white.opacity(0.96) : .primary
    }

    /// 液态玻璃模式下的高可读次级墨色（避免系统深色 .secondary 在多彩壁纸前过淡）
    public static func glassSecondaryInk(usesLiquidGlass: Bool) -> Color {
        usesLiquidGlass ? Color.white.opacity(0.78) : .secondary
    }

    /// 图标预览舞台与图鉴槽位统一底色（液态玻璃深色模式下呈现通透深色凹槽，消除突兀实心白底）
    public static func previewStageFill(isDark: Bool, usesLiquidGlass: Bool) -> Color {
        if isDark {
            return usesLiquidGlass ? Color.black.opacity(0.24) : Color(white: 0.14)
        }
        return usesLiquidGlass ? Color.white.opacity(0.84) : Color(white: 0.92)
    }

    /// 图标预览舞台与图鉴槽位统一细描边与分隔线颜色
    public static func previewStageBorder(isDark: Bool) -> Color {
        isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10)
    }

    /// 显式计算原生玻璃与镜面按钮的高对比 concrete sRGB 前景墨色（绕开 .glassEffect 对语义色 .primary 的自适应冲淡/反白）
    public static func readableGlassInk(
        colorScheme: ColorScheme,
        accentTint: Color? = nil,
        prominent: Bool = false,
        isEnabled: Bool = true
    ) -> Color {
        let dark = (colorScheme == .dark)
        if prominent {
            let fallbackColor = accentTint ?? Color(.sRGB, red: dark ? 0.204 : 0.020, green: dark ? 0.827 : 0.588, blue: dark ? 0.600 : 0.412, opacity: 1.0)
            if let rgb = resolvedSRGBComponents(from: fallbackColor),
               OmniContrastPolicy.prefersDarkInk(red: rgb.r, green: rgb.g, blue: rgb.b) {
                return Color(.sRGB, red: 0.05, green: 0.07, blue: 0.11, opacity: isEnabled ? 0.96 : 0.55)
            }
            return Color(.sRGB, red: 1.0, green: 1.0, blue: 1.0, opacity: isEnabled ? 0.98 : 0.60)
        }

        if let accentTint {
            if dark {
                return accentTint.opacity(isEnabled ? 0.98 : 0.45)
            }
            if let rgb = resolvedSRGBComponents(from: accentTint),
               OmniContrastPolicy.prefersDarkInk(red: rgb.r, green: rgb.g, blue: rgb.b) {
                return Color(.sRGB, red: 0.08, green: 0.10, blue: 0.14, opacity: isEnabled ? 0.94 : 0.42)
            }
            return accentTint.opacity(isEnabled ? 0.96 : 0.45)
        }

        return dark
            ? Color(.sRGB, red: 1.0, green: 1.0, blue: 1.0, opacity: isEnabled ? 0.96 : 0.44)
            : Color(.sRGB, red: 0.07, green: 0.09, blue: 0.13, opacity: isEnabled ? 0.95 : 0.42)
    }

    private static func resolvedSRGBComponents(from color: Color) -> (r: Double, g: Double, b: Double)? {
        #if canImport(AppKit)
        let nsColor = NSColor(color)
        guard let srgb = nsColor.usingColorSpace(.sRGB) else { return nil }
        return (Double(srgb.redComponent), Double(srgb.greenComponent), Double(srgb.blueComponent))
        #else
        return nil
        #endif
    }
}

// MARK: - 品牌环形徽记：对称 Duo 开口弧 + 强调色中心点
public struct OmniBrandMark: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.omniVisualTheme) private var visualTheme
    private let size: CGFloat
    private let isActive: Bool
    private let theme: OmniAccentTheme

    public init(size: CGFloat = 22, isActive: Bool = false, theme: OmniAccentTheme = .cobalt) {
        self.size = size
        self.isActive = isActive
        self.theme = theme
    }

    public var body: some View {
        let accent = OmniDesign.accent(for: theme, visualTheme: visualTheme, colorScheme: colorScheme)
        Canvas { ctx, canvasSize in
            let s = min(canvasSize.width, canvasSize.height)
            let center = CGPoint(x: s / 2.0, y: s / 2.0)
            let radius = s * 0.41
            var arcPath = Path()
            arcPath.addArc(
                center: center,
                radius: radius,
                startAngle: .degrees(145),
                endAngle: .degrees(35),
                clockwise: false
            )
            ctx.stroke(
                arcPath,
                with: .color(.primary.opacity(0.78)),
                style: StrokeStyle(lineWidth: max(1.6, s * 0.115), lineCap: .round)
            )
            let dotR = s * 0.16
            let dotRect = CGRect(x: center.x - dotR, y: center.y - dotR, width: dotR * 2, height: dotR * 2)
            ctx.fill(Path(ellipseIn: dotRect), with: .color(isActive ? Color.omniAmber : accent))
            if isActive {
                let bR = s * 0.085
                ctx.fill(
                    Path(ellipseIn: CGRect(x: s * 0.76 - bR, y: s * 0.22 - bR, width: bR * 2, height: bR * 2)),
                    with: .color(Color.omniAmber)
                )
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 精致细分隔线
public struct OmniBrandDivider: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.omniPanelBackdropStyle) private var panelBackdropStyle
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init() {}
    public var body: some View {
        let usesDarkGlass = OmniPanelAppearancePolicy.usesSmokedDarkGlass(
            backdropStyle: panelBackdropStyle,
            reduceTransparency: reduceTransparency
        ) && colorScheme == .dark
        Rectangle()
            .fill(usesDarkGlass ? Color.white.opacity(0.16) : Color.primary.opacity(0.08))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

// MARK: - Bento 内容层语义表面（遵循 HIG：内容层保持克制高可读，与顶部液态玻璃控制层分离）
public struct OmniGlassCard: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.omniVisualTheme) private var visualTheme
    @Environment(\.omniLiquidGlassIntensity) private var liquidGlassIntensity
    @Environment(\.omniPanelBackdropStyle) private var panelBackdropStyle
    private let cornerRadius: CGFloat
    private let tint: Color?
    private let emphasized: Bool

    public init(
        cornerRadius: CGFloat = OmniDesign.cardCornerRadius,
        tint: Color? = nil,
        emphasized: Bool = false
    ) {
        self.cornerRadius = cornerRadius
        self.tint = tint
        self.emphasized = emphasized
    }

    public func body(content: Content) -> some View {
        let dark = (colorScheme == .dark)
        let isClassic = (visualTheme == .classic)
        let themeTint = OmniDesign.themeSurfaceTint(for: visualTheme, colorScheme: colorScheme)
        let glassProfile = OmniLiquidGlassProfile.resolve(
            backdropStyle: panelBackdropStyle,
            intensity: liquidGlassIntensity,
            isClassicTheme: isClassic,
            reduceTransparency: reduceTransparency
        )

        let baseFill: Color = {
            if isClassic {
                if dark {
                    if glassProfile.usesNativeGlass {
                        return Color.black.opacity(glassProfile.darkClassicCardScrimOpacity)
                    }
                    return Color.white.opacity(glassProfile.cardFillOpacityDarkClassic)
                }
                return Color.white.opacity(glassProfile.cardFillOpacityLightClassic)
            }
            if dark {
                return Color.black.opacity(glassProfile.cardFillOpacityDarkThemed)
            }
            return Color.white.opacity(glassProfile.cardFillOpacityLightThemed)
        }()

        let borderGradient: LinearGradient = {
            if emphasized {
                return LinearGradient(
                    colors: [
                        tint?.opacity(0.60) ?? Color.omniCyan.opacity(0.55),
                        tint?.opacity(0.28) ?? Color.omniCyan.opacity(0.22)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            if !isClassic {
                return OmniDesign.themeRimGradient(for: visualTheme, colorScheme: colorScheme)
            }
            return LinearGradient(
                colors: dark
                    ? (glassProfile.usesNativeGlass
                        ? [Color.white.opacity(0.28), Color.white.opacity(0.08)]
                        : [Color.white.opacity(0.20), Color.white.opacity(0.06)])
                    : [Color.white.opacity(0.75), Color.black.opacity(0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }()
        let borderLineWidth: CGFloat = emphasized
            ? (isClassic ? 1.05 : 1.2)
            : (isClassic ? (dark && glassProfile.usesNativeGlass ? 0.9 : 0.85) : 1.0)
        let cardShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        return content
            .background {
                cardShape
                    .fill(baseFill)
                    .overlay {
                        if !isClassic && dark {
                            cardShape.fill(Color.white.opacity(0.04))
                        }
                    }
                    .overlay {
                        if !isClassic {
                            cardShape.fill(themeTint.opacity(dark ? 0.12 : 0.11))
                        }
                    }
                    .overlay {
                        if let tint {
                            cardShape.fill(tint.opacity(emphasized ? (dark ? 0.16 : 0.12) : 0.045))
                        }
                    }
            }
            .overlay(alignment: .top) {
                if glassProfile.usesNativeGlass {
                    LinearGradient(
                        colors: [
                            Color.white.opacity(dark ? 0.07 : 0.24),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 18)
                    .allowsHitTesting(false)
                }
            }
            .clipShape(cardShape)
            .overlay {
                cardShape
                    .strokeBorder(borderGradient, lineWidth: borderLineWidth)
                    .allowsHitTesting(false)
            }
    }
}

public extension View {
    func omniGlassCard(
        cornerRadius: CGFloat = OmniDesign.cardCornerRadius,
        tint: Color? = nil,
        emphasized: Bool = false
    ) -> some View {
        modifier(OmniGlassCard(cornerRadius: cornerRadius, tint: tint, emphasized: emphasized))
    }

    func omniBrandForeground() -> some View {
        foregroundStyle(Color.primary)
    }

    /// 启用高透水晶玻璃时为文字与图标补充细腻暗色微投影，确保明亮壁纸背景前依然字字清晰
    func omniCrystalLegibilityShadow(enabled: Bool = true) -> some View {
        modifier(OmniCrystalLegibilityShadowModifier(enabled: enabled))
    }

    /// 仅在纯色高对比或降透明模式下裁切容器外框圆角，玻璃模式下交由原生 `.glassEffect` 保留完整边缘折射光晕
    func omniSolidBackdropClip(cornerRadius: CGFloat, enabled: Bool) -> some View {
        modifier(OmniSolidBackdropClipModifier(cornerRadius: cornerRadius, enabled: enabled))
    }

    /// 包裹标准胶囊或圆角控制项为交互式 macOS 26 Liquid Glass，旧系统自动回退描边胶囊
    func omniGlassCapsule(
        tint: Color? = nil,
        interactive: Bool = true,
        fallbackFillOpacity: Double = 0.06
    ) -> some View {
        modifier(
            OmniGlassSurfaceModifier(
                shape: Capsule(),
                tint: tint,
                interactive: interactive,
                fallbackFillOpacity: fallbackFillOpacity
            )
        )
    }

    func omniGlassRounded(
        cornerRadius: CGFloat = OmniDesign.cardCornerRadius,
        tint: Color? = nil,
        interactive: Bool = false,
        fallbackFillOpacity: Double = 0.05
    ) -> some View {
        modifier(
            OmniGlassSurfaceModifier(
                shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
                tint: tint,
                interactive: interactive,
                fallbackFillOpacity: fallbackFillOpacity
            )
        )
    }

    /// 遵循 HIG 在 macOS 26 将交互操作按钮渲染为原生 `.glass` / `.glassProminent`（支持双层分级定位）
    func omniGlassActionButton(
        prominent: Bool = false,
        tint: Color? = nil,
        placement: OmniGlassButtonPlacement = .chrome
    ) -> some View {
        modifier(OmniGlassActionButtonModifier(prominent: prominent, tint: tint, placement: placement))
    }

    /// 在 macOS 26 对滚动内容应用柔和边缘过渡，避免列表滚过悬浮控制栏时生硬截断
    func omniSoftScrollEdge(_ edges: Edge.Set = .vertical) -> some View {
        modifier(OmniSoftScrollEdgeModifier(edges: edges))
    }

    /// 为相邻玻璃形变提供原生 `glassEffectID` 绑定，向下兼容旧版系统
    @ViewBuilder
    func omniGlassEffectID(_ id: (some Hashable & Sendable)?, in namespace: Namespace.ID) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            self.glassEffectID(id, in: namespace)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

/// 液态玻璃按钮渲染层级定位：区分控制层（原生 Metal 实时折射）与高密度列表行（纯矢量零 GPU 采样）
public enum OmniGlassButtonPlacement: Sendable {
    case chrome
    case listRow
}

/// 联合相邻 Liquid Glass 控件以获得统一光学融合与合并 GPU 渲染批次
@MainActor
public struct OmniGlassControlGroup<Content: View>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.omniPanelBackdropStyle) private var panelBackdropStyle
    private let spacing: CGFloat
    private let content: Content

    public init(spacing: CGFloat = 6, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        let usesLiveGlass = (panelBackdropStyle == .glass && !reduceTransparency)
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), usesLiveGlass {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

private struct OmniGlassSurfaceModifier<S: InsettableShape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.omniPanelBackdropStyle) private var panelBackdropStyle
    @Environment(\.colorScheme) private var colorScheme
    let shape: S
    let tint: Color?
    let interactive: Bool
    let fallbackFillOpacity: Double

    func body(content: Content) -> some View {
        let usesLiveGlass = (panelBackdropStyle == .glass && !reduceTransparency)
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), usesLiveGlass {
            let baseGlass: Glass = {
                var glass: Glass = .regular
                if let tint { glass = glass.tint(tint) }
                if interactive { glass = glass.interactive() }
                return glass
            }()
            content
                .contentShape(shape)
                .glassEffect(baseGlass, in: shape)
                .overlay {
                    shape
                        .strokeBorder(
                            OmniDesign.liquidGlassRimGradient(
                                colorScheme: colorScheme,
                                tint: tint,
                                emphasized: interactive
                            ),
                            lineWidth: 0.85
                        )
                        .allowsHitTesting(false)
                }
        } else {
            fallbackSurface(content: content)
        }
        #else
        fallbackSurface(content: content)
        #endif
    }

    @ViewBuilder
    private func fallbackSurface(content: Content) -> some View {
        let baseFill = colorScheme == .dark
            ? Color.white.opacity(reduceTransparency ? max(0.11, fallbackFillOpacity) : fallbackFillOpacity)
            : Color.black.opacity(reduceTransparency ? max(0.08, fallbackFillOpacity) : fallbackFillOpacity * 0.75)
        content
            .contentShape(shape)
            .background(
                shape.fill(tint ?? baseFill)
            )
            .overlay(
                shape.strokeBorder(
                    OmniDesign.liquidGlassRimGradient(colorScheme: colorScheme, tint: tint, emphasized: false),
                    lineWidth: 0.8
                )
                .allowsHitTesting(false)
            )
    }
}

private struct OmniGlassActionButtonModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.omniPanelBackdropStyle) private var panelBackdropStyle
    let prominent: Bool
    let tint: Color?
    let placement: OmniGlassButtonPlacement

    func body(content: Content) -> some View {
        let usesLiveGlass = (placement == .chrome && panelBackdropStyle == .glass && !reduceTransparency)
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), usesLiveGlass {
            // 隔离祖先视图 `.tint(brandAccent)`，以显式 concrete sRGB 墨色与饱和度可控的原生 Liquid Glass 确保文字高对比清晰
            content
                .buttonStyle(OmniNativeLiquidGlassButtonStyle(prominent: prominent, accentTint: tint))
                .tint(nil)
        } else {
            nonLiveButton(content: content)
        }
        #else
        nonLiveButton(content: content)
        #endif
    }

    @ViewBuilder
    private func nonLiveButton(content: Content) -> some View {
        content
            .buttonStyle(OmniOpticalSpecularButtonStyle(prominent: prominent, accentTint: tint))
            .tint(nil)
    }
}

#if compiler(>=6.2)
@available(macOS 26.0, *)
private struct OmniNativeLiquidGlassButtonStyle: ButtonStyle {
    let prominent: Bool
    let accentTint: Color?

    func makeBody(configuration: Configuration) -> some View {
        NativeLiquidGlassBody(configuration: configuration, prominent: prominent, accentTint: accentTint)
    }

    private struct NativeLiquidGlassBody: View {
        let configuration: Configuration
        let prominent: Bool
        let accentTint: Color?
        @Environment(\.controlSize) private var controlSize
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.omniVisualTheme) private var visualTheme
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        private var paddingMetrics: (h: CGFloat, v: CGFloat, minH: CGFloat) {
            switch controlSize {
            case .mini: return (8, 3, 18)
            case .small: return (10, 4.5, 22)
            case .large, .extraLarge: return (16, 8, 32)
            default: return (13, 6.5, 28)
            }
        }

        var body: some View {
            let metrics = paddingMetrics
            let dark = (colorScheme == .dark)
            let effectiveProminentTint: Color = accentTint ?? OmniDesign.accent(for: .cobalt, visualTheme: visualTheme, colorScheme: colorScheme)
            let resolvedInk = OmniDesign.readableGlassInk(
                colorScheme: colorScheme,
                accentTint: prominent ? effectiveProminentTint : accentTint,
                prominent: prominent,
                isEnabled: isEnabled
            )
            let liveGlass: Glass = {
                if prominent {
                    return .regular
                        .tint(effectiveProminentTint.opacity(dark ? 0.80 : 0.88))
                        .interactive()
                }
                if let accentTint {
                    return .regular
                        .tint(accentTint.opacity(dark ? 0.24 : 0.14))
                        .interactive()
                }
                return .regular
                    .tint(dark ? Color.white.opacity(0.05) : Color.black.opacity(0.045))
                    .interactive()
            }()

            configuration.label
                .fontWeight(prominent ? .semibold : .medium)
                .foregroundStyle(resolvedInk)
                .padding(.horizontal, metrics.h)
                .padding(.vertical, metrics.v)
                .frame(minHeight: metrics.minH)
                .contentShape(Capsule())
                .glassEffect(liveGlass, in: Capsule())
                .scaleEffect(configuration.isPressed ? 0.965 : (isHovered ? 1.015 : 1.0))
                .opacity(isEnabled ? 1.0 : 0.52)
                .animation(.spring(response: 0.24, dampingFraction: 0.76), value: configuration.isPressed)
                .animation(.spring(response: 0.22, dampingFraction: 0.80), value: isHovered)
                .onHover { isHovered = $0 }
        }
    }
}
#endif

/// 纯矢量光学镜面胶囊样式（零 Metal 玻璃采样开销）：专供滚动列表行、高频网格及降透明/纯色模式回退
private struct OmniOpticalSpecularButtonStyle: ButtonStyle {
    let prominent: Bool
    let accentTint: Color?

    func makeBody(configuration: Configuration) -> some View {
        OpticalSpecularBody(configuration: configuration, prominent: prominent, accentTint: accentTint)
    }

    private struct OpticalSpecularBody: View {
        let configuration: Configuration
        let prominent: Bool
        let accentTint: Color?
        @Environment(\.controlSize) private var controlSize
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
        @Environment(\.omniPanelBackdropStyle) private var panelBackdropStyle
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        private var paddingMetrics: (h: CGFloat, v: CGFloat, minH: CGFloat) {
            switch controlSize {
            case .mini: return (8, 3, 18)
            case .small: return (10, 4.5, 22)
            case .large, .extraLarge: return (16, 8, 32)
            default: return (13, 6.5, 28)
            }
        }

        var body: some View {
            let metrics = paddingMetrics
            let dark = (colorScheme == .dark)
            let highContrast = (panelBackdropStyle == .solid || reduceTransparency)
            let effectiveAccent = accentTint ?? Color.accentColor

            let fillColor: Color = {
                if prominent {
                    let baseAlpha = highContrast ? 0.96 : (configuration.isPressed ? 0.92 : (isHovered ? 0.95 : 0.88))
                    return effectiveAccent.opacity(baseAlpha)
                }
                if highContrast {
                    return dark
                        ? Color.white.opacity(configuration.isPressed ? 0.22 : (isHovered ? 0.18 : 0.14))
                        : Color.white.opacity(configuration.isPressed ? 0.92 : (isHovered ? 1.0 : 0.97))
                }
                if let accentTint {
                    return accentTint.opacity(configuration.isPressed ? 0.22 : (isHovered ? 0.17 : 0.12))
                }
                return dark
                    ? Color.white.opacity(configuration.isPressed ? 0.19 : (isHovered ? 0.15 : 0.11))
                    : Color.white.opacity(configuration.isPressed ? 0.82 : (isHovered ? 0.94 : 0.86))
            }()

            let labelForeground = OmniDesign.readableGlassInk(
                colorScheme: colorScheme,
                accentTint: prominent ? effectiveAccent : accentTint,
                prominent: prominent,
                isEnabled: isEnabled
            )

            return configuration.label
                .foregroundStyle(labelForeground)
                .padding(.horizontal, metrics.h)
                .padding(.vertical, metrics.v)
                .frame(minHeight: metrics.minH)
                .contentShape(Capsule())
                .background {
                    Capsule()
                        .fill(fillColor)
                        .overlay {
                            if !highContrast {
                                Capsule()
                                    .fill(OmniDesign.liquidGlassSheenGradient(colorScheme: colorScheme, prominent: prominent))
                                    .allowsHitTesting(false)
                            }
                        }
                        .shadow(
                            color: Color.black.opacity(dark ? 0.24 : 0.09),
                            radius: isHovered ? 2.8 : 2.0,
                            y: 1
                        )
                }
                .overlay {
                    Capsule()
                        .strokeBorder(
                            OmniDesign.liquidGlassRimGradient(
                                colorScheme: colorScheme,
                                tint: prominent ? effectiveAccent : accentTint,
                                emphasized: isHovered || prominent
                            ),
                            lineWidth: 0.85
                        )
                        .allowsHitTesting(false)
                }
                .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
                .opacity(isEnabled ? 1.0 : 0.52)
                .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
                .onHover { isHovered = $0 }
        }
    }
}

private struct OmniSoftScrollEdgeModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let edges: Edge.Set

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !reduceTransparency {
            content.scrollEdgeEffectStyle(.soft, for: edges)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

public struct OmniWindowGlass: ViewModifier {
    private let cornerRadius: CGFloat
    public init(cornerRadius: CGFloat = 0) { self.cornerRadius = cornerRadius }

    public func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content.containerShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            content
        }
        #else
        content
        #endif
    }
}

#if canImport(AppKit)
private struct OmniVisualEffectBackdrop: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let opacity: Double

    init(material: NSVisualEffectView.Material = .popover, opacity: Double = 1.0) {
        self.material = material
        self.opacity = opacity
    }

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.alphaValue = CGFloat(max(0.0, min(1.0, opacity)))
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.material != material {
            nsView.material = material
        }
        if nsView.blendingMode != .behindWindow {
            nsView.blendingMode = .behindWindow
        }
        if nsView.state != .active {
            nsView.state = .active
        }
        let targetAlpha = CGFloat(max(0.0, min(1.0, opacity)))
        if abs(nsView.alphaValue - targetAlpha) > 0.005 {
            nsView.alphaValue = targetAlpha
        }
    }
}

#endif

/// Bento Cockpit 纯净背板：macOS 26+ 使用完整原生 .glassEffect 液态玻璃折射，兼容纯色高对比与无障碍降透明模式
/// 8 套主题统一氛围光场渲染层：为浅色与深色模式分别调校通透亮度、渐变光晕及静态图形纹理（零后台能耗）
public struct OmniThemeAtmosphereLayer: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private let visualTheme: OmniVisualTheme
    private let accentTheme: OmniAccentTheme
    private let solidOpaque: Bool
    private let glassIntensity: Double

    public init(
        visualTheme: OmniVisualTheme,
        accentTheme: OmniAccentTheme = .cobalt,
        solidOpaque: Bool = true,
        glassIntensity: Double = 0.65
    ) {
        self.visualTheme = visualTheme
        self.accentTheme = accentTheme
        self.solidOpaque = solidOpaque
        self.glassIntensity = glassIntensity
    }

    public var body: some View {
        let dark = (colorScheme == .dark)
        let profile = OmniLiquidGlassProfile.resolve(
            backdropStyle: solidOpaque ? .solid : .glass,
            intensity: glassIntensity,
            isClassicTheme: visualTheme == .classic,
            reduceTransparency: reduceTransparency
        )

        ZStack {
            if !(visualTheme == .classic && dark && !solidOpaque) {
                baseFillGradient(dark: dark)
                    .opacity(profile.atmosphereBaseOpacity)
            }

            if dark && !solidOpaque && profile.darkSmokedScrimOpacity > 0.005 {
                LinearGradient(
                    colors: [
                        Color(red: 0.06, green: 0.07, blue: 0.10).opacity(profile.darkSmokedScrimOpacity * 0.92),
                        Color(red: 0.05, green: 0.06, blue: 0.09).opacity(profile.darkSmokedScrimOpacity * 1.08)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }

            glowOverlay(dark: dark)
                .opacity(profile.atmosphereGlowOpacity)

            textureOverlay(dark: dark)

            if profile.specularHighlightOpacity > 0.005 {
                LinearGradient(
                    colors: [
                        Color.white.opacity(dark ? profile.specularHighlightOpacity * 0.55 : profile.specularHighlightOpacity),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: UnitPoint(x: 0.5, y: 0.36)
                )
            }
        }
        .drawingGroup(opaque: false, colorMode: .nonLinear)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func baseFillGradient(dark: Bool) -> some View {
        switch visualTheme {
        case .classic:
            Color(red: dark ? 0.082 : 0.969, green: dark ? 0.090 : 0.973, blue: dark ? 0.110 : 0.980)
        case .intelligence:
            LinearGradient(
                colors: dark
                    ? [Color(red: 0.063, green: 0.035, blue: 0.125), Color(red: 0.118, green: 0.055, blue: 0.196), Color(red: 0.169, green: 0.071, blue: 0.165)]
                    : [Color(red: 0.875, green: 0.800, blue: 1.000), Color(red: 1.000, green: 0.820, blue: 0.910), Color(red: 1.000, green: 0.878, blue: 0.737)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .neon:
            LinearGradient(
                colors: dark
                    ? [Color(red: 0.031, green: 0.020, blue: 0.098), Color(red: 0.094, green: 0.039, blue: 0.212), Color(red: 0.153, green: 0.051, blue: 0.271)]
                    : [Color(red: 0.710, green: 0.941, blue: 1.000), Color(red: 0.843, green: 0.769, blue: 1.000), Color(red: 1.000, green: 0.780, blue: 0.941)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .nightSky:
            LinearGradient(
                colors: dark
                    ? [Color(red: 0.020, green: 0.039, blue: 0.122), Color(red: 0.059, green: 0.106, blue: 0.282), Color(red: 0.098, green: 0.153, blue: 0.400)]
                    : [Color(red: 0.749, green: 0.847, blue: 1.000), Color(red: 0.698, green: 0.776, blue: 1.000), Color(red: 0.824, green: 0.839, blue: 1.000)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .aurora:
            LinearGradient(
                colors: dark
                    ? [Color(red: 0.016, green: 0.067, blue: 0.094), Color(red: 0.035, green: 0.165, blue: 0.212), Color(red: 0.075, green: 0.118, blue: 0.243)]
                    : [Color(red: 0.682, green: 0.949, blue: 0.886), Color(red: 0.710, green: 0.902, blue: 1.000), Color(red: 0.847, green: 0.784, blue: 1.000)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .synthwave:
            LinearGradient(
                colors: dark
                    ? [Color(red: 0.078, green: 0.027, blue: 0.141), Color(red: 0.220, green: 0.051, blue: 0.251), Color(red: 0.290, green: 0.067, blue: 0.267)]
                    : [Color(red: 1.000, green: 0.792, blue: 0.898), Color(red: 0.910, green: 0.749, blue: 1.000), Color(red: 1.000, green: 0.831, blue: 0.690)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .ember:
            LinearGradient(
                colors: dark
                    ? [Color(red: 0.086, green: 0.024, blue: 0.016), Color(red: 0.243, green: 0.063, blue: 0.027), Color(red: 0.345, green: 0.090, blue: 0.035)]
                    : [Color(red: 1.000, green: 0.863, blue: 0.729), Color(red: 1.000, green: 0.769, blue: 0.639), Color(red: 1.000, green: 0.902, blue: 0.745)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .abyss:
            LinearGradient(
                colors: dark
                    ? [Color(red: 0.012, green: 0.055, blue: 0.086), Color(red: 0.027, green: 0.149, blue: 0.220), Color(red: 0.039, green: 0.224, blue: 0.310)]
                    : [Color(red: 0.690, green: 0.918, blue: 0.969), Color(red: 0.659, green: 0.863, blue: 0.973), Color(red: 0.769, green: 0.941, blue: 0.961)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    @ViewBuilder
    private func glowOverlay(dark: Bool) -> some View {
        switch visualTheme {
        case .classic:
            let classicAccent = OmniDesign.accent(for: accentTheme, colorScheme: colorScheme)
            RadialGradient(
                colors: [classicAccent.opacity(dark ? 0.085 : 0.055), Color.clear],
                center: .top,
                startRadius: 0,
                endRadius: 380
            )
        case .intelligence:
            ZStack {
                RadialGradient(
                    colors: [
                        Color(red: 0.56, green: 0.26, blue: 0.98).opacity(dark ? 0.48 : 0.36),
                        Color.clear
                    ],
                    center: .topLeading,
                    startRadius: 8,
                    endRadius: 360
                )
                RadialGradient(
                    colors: [
                        Color(red: 0.93, green: 0.28, blue: 0.60).opacity(dark ? 0.44 : 0.34),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.85, y: 0.48),
                    startRadius: 10,
                    endRadius: 330
                )
                RadialGradient(
                    colors: [
                        Color(red: 0.98, green: 0.46, blue: 0.14).opacity(dark ? 0.42 : 0.36),
                        Color.clear
                    ],
                    center: .bottom,
                    startRadius: 10,
                    endRadius: 320
                )
            }
        case .neon:
            ZStack {
                RadialGradient(
                    colors: [
                        Color(red: 0.06, green: 0.85, blue: 0.98).opacity(dark ? 0.48 : 0.42),
                        Color.clear
                    ],
                    center: .topLeading,
                    startRadius: 8,
                    endRadius: 340
                )
                RadialGradient(
                    colors: [
                        Color(red: 0.65, green: 0.24, blue: 0.98).opacity(dark ? 0.52 : 0.34),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.86, y: 0.48),
                    startRadius: 10,
                    endRadius: 330
                )
                RadialGradient(
                    colors: [
                        Color(red: 0.93, green: 0.24, blue: 0.72).opacity(dark ? 0.55 : 0.44),
                        Color.clear
                    ],
                    center: .bottom,
                    startRadius: 8,
                    endRadius: 340
                )
            }
        case .nightSky:
            ZStack {
                RadialGradient(
                    colors: [
                        Color(red: 0.34, green: 0.54, blue: 1.00).opacity(dark ? 0.42 : 0.36),
                        Color.clear
                    ],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 380
                )
                RadialGradient(
                    colors: [
                        Color(red: 0.22, green: 0.32, blue: 0.86).opacity(dark ? 0.36 : 0.30),
                        Color.clear
                    ],
                    center: .bottomLeading,
                    startRadius: 10,
                    endRadius: 360
                )
            }
        case .aurora:
            ZStack {
                RadialGradient(
                    colors: [
                        Color(red: 0.08, green: 0.88, blue: 0.70).opacity(dark ? 0.52 : 0.42),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.20, y: 0.72),
                    startRadius: 10,
                    endRadius: 360
                )
                RadialGradient(
                    colors: [
                        Color(red: 0.20, green: 0.74, blue: 0.98).opacity(dark ? 0.42 : 0.36),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.45, y: 0.32),
                    startRadius: 10,
                    endRadius: 330
                )
                RadialGradient(
                    colors: [
                        Color(red: 0.56, green: 0.36, blue: 0.98).opacity(dark ? 0.40 : 0.34),
                        Color.clear
                    ],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 320
                )
            }
        case .synthwave:
            RadialGradient(
                colors: [
                    Color(red: 0.96, green: 0.26, blue: 0.64).opacity(dark ? 0.58 : 0.42),
                    Color(red: 0.98, green: 0.56, blue: 0.18).opacity(dark ? 0.40 : 0.32),
                    Color.clear
                ],
                center: UnitPoint(x: 0.5, y: 0.72),
                startRadius: 10,
                endRadius: 360
            )
        case .ember:
            ZStack {
                RadialGradient(
                    colors: [
                        Color(red: 0.98, green: 0.42, blue: 0.10).opacity(dark ? 0.58 : 0.44),
                        Color.clear
                    ],
                    center: .bottom,
                    startRadius: 10,
                    endRadius: 350
                )
                RadialGradient(
                    colors: [
                        Color(red: 0.94, green: 0.26, blue: 0.16).opacity(dark ? 0.34 : 0.26),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.85, y: 0.42),
                    startRadius: 10,
                    endRadius: 300
                )
            }
        case .abyss:
            ZStack {
                RadialGradient(
                    colors: [
                        Color(red: 0.08, green: 0.78, blue: 0.92).opacity(dark ? 0.52 : 0.42),
                        Color.clear
                    ],
                    center: .bottomTrailing,
                    startRadius: 10,
                    endRadius: 370
                )
                RadialGradient(
                    colors: [
                        Color(red: 0.16, green: 0.86, blue: 0.96).opacity(dark ? 0.34 : 0.30),
                        Color.clear
                    ],
                    center: .topLeading,
                    startRadius: 10,
                    endRadius: 330
                )
            }
        }
    }

    @ViewBuilder
    private func textureOverlay(dark: Bool) -> some View {
        switch visualTheme {
        case .neon:
            Canvas { ctx, size in
                let barY = size.height * 0.84
                let margin = min(14.0, size.width * 0.06)
                var barPath = Path()
                barPath.move(to: CGPoint(x: margin, y: barY))
                barPath.addLine(to: CGPoint(x: size.width - margin, y: barY))

                let barGradient = Gradient(colors: [
                    Color(red: 0.92, green: 0.26, blue: 0.88).opacity(dark ? 0.90 : 0.75),
                    Color(red: 0.08, green: 0.88, blue: 0.98).opacity(dark ? 0.96 : 0.88),
                    Color(red: 0.92, green: 0.26, blue: 0.88).opacity(dark ? 0.90 : 0.75)
                ])
                let bloomGradient = Gradient(colors: [
                    Color(red: 0.92, green: 0.26, blue: 0.88).opacity(dark ? 0.42 : 0.28),
                    Color(red: 0.08, green: 0.88, blue: 0.98).opacity(dark ? 0.50 : 0.34),
                    Color(red: 0.92, green: 0.26, blue: 0.88).opacity(dark ? 0.42 : 0.28)
                ])
                let shading = GraphicsContext.Shading.linearGradient(
                    barGradient,
                    startPoint: CGPoint(x: margin, y: barY),
                    endPoint: CGPoint(x: size.width - margin, y: barY)
                )
                let bloomShading = GraphicsContext.Shading.linearGradient(
                    bloomGradient,
                    startPoint: CGPoint(x: margin, y: barY),
                    endPoint: CGPoint(x: size.width - margin, y: barY)
                )

                var bloomCtx = ctx
                bloomCtx.addFilter(.blur(radius: 5.5))
                bloomCtx.stroke(barPath, with: bloomShading, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                ctx.stroke(barPath, with: shading, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))

                let topY = size.height * 0.08
                var topPath = Path()
                topPath.move(to: CGPoint(x: margin * 1.4, y: topY))
                topPath.addLine(to: CGPoint(x: size.width - margin * 1.4, y: topY))
                let topShading = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [
                        Color(red: 0.08, green: 0.88, blue: 0.98).opacity(dark ? 0.55 : 0.40),
                        Color(red: 0.68, green: 0.34, blue: 0.98).opacity(dark ? 0.45 : 0.34)
                    ]),
                    startPoint: CGPoint(x: margin * 1.4, y: topY),
                    endPoint: CGPoint(x: size.width - margin * 1.4, y: topY)
                )
                ctx.stroke(topPath, with: topShading, style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            }
        case .nightSky:
            Canvas { ctx, size in
                let points: [(Double, Double, Double)] = [
                    (0.08, 0.14, 1.3), (0.16, 0.32, 1.0), (0.24, 0.18, 1.7), (0.31, 0.44, 1.1),
                    (0.38, 0.12, 1.5), (0.45, 0.29, 1.2), (0.53, 0.16, 1.8), (0.61, 0.37, 1.0),
                    (0.68, 0.11, 1.6), (0.76, 0.25, 1.3), (0.83, 0.15, 1.5), (0.91, 0.31, 1.2),
                    (0.11, 0.62, 1.4), (0.19, 0.78, 1.1), (0.28, 0.88, 1.6), (0.36, 0.69, 1.2),
                    (0.46, 0.82, 1.5), (0.54, 0.58, 1.1), (0.63, 0.74, 1.7), (0.72, 0.49, 1.8),
                    (0.79, 0.86, 1.3), (0.88, 0.64, 1.5), (0.94, 0.79, 1.2), (0.06, 0.47, 1.3),
                    (0.42, 0.48, 1.1), (0.86, 0.44, 1.4)
                ]
                let starColor = dark
                    ? Color(red: 0.92, green: 0.96, blue: 1.00).opacity(0.88)
                    : Color(red: 0.18, green: 0.30, blue: 0.78).opacity(0.58)
                let brightWhite = dark
                    ? Color.white.opacity(0.96)
                    : Color.white.opacity(0.78)
                for (index, item) in points.enumerated() {
                    let (nx, ny, r) = item
                    let pt = CGPoint(x: nx * size.width, y: ny * size.height)
                    let color = (index % 3 == 0) ? brightWhite : starColor
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)),
                        with: .color(color)
                    )
                }

                let sparkles: [(Double, Double, Double)] = [
                    (0.22, 0.24, 4.8), (0.58, 0.20, 5.5), (0.77, 0.54, 5.0),
                    (0.35, 0.76, 4.6), (0.89, 0.28, 4.4)
                ]
                for (nx, ny, arm) in sparkles {
                    let cx = nx * size.width
                    let cy = ny * size.height
                    var diamond = Path()
                    diamond.move(to: CGPoint(x: cx, y: cy - arm))
                    diamond.addQuadCurve(to: CGPoint(x: cx + arm, y: cy), control: CGPoint(x: cx + arm * 0.2, y: cy - arm * 0.2))
                    diamond.addQuadCurve(to: CGPoint(x: cx, y: cy + arm), control: CGPoint(x: cx + arm * 0.2, y: cy + arm * 0.2))
                    diamond.addQuadCurve(to: CGPoint(x: cx - arm, y: cy), control: CGPoint(x: cx - arm * 0.2, y: cy + arm * 0.2))
                    diamond.addQuadCurve(to: CGPoint(x: cx, y: cy - arm), control: CGPoint(x: cx - arm * 0.2, y: cy - arm * 0.2))
                    diamond.closeSubpath()
                    ctx.fill(diamond, with: .color(brightWhite))
                }
            }
        case .aurora:
            Canvas { ctx, size in
                var ribbon1 = Path()
                ribbon1.move(to: CGPoint(x: -size.width * 0.1, y: size.height * 0.58))
                ribbon1.addCurve(
                    to: CGPoint(x: size.width * 1.1, y: size.height * 0.26),
                    control1: CGPoint(x: size.width * 0.30, y: size.height * 0.28),
                    control2: CGPoint(x: size.width * 0.70, y: size.height * 0.56)
                )
                let greenCurtain = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [
                        Color(red: 0.08, green: 0.90, blue: 0.72).opacity(dark ? 0.30 : 0.24),
                        Color(red: 0.18, green: 0.78, blue: 0.98).opacity(dark ? 0.26 : 0.22),
                        Color(red: 0.56, green: 0.36, blue: 0.98).opacity(dark ? 0.22 : 0.18)
                    ]),
                    startPoint: CGPoint(x: 0, y: size.height * 0.6),
                    endPoint: CGPoint(x: size.width, y: size.height * 0.2)
                )

                var ribbon2 = Path()
                ribbon2.move(to: CGPoint(x: -size.width * 0.05, y: size.height * 0.82))
                ribbon2.addCurve(
                    to: CGPoint(x: size.width * 1.05, y: size.height * 0.50),
                    control1: CGPoint(x: size.width * 0.35, y: size.height * 0.62),
                    control2: CGPoint(x: size.width * 0.72, y: size.height * 0.78)
                )
                let violetCurtain = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [
                        Color(red: 0.12, green: 0.84, blue: 0.68).opacity(dark ? 0.24 : 0.20),
                        Color(red: 0.58, green: 0.34, blue: 0.96).opacity(dark ? 0.28 : 0.22)
                    ]),
                    startPoint: CGPoint(x: 0, y: size.height * 0.8),
                    endPoint: CGPoint(x: size.width, y: size.height * 0.45)
                )

                var blurred = ctx
                blurred.addFilter(.blur(radius: 14))
                let ribbonWidth = max(22.0, min(56.0, size.height * 0.18))
                blurred.stroke(ribbon1, with: greenCurtain, style: StrokeStyle(lineWidth: ribbonWidth, lineCap: .round))
                blurred.stroke(ribbon2, with: violetCurtain, style: StrokeStyle(lineWidth: ribbonWidth * 0.85, lineCap: .round))
            }
        case .synthwave:
            Canvas { ctx, size in
                let horizonY = size.height * 0.52
                let lineColor = dark
                    ? Color(red: 0.98, green: 0.42, blue: 0.76).opacity(0.40)
                    : Color(red: 0.86, green: 0.14, blue: 0.52).opacity(0.28)
                let horizonGlowColor = dark
                    ? Color(red: 1.00, green: 0.64, blue: 0.34).opacity(0.65)
                    : Color(red: 0.92, green: 0.20, blue: 0.56).opacity(0.45)

                var horizonPath = Path()
                horizonPath.move(to: CGPoint(x: 0, y: horizonY))
                horizonPath.addLine(to: CGPoint(x: size.width, y: horizonY))
                ctx.stroke(horizonPath, with: .color(horizonGlowColor), lineWidth: 1.6)

                let rows = 8
                for idx in 1...rows {
                    let t = Double(idx) / Double(rows)
                    let y = horizonY + pow(t, 1.55) * (size.height - horizonY)
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                    ctx.stroke(path, with: .color(lineColor), lineWidth: 1.0)
                }
                let cols = 10
                let centerX = size.width * 0.5
                for idx in 0...cols {
                    let t = Double(idx) / Double(cols) - 0.5
                    var path = Path()
                    path.move(to: CGPoint(x: centerX + t * size.width * 0.36, y: horizonY))
                    path.addLine(to: CGPoint(x: centerX + t * size.width * 2.25, y: size.height))
                    ctx.stroke(path, with: .color(lineColor), lineWidth: 1.0)
                }
            }
        case .ember:
            Canvas { ctx, size in
                let sparks: [(Double, Double, Double)] = [
                    (0.08, 0.88, 1.8), (0.15, 0.72, 1.3), (0.22, 0.84, 2.0), (0.29, 0.64, 1.4),
                    (0.36, 0.91, 1.6), (0.43, 0.78, 1.2), (0.50, 0.68, 1.9), (0.56, 0.86, 1.5),
                    (0.62, 0.58, 1.2), (0.69, 0.81, 2.1), (0.75, 0.69, 1.4), (0.81, 0.89, 1.7),
                    (0.87, 0.74, 1.3), (0.93, 0.85, 1.8), (0.18, 0.50, 1.1), (0.39, 0.54, 1.3),
                    (0.65, 0.47, 1.2), (0.84, 0.55, 1.4), (0.47, 0.41, 1.1), (0.73, 0.36, 1.2)
                ]
                let haloColor = dark
                    ? Color(red: 1.00, green: 0.50, blue: 0.14).opacity(0.32)
                    : Color(red: 0.96, green: 0.38, blue: 0.06).opacity(0.24)
                let coreColor = dark
                    ? Color(red: 1.00, green: 0.78, blue: 0.36).opacity(0.86)
                    : Color(red: 0.92, green: 0.34, blue: 0.04).opacity(0.52)
                for (nx, ny, r) in sparks {
                    let pt = CGPoint(x: nx * size.width, y: ny * size.height)
                    let haloR = r * 2.1
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: pt.x - haloR, y: pt.y - haloR, width: haloR * 2, height: haloR * 2)),
                        with: .color(haloColor)
                    )
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)),
                        with: .color(coreColor)
                    )
                }
            }
        case .abyss:
            Canvas { ctx, size in
                let bubbles: [(Double, Double, Double)] = [
                    (0.10, 0.82, 5.2), (0.19, 0.66, 3.4), (0.27, 0.87, 6.4), (0.35, 0.54, 3.0),
                    (0.44, 0.76, 4.6), (0.53, 0.88, 6.2), (0.61, 0.62, 3.8), (0.70, 0.72, 4.4),
                    (0.78, 0.84, 5.8), (0.88, 0.70, 4.2), (0.24, 0.38, 2.8), (0.49, 0.40, 3.2),
                    (0.74, 0.42, 3.6), (0.91, 0.48, 3.0), (0.14, 0.24, 2.5)
                ]
                let ringColor = dark
                    ? Color(red: 0.22, green: 0.90, blue: 0.98).opacity(0.58)
                    : Color(red: 0.02, green: 0.54, blue: 0.80).opacity(0.42)
                let highlightColor = dark
                    ? Color.white.opacity(0.42)
                    : Color.white.opacity(0.65)
                for (nx, ny, r) in bubbles {
                    let pt = CGPoint(x: nx * size.width, y: ny * size.height)
                    let rect = CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)
                    ctx.stroke(Path(ellipseIn: rect), with: .color(ringColor), lineWidth: 1.15)

                    var arc = Path()
                    arc.addArc(
                        center: pt,
                        radius: max(1.0, r * 0.65),
                        startAngle: .degrees(205),
                        endAngle: .degrees(265),
                        clockwise: false
                    )
                    ctx.stroke(arc, with: .color(highlightColor), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
                }
            }
        default:
            EmptyView()
        }
    }
}

/// 控制台、浮窗通用底层材质（融合 Liquid Glass 玻璃质感与 8 套视觉氛围主题）
public struct OmniPanelBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private let cornerRadius: CGFloat
    private let theme: OmniAccentTheme
    private let visualTheme: OmniVisualTheme
    private let backdropStyle: OmniPanelBackdropStyle
    private let glassIntensity: Double
    private let shape: RoundedRectangle

    public init(
        cornerRadius: CGFloat = OmniDesign.panelCornerRadius,
        theme: OmniAccentTheme = .cobalt,
        visualTheme: OmniVisualTheme = .classic,
        backdropStyle: OmniPanelBackdropStyle = .glass,
        glassIntensity: Double = 0.65
    ) {
        self.cornerRadius = cornerRadius
        self.theme = theme
        self.visualTheme = visualTheme
        self.backdropStyle = backdropStyle
        self.glassIntensity = glassIntensity
        self.shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    public var body: some View {
        let profile = OmniLiquidGlassProfile.resolve(
            backdropStyle: backdropStyle,
            intensity: glassIntensity,
            isClassicTheme: visualTheme == .classic,
            reduceTransparency: reduceTransparency
        )

        ZStack {
            if profile.usesNativeGlass {
                #if canImport(AppKit) && compiler(>=6.2)
                if #available(macOS 26.0, *) {
                    // 严格遵循 Apple Liquid Glass 规范：使用单层完整 alpha == 1.0 的原生 Glass.regular；
                    // 全区间不叠加黑雾、不切换至 raw .clear，仅叠加等亮度中性 .ultraThinMaterial 柔雾垫层，
                    // 在保持明暗亮度恒定的同时自然柔化底层壁纸细节与组件文字。
                    let baseGlass: Glass = {
                        var glass: Glass = .regular
                        if visualTheme != .classic {
                            let tint = OmniDesign.themeSurfaceTint(for: visualTheme, colorScheme: colorScheme)
                                .opacity(max(0.06, min(0.24, 0.14 * profile.nativeTintAlphaMultiplier)))
                            glass = glass.tint(tint)
                        }
                        return glass
                    }()
                    if cornerRadius > 0 {
                        Color.clear
                            .glassEffect(baseGlass, in: shape)
                    } else {
                        Color.clear
                            .glassEffect(baseGlass, in: Rectangle())
                    }
                    if profile.frostedOverlayOpacity > 0.005 {
                        shape
                            .fill(.ultraThinMaterial)
                            .opacity(profile.frostedOverlayOpacity)
                    }
                } else {
                    OmniVisualEffectBackdrop(material: .popover, opacity: 1.0)
                        .clipShape(shape)
                }
                #elseif canImport(AppKit)
                OmniVisualEffectBackdrop(material: .popover, opacity: 1.0)
                    .clipShape(shape)
                #endif
            }

            OmniThemeAtmosphereLayer(
                visualTheme: visualTheme,
                accentTheme: theme,
                solidOpaque: !profile.usesNativeGlass,
                glassIntensity: profile.effectiveIntensity
            )
            .clipShape(shape)
        }
        .allowsHitTesting(false)
    }
}

/// 独立设置、引导与更新弹窗底布：与控制台、剪贴板共享同一套 8 主题氛围光场与 Liquid Glass 通透调节，保证跨窗口 100% 视觉统一
public struct OmniSettingsWindowCanvas: View {
    private let theme: OmniAccentTheme
    private let visualTheme: OmniVisualTheme
    private let backdropStyle: OmniPanelBackdropStyle
    private let glassIntensity: Double

    public init(
        theme: OmniAccentTheme = .cobalt,
        visualTheme: OmniVisualTheme = .classic,
        backdropStyle: OmniPanelBackdropStyle = .glass,
        glassIntensity: Double = 0.65
    ) {
        self.theme = theme
        self.visualTheme = visualTheme
        self.backdropStyle = backdropStyle
        self.glassIntensity = glassIntensity
    }

    public var body: some View {
        OmniPanelBackdrop(
            cornerRadius: 0,
            theme: theme,
            visualTheme: visualTheme,
            backdropStyle: backdropStyle,
            glassIntensity: glassIntensity
        )
    }
}

/// 8 套视觉氛围主题实时微缩卡片选择器（随当前浅色/深色外观自适应呈现亮色或暗色样式）
@MainActor
public struct OmniVisualThemePickerView: View {
    @Environment(\.colorScheme) private var colorScheme
    private let selectedTheme: OmniVisualTheme
    private let accentTheme: OmniAccentTheme
    private let compact: Bool
    private let onSelect: @MainActor (OmniVisualTheme) -> Void

    public init(
        selectedTheme: OmniVisualTheme,
        accentTheme: OmniAccentTheme,
        compact: Bool = false,
        onSelect: @escaping @MainActor (OmniVisualTheme) -> Void
    ) {
        self.selectedTheme = selectedTheme
        self.accentTheme = accentTheme
        self.compact = compact
        self.onSelect = onSelect
    }

    public var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: compact ? 8 : 10), count: 4)
        LazyVGrid(columns: columns, spacing: compact ? 8 : 10) {
            ForEach(OmniVisualTheme.allCases) { theme in
                let isSelected = (selectedTheme == theme)
                let themeAccent = OmniDesign.accent(for: accentTheme, visualTheme: theme, colorScheme: colorScheme)
                let cardShape = RoundedRectangle(cornerRadius: compact ? 9 : 11, style: .continuous)

                Button {
                    onSelect(theme)
                } label: {
                    VStack(spacing: compact ? 5 : 6) {
                        ZStack(alignment: .topLeading) {
                            OmniThemeAtmosphereLayer(
                                visualTheme: theme,
                                accentTheme: accentTheme,
                                solidOpaque: true
                            )
                            VStack(alignment: .leading, spacing: 3.5) {
                                Capsule()
                                    .fill(themeAccent)
                                    .frame(width: compact ? 22 : 28, height: 4)
                                Capsule()
                                    .fill(Color.primary.opacity(0.28))
                                    .frame(width: compact ? 36 : 46, height: 3.5)
                            }
                            .padding(compact ? 7 : 9)
                        }
                        .drawingGroup(opaque: true)
                        .frame(height: compact ? 46 : 58)
                        .clipShape(cardShape)
                        .overlay {
                            let rim = OmniDesign.themeRimGradient(for: theme, colorScheme: colorScheme)
                            cardShape
                                .strokeBorder(
                                    isSelected ? AnyShapeStyle(themeAccent) : AnyShapeStyle(rim),
                                    lineWidth: isSelected ? 2.0 : 1.15
                                )
                                .allowsHitTesting(false)
                        }

                        HStack(spacing: 4) {
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: compact ? 10 : 11, weight: .semibold))
                                    .foregroundStyle(themeAccent)
                            }
                            Text(OmniL10n.tr("visualTheme." + theme.rawValue))
                                .font(.system(size: compact ? 10.5 : 11.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                    .padding(compact ? 3 : 4)
                    .background(
                        RoundedRectangle(cornerRadius: compact ? 11 : 13, style: .continuous)
                            .fill(isSelected ? themeAccent.opacity(0.09) : Color.clear)
                    )
                    .omniHoverInteractive(cornerRadius: compact ? 11 : 13)
                    .contentShape(RoundedRectangle(cornerRadius: compact ? 11 : 13, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// 浏览器式仅限顶部的标题栏拖动条：关闭全窗口背景拖动后，仅在该区域内响应左键拖拽与原生双击缩放/最小化，
/// 同时为左上角红黄绿交通灯控制按钮提供统一的顶部呼吸安全区。
@MainActor
public struct OmniWindowTitlebarDragStrip: View {
    private let height: CGFloat

    public init(height: CGFloat = OmniSettingsWindowGeometry.titlebarSafeInset) {
        self.height = height
    }

    public var body: some View {
        #if canImport(AppKit)
        OmniWindowTitlebarDragRepresentable()
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .contentShape(Rectangle())
        #else
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
        #endif
    }
}

#if canImport(AppKit)
private struct OmniWindowTitlebarDragRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> OmniTitlebarDragNSView {
        let view = OmniTitlebarDragNSView()
        view.autoresizingMask = [.width, .height]
        return view
    }

    func updateNSView(_ nsView: OmniTitlebarDragNSView, context: Context) {}
}

private final class OmniTitlebarDragNSView: NSView {
    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else {
            super.mouseDown(with: event)
            return
        }
        if event.clickCount == 2 {
            let action = UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") ?? "Maximize"
            if action == "Minimize" {
                window.performMiniaturize(nil)
            } else if action != "None" {
                window.performZoom(nil)
            }
            return
        }
        window.performDrag(with: event)
    }
}
#endif

// MARK: - 工业精密刻度推子（替代系统默认细蓝条，支持可选步进对齐）
@MainActor
public struct OmniPrecisionSlider: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.omniPanelBackdropStyle) private var panelBackdropStyle
    @Binding private var value: Double
    private let range: ClosedRange<Double>
    private let step: Double?
    private let accentColor: Color
    private let scrollStepPercent: Int
    private let invertsScrollDirection: Bool
    private let allowsScrollWheelAdjustment: Bool
    private let onEditingChanged: (Bool) -> Void
    @State private var isDragging = false
    @State private var isHovered = false
    @State private var scrollMonitor: Any? = nil

    public init(
        value: Binding<Double>,
        in range: ClosedRange<Double> = 0.0...1.0,
        step: Double? = nil,
        accentColor: Color,
        scrollStepPercent: Int = 5,
        invertsScrollDirection: Bool = false,
        allowsScrollWheelAdjustment: Bool = false,
        onEditingChanged: @escaping (Bool) -> Void = { _ in }
    ) {
        self._value = value
        self.range = range
        self.step = step
        self.accentColor = accentColor
        self.scrollStepPercent = scrollStepPercent
        self.invertsScrollDirection = invertsScrollDirection
        self.allowsScrollWheelAdjustment = allowsScrollWheelAdjustment
        self.onEditingChanged = onEditingChanged
    }

    public var body: some View {
        let usesLiveGlass = (panelBackdropStyle == .glass && !reduceTransparency)
        GeometryReader { geo in
            let width = max(16.0, geo.size.width)
            let baseThumbW: CGFloat = 13.0
            let activeThumbW: CGFloat = isDragging ? 26.0 : baseThumbW
            let activeThumbH: CGFloat = isDragging ? 20.0 : 15.0
            let trackW = max(1.0, width - baseThumbW)
            let span = max(0.0001, range.upperBound - range.lowerBound)
            let fraction = max(0.0, min(1.0, (value - range.lowerBound) / span))
            let thumbX = fraction * trackW
            let thumbOffsetX = thumbX - (activeThumbW - baseThumbW) / 2.0
            let dark = (colorScheme == .dark)

            ZStack(alignment: .leading) {
                // 11 根精密刻度齿 (0% / 50% / 100% 加高)
                HStack(spacing: 0) {
                    ForEach(0..<11, id: \.self) { idx in
                        Rectangle()
                            .fill(Color.primary.opacity(idx % 5 == 0 ? 0.34 : 0.16))
                            .frame(width: 1, height: idx % 5 == 0 ? 9 : 5)
                        if idx < 10 { Spacer(minLength: 0) }
                    }
                }
                .padding(.horizontal, baseThumbW / 2.0)

                // 背景轨
                Capsule()
                    .fill(Color.primary.opacity(dark ? 0.16 : 0.12))
                    .frame(height: 4)

                // 已填轨
                Capsule()
                    .fill(accentColor)
                    .frame(width: max(4.0, thumbX + baseThumbW / 2.0), height: 4)

                // 工业圆润胶囊推子：静止态实心零 GPU 玻璃开销；拖拽中切换为纯净透明液态玻璃折射透镜
                precisionSliderThumb(
                    dark: dark,
                    usesLiveGlass: usesLiveGlass,
                    width: activeThumbW,
                    height: activeThumbH
                )
                .offset(x: thumbOffsetX)
                .animation(.spring(response: 0.24, dampingFraction: 0.72), value: isDragging)
            }
            .frame(height: 18)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if !isDragging {
                            isDragging = true
                            onEditingChanged(true)
                        }
                        let raw = (drag.location.x - baseThumbW / 2.0) / trackW
                        let clamped = max(0.0, min(1.0, Double(raw)))
                        var resolved = range.lowerBound + clamped * span
                        if let step, step > 0 {
                            let stepped = range.lowerBound + ((resolved - range.lowerBound) / step).rounded() * step
                            resolved = max(range.lowerBound, min(range.upperBound, stepped))
                        }
                        value = resolved
                    }
                    .onEnded { _ in
                        isDragging = false
                        onEditingChanged(false)
                    }
            )
            .onHover { hovering in
                isHovered = hovering
                reconcileScrollMonitor(active: allowsScrollWheelAdjustment && hovering)
            }
            .onDisappear {
                isHovered = false
                reconcileScrollMonitor(active: false)
            }
        }
        .frame(height: 18)
    }

    private func reconcileScrollMonitor(active: Bool) {
        #if canImport(AppKit)
        if active && allowsScrollWheelAdjustment {
            guard scrollMonitor == nil else { return }
            scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
                let handled = MainActor.assumeIsolated { () -> Bool in
                    guard self.isHovered else { return false }
                    guard let next = OmniSliderScrollCalculator.adjustedValue(
                        current: self.value,
                        range: self.range,
                        step: self.step,
                        deltaX: Double(event.scrollingDeltaX),
                        deltaY: Double(event.scrollingDeltaY),
                        hasPreciseDeltas: event.hasPreciseScrollingDeltas,
                        stepPercent: self.scrollStepPercent,
                        inverted: self.invertsScrollDirection
                    ) else {
                        return false
                    }
                    self.value = next
                    return true
                }
                return handled ? nil : event
            }
        } else if let existing = scrollMonitor {
            NSEvent.removeMonitor(existing)
            scrollMonitor = nil
        }
        #endif
    }

    @ViewBuilder
    private func precisionSliderThumb(dark: Bool, usesLiveGlass: Bool, width: CGFloat, height: CGFloat) -> some View {
        if isDragging {
            OmniInteractiveClearGlassLens(usesLiveGlass: usesLiveGlass, dark: dark, accent: accentColor)
                .frame(width: width, height: height)
        } else {
            Capsule()
                .fill(Color.white)
                .frame(width: width, height: height)
                .overlay(
                    Capsule()
                        .strokeBorder(accentColor, lineWidth: 1.8)
                )
                .shadow(color: Color.black.opacity(dark ? 0.30 : 0.22), radius: 2.0, y: 1)
        }
    }
}

/// Apple HIG 纯净交互态透明液态玻璃折射透镜（仅在交互按住/拖拽/滑行时挂载，静止态零 Metal GPU 采样开销）
private struct OmniInteractiveClearGlassLens: View {
    let usesLiveGlass: Bool
    let dark: Bool
    let accent: Color

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), usesLiveGlass {
            Capsule()
                .fill(Color.clear)
                .glassEffect(.clear, in: Capsule())
        } else {
            fallbackLens
        }
        #else
        fallbackLens
        #endif
    }

    private var fallbackLens: some View {
        Capsule()
            .fill(Color.white.opacity(dark ? 0.06 : 0.10))
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.92), lineWidth: 1.4)
                    .allowsHitTesting(false)
            )
            .overlay(
                Capsule()
                    .inset(by: 1.2)
                    .strokeBorder(accent.opacity(0.45), lineWidth: 0.9)
                    .allowsHitTesting(false)
            )
            .shadow(color: Color.black.opacity(dark ? 0.28 : 0.18), radius: 3.5, y: 1)
    }
}

/// 遵循 HIG：macOS 26 液态玻璃 + soft scrollEdge 模式下隐去硬分割线，纯色 / 降透明 / 旧系统下回退精细分割线
public struct OmniChromeDivider: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private let backdropStyle: OmniPanelBackdropStyle

    public init(backdropStyle: OmniPanelBackdropStyle = .glass) {
        self.backdropStyle = backdropStyle
    }

    public var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), backdropStyle == .glass, !reduceTransparency {
            EmptyView()
        } else {
            OmniBrandDivider()
        }
        #else
        OmniBrandDivider()
        #endif
    }
}

/// 面板外框高光细描边：液态玻璃模式下呈现通透顶部镜面边缘，纯色模式下维持清晰对比描边
public struct OmniPanelRimModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.omniVisualTheme) private var visualTheme
    private let cornerRadius: CGFloat
    private let backdropStyle: OmniPanelBackdropStyle

    public init(
        cornerRadius: CGFloat = OmniDesign.panelCornerRadius,
        backdropStyle: OmniPanelBackdropStyle = .glass
    ) {
        self.cornerRadius = cornerRadius
        self.backdropStyle = backdropStyle
    }

    public func body(content: Content) -> some View {
        let usesLiquidChrome = (backdropStyle == .glass && !reduceTransparency)
        let rimGradient: LinearGradient = {
            if visualTheme == .classic && usesLiquidChrome && colorScheme == .dark {
                return LinearGradient(
                    colors: [
                        Color.white.opacity(0.44),
                        Color.white.opacity(0.16),
                        Color.white.opacity(0.28)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            return (visualTheme != .classic || usesLiquidChrome)
                ? OmniDesign.themeRimGradient(for: visualTheme, colorScheme: colorScheme)
                : OmniDesign.brandStroke
        }()
        let rimShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        return content.overlay {
            ZStack {
                if visualTheme != .classic {
                    rimShape
                        .strokeBorder(rimGradient, lineWidth: 8)
                        .blur(radius: 5.5)
                        .opacity(colorScheme == .dark ? 0.58 : 0.48)
                        .clipShape(rimShape)
                }
                rimShape
                    .strokeBorder(
                        rimGradient,
                        lineWidth: visualTheme == .classic ? (usesLiquidChrome ? (colorScheme == .dark ? 1.0 : 0.75) : 1.0) : 1.75
                    )
            }
            .allowsHitTesting(false)
        }
    }
}

private struct OmniCrystalLegibilityShadowModifier: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        // 对齐 macOS 官方桌面 Liquid Glass 小组件：不再对容器整树施加黑影，保持文字与描边自然锐利
        content
    }
}

private struct OmniSolidBackdropClipModifier: ViewModifier {
    let cornerRadius: CGFloat
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            content
        }
    }
}

public extension View {
    func omniPanelRim(
        cornerRadius: CGFloat = OmniDesign.panelCornerRadius,
        backdropStyle: OmniPanelBackdropStyle = .glass
    ) -> some View {
        modifier(OmniPanelRimModifier(cornerRadius: cornerRadius, backdropStyle: backdropStyle))
    }
}

// MARK: - 品牌主题化分段选择器（底轨 -> 单枚常驻 Liquid Glass 滑动透镜 -> 顶层 sRGB 高对比文字）
@MainActor
public struct OmniSegmentedControl<SelectionValue: Hashable>: View {
    public struct Option: Identifiable {
        public let value: SelectionValue
        public let title: String
        public var id: SelectionValue { value }

        public init(value: SelectionValue, title: String) {
            self.value = value
            self.title = title
        }
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.omniVisualTheme) private var visualTheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.omniPanelBackdropStyle) private var panelBackdropStyle
    @Binding private var selection: SelectionValue
    private let options: [Option]
    private let theme: OmniAccentTheme
    private let compact: Bool

    @State private var dragThumbX: CGFloat? = nil
    @State private var dragStartOriginX: CGFloat = 0
    @State private var dragStartedOnThumb: Bool = false
    @State private var isPressingTrack: Bool = false
    @State private var isDraggingThumb: Bool = false
    @State private var isGlidingThumb: Bool = false
    @State private var lastCrossedHapticIndex: Int? = nil
    @State private var glideResetTask: Task<Void, Never>? = nil

    public init(
        selection: Binding<SelectionValue>,
        options: [Option],
        theme: OmniAccentTheme,
        compact: Bool = false
    ) {
        self._selection = selection
        self.options = options
        self.theme = theme
        self.compact = compact
    }

    private var selectedIndex: Int {
        options.firstIndex(where: { $0.value == selection }) ?? 0
    }

    public var body: some View {
        let dark = (colorScheme == .dark)
        let accent = OmniDesign.accent(for: theme, visualTheme: visualTheme, colorScheme: colorScheme)
        let usesLiveGlass = (panelBackdropStyle == .glass && !reduceTransparency)
        let trackPadding: CGFloat = compact ? 2.5 : 3.0
        let count = max(1, options.count)

        GeometryReader { geo in
            let innerWidth = max(1.0, geo.size.width - trackPadding * 2.0)
            let itemWidth = innerWidth / CGFloat(count)
            let baseThumbX = CGFloat(selectedIndex) * itemWidth
            let maxOffset = max(0.0, innerWidth - itemWidth)
            let rawOffset = dragThumbX ?? baseThumbX
            let effectiveThumbX = CGFloat(
                OmniSegmentDragCalculator.rubberBandedThumbOffset(
                    rawOffset: Double(rawOffset),
                    maxOffset: Double(maxOffset)
                )
            )
            let highlightedIndex: Int = {
                if let dragThumbX {
                    return OmniSegmentDragCalculator.resolvedIndex(
                        locationX: Double(dragThumbX + itemWidth * 0.5),
                        totalWidth: Double(innerWidth),
                        count: count
                    ) ?? selectedIndex
                }
                return selectedIndex
            }()

            let pillHeight = max(18.0, geo.size.height - trackPadding * 2.0)
            let isLensActive = isPressingTrack || isDraggingThumb || isGlidingThumb

            ZStack(alignment: .leading) {
                // Layer 0：轻量凹槽底轨
                Capsule()
                    .fill(dark ? Color.black.opacity(0.18) : Color.black.opacity(0.06))
                    .overlay(
                        Capsule()
                            .strokeBorder(dark ? Color.white.opacity(0.22) : Color.primary.opacity(0.09), lineWidth: 0.8)
                            .allowsHitTesting(false)
                    )
                    .zIndex(0)

                // Layer 1a：静止态高对比选中胶囊底片（位于文字下方；透镜激活时平滑淡出避免双层重影）
                staticSelectedPill(accent: accent, dark: dark)
                    .frame(width: itemWidth, height: pillHeight)
                    .offset(x: trackPadding + effectiveThumbX)
                    .opacity(isLensActive ? 0.0 : 1.0)
                    .zIndex(0.5)
                    .allowsHitTesting(false)

                // Layer 1b：仅在按下/拖拽/点击滑行期间挂载的纯净透明 Liquid Glass 悬浮折射透镜
                // 严格置于底轨上方、文字下方，只折射底轨边缘与背景，绝不对小字号文字施加模糊或泛白遮挡
                if isLensActive {
                    OmniInteractiveClearGlassLens(usesLiveGlass: usesLiveGlass, dark: dark, accent: accent)
                        .frame(width: itemWidth, height: pillHeight)
                        .scaleEffect(
                            x: isDraggingThumb ? 1.10 : (isGlidingThumb ? 1.12 : 1.07),
                            y: isDraggingThumb ? 1.38 : (isGlidingThumb ? 1.26 : 1.30)
                        )
                        .offset(x: trackPadding + effectiveThumbX)
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                        .zIndex(1)
                        .allowsHitTesting(false)
                }

                // Layer 2：顶层高对比 concrete sRGB 文字（永远位于玻璃透镜上方，保持 100% 锐利清晰与轻度光学放大）
                HStack(spacing: 0) {
                    ForEach(Array(options.enumerated()), id: \.offset) { idx, option in
                        let isActiveText = (highlightedIndex == idx)
                        let activeInk = dark
                            ? Color(.sRGB, red: 1.0, green: 1.0, blue: 1.0, opacity: 1.0)
                            : Color(.sRGB, red: 0.043, green: 0.059, blue: 0.090, opacity: 0.98)
                        let inactiveInk = dark
                            ? Color(.sRGB, red: 1.0, green: 1.0, blue: 1.0, opacity: 0.76)
                            : Color(.sRGB, red: 0.08, green: 0.10, blue: 0.14, opacity: 0.64)

                        Text(option.title)
                            .font(.system(size: compact ? 10.5 : 11, weight: isActiveText ? .semibold : .medium))
                            .foregroundStyle(isActiveText ? activeInk : inactiveInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.80)
                            .padding(.horizontal, compact ? 5 : 7)
                            .scaleEffect((isLensActive && isActiveText) ? 1.04 : 1.0)
                            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isActiveText)
                            .frame(width: itemWidth, height: geo.size.height)
                    }
                }
                .padding(.horizontal, trackPadding)
                .zIndex(2)
                .allowsHitTesting(false)
            }
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !isPressingTrack {
                            isPressingTrack = true
                        }
                        let travel = hypot(value.translation.width, value.translation.height)
                        if !isDraggingThumb && travel >= 4.0 {
                            isDraggingThumb = true
                            let startRelX = value.startLocation.x - trackPadding
                            let thumbStart = CGFloat(selectedIndex) * itemWidth
                            dragStartedOnThumb = (startRelX >= thumbStart && startRelX <= thumbStart + itemWidth)
                            dragStartOriginX = thumbStart
                            lastCrossedHapticIndex = selectedIndex
                        }

                        guard isDraggingThumb else { return }
                        let candidateX: CGFloat = dragStartedOnThumb
                            ? (dragStartOriginX + value.translation.width)
                            : (value.location.x - trackPadding - itemWidth * 0.5)
                        dragThumbX = candidateX

                        if let crossedIdx = OmniSegmentDragCalculator.resolvedIndex(
                            locationX: Double(candidateX + itemWidth * 0.5),
                            totalWidth: Double(innerWidth),
                            count: count
                        ), crossedIdx != lastCrossedHapticIndex {
                            lastCrossedHapticIndex = crossedIdx
                            #if canImport(AppKit)
                            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            #endif
                        }
                    }
                    .onEnded { value in
                        let travel = hypot(value.translation.width, value.translation.height)
                        let targetIdx: Int? = {
                            if travel < 4.0 {
                                return OmniSegmentDragCalculator.resolvedIndex(
                                    locationX: Double(value.location.x - trackPadding),
                                    totalWidth: Double(innerWidth),
                                    count: count
                                )
                            }
                            let finalCenterX = (dragThumbX ?? baseThumbX) + itemWidth * 0.5
                            return OmniSegmentDragCalculator.resolvedIndex(
                                locationX: Double(finalCenterX),
                                totalWidth: Double(innerWidth),
                                count: count
                            )
                        }()

                        if travel < 4.0, let targetIdx, targetIdx != selectedIndex {
                            isGlidingThumb = true
                            glideResetTask?.cancel()
                            glideResetTask = Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(240))
                                guard !Task.isCancelled else { return }
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                                    isGlidingThumb = false
                                }
                            }
                        } else {
                            isGlidingThumb = false
                        }

                        withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                            dragThumbX = nil
                            isPressingTrack = false
                            isDraggingThumb = false
                            dragStartedOnThumb = false
                            lastCrossedHapticIndex = nil
                            if let targetIdx, options.indices.contains(targetIdx), selection != options[targetIdx].value {
                                selection = options[targetIdx].value
                            }
                        }
                    }
            )
            .animation(.spring(response: 0.36, dampingFraction: 0.78), value: selectedIndex)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isPressingTrack)
            .animation(.spring(response: 0.24, dampingFraction: 0.76), value: isDraggingThumb)
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isGlidingThumb)
        }
        .frame(height: compact ? 26 : 30)
        .onDisappear {
            glideResetTask?.cancel()
            glideResetTask = nil
        }
    }

    private func staticSelectedPill(accent: Color, dark: Bool) -> some View {
        let fill: Color = dark ? Color.white.opacity(0.22) : Color.white.opacity(0.92)
        let stroke: Color = dark ? Color.white.opacity(0.40) : accent.opacity(0.24)
        let shadow: Color = Color.black.opacity(dark ? 0.24 : 0.10)
        return Capsule()
            .fill(fill)
            .overlay(
                Capsule()
                    .fill(accent.opacity(dark ? 0.26 : 0.08))
                    .allowsHitTesting(false)
            )
            .overlay(
                Capsule()
                    .strokeBorder(stroke, lineWidth: 0.85)
                    .allowsHitTesting(false)
            )
            .shadow(color: shadow, radius: 2.2, y: 1)
    }
}

// MARK: - 品牌主题化胶囊开关与复选框样式（遵循当前 OmniAccentTheme，不退回系统蓝）
public struct OmniSwitchToggleStyle: ToggleStyle {
    private let theme: OmniAccentTheme

    public init(theme: OmniAccentTheme = .cobalt) {
        self.theme = theme
    }

    public func makeBody(configuration: Configuration) -> some View {
        SwitchBody(configuration: configuration, theme: theme)
    }

    @MainActor
    private struct SwitchBody: View {
        let configuration: Configuration
        let theme: OmniAccentTheme
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.omniVisualTheme) private var visualTheme
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
        @Environment(\.omniPanelBackdropStyle) private var panelBackdropStyle
        @State private var dragTranslationX: CGFloat?

        var body: some View {
            let accent = OmniDesign.accent(for: theme, visualTheme: visualTheme, colorScheme: colorScheme)
            let contrast = OmniDesign.accentContrast(for: theme, visualTheme: visualTheme, colorScheme: colorScheme)
            let dark = (colorScheme == .dark)
            let usesLiveGlass = (panelBackdropStyle == .glass && !reduceTransparency)
            let baseOffset: CGFloat = configuration.isOn ? 7.5 : -7.5
            let activeOffset: CGFloat = {
                if let dragTranslationX {
                    return min(max(baseOffset + dragTranslationX, -7.5), 7.5)
                }
                return baseOffset
            }()
            let effectiveOn: Bool = dragTranslationX != nil ? (activeOffset >= 0) : configuration.isOn
            let thumbColor: Color = (visualTheme == .classic && theme == .mono && dark && effectiveOn)
                ? contrast
                : .white

            HStack(spacing: 10) {
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                        configuration.isOn.toggle()
                    }
                } label: {
                    HStack {
                        configuration.label
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                let isDraggingSwitch = (dragTranslationX != nil)
                ZStack {
                    Capsule()
                        .fill(
                            effectiveOn
                                ? accent
                                : Color.primary.opacity(dark ? 0.18 : 0.14)
                        )
                        .frame(width: 34, height: 19)
                    switchThumbView(
                        isDraggingSwitch: isDraggingSwitch,
                        usesLiveGlass: usesLiveGlass,
                        dark: dark,
                        accent: accent,
                        thumbColor: thumbColor
                    )
                    .offset(x: activeOffset)
                }
                .contentShape(Capsule())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            dragTranslationX = value.translation.width
                        }
                        .onEnded { value in
                            let next = OmniSegmentDragCalculator.resolvedToggleState(
                                current: configuration.isOn,
                                dragTranslationX: Double(value.translation.width)
                            )
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                                dragTranslationX = nil
                                configuration.isOn = next
                            }
                        }
                )
                .animation(.spring(response: 0.32, dampingFraction: 0.72), value: configuration.isOn)
                .animation(.spring(response: 0.22, dampingFraction: 0.76), value: dragTranslationX != nil)
            }
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1.0 : 0.45)
        }

        @ViewBuilder
        private func switchThumbView(
            isDraggingSwitch: Bool,
            usesLiveGlass: Bool,
            dark: Bool,
            accent: Color,
            thumbColor: Color
        ) -> some View {
            if isDraggingSwitch {
                OmniInteractiveClearGlassLens(usesLiveGlass: usesLiveGlass, dark: dark, accent: accent)
                    .frame(width: 24, height: 22)
            } else {
                Capsule()
                    .fill(thumbColor)
                    .frame(width: 15, height: 15)
                    .shadow(color: Color.black.opacity(0.22), radius: 1.5, y: 0.5)
            }
        }
    }
}

public struct OmniCheckboxToggleStyle: ToggleStyle {
    private let theme: OmniAccentTheme

    public init(theme: OmniAccentTheme = .cobalt) {
        self.theme = theme
    }

    public func makeBody(configuration: Configuration) -> some View {
        CheckboxBody(configuration: configuration, theme: theme)
    }

    @MainActor
    private struct CheckboxBody: View {
        let configuration: Configuration
        let theme: OmniAccentTheme
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.omniVisualTheme) private var visualTheme

        var body: some View {
            let accent = OmniDesign.accent(for: theme, visualTheme: visualTheme, colorScheme: colorScheme)
            let contrast = OmniDesign.accentContrast(for: theme, visualTheme: visualTheme, colorScheme: colorScheme)

            Button {
                configuration.isOn.toggle()
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .fill(
                            configuration.isOn
                                ? accent
                                : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05)
                        )
                        .frame(width: 16, height: 16)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .strokeBorder(
                                    configuration.isOn
                                        ? accent
                                        : Color.primary.opacity(colorScheme == .dark ? 0.28 : 0.22),
                                    lineWidth: 1
                                )
                        )
                    if configuration.isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(contrast)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(isEnabled ? 1.0 : 0.45)
        }
    }
}

// MARK: - CPU / 遥测实时折线微图
public struct OmniSparklineView: View {
    private let values: [Double]
    private let accentColor: Color

    public init(values: [Double], accentColor: Color) {
        self.values = values
        self.accentColor = accentColor
    }

    public var body: some View {
        GeometryReader { geo in
            let pts = values.isEmpty ? [0.0, 0.0] : (values.count == 1 ? [values[0], values[0]] : values)
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                Path { path in
                    for (idx, val) in pts.enumerated() {
                        let x = (CGFloat(idx) / CGFloat(pts.count - 1)) * w
                        let norm = max(0.0, min(1.0, val / 100.0))
                        let y = h - 2.0 - CGFloat(norm) * max(1.0, h - 4.0)
                        if idx == 0 {
                            path.move(to: CGPoint(x: x, y: h))
                            path.addLine(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                    path.addLine(to: CGPoint(x: w, y: h))
                    path.closeSubpath()
                }
                .fill(accentColor.opacity(0.16))

                Path { path in
                    for (idx, val) in pts.enumerated() {
                        let x = (CGFloat(idx) / CGFloat(pts.count - 1)) * w
                        let norm = max(0.0, min(1.0, val / 100.0))
                        let y = h - 2.0 - CGFloat(norm) * max(1.0, h - 4.0)
                        if idx == 0 {
                            path.move(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                }
                .stroke(accentColor, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

// MARK: - 冷杉高密度环形性能微仪表（CPU / 四色内存环）
public struct OmniRingGaugeView: View {
    @Environment(\.colorScheme) private var colorScheme
    private let progress: Double
    private let valueText: String
    private let label: String
    private let accentColor: Color
    private let size: CGFloat

    public init(
        progress: Double,
        valueText: String,
        label: String,
        accentColor: Color,
        size: CGFloat = 54
    ) {
        self.progress = max(0.0, min(1.0, progress))
        self.valueText = valueText
        self.label = label
        self.accentColor = accentColor
        self.size = size
    }

    public var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.10), lineWidth: 5.5)

            Circle()
                .trim(from: 0, to: CGFloat(progress))
                .stroke(accentColor, style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
                .rotationEffect(.degrees(-90))

            VStack(spacing: 0) {
                Text(valueText)
                    .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(label)
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
        }
        .frame(width: size, height: size)
    }
}

public struct OmniMemoryRingGaugeView: View {
    @Environment(\.colorScheme) private var colorScheme
    private let appFraction: Double
    private let wiredFraction: Double
    private let compressedFraction: Double
    private let usedPercentText: String
    private let label: String
    private let accentColor: Color
    private let size: CGFloat

    public init(
        appFraction: Double,
        wiredFraction: Double,
        compressedFraction: Double,
        usedPercentText: String,
        label: String,
        accentColor: Color,
        size: CGFloat = 54
    ) {
        let app = max(0.0, min(1.0, appFraction))
        let wired = max(0.0, min(1.0 - app, wiredFraction))
        let comp = max(0.0, min(1.0 - app - wired, compressedFraction))
        self.appFraction = app
        self.wiredFraction = wired
        self.compressedFraction = comp
        self.usedPercentText = usedPercentText
        self.label = label
        self.accentColor = accentColor
        self.size = size
    }

    public var body: some View {
        let wiredEnd = appFraction + wiredFraction
        let compEnd = wiredEnd + compressedFraction
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.10), lineWidth: 5.5)

            if appFraction > 0.002 {
                Circle()
                    .trim(from: 0, to: CGFloat(appFraction))
                    .stroke(accentColor, style: StrokeStyle(lineWidth: 5.5, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            if wiredFraction > 0.002 {
                Circle()
                    .trim(from: CGFloat(appFraction), to: CGFloat(wiredEnd))
                    .stroke(Color.cyan, style: StrokeStyle(lineWidth: 5.5, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            if compressedFraction > 0.002 {
                Circle()
                    .trim(from: CGFloat(wiredEnd), to: CGFloat(compEnd))
                    .stroke(Color.orange, style: StrokeStyle(lineWidth: 5.5, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }

            VStack(spacing: 0) {
                Text(usedPercentText)
                    .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(label)
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
        }
        .frame(width: size, height: size)
    }
}

private struct OmniHoverInteractiveModifier: ViewModifier {
    @Environment(\.omniPanelBackdropStyle) private var backdropStyle
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let cornerRadius: CGFloat
    let isCapsule: Bool
    @State private var isHovered = false

    func body(content: Content) -> some View {
        let hoverFill = Color.primary.opacity(isHovered ? 0.065 : 0.0)
        content
            .background {
                hoverBackground(hoverFill: hoverFill)
                    .allowsHitTesting(false)
            }
            .animation(.easeOut(duration: 0.14), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }

    @ViewBuilder
    private func hoverBackground(hoverFill: Color) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), backdropStyle == .glass, !reduceTransparency {
            if isHovered {
                if isCapsule {
                    Color.clear
                        .glassEffect(.regular.interactive(), in: Capsule())
                } else {
                    Color.clear
                        .glassEffect(
                            .regular.interactive(),
                            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        )
                }
            } else {
                Color.clear
            }
        } else if isCapsule {
            Capsule().fill(hoverFill)
        } else {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(hoverFill)
        }
        #else
        if isCapsule {
            Capsule().fill(hoverFill)
        } else {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(hoverFill)
        }
        #endif
    }
}

public extension View {
    func omniHoverInteractive(cornerRadius: CGFloat = 8, isCapsule: Bool = false) -> some View {
        modifier(OmniHoverInteractiveModifier(cornerRadius: cornerRadius, isCapsule: isCapsule))
    }
}
#endif
