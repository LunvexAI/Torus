import Foundation

/// 控制台与设置窗的品牌强调色方案（冷杉翠绿默认，全套兼容浅色与深色模式）
public enum OmniAccentTheme: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case pine
    case teal
    case mono
    case cobalt
    case amber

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
    case primary

    public var id: String { rawValue }

    /// 除核心主图标外的所有可选扩展功能胶囊（均默认关闭，按需开启）
    public static var optionalKinds: [OmniMenuBarCapsuleKind] {
        [.clipboard, .cpu, .gpu, .memory, .network, .temperature, .fps, .disk, .power, .focusMic, .vitals, .plugin]
    }

    /// 是否采用上下双行功能标识 + 实时数值渲染风格
    public var isLabeledMetric: Bool {
        switch self {
        case .cpu, .gpu, .memory, .network, .temperature, .fps, .disk, .power, .plugin:
            return true
        case .clipboard, .focusMic, .vitals, .primary:
            return false
        }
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

/// 菜单栏多胶囊间距预设（彻底消除多个系统 NSStatusItem 间的强制宽空白）
public enum OmniCapsuleSpacingPreset: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case ultraCompact
    case compact
    case comfortable

    public var id: String { rawValue }

    public var gapPt: Double {
        switch self {
        case .ultraCompact: return 2.0
        case .compact: return 4.0
        case .comfortable: return 8.0
        }
    }

    public var horizontalInsetPt: Double {
        switch self {
        case .ultraCompact: return 1.5
        case .compact: return 2.0
        case .comfortable: return 3.0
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
        clipboardTrailingTextWidthPt: CGFloat = 0.0
    ) -> CGFloat {
        let clampedIcon = max(16.0, min(26.0, iconSizePt))
        let extraClipWidth = max(0.0, min(110.0, clipboardTrailingTextWidthPt))
        switch kind {
        case .clipboard:
            return clampedIcon + extraClipWidth
        case .network:
            return max(46.0, (clampedIcon * 2.15).rounded())
        case .plugin:
            return max(38.0, (clampedIcon * 1.75).rounded())
        case .cpu, .gpu, .memory, .temperature, .fps, .disk, .power:
            return max(34.0, (clampedIcon * 1.55).rounded())
        case .focusMic, .vitals, .primary:
            return clampedIcon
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
        clipboardTrailingTextWidthPt: CGFloat = 0.0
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
                clipboardTrailingTextWidthPt: clipboardTrailingTextWidthPt
            )
            let rect = CGRect(x: x, y: y, width: width, height: clampedIcon)
            slots.append(OmniCapsuleSlotRect(kind: kind, frame: rect))
            x += width
            if index + 1 < capsules.count {
                x += gap
            }
        }
        let totalWidth = max(clampedIcon + inset * 2.0, x + inset)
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
