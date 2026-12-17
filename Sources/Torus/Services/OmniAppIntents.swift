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
    public var onToggleNightShift: (@MainActor () -> String)?
    public var onToggleTrueTone: (@MainActor () -> String)?
    public var onSleepDisplay: (@MainActor () -> String)?
    public var onEjectAllVolumes: (@MainActor () -> String)?
    public var onStartFocusTimer: (@MainActor (_ minutes: Int) -> String)?
    public var onStopFocusTimer: (@MainActor () -> String)?
    public var onStartScreenCleaning: (@MainActor () -> String)?
    public var onRunHardwareAIDiagnosis: (@MainActor () async -> String)?
    public var onSummarizeLatestClipboard: (@MainActor () async -> String)?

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
public struct TorusToggleNightShiftIntent: AppIntent {
    public static let title: LocalizedStringResource = "切换 Torus 夜览护眼模式"
    public static let description = IntentDescription("快速开启或关闭 macOS 夜览护眼显示。")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = OmniAppIntentsBridge.shared.onToggleNightShift?()
            ?? OmniL10n.tr("appIntents.notReady")
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

@available(macOS 14.0, *)
public struct TorusStartScreenCleaningIntent: AppIntent {
    public static let title: LocalizedStringResource = "开启 Torus 清洁屏幕模式"
    public static let description = IntentDescription("锁定屏幕并屏蔽误触，方便擦拭 Mac 屏幕与键盘。")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = OmniAppIntentsBridge.shared.onStartScreenCleaning?()
            ?? OmniL10n.tr("appIntents.notReady")
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

@available(macOS 14.0, *)
public struct TorusHardwareAIDiagnosisIntent: AppIntent {
    public static let title: LocalizedStringResource = "运行 Torus 硬件耗电诊断"
    public static let description = IntentDescription("调用 Apple Intelligence 端侧模型离线分析 CPU、功耗与高耗能进程。")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let message: String
        if let handler = OmniAppIntentsBridge.shared.onRunHardwareAIDiagnosis {
            message = await handler()
        } else {
            message = OmniL10n.tr("appIntents.notReady")
        }
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

@available(macOS 14.0, *)
public struct TorusSummarizeClipboardIntent: AppIntent {
    public static let title: LocalizedStringResource = "提炼 Torus 最新剪贴板摘要"
    public static let description = IntentDescription("使用 Apple Intelligence 端侧模型提炼最近一条剪贴板文本的核心要点。")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let message: String
        if let handler = OmniAppIntentsBridge.shared.onSummarizeLatestClipboard {
            message = await handler()
        } else {
            message = OmniL10n.tr("appIntents.notReady")
        }
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

@available(macOS 14.0, *)
public struct TorusToggleTrueToneIntent: AppIntent {
    public static let title: LocalizedStringResource = "切换 Torus 原彩显示 (True Tone)"
    public static let description = IntentDescription("快速开启或关闭 macOS 原彩显示自适应白平衡。")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = OmniAppIntentsBridge.shared.onToggleTrueTone?()
            ?? OmniL10n.tr("appIntents.notReady")
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

@available(macOS 14.0, *)
public struct TorusSleepDisplayIntent: AppIntent {
    public static let title: LocalizedStringResource = "通过 Torus 立即息屏"
    public static let description = IntentDescription("立即关闭 Mac 显示器背光进入息屏状态。")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = OmniAppIntentsBridge.shared.onSleepDisplay?()
            ?? OmniL10n.tr("appIntents.notReady")
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

@available(macOS 14.0, *)
public struct TorusEjectExternalVolumesIntent: AppIntent {
    public static let title: LocalizedStringResource = "通过 Torus 安全弹出全部外置磁盘"
    public static let description = IntentDescription("卸载并安全弹出当前已挂载的全部外置 USB 与移动存储卷。")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = OmniAppIntentsBridge.shared.onEjectAllVolumes?()
            ?? OmniL10n.tr("appIntents.notReady")
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

@available(macOS 14.0, *)
public struct TorusStartFocusTimerIntent: AppIntent {
    public static let title: LocalizedStringResource = "开启 Torus 专注计时器"
    public static let description = IntentDescription("启动一个指定分钟数的本地番茄钟或专注倒计时。")
    public static let openAppWhenRun: Bool = false

    @Parameter(title: "分钟数", default: 25, inclusiveRange: (1, 360))
    public var minutes: Int

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = OmniAppIntentsBridge.shared.onStartFocusTimer?(minutes)
            ?? OmniL10n.tr("appIntents.notReady")
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

@available(macOS 14.0, *)
public struct TorusStopFocusTimerIntent: AppIntent {
    public static let title: LocalizedStringResource = "停止 Torus 专注计时器"
    public static let description = IntentDescription("重置并关闭当前运行中的专注计时器。")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let message = OmniAppIntentsBridge.shared.onStopFocusTimer?()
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
        AppShortcut(
            intent: TorusToggleNightShiftIntent(),
            phrases: [
                "切换 \(.applicationName) 夜览模式",
                "Toggle Night Shift with \(.applicationName)"
            ],
            shortTitle: "切换夜览",
            systemImageName: "moon.stars.fill"
        )
        AppShortcut(
            intent: TorusStartScreenCleaningIntent(),
            phrases: [
                "用 \(.applicationName) 清洁屏幕",
                "Start screen cleaning with \(.applicationName)"
            ],
            shortTitle: "清洁屏幕",
            systemImageName: "sparkles.rectangle.stack.fill"
        )
        AppShortcut(
            intent: TorusHardwareAIDiagnosisIntent(),
            phrases: [
                "用 \(.applicationName) 诊断性能耗电",
                "Diagnose Mac performance with \(.applicationName)"
            ],
            shortTitle: "硬件智能诊断",
            systemImageName: "sparkles"
        )
        AppShortcut(
            intent: TorusSummarizeClipboardIntent(),
            phrases: [
                "用 \(.applicationName) 摘要最新剪贴板",
                "Summarize clipboard with \(.applicationName)"
            ],
            shortTitle: "剪贴板摘要",
            systemImageName: "doc.text.magnifyingglass"
        )
    }
}
