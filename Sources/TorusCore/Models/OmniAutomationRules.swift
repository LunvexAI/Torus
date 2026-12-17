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
    /// 每日固定时刻触发（24 小时制）
    case dailySchedule(hour: Int, minute: Int)
    /// 指定应用启动时触发（匹配应用名或 Bundle ID）
    case appLaunched(String)
    /// 专注计时器或番茄钟进入运行态时触发
    case focusTimerStarted
    /// 专注计时器或番茄钟完成倒计时时触发
    case focusTimerCompleted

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
        case .dailySchedule(let hour, let minute):
            guard let curH = context.currentHour, let curM = context.currentMinute else { return false }
            let targetH = max(0, min(23, hour))
            let targetM = max(0, min(59, minute))
            return curH == targetH && curM == targetM
        case .appLaunched(let target):
            let trimmed = target.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !trimmed.isEmpty, let launched = context.lastLaunchedAppName?.lowercased() else { return false }
            return launched.contains(trimmed)
        case .focusTimerStarted:
            return context.focusTimerPhase == .running
        case .focusTimerCompleted:
            return context.focusTimerPhase == .completed
        }
    }
}

/// 自动化工作流命中后按顺序执行的联动动作（支持延迟步骤）
public enum OmniAutomationAction: Sendable, Equatable, Hashable, Codable {
    case muteOutput(Bool)
    case muteMicrophone(Bool)
    case selectAudioOutputUID(String)
    case engageAwake(OmniAwakeMode)
    case disengageAwake
    case pauseClipboard(Bool)
    case applySceneProfile(OmniSceneProfile)
    case setRefreshCadence(OmniRefreshCadencePreset)
    case delaySeconds(Int)
    case setDarkMode(Bool)
    case setNightShift(Bool)
    case setTrueTone(Bool)
    case startFocusTimer(minutes: Int)
    case ejectAllExternalVolumes
    case showLiveHUD(title: String, detail: String?)
}

/// 工作流动作序列规范化（钳制单步延迟至 1...60 秒，并合并冗余边界）
public enum OmniWorkflowExecutionPlan: Sendable {
    public static let minDelaySeconds = 1
    public static let maxDelaySeconds = 60

    public static func clampedDelaySeconds(_ seconds: Int) -> Int {
        max(minDelaySeconds, min(maxDelaySeconds, seconds))
    }

    public static func normalize(_ actions: [OmniAutomationAction]) -> [OmniAutomationAction] {
        actions.map { action in
            switch action {
            case .delaySeconds(let seconds):
                return .delaySeconds(clampedDelaySeconds(seconds))
            case .startFocusTimer(let minutes):
                return .startFocusTimer(minutes: max(1, min(360, minutes)))
            case .showLiveHUD(let title, let detail):
                let safeTitle = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
                let safeDetail = detail?.trimmingCharacters(in: .whitespacesAndNewlines)
                return .showLiveHUD(
                    title: safeTitle.isEmpty ? "Torus" : safeTitle,
                    detail: (safeDetail?.isEmpty == false) ? String(safeDetail!.prefix(120)) : nil
                )
            default:
                return action
            }
        }
    }
}

/// 单条「条件 → 联动动作」自动化规则 / 多步骤工作流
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
    public var currentHour: Int?
    public var currentMinute: Int?
    public var lastLaunchedAppName: String?
    public var focusTimerPhase: OmniFocusTimerPhase

    public init(
        activeWifiSSID: String? = nil,
        runningAppNames: Set<String> = [],
        isPluggedIn: Bool = true,
        hasInternalBattery: Bool = true,
        batteryPercent: Int = 100,
        hasExternalDisplay: Bool = false,
        currentHour: Int? = nil,
        currentMinute: Int? = nil,
        lastLaunchedAppName: String? = nil,
        focusTimerPhase: OmniFocusTimerPhase = .idle
    ) {
        self.activeWifiSSID = activeWifiSSID
        self.runningAppNames = runningAppNames
        self.isPluggedIn = isPluggedIn
        self.hasInternalBattery = hasInternalBattery
        self.batteryPercent = max(0, min(100, batteryPercent))
        self.hasExternalDisplay = hasExternalDisplay
        self.currentHour = currentHour
        self.currentMinute = currentMinute
        self.lastLaunchedAppName = lastLaunchedAppName
        self.focusTimerPhase = focusTimerPhase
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
