import Foundation

/// 控制台与设置窗的品牌强调色方案（航电冷蓝默认，全套兼容浅色与深色模式）
public enum OmniAccentTheme: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case cobalt
    case pine
    case teal
    case mono
    case amber

    public var id: String { rawValue }
}

/// 全应用氛围视觉主题（8 套：兼顾通透明亮浅色模式与沉浸深色模式，同步生效控制台/浮窗/设置/引导/更新弹窗）
public enum OmniVisualTheme: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case classic
    case intelligence
    case neon
    case nightSky
    case aurora
    case synthwave
    case ember
    case abyss

    public var id: String { rawValue }
}

/// 蓝牙音箱/耳机活跃时的底部音量指示配色模式
public enum OmniBluetoothVolumeTintMode: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case systemBlue
    case accentTheme
    case monochrome

    public var id: String { rawValue }
}

/// 蓝牙音频接管中心图标样式偏好
public enum OmniBluetoothTakeoverGlyph: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case auto
    case bluetooth
    case inEar
    case overEar
    case speaker

    public var id: String { rawValue }
}

/// 控制台主面板背景材质（半透明玻璃 / 高对比纯色）
public enum OmniPanelBackdropStyle: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case glass
    case solid

    public var id: String { rawValue }
}

/// 状态面板打开入场动画（自动遵循系统「减弱动态效果」无障碍设置）
public enum OmniPanelOpenAnimation: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case fade
    case drop
    case slide
    case quick
    case none

    public var id: String { rawValue }
}

/// Liquid Glass 液态玻璃通透度档位（供界面与测试语义判定）
public enum OmniLiquidGlassTier: String, Sendable, Equatable {
    case solid
    case frosted
    case balanced
    case crystal
}

/// 悬浮液态玻璃面板外观策略：
/// 在启用 Liquid Glass 且未开启系统「减少透明度」时，统一采用深色烟熏玻璃与纯白高对比文字，
/// 确保无论背后桌面壁纸或底层应用窗口偏亮或偏暗，文字与控件始终清晰可读；
/// 切换至「纯色高对比」或开启「减少透明度」时立即恢复跟随系统浅色/深色外观。
public enum OmniPanelAppearancePolicy: Sendable {
    public static func usesSmokedDarkGlass(
        backdropStyle: OmniPanelBackdropStyle,
        reduceTransparency: Bool
    ) -> Bool {
        backdropStyle == .glass && !reduceTransparency
    }
}

/// Liquid Glass 连续光学参数解析器（0.0...0.70 通透强度 -> macOS 26 原生质感、底色与卡片透明度）
public struct OmniLiquidGlassProfile: Sendable, Equatable {
    /// 与 macOS 官方桌面 Liquid Glass 小组件对齐的最大清晰度上限（禁止进入 raw `.clear` 穿透模式）
    public static let maxGlassTransparency: Double = 0.70
    /// 默认均衡通透度
    public static let defaultGlassTransparency: Double = 0.65

    public let effectiveIntensity: Double
    public let tier: OmniLiquidGlassTier
    public let usesNativeGlass: Bool
    public let prefersClearGlassStyle: Bool
    public let atmosphereBaseOpacity: Double
    public let atmosphereGlowOpacity: Double
    public let nativeTintAlphaMultiplier: Double
    public let cardFillOpacityLightClassic: Double
    public let cardFillOpacityLightThemed: Double
    public let cardFillOpacityDarkClassic: Double
    public let cardFillOpacityDarkThemed: Double
    public let specularHighlightOpacity: Double
    public let darkSmokedGlassTintAlpha: Double
    public let darkSmokedScrimOpacity: Double
    public let darkClassicCardScrimOpacity: Double
    public let frostedOverlayOpacity: Double

    public static func resolve(
        backdropStyle: OmniPanelBackdropStyle,
        intensity: Double,
        isClassicTheme: Bool,
        reduceTransparency: Bool
    ) -> OmniLiquidGlassProfile {
        let clamped = max(
            0.0,
            min(Self.maxGlassTransparency, intensity.isFinite ? intensity : Self.defaultGlassTransparency)
        )
        let effective = (backdropStyle == .solid || reduceTransparency) ? 0.0 : clamped
        let usesNativeGlass = effective > 0.005
        // 严格锁定在单层原生 Glass.regular 清晰度上限内，永不切换至会穿透背景锯齿与文字的 raw .clear 模式
        let prefersClearGlassStyle = false
        let normalized = usesNativeGlass ? min(1.0, effective / Self.maxGlassTransparency) : 0.0

        let tier: OmniLiquidGlassTier = {
            if effective <= 0.005 { return .solid }
            if effective <= 0.35 { return .frosted }
            if effective <= 0.66 { return .balanced }
            return .crystal
        }()

        let atmosphereBaseOpacity: Double = {
            if !usesNativeGlass { return 1.0 }
            if isClassicTheme {
                // Classic 模式下大幅降低背板遮罩不透明度，保留 macOS 26 原生 Glass.regular 的清澈物理折射
                return max(0.0, 0.14 * (1.0 - normalized))
            }
            return max(0.06, 0.42 - normalized * 0.34)
        }()
        let atmosphereGlowOpacity = 1.0 - normalized * 0.18
        let nativeTintAlphaMultiplier = 0.45 + normalized * 0.65

        let cardFillOpacityLightClassic = 0.54 - normalized * 0.32
        let cardFillOpacityLightThemed = 0.50 - normalized * 0.30
        let cardFillOpacityDarkClassic = 0.14 - normalized * 0.04
        let cardFillOpacityDarkThemed = 0.38 - normalized * 0.22
        let specularHighlightOpacity = usesNativeGlass ? (0.14 + normalized * 0.14) : 0.0
        let darkSmokedGlassTintAlpha = usesNativeGlass ? max(0.0, 0.14 - normalized * 0.08) : 0.0
        // 全区间零黑纱：仅通过等亮度中性 .ultraThinMaterial 柔雾垫层调节通透感，明暗度始终恒定
        let darkSmokedScrimOpacity: Double = 0.0
        let darkClassicCardScrimOpacity: Double = usesNativeGlass ? 0.12 : 0.0
        // 在 70% 上限时仍保留 0.22 基准柔雾柔化壁纸树叶与底层文字，向左拖动平滑递增至 0.78
        let frostedOverlayOpacity: Double = usesNativeGlass
            ? (0.22 + pow(max(0.0, 1.0 - normalized), 1.15) * 0.56)
            : 0.0

        return OmniLiquidGlassProfile(
            effectiveIntensity: effective,
            tier: tier,
            usesNativeGlass: usesNativeGlass,
            prefersClearGlassStyle: prefersClearGlassStyle,
            atmosphereBaseOpacity: atmosphereBaseOpacity,
            atmosphereGlowOpacity: atmosphereGlowOpacity,
            nativeTintAlphaMultiplier: nativeTintAlphaMultiplier,
            cardFillOpacityLightClassic: cardFillOpacityLightClassic,
            cardFillOpacityLightThemed: cardFillOpacityLightThemed,
            cardFillOpacityDarkClassic: cardFillOpacityDarkClassic,
            cardFillOpacityDarkThemed: cardFillOpacityDarkThemed,
            specularHighlightOpacity: specularHighlightOpacity,
            darkSmokedGlassTintAlpha: darkSmokedGlassTintAlpha,
            darkSmokedScrimOpacity: darkSmokedScrimOpacity,
            darkClassicCardScrimOpacity: darkClassicCardScrimOpacity,
            frostedOverlayOpacity: frostedOverlayOpacity
        )
    }
}

/// 菜单栏多胶囊微件类型（自左向右紧密合体排版于同一 NSStatusItem 内）
public enum OmniMenuBarCapsuleKind: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case clipboard
    case focusMic
    case vitals
    case cpu
    case gpu
    case memory
    case network
    case temperature
    case fps
    case disk
    case power
    case plugin
    case nowPlaying
    case workBreak
    case primary

    public var id: String { rawValue }

    /// 除核心主图标外的所有可选扩展功能胶囊（均默认关闭，按需开启）
    public static var optionalKinds: [OmniMenuBarCapsuleKind] {
        [.clipboard, .cpu, .gpu, .memory, .network, .temperature, .fps, .disk, .power, .nowPlaying, .workBreak, .focusMic, .vitals, .plugin]
    }

    /// 菜单栏默认排列顺序（主图标默认居最右，支持自由拖拽或按钮重新排序）
    public static let defaultDisplayOrder: [OmniMenuBarCapsuleKind] = [
        .clipboard, .cpu, .gpu, .memory, .network, .temperature, .fps, .disk, .power,
        .focusMic, .vitals, .nowPlaying, .workBreak, .plugin, .primary
    ]

    /// 默认开启「悬停展开预览面板」的图标集合（默认全部胶囊与主图标开启，支持按胶囊逐一或一键关闭）
    public static let defaultHoverEnabledCapsules: Set<OmniMenuBarCapsuleKind> = Set(OmniMenuBarCapsuleKind.allCases)

    /// 设置页「全部图标悬停预览独立开关」排序列表（主图标置顶，其后为全部可选扩展胶囊）
    public static var allOrderedForSettings: [OmniMenuBarCapsuleKind] {
        [.primary] + optionalKinds
    }

    /// 是否采用上下双行功能标识 + 实时数值渲染风格
    public var isLabeledMetric: Bool {
        switch self {
        case .cpu, .gpu, .memory, .network, .temperature, .fps, .disk, .power, .plugin:
            return true
        case .clipboard, .focusMic, .vitals, .nowPlaying, .workBreak, .primary:
            return false
        }
    }
}

/// 菜单栏多胶囊悬停预览与切换延时决策器（纯函数逻辑，便于完整单测）
public enum OmniHoverPreviewPolicy {
    public static let initialOpenDelayMilliseconds: Int = 500
    public static let initialOpenDelayNanoseconds: UInt64 = UInt64(initialOpenDelayMilliseconds) * 1_000_000
    public static let switchCapsuleDelayMilliseconds: Int = 220
    public static let switchCapsuleDelayNanoseconds: UInt64 = UInt64(switchCapsuleDelayMilliseconds) * 1_000_000
    public static let minOpenDelayMilliseconds: Int = 200
    public static let maxOpenDelayMilliseconds: Int = 1000
    public static let openDelayPresetMilliseconds: [Int] = [300, 500, 750, 1000]
    /// 默认不因鼠标移出窗口而自动收起面板，避免点击下钻改变窗口尺寸后误关闭
    public static let defaultAutoDismissesOnMouseLeave: Bool = false
    /// 悬停刚刚展开后的短暂点击宽限期（秒）：防止悬停刚弹窗的瞬间被用户紧随其后的单击立刻关掉
    public static let recentlyOpenedClickGraceSeconds: TimeInterval = 0.25
    /// 指针连续落在受保护悬停热区之外的采样次数阈值（配合 160ms 周期 ≈ 320ms 防抖自动收起）
    public static let outsideDismissTickThreshold: Int = 2

    /// 将首次悬停触发延时钳制到安全范围（200~1000ms）
    public static func clampedOpenDelayMilliseconds(_ milliseconds: Int) -> Int {
        max(minOpenDelayMilliseconds, min(maxOpenDelayMilliseconds, milliseconds))
    }

    /// 判断指定图标/胶囊当前是否启用鼠标悬停预览
    public static func isHoverEnabled(
        for kind: OmniMenuBarCapsuleKind,
        enabledCapsules: Set<OmniMenuBarCapsuleKind>
    ) -> Bool {
        enabledCapsules.contains(kind)
    }

    /// 生成开关变更后的悬停启用集合
    public static func updatedCapsules(
        _ current: Set<OmniMenuBarCapsuleKind>,
        setting kind: OmniMenuBarCapsuleKind,
        enabled: Bool
    ) -> Set<OmniMenuBarCapsuleKind> {
        var next = current
        if enabled {
            next.insert(kind)
        } else {
            next.remove(kind)
        }
        return next
    }

    /// 计算悬停预览触发延时：已在预览态切换相邻胶囊时响应更快（且不超过首开延时上限）
    public static func switchDelayNanoseconds(
        currentPreview: OmniMenuBarCapsuleKind?,
        initialOpenDelayMs: Int = initialOpenDelayMilliseconds
    ) -> UInt64 {
        let clampedInitialNs = UInt64(clampedOpenDelayMilliseconds(initialOpenDelayMs)) * 1_000_000
        if currentPreview == nil {
            return clampedInitialNs
        }
        return min(switchCapsuleDelayNanoseconds, clampedInitialNs)
    }

    /// 判断在「悬停展开态」下再次单击同一菜单栏胶囊时，是先锁定为固定面板还是直接收起
    public static func shouldPinInsteadOfDismissOnIconClick(
        autoDismissesOnMouseLeave: Bool,
        elapsedSinceHoverOpen: TimeInterval?
    ) -> Bool {
        if autoDismissesOnMouseLeave {
            return true
        }
        if let elapsed = elapsedSinceHoverOpen, elapsed >= 0, elapsed < recentlyOpenedClickGraceSeconds {
            return true
        }
        return false
    }

    /// 计算悬停离场防抖计数：仍在热区或受保护交互态时立即归零，否则累加离场采样
    public static func nextOutsideTickCount(
        current: Int,
        isPointerInsideOrProtected: Bool
    ) -> Int {
        isPointerInsideOrProtected ? 0 : (max(0, current) + 1)
    }

    /// 是否达到自动收起悬停预览面板的条件
    public static func shouldDismissHoverPreview(outsideTicks: Int) -> Bool {
        outsideTicks >= outsideDismissTickThreshold
    }
}

/// 多胶囊菜单栏一键场景预设
public enum OmniCapsulePreset: String, CaseIterable, Identifiable, Sendable {
    case minimal
    case developer
    case allInOne

    public var id: String { rawValue }

    public var enabledOptionalCapsules: Set<OmniMenuBarCapsuleKind> {
        switch self {
        case .minimal:
            return []
        case .developer:
            return [.cpu, .memory, .network, .temperature]
        case .allInOne:
            return [.cpu, .gpu, .memory, .network, .temperature, .fps, .disk, .power]
        }
    }
}

/// 刘海屏菜单栏宽度占用风险等级
public enum OmniMenuBarWidthRisk: String, Sendable, Equatable, Hashable {
    case safe
    case caution
    case high
}

/// 菜单栏主图标视觉原型样式
public enum OmniPrimaryIconStyle: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    /// 棱镜双轨胶囊（默认原创样式：紧凑微胶囊内含左侧语义棱镜核 + 右侧上下双轨进度条）
    case prismCapsule
    /// 双弧环枢（原创对称样式：左右对称双半弧 + 中心极简枢轴状态点，无 Wi-Fi 扇形与底点）
    case splitTorus
    /// 经典三合一微环（保留可选：外环 + 中心槽 + 底部音量点/弧）
    case classicRing

    public var id: String { rawValue }
}

/// 菜单栏多胶囊间距预设（彻底消除多个系统 NSStatusItem 间的强制宽空白）
public enum OmniCapsuleSpacingPreset: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case ultraCompact
    case compact
    case comfortable

    public var id: String { rawValue }

    public var gapPt: Double {
        switch self {
        case .ultraCompact: return 0.5
        case .compact: return 1.0
        case .comfortable: return 3.0
        }
    }

    public var horizontalInsetPt: Double {
        switch self {
        case .ultraCompact: return 0.0
        case .compact: return 0.0
        case .comfortable: return 1.0
        }
    }
}

/// 单个胶囊在合体菜单栏条中的局部绘制与点击命中矩形
public struct OmniCapsuleSlotRect: Sendable, Equatable, Hashable {
    public let kind: OmniMenuBarCapsuleKind
    public let frame: CGRect

    public init(kind: OmniMenuBarCapsuleKind, frame: CGRect) {
        self.kind = kind
        self.frame = frame
    }
}

/// 单 NSStatusItem 多胶囊合体横条几何排版器（纯值逻辑，可独立单测）
public struct OmniStatusBarStripLayout: Sendable, Equatable {
    public let slots: [OmniCapsuleSlotRect]
    public let totalWidth: CGFloat
    public let barHeight: CGFloat

    public init(slots: [OmniCapsuleSlotRect], totalWidth: CGFloat, barHeight: CGFloat) {
        self.slots = slots
        self.totalWidth = totalWidth
        self.barHeight = barHeight
    }

    public static func slotWidth(
        for kind: OmniMenuBarCapsuleKind,
        iconSizePt: CGFloat,
        clipboardTrailingTextWidthPt: CGFloat = 0.0,
        primaryIconStyle: OmniPrimaryIconStyle = .classicRing,
        nowPlayingHasMetadata: Bool = true
    ) -> CGFloat {
        let clampedIcon = max(16.0, min(26.0, iconSizePt))
        let extraClipWidth = max(0.0, min(110.0, clipboardTrailingTextWidthPt))
        switch kind {
        case .clipboard:
            return max(14.0, (clampedIcon * 0.80).rounded()) + extraClipWidth
        case .network:
            return max(30.0, (clampedIcon * 1.35).rounded())
        case .plugin:
            return max(26.0, (clampedIcon * 1.20).rounded())
        case .nowPlaying:
            return nowPlayingHasMetadata
                ? max(48.0, (clampedIcon * 2.20).rounded())
                : max(16.0, (clampedIcon * 0.84).rounded())
        case .cpu, .gpu, .memory, .temperature, .fps, .disk, .power:
            return max(23.0, (clampedIcon * 1.06).rounded())
        case .workBreak:
            return max(20.0, (clampedIcon * 0.98).rounded())
        case .primary, .focusMic, .vitals:
            return max(15.0, (clampedIcon * 0.92).rounded())
        }
    }

    /// 根据合体状态条实测总宽判断在 14"/16" 刘海屏上的遮挡风险
    public static func notchOverlapRisk(totalWidthPt: CGFloat) -> OmniMenuBarWidthRisk {
        if totalWidthPt > 220.0 {
            return .high
        }
        if totalWidthPt > 160.0 {
            return .caution
        }
        return .safe
    }

    public static func compute(
        activeCapsules: [OmniMenuBarCapsuleKind],
        iconSizePt: CGFloat,
        barHeight: CGFloat = 22.0,
        spacing: OmniCapsuleSpacingPreset = .compact,
        clipboardTrailingTextWidthPt: CGFloat = 0.0,
        primaryIconStyle: OmniPrimaryIconStyle = .classicRing,
        nowPlayingHasMetadata: Bool = true
    ) -> OmniStatusBarStripLayout {
        let capsules = activeCapsules.isEmpty ? [.primary] : activeCapsules
        let clampedIcon = max(16.0, min(26.0, iconSizePt))
        let height = max(clampedIcon, barHeight)
        let inset = CGFloat(spacing.horizontalInsetPt)
        let gap = CGFloat(spacing.gapPt)

        var x = inset
        let y = ((height - clampedIcon) / 2.0).rounded(.toNearestOrEven)
        var slots: [OmniCapsuleSlotRect] = []
        slots.reserveCapacity(capsules.count)

        for (index, kind) in capsules.enumerated() {
            let width = slotWidth(
                for: kind,
                iconSizePt: clampedIcon,
                clipboardTrailingTextWidthPt: clipboardTrailingTextWidthPt,
                primaryIconStyle: primaryIconStyle,
                nowPlayingHasMetadata: nowPlayingHasMetadata
            )
            let rect = CGRect(x: x, y: y, width: width, height: clampedIcon)
            slots.append(OmniCapsuleSlotRect(kind: kind, frame: rect))
            x += width
            if index + 1 < capsules.count {
                x += gap
            }
        }
        let totalWidth = max(16.0, x + inset)
        return OmniStatusBarStripLayout(slots: slots, totalWidth: totalWidth, barHeight: height)
    }

    public func slot(for kind: OmniMenuBarCapsuleKind) -> OmniCapsuleSlotRect? {
        slots.first { $0.kind == kind }
    }

    /// 按 X 坐标匹配所属胶囊（落入胶囊间距缝隙时自动就近归属）
    public func hitTest(pointX: CGFloat) -> OmniMenuBarCapsuleKind? {
        guard !slots.isEmpty else { return nil }
        if let exact = slots.first(where: { pointX >= $0.frame.minX && pointX <= $0.frame.maxX }) {
            return exact.kind
        }
        return slots.min(by: { abs(pointX - $0.frame.midX) < abs(pointX - $1.frame.midX) })?.kind
    }
}

/// 菜单栏胶囊全序归一化与排序编辑器（纯函数，支持自由拖拽、左右换位与旧配置补齐）
public enum OmniMenuBarCapsuleOrder: Sendable {
    public static func normalized(_ order: [OmniMenuBarCapsuleKind]) -> [OmniMenuBarCapsuleKind] {
        var seen = Set<OmniMenuBarCapsuleKind>()
        var result: [OmniMenuBarCapsuleKind] = []
        result.reserveCapacity(OmniMenuBarCapsuleKind.defaultDisplayOrder.count)
        for kind in order where seen.insert(kind).inserted {
            result.append(kind)
        }
        for fallback in OmniMenuBarCapsuleKind.defaultDisplayOrder where seen.insert(fallback).inserted {
            result.append(fallback)
        }
        return result
    }

    public static func normalized(rawValues: [String]) -> [OmniMenuBarCapsuleKind] {
        normalized(rawValues.compactMap { OmniMenuBarCapsuleKind(rawValue: $0) })
    }

    /// 在全序中将指定胶囊移动 offset 步
    public static func moving(
        _ order: [OmniMenuBarCapsuleKind],
        kind: OmniMenuBarCapsuleKind,
        offset: Int
    ) -> [OmniMenuBarCapsuleKind] {
        var list = normalized(order)
        guard offset != 0, let idx = list.firstIndex(of: kind) else { return list }
        let target = max(0, min(list.count - 1, idx + offset))
        guard target != idx else { return list }
        let item = list.remove(at: idx)
        list.insert(item, at: target)
        return list
    }

    /// 在当前已启用胶囊序列中将 kind 向左(-1)/向右(+1)相邻换位，确保每次点击都立即改变可见顺序
    public static func movingActive(
        _ order: [OmniMenuBarCapsuleKind],
        activeKinds: [OmniMenuBarCapsuleKind],
        kind: OmniMenuBarCapsuleKind,
        delta: Int
    ) -> [OmniMenuBarCapsuleKind] {
        let base = normalized(order)
        guard delta != 0 else { return base }
        let orderedActive = activeKinds.filter { base.contains($0) }
        guard let activeIdx = orderedActive.firstIndex(of: kind) else {
            return moving(base, kind: kind, offset: delta)
        }
        let targetActiveIdx = max(0, min(orderedActive.count - 1, activeIdx + delta))
        guard targetActiveIdx != activeIdx else { return base }
        let targetKind = orderedActive[targetActiveIdx]
        return moving(base, from: kind, to: targetKind)
    }

    /// 将 sourceKind 移动并插入到 targetKind 的当前位置
    public static func moving(
        _ order: [OmniMenuBarCapsuleKind],
        from sourceKind: OmniMenuBarCapsuleKind,
        to targetKind: OmniMenuBarCapsuleKind
    ) -> [OmniMenuBarCapsuleKind] {
        var list = normalized(order)
        guard sourceKind != targetKind,
              let fromIdx = list.firstIndex(of: sourceKind),
              let toIdx = list.firstIndex(of: targetKind) else {
            return list
        }
        let moved = list.remove(at: fromIdx)
        list.insert(moved, at: toIdx)
        return list
    }

    /// 将重新排序后的「已启用胶囊子序列」回填合并到完整全序中（未启用胶囊保持原有相对位置）
    public static func applyingActiveOrder(
        _ fullOrder: [OmniMenuBarCapsuleKind],
        activeOrder: [OmniMenuBarCapsuleKind]
    ) -> [OmniMenuBarCapsuleKind] {
        let base = normalized(fullOrder)
        let activeSet = Set(activeOrder)
        var dedupedActive: [OmniMenuBarCapsuleKind] = []
        var seenActive = Set<OmniMenuBarCapsuleKind>()
        for kind in activeOrder where base.contains(kind) && seenActive.insert(kind).inserted {
            dedupedActive.append(kind)
        }
        guard !dedupedActive.isEmpty else { return base }

        var result: [OmniMenuBarCapsuleKind] = []
        result.reserveCapacity(base.count)
        var activeCursor = 0
        for kind in base {
            if activeSet.contains(kind) {
                if activeCursor < dedupedActive.count {
                    result.append(dedupedActive[activeCursor])
                    activeCursor += 1
                }
            } else {
                result.append(kind)
            }
        }
        while activeCursor < dedupedActive.count {
            result.append(dedupedActive[activeCursor])
            activeCursor += 1
        }
        return normalized(result)
    }
}

/// 屏幕坐标系下的状态栏多胶囊点击/指针命中解析器（纯函数，防跨窗口或 nil window 坐标错位）
public enum OmniStatusBarHitResolver: Sendable {
    public static func resolveCapsule(
        screenPoint: CGPoint,
        slotScreenRects: [(kind: OmniMenuBarCapsuleKind, rect: CGRect)]
    ) -> OmniMenuBarCapsuleKind? {
        let validSlots = slotScreenRects.filter { $0.rect.width > 0 && $0.rect.height > 0 }
        guard !validSlots.isEmpty else { return nil }
        if let exact = validSlots.first(where: { $0.rect.contains(screenPoint) }) {
            return exact.kind
        }
        return validSlots.min(by: { abs(screenPoint.x - $0.rect.midX) < abs(screenPoint.x - $1.rect.midX) })?.kind
    }
}

/// 刘海屏防溢出保护：当启用自动精简且总宽度超出安全上限时，按展示序列从末尾起逐个收起可选胶囊，主图标永不折叠。
public enum OmniNotchOverflowGuard: Sendable {
    public struct Resolution: Sendable, Equatable {
        public let visible: [OmniMenuBarCapsuleKind]
        public let collapsed: [OmniMenuBarCapsuleKind]

        public init(visible: [OmniMenuBarCapsuleKind], collapsed: [OmniMenuBarCapsuleKind]) {
            self.visible = visible
            self.collapsed = collapsed
        }
    }

    public static func resolve(
        orderedActiveCapsules: [OmniMenuBarCapsuleKind],
        maxAllowedWidthPt: CGFloat,
        iconSizePt: CGFloat,
        spacing: OmniCapsuleSpacingPreset,
        clipboardTrailingTextWidthPt: CGFloat = 0.0,
        primaryIconStyle: OmniPrimaryIconStyle = .classicRing,
        nowPlayingHasMetadata: Bool = true,
        enabled: Bool
    ) -> Resolution {
        let sanitized = orderedActiveCapsules.isEmpty ? [.primary] : orderedActiveCapsules
        guard enabled, maxAllowedWidthPt > 0 else {
            return Resolution(visible: sanitized, collapsed: [])
        }
        var current = sanitized
        var collapsed: [OmniMenuBarCapsuleKind] = []

        while true {
            let layout = OmniStatusBarStripLayout.compute(
                activeCapsules: current,
                iconSizePt: iconSizePt,
                barHeight: iconSizePt,
                spacing: spacing,
                clipboardTrailingTextWidthPt: current.contains(.clipboard) ? clipboardTrailingTextWidthPt : 0.0,
                primaryIconStyle: primaryIconStyle,
                nowPlayingHasMetadata: nowPlayingHasMetadata
            )
            if layout.totalWidth <= maxAllowedWidthPt {
                break
            }
            guard let dropIdx = current.lastIndex(where: { $0 != .primary }) else {
                break
            }
            collapsed.append(current.remove(at: dropIdx))
        }
        return Resolution(visible: current, collapsed: collapsed.reversed())
    }
}

/// 控制台尺寸与排布预设档位
public enum OmniPanelSizePreset: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case compact    // 紧凑模式 (472×640)
    case panoramic  // 全景高视野默认 (500×840)
    case wide       // 宽屏双栏指挥台 (660×780)

    public var id: String { rawValue }

    public var designWidth: Double {
        switch self {
        case .compact: return 472.0
        case .panoramic: return 500.0
        case .wide: return 660.0
        }
    }

    public var designHeight: Double {
        switch self {
        case .compact: return 640.0
        case .panoramic: return 840.0
        case .wide: return 780.0
        }
    }
}

/// 菜单栏长文本左右往复跑马灯偏移计算器（起点停顿 -> 平滑左滚 -> 终点停顿 -> 平滑右回，零跳变）
public enum OmniMarqueeOffsetCalculator: Sendable {
    public static func pingPongOffset(
        textWidth: Double,
        viewportWidth: Double,
        elapsedSeconds: Double,
        edgePauseSeconds: Double = 1.6,
        scrollSpeedPtPerSec: Double = 22.0
    ) -> Double {
        let overflow = textWidth - viewportWidth
        guard overflow > 1.0,
              viewportWidth > 0,
              scrollSpeedPtPerSec > 0,
              elapsedSeconds.isFinite,
              elapsedSeconds >= 0 else {
            return 0.0
        }
        let pause = max(0.0, edgePauseSeconds)
        let travelSeconds = overflow / scrollSpeedPtPerSec
        let cycle = pause * 2.0 + travelSeconds * 2.0
        guard cycle > 0 else { return 0.0 }
        let t = elapsedSeconds.truncatingRemainder(dividingBy: cycle)
        if t <= pause {
            return 0.0
        }
        if t <= pause + travelSeconds {
            return min(overflow, (t - pause) * scrollSpeedPtPerSec)
        }
        if t <= pause * 2.0 + travelSeconds {
            return overflow
        }
        return max(0.0, overflow - (t - pause * 2.0 - travelSeconds) * scrollSpeedPtPerSec)
    }
}

/// 按当前下拉面板路由动态计算最优无留白窗口设计尺寸
public enum OmniPanelSizeResolver: Sendable {
    public static func designSize(
        for route: OmniPanelRoute,
        preset: OmniPanelSizePreset,
        isCustomizingTab: Bool = false,
        readsRunningMediaTrackInfo: Bool = true
    ) -> CGSize {
        let baseW = CGFloat(preset.designWidth)
        let baseH = CGFloat(preset.designHeight)
        switch route {
        case .summary:
            return CGSize(width: baseW, height: baseH)
        case .nowPlayingDetails:
            return readsRunningMediaTrackInfo
                ? CGSize(width: 416.0, height: 544.0)
                : CGSize(width: 416.0, height: 320.0)
        case .workBreakDetails:
            return CGSize(width: 416.0, height: 610.0)
        case .audioDetails:
            return CGSize(width: min(baseW, 480.0), height: min(baseH, 560.0))
        case .batteryDetails:
            return CGSize(width: min(baseW, 480.0), height: min(baseH, 620.0))
        case .wifiDetails, .ethernetDetails:
            return CGSize(width: min(baseW, 480.0), height: min(baseH, 640.0))
        case .inputSourceList:
            return CGSize(width: min(baseW, 440.0), height: min(baseH, 480.0))
        case .systemVitalsDetails:
            return CGSize(width: max(480.0, min(baseW, 560.0)), height: min(baseH, 760.0))
        case .pluginDetails:
            return CGSize(width: min(baseW, 420.0), height: min(baseH, 480.0))
        }
    }
}

/// 宽屏双栏指挥台分栏器（左栏硬件与常用控制流 / 右栏遥测与网络监测流，严格保持用户在每栏内的排序）
public enum OmniWideColumnSplitter: Sendable {
    public static func isRightTelemetryColumn(_ section: OmniPopupSection) -> Bool {
        switch section {
        case .battery, .systemVitals, .network, .vpn:
            return true
        case .awake, .volume, .audioInput, .bluetooth, .inputSource, .systemControls, .clipboard:
            return false
        }
    }

    public static func split(_ sections: [OmniPopupSection]) -> (left: [OmniPopupSection], right: [OmniPopupSection]) {
        var left: [OmniPopupSection] = []
        var right: [OmniPopupSection] = []
        for section in sections {
            if isRightTelemetryColumn(section) {
                right.append(section)
            } else {
                left.append(section)
            }
        }
        return (left, right)
    }
}

/// Bento 驾驶舱双列/通栏行描述（完全尊重用户的模块可见性与排序顺序）
public enum OmniBentoRow: Sendable, Equatable, Hashable, Identifiable {
    case full(OmniPopupSection)
    case pair(OmniPopupSection, OmniPopupSection)

    public var id: String {
        switch self {
        case .full(let section):
            return "full-\(section.rawValue)"
        case .pair(let left, let right):
            return "pair-\(left.rawValue)-\(right.rawValue)"
        }
    }
}

public enum OmniBentoRowPacker {
    /// 定义各功能模块在 Bento 网格中的首选宽度；多设备列表、精密推子与性能微仪表默认占通栏
    public static func isHalfWidth(_ section: OmniPopupSection) -> Bool {
        switch section {
        case .awake, .battery, .network, .vpn, .audioInput, .inputSource, .systemControls, .clipboard:
            return true
        case .bluetooth, .volume, .systemVitals:
            return false
        }
    }

    /// 按用户设定顺序将模块打包为通栏或双列行；落单半宽模块自动展宽为通栏，消除右侧留白
    public static func pack(_ sections: [OmniPopupSection]) -> [OmniBentoRow] {
        var rows: [OmniBentoRow] = []
        var pendingLeft: OmniPopupSection?

        for section in sections {
            if isHalfWidth(section) {
                if let left = pendingLeft {
                    rows.append(.pair(left, section))
                    pendingLeft = nil
                } else {
                    pendingLeft = section
                }
            } else {
                if let left = pendingLeft {
                    rows.append(.full(left))
                    pendingLeft = nil
                }
                rows.append(.full(section))
            }
        }

        if let leftover = pendingLeft {
            rows.append(.full(leftover))
        }
        return rows
    }
}

/// 菜单栏 NSStatusItem 默认靠右位置策略（基于 macOS 标准 Preferred Position 偏好键，零私有 API 且绝不覆盖用户手动拖拽）
public enum OmniStatusItemPositionPolicy: Sendable {
    public static let mainAutosaveName: String = "com.torus.statusitem.main"
    public static let focusTimerAutosaveName: String = "com.torus.statusitem.focusTimer"
    /// 距离屏幕最右端的默认期望偏移（pt）：约位于时钟 + 控制中心 + 电池之后、系统 Wi-Fi 图标旁
    public static let defaultMainPreferredPosition: Double = 238.0
    /// 专注计时器按需胶囊默认紧邻主图标左侧
    public static let defaultFocusTimerPreferredPosition: Double = 286.0
    /// 上一版出厂默认偏移（用于一次性静默迁移，避免升级用户仍停在最右端控制中心旁）
    public static let legacyMainPreferredPosition: Double = 1.0
    public static let legacyFocusTimerPreferredPosition: Double = 48.0

    public static func preferredPositionKey(for autosaveName: String) -> String {
        "NSStatusItem Preferred Position \(autosaveName)"
    }

    /// 仅在偏好键尚未存在或仍为旧版出厂默认值时写入默认推荐偏移；用户手动拖拽值绝不覆盖
    @discardableResult
    public static func seedPreferredPositionIfUnset(
        autosaveName: String,
        defaultPosition: Double,
        legacyDefaultPosition: Double? = nil,
        userDefaults: UserDefaults = .standard
    ) -> Bool {
        let key = preferredPositionKey(for: autosaveName)
        if let existing = userDefaults.object(forKey: key) as? NSNumber {
            let resolvedLegacy = legacyDefaultPosition ?? {
                if autosaveName == mainAutosaveName { return legacyMainPreferredPosition }
                if autosaveName == focusTimerAutosaveName { return legacyFocusTimerPreferredPosition }
                return nil
            }()
            guard let legacy = resolvedLegacy, abs(existing.doubleValue - legacy) < 0.01 else {
                return false
            }
            userDefaults.set(defaultPosition, forKey: key)
            return true
        }
        guard userDefaults.object(forKey: key) == nil else {
            return false
        }
        userDefaults.set(defaultPosition, forKey: key)
        return true
    }

    /// 强制重置指定状态栏项的首选位置到默认推荐值（用于设置页一键归位）
    public static func resetPreferredPositionToRightmost(
        autosaveName: String,
        defaultPosition: Double,
        userDefaults: UserDefaults = .standard
    ) {
        let key = preferredPositionKey(for: autosaveName)
        userDefaults.set(defaultPosition, forKey: key)
    }
}
