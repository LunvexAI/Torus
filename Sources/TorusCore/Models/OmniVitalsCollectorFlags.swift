import Foundation

/// 设备状态单项采集类型（共 7 项，用户可按需逐项开启或关闭以节省后台资源）
public enum OmniVitalsCollectorKind: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case cpu
    case memory
    case gpu
    case fps
    case thermalAndFans
    case diskAndVolumes
    case topProcesses

    public var id: String { rawValue }

    /// SF Symbol 图标名
    public var systemImage: String {
        switch self {
        case .cpu: return "cpu"
        case .memory: return "memorychip"
        case .gpu: return "sparkles.rectangle.stack"
        case .fps: return "speedometer"
        case .thermalAndFans: return "thermometer.medium"
        case .diskAndVolumes: return "internaldrive"
        case .topProcesses: return "list.bullet.rectangle"
        }
    }

    /// 预估采集开销等级（用于设置界面提示）
    public var costLevelKey: String {
        switch self {
        case .cpu, .memory: return "vitals.collector.cost.veryLow"
        case .gpu, .fps: return "vitals.collector.cost.low"
        case .thermalAndFans, .diskAndVolumes: return "vitals.collector.cost.medium"
        case .topProcesses: return "vitals.collector.cost.high"
        }
    }

    /// 关闭该采集项时应联动关闭的菜单栏胶囊（避免菜单栏残留停滞数值）
    public var linkedMenuBarCapsule: OmniMenuBarCapsuleKind? {
        switch self {
        case .cpu: return .cpu
        case .memory: return .memory
        case .gpu: return .gpu
        case .fps: return .fps
        case .thermalAndFans: return .temperature
        case .diskAndVolumes: return .disk
        case .topProcesses: return nil
        }
    }
}

/// 一键采集预设
public enum OmniVitalsCollectorPreset: String, CaseIterable, Identifiable, Sendable {
    /// 精简省电：仅保留极低开销的 CPU 与内存
    case minimal
    /// 均衡推荐（默认）：CPU + 内存 + GPU + 温度风扇
    case balanced
    /// 完整监控：全部 7 项开启
    case full

    public var id: String { rawValue }

    public var flags: OmniVitalsCollectorFlags {
        switch self {
        case .minimal:
            return OmniVitalsCollectorFlags(
                cpu: true,
                memory: true,
                gpu: false,
                fps: false,
                thermalAndFans: false,
                diskAndVolumes: false,
                topProcesses: false
            )
        case .balanced:
            return .balanced
        case .full:
            return .full
        }
    }
}

/// 设备状态逐项采集开关集合（单一真相源，默认使用「均衡推荐」）
public struct OmniVitalsCollectorFlags: Sendable, Equatable, Hashable, Codable {
    public var cpu: Bool
    public var memory: Bool
    public var gpu: Bool
    public var fps: Bool
    public var thermalAndFans: Bool
    public var diskAndVolumes: Bool
    public var topProcesses: Bool

    /// 均衡推荐默认组合（关闭高开销 Top 进程与低频 FPS）
    public static let balanced = OmniVitalsCollectorFlags(
        cpu: true,
        memory: true,
        gpu: true,
        fps: false,
        thermalAndFans: true,
        diskAndVolumes: false,
        topProcesses: false
    )

    public static let full = OmniVitalsCollectorFlags(
        cpu: true,
        memory: true,
        gpu: true,
        fps: true,
        thermalAndFans: true,
        diskAndVolumes: true,
        topProcesses: true
    )

    public init(
        cpu: Bool = true,
        memory: Bool = true,
        gpu: Bool = true,
        fps: Bool = false,
        thermalAndFans: Bool = true,
        diskAndVolumes: Bool = false,
        topProcesses: Bool = false
    ) {
        self.cpu = cpu
        self.memory = memory
        self.gpu = gpu
        self.fps = fps
        self.thermalAndFans = thermalAndFans
        self.diskAndVolumes = diskAndVolumes
        self.topProcesses = topProcesses
    }

    public var enabledCount: Int {
        OmniVitalsCollectorKind.allCases.reduce(0) { $0 + (isEnabled($1) ? 1 : 0) }
    }

    public var allDisabled: Bool {
        enabledCount == 0
    }

    public var activePreset: OmniVitalsCollectorPreset? {
        for preset in OmniVitalsCollectorPreset.allCases where preset.flags == self {
            return preset
        }
        return nil
    }

    public func isEnabled(_ kind: OmniVitalsCollectorKind) -> Bool {
        switch kind {
        case .cpu: return cpu
        case .memory: return memory
        case .gpu: return gpu
        case .fps: return fps
        case .thermalAndFans: return thermalAndFans
        case .diskAndVolumes: return diskAndVolumes
        case .topProcesses: return topProcesses
        }
    }

    public mutating func setEnabled(_ enabled: Bool, for kind: OmniVitalsCollectorKind) {
        switch kind {
        case .cpu: cpu = enabled
        case .memory: memory = enabled
        case .gpu: gpu = enabled
        case .fps: fps = enabled
        case .thermalAndFans: thermalAndFans = enabled
        case .diskAndVolumes: diskAndVolumes = enabled
        case .topProcesses: topProcesses = enabled
        }
    }

    /// 返回当前已关闭采集项所对应的全部菜单栏胶囊（供联动自动关闭使用）
    public var disabledLinkedCapsules: Set<OmniMenuBarCapsuleKind> {
        var result = Set<OmniMenuBarCapsuleKind>()
        for kind in OmniVitalsCollectorKind.allCases where !isEnabled(kind) {
            if let capsule = kind.linkedMenuBarCapsule {
                result.insert(capsule)
            }
        }
        return result
    }
}

/// 采集开关本地持久化存储（原子 JSON）
public final class OmniVitalsCollectorStore: Sendable {
    private let fileURL: URL

    public init(directory: URL? = nil) {
        let baseDir: URL
        if let directory {
            baseDir = directory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            baseDir = appSupport.appendingPathComponent("Torus", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
        self.fileURL = baseDir.appendingPathComponent("vitals_collector_flags.json")
    }

    public func load() -> OmniVitalsCollectorFlags {
        guard let data = try? Data(contentsOf: fileURL) else { return .balanced }
        return (try? JSONDecoder().decode(OmniVitalsCollectorFlags.self, from: data)) ?? .balanced
    }

    public func save(_ flags: OmniVitalsCollectorFlags) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(flags) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }
}
