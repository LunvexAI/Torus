import Foundation

/// 外接显示器在特定工作台快照下的目标亮度预设
public struct OmniDeskDisplayBrightnessPreset: Codable, Equatable, Hashable, Sendable {
    public var displayID: UInt32
    public var displayName: String
    public var brightness: Double

    public init(displayID: UInt32, displayName: String, brightness: Double) {
        self.displayID = displayID
        self.displayName = displayName
        self.brightness = max(0.05, min(1.0, brightness))
    }
}

/// 外接屏 + 音频 + 防休眠工作台快照配置（Multi-Desk Profile）
public struct OmniDeskProfile: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var audioOutputUID: String?
    public var audioOutputName: String?
    public var muteMicrophone: Bool?
    public var awakeMode: OmniAwakeMode?
    public var displayBrightnesses: [OmniDeskDisplayBrightnessPreset]
    /// 绑定此外接屏拓扑签名后，系统热插拔命中同一批外接屏时自动恢复该工作台
    public var autoApplyDisplaySignature: String?

    public init(
        id: UUID = UUID(),
        name: String,
        audioOutputUID: String? = nil,
        audioOutputName: String? = nil,
        muteMicrophone: Bool? = nil,
        awakeMode: OmniAwakeMode? = nil,
        displayBrightnesses: [OmniDeskDisplayBrightnessPreset] = [],
        autoApplyDisplaySignature: String? = nil
    ) {
        self.id = id
        self.name = name
        self.audioOutputUID = audioOutputUID
        self.audioOutputName = audioOutputName
        self.muteMicrophone = muteMicrophone
        self.awakeMode = awakeMode
        self.displayBrightnesses = displayBrightnesses
        self.autoApplyDisplaySignature = autoApplyDisplaySignature
    }
}

/// 多外接屏工作台快照采集与拓扑签名匹配器
public enum OmniDeskProfileMatcher: Sendable {
    /// 生成当前已连接外接显示器的稳定签名；无外接屏时返回 nil
    public static func displaySignature(
        for displays: [OmniDDCDisplayInfo],
        builtinDisplayID: UInt32?
    ) -> String? {
        let external = displays
            .filter { $0.id != builtinDisplayID }
            .sorted { lhs, rhs in
                let leftKey = lhs.name.lowercased()
                let rightKey = rhs.name.lowercased()
                if leftKey != rightKey { return leftKey < rightKey }
                return lhs.id < rhs.id
            }
        guard !external.isEmpty else { return nil }
        return external
            .map { "\($0.name)#\($0.id)" }
            .joined(separator: "|")
    }

    /// 采集当前实时工作台状态为可复用快照
    public static func captureCurrentDeskProfile(
        name: String,
        scene: OmniSceneState,
        bindCurrentDisplays: Bool
    ) -> OmniDeskProfile {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let signature = displaySignature(for: scene.ddcDisplays, builtinDisplayID: scene.builtinDisplayID)

        let displayPresets = scene.ddcDisplays
            .filter { $0.id != scene.builtinDisplayID && $0.isControlSupported }
            .map { OmniDeskDisplayBrightnessPreset(displayID: $0.id, displayName: $0.name, brightness: $0.brightness) }

        let currentAudio = scene.outputDevices.first(where: { $0.isCurrent })
        let fallbackName: String = {
            if let firstDisplay = displayPresets.first?.displayName {
                return firstDisplay
            }
            if let audioName = currentAudio?.name {
                return audioName
            }
            return "Desk Profile"
        }()

        return OmniDeskProfile(
            name: trimmed.isEmpty ? fallbackName : trimmed,
            audioOutputUID: currentAudio?.uid,
            audioOutputName: currentAudio?.name,
            muteMicrophone: scene.isInputMuted,
            awakeMode: scene.isAwakeEngaged ? scene.awakeMode : nil,
            displayBrightnesses: displayPresets,
            autoApplyDisplaySignature: bindCurrentDisplays ? signature : nil
        )
    }

    /// 根据当前外接屏拓扑签名匹配绑定的工作台快照
    public static func matchedProfile(
        for displays: [OmniDDCDisplayInfo],
        builtinDisplayID: UInt32?,
        profiles: [OmniDeskProfile]
    ) -> OmniDeskProfile? {
        guard let signature = displaySignature(for: displays, builtinDisplayID: builtinDisplayID) else {
            return nil
        }
        return profiles.first { $0.autoApplyDisplaySignature == signature }
    }
}
