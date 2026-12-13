import Foundation
import AppIntents
import TorusCore

/// 主应用与系统 Siri / Spotlight / 快捷指令 (`AppIntents`) 的受管桥接器
@MainActor
public final class OmniAppIntentsBridge {
    public static let shared = OmniAppIntentsBridge()

    public var onEngageAwake: (@MainActor (_ hours: Int?) -> String)?
    public var onDisengageAwake: (@MainActor () -> String)?
    public var onSwitchSceneProfile: (@MainActor (OmniSceneProfile) -> String)?
    public var onToggleMicMute: (@MainActor () -> String)?
    public var onQuerySystemSummary: (@MainActor () -> String)?

    private init() {}
}

@available(macOS 14.0, *)
public enum TorusAwakeDurationAppEnum: String, AppEnum {
    case thirtyMinutes
    case oneHour
    case twoHours
    case fourHours
    case indefinite

    public static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "防休眠时长")
    }

    public static var caseDisplayRepresentations: [TorusAwakeDurationAppEnum: DisplayRepresentation] {
        [
            .thirtyMinutes: DisplayRepresentation(title: "30 分钟"),
            .oneHour: DisplayRepresentation(title: "1 小时"),
            .twoHours: DisplayRepresentation(title: "2 小时"),
            .fourHours: DisplayRepresentation(title: "4 小时"),
            .indefinite: DisplayRepresentation(title: "无限期")
        ]
    }

    var hours: Int? {
        switch self {
        case .thirtyMinutes: return nil
        case .oneHour: return 1
        case .twoHours: return 2
        case .fourHours: return 4
        case .indefinite: return 0
        }
    }
}

@available(macOS 14.0, *)
public enum TorusSceneProfileAppEnum: String, AppEnum {
    case desk
    case batterySaver
    case presentation

    public static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "智能情境模式")
    }

    public static var caseDisplayRepresentations: [TorusSceneProfileAppEnum: DisplayRepresentation] {
        [
            .desk: DisplayRepresentation(title: "工作台插电"),
            .batterySaver: DisplayRepresentation(title: "移动省电"),
            .presentation: DisplayRepresentation(title: "演示会议")
        ]
    }

    var sceneProfile: OmniSceneProfile {
        switch self {
        case .desk: return .desk
        case .batterySaver: return .batterySaver
        case .presentation: return .presentation
        }
    }
}

@available(macOS 14.0, *)
public struct TorusEngageAwakeIntent: AppIntent {
    public static let title: LocalizedStringResource = "开启 Torus 防休眠保活"
    public static let description = IntentDescription("防止 Mac 进入睡眠并支持设定保活时长。")
    public static let openAppWhenRun: Bool = false

    @Parameter(title: "保活时长", default: .oneHour)
    public var duration: TorusAwakeDurationAppEnum

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = OmniAppIntentsBridge.shared.onEngageAwake?(duration.hours)
            ?? OmniL10n.tr("appIntents.notReady")
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

@available(macOS 14.0, *)
public struct TorusDisengageAwakeIntent: AppIntent {
    public static let title: LocalizedStringResource = "关闭 Torus 防休眠"
    public static let description = IntentDescription("恢复 Mac 正常休眠策略。")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = OmniAppIntentsBridge.shared.onDisengageAwake?()
            ?? OmniL10n.tr("appIntents.notReady")
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

@available(macOS 14.0, *)
public struct TorusSwitchSceneProfileIntent: AppIntent {
    public static let title: LocalizedStringResource = "切换 Torus 智能情境模式"
    public static let description = IntentDescription("在工作台插电、移动省电或演示会议模式之间切换。")
    public static let openAppWhenRun: Bool = false

    @Parameter(title: "情境模式", default: .presentation)
    public var profile: TorusSceneProfileAppEnum

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = OmniAppIntentsBridge.shared.onSwitchSceneProfile?(profile.sceneProfile)
            ?? OmniL10n.tr("appIntents.notReady")
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

@available(macOS 14.0, *)
public struct TorusToggleMicMuteIntent: AppIntent {
    public static let title: LocalizedStringResource = "切换 Torus 麦克风静音"
    public static let description = IntentDescription("快速开启或静音当前系统音频输入麦克风。")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = OmniAppIntentsBridge.shared.onToggleMicMute?()
            ?? OmniL10n.tr("appIntents.notReady")
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

@available(macOS 14.0, *)
public struct TorusSystemSummaryIntent: AppIntent {
    public static let title: LocalizedStringResource = "查询 Torus 系统硬件摘要"
    public static let description = IntentDescription("播报当前电池电量、功耗、CPU 与内存实时状态。")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = OmniAppIntentsBridge.shared.onQuerySystemSummary?()
            ?? OmniL10n.tr("appIntents.notReady")
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

@available(macOS 14.0, *)
public struct TorusAppShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: TorusEngageAwakeIntent(),
            phrases: [
                "用 \(.applicationName) 开启防休眠",
                "Keep Mac awake with \(.applicationName)"
            ],
            shortTitle: "开启防休眠",
            systemImageName: "cup.and.saucer.fill"
        )
        AppShortcut(
            intent: TorusSwitchSceneProfileIntent(),
            phrases: [
                "切换 \(.applicationName) 情境模式",
                "Switch \(.applicationName) profile"
            ],
            shortTitle: "切换情境模式",
            systemImageName: "sparkles.rectangle.stack"
        )
        AppShortcut(
            intent: TorusToggleMicMuteIntent(),
            phrases: [
                "静音 \(.applicationName) 麦克风",
                "Toggle microphone mute in \(.applicationName)"
            ],
            shortTitle: "切换麦克风静音",
            systemImageName: "mic.slash.fill"
        )
        AppShortcut(
            intent: TorusSystemSummaryIntent(),
            phrases: [
                "查询 \(.applicationName) 系统状态",
                "Check Mac status with \(.applicationName)"
            ],
            shortTitle: "系统状态摘要",
            systemImageName: "gauge.with.dots.needle.33percent"
        )
    }
}
