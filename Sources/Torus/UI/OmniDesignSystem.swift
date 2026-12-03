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
                ? Color(red: 0.357, green: 0.616, blue: 0.976) // #5B9DF9
                : Color(red: 0.145, green: 0.388, blue: 0.922) // #2563EB
        case .amber:
            return dark
                ? Color(red: 0.910, green: 0.545, blue: 0.157) // #E88B28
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
}

// MARK: - 品牌环形徽记：对称 Duo 开口弧 + 强调色中心点
public struct OmniBrandMark: View {
    @Environment(\.colorScheme) private var colorScheme
    private let size: CGFloat
    private let isActive: Bool
    private let theme: OmniAccentTheme

    public init(size: CGFloat = 22, isActive: Bool = false, theme: OmniAccentTheme = .pine) {
        self.size = size
        self.isActive = isActive
        self.theme = theme
    }

    public var body: some View {
        let accent = OmniDesign.accent(for: theme, colorScheme: colorScheme)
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
    public init() {}
    public var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

// MARK: - Bento 内容层语义表面（遵循 HIG：内容层保持克制高可读，与顶部液态玻璃控制层分离）
public struct OmniGlassCard: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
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
        let baseFill: Color = {
            if colorScheme == .dark {
                return Color.white.opacity(reduceTransparency ? 0.12 : 0.09)
            }
            return Color.white.opacity(reduceTransparency ? 0.94 : 0.74)
        }()
        let borderGradient = LinearGradient(
            colors: emphasized
                ? [tint?.opacity(0.60) ?? Color.omniCyan.opacity(0.55), tint?.opacity(0.28) ?? Color.omniCyan.opacity(0.22)]
                : (colorScheme == .dark
                    ? [Color.white.opacity(0.18), Color.white.opacity(0.05)]
                    : [Color.white.opacity(0.75), Color.black.opacity(0.08)]),
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        let cardShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        return content
            .background {
                cardShape
                    .fill(baseFill)
                    .overlay {
                        if let tint {
                            cardShape.fill(tint.opacity(emphasized ? (colorScheme == .dark ? 0.16 : 0.12) : 0.045))
                        }
                    }
            }
            .clipShape(cardShape)
            .overlay {
                cardShape
                    .strokeBorder(borderGradient, lineWidth: emphasized ? 1.05 : 0.85)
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

    /// 遵循 HIG 在 macOS 26 将交互操作按钮渲染为原生 `.glass` / `.glassProminent`
    func omniGlassActionButton(prominent: Bool = false, tint: Color? = nil) -> some View {
        modifier(OmniGlassActionButtonModifier(prominent: prominent, tint: tint))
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

/// 联合相邻 Liquid Glass 控件以获得统一光学融合与合并 GPU 渲染批次
@MainActor
public struct OmniGlassControlGroup<Content: View>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private let spacing: CGFloat
    private let content: Content

    public init(spacing: CGFloat = 6, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !reduceTransparency {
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
    @Environment(\.colorScheme) private var colorScheme
    let shape: S
    let tint: Color?
    let interactive: Bool
    let fallbackFillOpacity: Double

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !reduceTransparency {
            let baseGlass: Glass = {
                var glass: Glass = .regular
                if let tint { glass = glass.tint(tint) }
                if interactive { glass = glass.interactive() }
                return glass
            }()
            content.glassEffect(baseGlass, in: shape)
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
            .background(
                shape.fill(tint ?? baseFill)
            )
            .overlay(
                shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
                    .allowsHitTesting(false)
            )
    }
}

private struct OmniGlassActionButtonModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let prominent: Bool
    let tint: Color?

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), !reduceTransparency {
            if prominent {
                if let tint {
                    content.buttonStyle(.glassProminent).tint(tint)
                } else {
                    content.buttonStyle(.glassProminent)
                }
            } else {
                // 隔离祖先视图 `.tint(brandAccent)`，防止次级按钮被染成实心品牌色而降低文字可读性
                content
                    .buttonStyle(OmniSecondaryGlassButtonStyle(accentTint: tint))
                    .tint(nil)
            }
        } else {
            fallbackButton(content: content)
        }
        #else
        fallbackButton(content: content)
        #endif
    }

    @ViewBuilder
    private func fallbackButton(content: Content) -> some View {
        if prominent {
            if let tint {
                content.buttonStyle(.borderedProminent).tint(tint)
            } else {
                content.buttonStyle(.borderedProminent)
            }
        } else {
            content
                .buttonStyle(OmniSecondaryGlassButtonStyle(accentTint: tint))
                .tint(nil)
        }
    }
}

private struct OmniSecondaryGlassButtonStyle: ButtonStyle {
    let accentTint: Color?

    func makeBody(configuration: Configuration) -> some View {
        SecondaryGlassBody(configuration: configuration, accentTint: accentTint)
    }

    private struct SecondaryGlassBody: View {
        let configuration: Configuration
        let accentTint: Color?
        @Environment(\.controlSize) private var controlSize
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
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
            let label = configuration.label
                .foregroundStyle(isEnabled ? Color.primary : Color.secondary)
                .padding(.horizontal, metrics.h)
                .padding(.vertical, metrics.v)
                .frame(minHeight: metrics.minH)
                .contentShape(Capsule())

            #if compiler(>=6.2)
            if #available(macOS 26.0, *), !reduceTransparency {
                let glass: Glass = {
                    var g: Glass = .regular
                    if let accentTint { g = g.tint(accentTint.opacity(0.20)) }
                    return g.interactive()
                }()
                label
                    .glassEffect(glass, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                Color.primary.opacity(
                                    colorScheme == .dark
                                        ? (isHovered ? 0.24 : 0.16)
                                        : (isHovered ? 0.18 : 0.12)
                                ),
                                lineWidth: 0.75
                            )
                            .allowsHitTesting(false)
                    )
                    .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
                    .opacity(isEnabled ? 1.0 : 0.55)
                    .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
                    .onHover { isHovered = $0 }
            } else {
                fallbackPill(label: label)
            }
            #else
            fallbackPill(label: label)
            #endif
        }

        private func fallbackPill<V: View>(label: V) -> some View {
            let fillColor: Color = colorScheme == .dark
                ? Color.white.opacity(configuration.isPressed ? 0.18 : (isHovered ? 0.15 : 0.11))
                : Color.white.opacity(configuration.isPressed ? 0.88 : (isHovered ? 0.98 : 0.94))
            return label
                .background(
                    Capsule()
                        .fill(fillColor)
                        .shadow(
                            color: Color.black.opacity(colorScheme == .dark ? 0.24 : 0.08),
                            radius: 2,
                            y: 1
                        )
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            Color.primary.opacity(colorScheme == .dark ? 0.18 : 0.14),
                            lineWidth: 0.8
                        )
                        .allowsHitTesting(false)
                )
                .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
                .opacity(isEnabled ? 1.0 : 0.55)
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
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = .popover
        nsView.blendingMode = .behindWindow
        nsView.state = .active
    }
}

#if compiler(>=6.2)
@available(macOS 26.0, *)
private struct OmniNativeLiquidGlassBackdrop: NSViewRepresentable {
    let cornerRadius: CGFloat
    let style: NSGlassEffectView.Style
    let tintColor: NSColor?

    init(
        cornerRadius: CGFloat = OmniDesign.panelCornerRadius,
        style: NSGlassEffectView.Style = .regular,
        tintColor: NSColor? = nil
    ) {
        self.cornerRadius = cornerRadius
        self.style = style
        self.tintColor = tintColor
    }

    func makeNSView(context: Context) -> NSGlassEffectView {
        let view = NSGlassEffectView()
        view.style = style
        view.cornerRadius = cornerRadius
        view.tintColor = tintColor
        view.autoresizingMask = [.width, .height]
        return view
    }

    func updateNSView(_ nsView: NSGlassEffectView, context: Context) {
        if nsView.style != style {
            nsView.style = style
        }
        if abs(nsView.cornerRadius - cornerRadius) > 0.5 {
            nsView.cornerRadius = cornerRadius
        }
        if nsView.tintColor != tintColor {
            nsView.tintColor = tintColor
        }
    }
}
#endif
#endif

/// Bento Cockpit 纯净背板：macOS 26 启用原生 NSGlassEffectView 液态玻璃折射，兼容纯色高对比与无障碍降透明模式
public struct OmniPanelBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private let cornerRadius: CGFloat
    private let theme: OmniAccentTheme
    private let backdropStyle: OmniPanelBackdropStyle
    private let shape: RoundedRectangle

    public init(
        cornerRadius: CGFloat = OmniDesign.panelCornerRadius,
        theme: OmniAccentTheme = .pine,
        backdropStyle: OmniPanelBackdropStyle = .glass
    ) {
        self.cornerRadius = cornerRadius
        self.theme = theme
        self.backdropStyle = backdropStyle
        self.shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    public var body: some View {
        let solidColor: Color = colorScheme == .dark
            ? Color(red: 0.082, green: 0.090, blue: 0.110) // #15171C 深石墨
            : Color(red: 0.969, green: 0.973, blue: 0.980) // #F7F8FA 暖陶瓷白
        let legacyGlassOverlay: Color = colorScheme == .dark
            ? Color(red: 0.082, green: 0.090, blue: 0.110).opacity(0.72)
            : Color(red: 0.969, green: 0.973, blue: 0.980).opacity(0.76)
        let accent = OmniDesign.accent(for: theme, colorScheme: colorScheme)
        let useSolid = (backdropStyle == .solid || reduceTransparency)

        ZStack {
            if useSolid {
                shape.fill(solidColor)
            } else {
                #if canImport(AppKit) && compiler(>=6.2)
                if #available(macOS 26.0, *) {
                    OmniNativeLiquidGlassBackdrop(cornerRadius: cornerRadius, style: .regular)
                    shape.fill(
                        colorScheme == .dark
                            ? Color.black.opacity(0.18)
                            : Color.white.opacity(0.22)
                    )
                } else {
                    OmniVisualEffectBackdrop()
                    shape.fill(legacyGlassOverlay)
                }
                #elseif canImport(AppKit)
                OmniVisualEffectBackdrop()
                shape.fill(legacyGlassOverlay)
                #else
                shape.fill(legacyGlassOverlay)
                #endif
            }

            RadialGradient(
                colors: [
                    accent.opacity(useSolid ? (colorScheme == .dark ? 0.08 : 0.05) : (colorScheme == .dark ? 0.065 : 0.04)),
                    Color.clear
                ],
                center: .top,
                startRadius: 0,
                endRadius: 340
            )
        }
        .clipShape(shape)
        .allowsHitTesting(false)
    }
}

/// 独立设置与引导窗口底布：保持柔和均匀的中性表面以衬托浮岛式 Liquid Glass 侧边栏
public struct OmniSettingsWindowCanvas: View {
    @Environment(\.colorScheme) private var colorScheme
    private let theme: OmniAccentTheme

    public init(theme: OmniAccentTheme = .pine) {
        self.theme = theme
    }

    public var body: some View {
        let baseColor: Color = colorScheme == .dark
            ? Color(red: 0.090, green: 0.098, blue: 0.118)
            : Color(red: 0.945, green: 0.953, blue: 0.965)
        let accent = OmniDesign.accent(for: theme, colorScheme: colorScheme)
        ZStack {
            baseColor
            RadialGradient(
                colors: [accent.opacity(colorScheme == .dark ? 0.075 : 0.045), Color.clear],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 560
            )
        }
        .allowsHitTesting(false)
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
        GeometryReader { geo in
            let width = max(16.0, geo.size.width)
            let thumbW: CGFloat = 11.0
            let trackW = max(1.0, width - thumbW)
            let span = max(0.0001, range.upperBound - range.lowerBound)
            let fraction = max(0.0, min(1.0, (value - range.lowerBound) / span))
            let thumbX = fraction * trackW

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
                .padding(.horizontal, thumbW / 2.0)

                // 背景轨
                Capsule()
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.12))
                    .frame(height: 4)

                // 已填轨
                Capsule()
                    .fill(accentColor)
                    .frame(width: max(4.0, thumbX + thumbW / 2.0), height: 4)

                // 工业矩形圆角推子
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white : Color.white)
                    .frame(width: thumbW, height: 15)
                    .overlay(
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .strokeBorder(accentColor, lineWidth: 1.8)
                    )
                    .shadow(color: Color.black.opacity(0.28), radius: 2, y: 1)
                    .offset(x: thumbX)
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
                        let raw = (drag.location.x - thumbW / 2.0) / trackW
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
        let rimGradient: LinearGradient = usesLiquidChrome
            ? LinearGradient(
                colors: [
                    Color.white.opacity(colorScheme == .dark ? 0.22 : 0.65),
                    Color.white.opacity(colorScheme == .dark ? 0.04 : 0.14)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            : OmniDesign.brandStroke

        return content.overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(rimGradient, lineWidth: usesLiquidChrome ? 0.75 : 1.0)
                .allowsHitTesting(false)
        )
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

// MARK: - 品牌主题化分段选择器（遵循 Apple HIG：内容层卡片内使用锐利高对比浮起胶囊，杜绝毛玻璃层遮挡选中文字）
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
    @Namespace private var selectionNamespace
    @Binding private var selection: SelectionValue
    private let options: [Option]
    private let theme: OmniAccentTheme

    public init(
        selection: Binding<SelectionValue>,
        options: [Option],
        theme: OmniAccentTheme
    ) {
        self._selection = selection
        self.options = options
        self.theme = theme
    }

    public var body: some View {
        let accent = OmniDesign.accent(for: theme, colorScheme: colorScheme)
        let pillFill: Color = colorScheme == .dark ? Color.white.opacity(0.19) : .white
        let pillStroke: Color = accent.opacity(colorScheme == .dark ? 0.45 : 0.34)
        let pillShadow: Color = Color.black.opacity(colorScheme == .dark ? 0.28 : 0.12)

        HStack(spacing: 3) {
            ForEach(options) { option in
                let isSelected = (selection == option.value)
                Button {
                    selection = option.value
                } label: {
                    Text(option.title)
                        .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .frame(maxWidth: .infinity)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(pillFill)
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(pillStroke, lineWidth: 0.9)
                                    )
                                    .shadow(color: pillShadow, radius: 2.5, y: 1)
                                    .matchedGeometryEffect(id: "omniSegmentActive", in: selectionNamespace)
                            }
                        }
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            Capsule()
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.065))
        )
        .overlay(
            Capsule()
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.085), lineWidth: 0.8)
                .allowsHitTesting(false)
        )
        .animation(.smooth(duration: 0.22), value: selection)
    }
}

// MARK: - 品牌主题化胶囊开关与复选框样式（遵循当前 OmniAccentTheme，不退回系统蓝）
public struct OmniSwitchToggleStyle: ToggleStyle {
    private let theme: OmniAccentTheme

    public init(theme: OmniAccentTheme = .pine) {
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

        var body: some View {
            let accent = OmniDesign.accent(for: theme, colorScheme: colorScheme)
            let contrast = OmniDesign.accentContrast(for: theme, colorScheme: colorScheme)
            let thumbColor: Color = (theme == .mono && colorScheme == .dark && configuration.isOn)
                ? contrast
                : .white

            Button {
                configuration.isOn.toggle()
            } label: {
                HStack(spacing: 10) {
                    configuration.label
                    Spacer(minLength: 6)
                    ZStack {
                        Capsule()
                            .fill(
                                configuration.isOn
                                    ? accent
                                    : Color.primary.opacity(colorScheme == .dark ? 0.18 : 0.14)
                            )
                            .frame(width: 34, height: 19)
                        Circle()
                            .fill(thumbColor)
                            .frame(width: 15, height: 15)
                            .shadow(color: Color.black.opacity(0.22), radius: 1.5, y: 0.5)
                            .offset(x: configuration.isOn ? 7.5 : -7.5)
                    }
                    .animation(.easeOut(duration: 0.14), value: configuration.isOn)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(isEnabled ? 1.0 : 0.45)
        }
    }
}

public struct OmniCheckboxToggleStyle: ToggleStyle {
    private let theme: OmniAccentTheme

    public init(theme: OmniAccentTheme = .pine) {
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

        var body: some View {
            let accent = OmniDesign.accent(for: theme, colorScheme: colorScheme)
            let contrast = OmniDesign.accentContrast(for: theme, colorScheme: colorScheme)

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
#endif
