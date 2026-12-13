import Foundation

/// 自动化规则触发条件
public enum OmniAutomationTrigger: Sendable, Equatable, Hashable, Codable {
    /// 连接到指定 Wi-Fi 网络 SSID
    case wifiSSIDConnected(String)
    /// 检测到指定进程名称之一的会议/专注应用处于运行态
    case meetingAppRunning([String])
    /// 拔掉外接电源且内置电池电量低于阈值百分比
    case powerDisconnectedBelowBattery(Int)
    /// 检测到外接显示器接入
    case externalDisplayConnected
    /// 接入外接电源适配器
    case externalPowerPluggedIn

    public static let defaultMeetingApps: [String] = [
        "zoom.us",
        "TencentMeeting",
        "腾讯会议",
        "Feishu",
        "Lark",
        "Microsoft Teams",
        "FaceTime"
    ]

    public func isSatisfied(in context: OmniAutomationContext) -> Bool {
        switch self {
        case .wifiSSIDConnected(let targetSSID):
            let trimmed = targetSSID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, let current = context.activeWifiSSID else { return false }
            return current.caseInsensitiveCompare(trimmed) == .orderedSame
        case .meetingAppRunning(let targets):
            let loweredTargets = targets
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
            guard !loweredTargets.isEmpty else { return false }
            let activeNames = context.runningAppNames.map { $0.lowercased() }
            return loweredTargets.contains { target in
                activeNames.contains { $0.contains(target) }
            }
        case .powerDisconnectedBelowBattery(let thresholdPercent):
            guard context.hasInternalBattery, !context.isPluggedIn else { return false }
            let clampedThreshold = max(5, min(90, thresholdPercent))
            return context.batteryPercent <= clampedThreshold
        case .externalDisplayConnected:
            return context.hasExternalDisplay
        case .externalPowerPluggedIn:
            return context.isPluggedIn
        }
    }
}

/// 自动化规则命中后执行的联动动作
public enum OmniAutomationAction: Sendable, Equatable, Hashable, Codable {
    case muteOutput(Bool)
    case muteMicrophone(Bool)
    case selectAudioOutputUID(String)
    case engageAwake(OmniAwakeMode)
    case disengageAwake
    case pauseClipboard(Bool)
    case applySceneProfile(OmniSceneProfile)
    case setRefreshCadence(OmniRefreshCadencePreset)
}

/// 单条「条件 → 联动动作」自动化规则
public struct OmniAutomationRule: Identifiable, Sendable, Equatable, Hashable, Codable {
    public var id: UUID
    public var name: String
    public var isEnabled: Bool
    public var trigger: OmniAutomationTrigger
    public var actions: [OmniAutomationAction]

    public init(
        id: UUID = UUID(),
        name: String,
        isEnabled: Bool = false,
        trigger: OmniAutomationTrigger,
        actions: [OmniAutomationAction]
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.trigger = trigger
        self.actions = actions
    }

    /// 内置 3 条开箱模板（默认处于关闭状态，由用户按需启用，不擅自接管系统状态）
    public static let defaultTemplates: [OmniAutomationRule] = [
        OmniAutomationRule(
            id: UUID(uuidString: "A1000000-0000-4000-8000-000000000001")!,
            name: "办公 Wi-Fi 静音保活联动",
            isEnabled: false,
            trigger: .wifiSSIDConnected("Office-5G"),
            actions: [.muteOutput(true), .applySceneProfile(.desk)]
        ),
        OmniAutomationRule(
            id: UUID(uuidString: "A1000000-0000-4000-8000-000000000002")!,
            name: "会议软件防休眠与隐私保护",
            isEnabled: false,
            trigger: .meetingAppRunning(OmniAutomationTrigger.defaultMeetingApps),
            actions: [.engageAwake(.displayAlwaysOn), .pauseClipboard(true)]
        ),
        OmniAutomationRule(
            id: UUID(uuidString: "A1000000-0000-4000-8000-000000000003")!,
            name: "低电外出自动省电降频",
            isEnabled: false,
            trigger: .powerDisconnectedBelowBattery(25),
            actions: [.applySceneProfile(.batterySaver), .setRefreshCadence(.powerSaver)]
        )
    ]
}

/// 自动化规则评估上下文快照
public struct OmniAutomationContext: Sendable, Equatable {
    public var activeWifiSSID: String?
    public var runningAppNames: Set<String>
    public var isPluggedIn: Bool
    public var hasInternalBattery: Bool
    public var batteryPercent: Int
    public var hasExternalDisplay: Bool

    public init(
        activeWifiSSID: String? = nil,
        runningAppNames: Set<String> = [],
        isPluggedIn: Bool = true,
        hasInternalBattery: Bool = true,
        batteryPercent: Int = 100,
        hasExternalDisplay: Bool = false
    ) {
        self.activeWifiSSID = activeWifiSSID
        self.runningAppNames = runningAppNames
        self.isPluggedIn = isPluggedIn
        self.hasInternalBattery = hasInternalBattery
        self.batteryPercent = max(0, min(100, batteryPercent))
        self.hasExternalDisplay = hasExternalDisplay
    }
}

/// 边沿触发自动化规则决策器（仅在条件由 false 跃迁为 true 时返回待执行规则）
public enum OmniAutomationEvaluator: Sendable {
    public static func matchingRules(
        rules: [OmniAutomationRule],
        previousContext: OmniAutomationContext?,
        currentContext: OmniAutomationContext
    ) -> [OmniAutomationRule] {
        rules.filter { rule in
            guard rule.isEnabled, !rule.actions.isEmpty else { return false }
            let nowSatisfied = rule.trigger.isSatisfied(in: currentContext)
            guard nowSatisfied else { return false }
            guard let previousContext else { return true }
            return !rule.trigger.isSatisfied(in: previousContext)
        }
    }
}
