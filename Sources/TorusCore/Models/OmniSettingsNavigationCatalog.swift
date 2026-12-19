import Foundation

/// 重构后设置窗口左侧一级分组（4 分组共 8 频道）
public enum OmniSettingsSidebarGroup: String, CaseIterable, Identifiable, Sendable, Hashable {
    case appearance
    case hardware
    case productivity
    case system

    public var id: String { rawValue }

    public var l10nKey: String {
        "settings.group." + rawValue
    }

    public var channels: [OmniSettingsChannel] {
        OmniSettingsChannel.channels(in: self)
    }
}

/// 重构后设置窗口左侧 8 大高内聚频道
public enum OmniSettingsChannel: String, CaseIterable, Identifiable, Sendable, Hashable {
    // 1. 状态栏与外观
    case menuBarAndIcons
    case themeAndConsole

    // 2. 硬件与监控
    case powerAndAwake
    case hardwareAndNetwork
    case performanceAndSensors

    // 3. 效率与智能
    case clipboard
    case automationAndAI

    // 4. 系统
    case generalAndAbout

    public var id: String { rawValue }

    public var group: OmniSettingsSidebarGroup {
        switch self {
        case .menuBarAndIcons, .themeAndConsole:
            return .appearance
        case .powerAndAwake, .hardwareAndNetwork, .performanceAndSensors:
            return .hardware
        case .clipboard, .automationAndAI:
            return .productivity
        case .generalAndAbout:
            return .system
        }
    }

    public var icon: String {
        switch self {
        case .menuBarAndIcons: return "menubar.rectangle"
        case .themeAndConsole: return "paintpalette.fill"
        case .powerAndAwake: return "bolt.batteryblock.fill"
        case .hardwareAndNetwork: return "display.2"
        case .performanceAndSensors: return "cpu.fill"
        case .clipboard: return "doc.on.clipboard.fill"
        case .automationAndAI: return "sparkles"
        case .generalAndAbout: return "gearshape.fill"
        }
    }

    public var l10nKey: String {
        "settings.channel." + rawValue
    }

    public var showsAIBadge: Bool {
        self == .automationAndAI
    }

    public static func channels(in group: OmniSettingsSidebarGroup) -> [OmniSettingsChannel] {
        allCases.filter { $0.group == group }
    }
}

/// 频道 1（菜单栏与图标）页内分段
public enum OmniSettingsMenuBarSegment: String, CaseIterable, Identifiable, Sendable, Hashable {
    case primaryIcon
    case capsules
    case paletteAndGuide

    public var id: String { rawValue }
    public var l10nKey: String {
        switch self {
        case .primaryIcon: return "settings.seg.primaryIcon"
        case .capsules: return "settings.seg.capsules"
        case .paletteAndGuide: return "settings.seg.paletteAndGuide"
        }
    }
}

/// 频道 2（主题与控制台）页内分段
public enum OmniSettingsThemeConsoleSegment: String, CaseIterable, Identifiable, Sendable, Hashable {
    case theme
    case console

    public var id: String { rawValue }
    public var l10nKey: String {
        switch self {
        case .theme: return "settings.seg.theme"
        case .console: return "settings.seg.console"
        }
    }
}

/// 频道 4（外设、显示与网络）页内分段
public enum OmniSettingsHardwareNetworkSegment: String, CaseIterable, Identifiable, Sendable, Hashable {
    case audioBluetooth
    case displays
    case network

    public var id: String { rawValue }
    public var l10nKey: String {
        switch self {
        case .audioBluetooth: return "settings.seg.audioBluetooth"
        case .displays: return "settings.seg.displays"
        case .network: return "settings.seg.network"
        }
    }
}

/// 频道 6（剪贴板）页内分段
public enum OmniSettingsClipboardSegment: String, CaseIterable, Identifiable, Sendable, Hashable {
    case generalAndUI
    case shortcutsAndPrivacy

    public var id: String { rawValue }
    public var l10nKey: String {
        switch self {
        case .generalAndUI: return "settings.seg.clipboardGeneral"
        case .shortcutsAndPrivacy: return "settings.seg.clipboardPrivacy"
        }
    }
}

/// 频道 7（场景、自动化与 AI）页内分段
public enum OmniSettingsAutomationAISegment: String, CaseIterable, Identifiable, Sendable, Hashable {
    case scenesAndRules
    case workBreak
    case aiAndPlugins

    public var id: String { rawValue }
    public var l10nKey: String {
        switch self {
        case .scenesAndRules: return "settings.seg.scenesAndRules"
        case .workBreak: return "settings.seg.workBreak"
        case .aiAndPlugins: return "settings.seg.aiAndPlugins"
        }
    }
}

/// 频道 8（通用、快捷键与关于）页内分段
public enum OmniSettingsGeneralAboutSegment: String, CaseIterable, Identifiable, Sendable, Hashable {
    case preferences
    case hotKeys
    case backupAndAbout

    public var id: String { rawValue }
    public var l10nKey: String {
        switch self {
        case .preferences: return "settings.seg.sysPreferences"
        case .hotKeys: return "settings.seg.sysHotKeys"
        case .backupAndAbout: return "settings.seg.sysBackupAbout"
        }
    }
}

/// 设置项全局搜索索引条目
public struct OmniSettingsSearchItem: Identifiable, Sendable, Hashable {
    public let id: String
    public let channel: OmniSettingsChannel
    public let segmentID: String?
    public let segmentL10nKey: String?
    public let titleKey: String
    public let subtitleKey: String?
    public let keywords: [String]

    public init(
        id: String,
        channel: OmniSettingsChannel,
        segmentID: String? = nil,
        segmentL10nKey: String? = nil,
        titleKey: String,
        subtitleKey: String? = nil,
        keywords: [String]
    ) {
        self.id = id
        self.channel = channel
        self.segmentID = segmentID
        self.segmentL10nKey = segmentL10nKey
        self.titleKey = titleKey
        self.subtitleKey = subtitleKey
        self.keywords = keywords
    }
}

/// 跨频道全局设置检索引擎
public enum OmniSettingsSearchEngine {
    public static let catalog: [OmniSettingsSearchItem] = [
        // 1. 菜单栏与图标
        OmniSettingsSearchItem(
            id: "primary-icon-style",
            channel: .menuBarAndIcons,
            segmentID: OmniSettingsMenuBarSegment.primaryIcon.rawValue,
            segmentL10nKey: OmniSettingsMenuBarSegment.primaryIcon.l10nKey,
            titleKey: "settings.section.primaryIconStyle",
            subtitleKey: "settings.hint.primaryIconStyle",
            keywords: ["主图标", "双豁口", "方环", "双弧", "圆环", "primary icon", "squircle", "torus", "dock"]
        ),
        OmniSettingsSearchItem(
            id: "icon-size-stroke",
            channel: .menuBarAndIcons,
            segmentID: OmniSettingsMenuBarSegment.primaryIcon.rawValue,
            segmentL10nKey: OmniSettingsMenuBarSegment.primaryIcon.l10nKey,
            titleKey: "settings.section.iconSize",
            subtitleKey: "settings.hint.iconSize",
            keywords: ["图标尺寸", "大小", "粗细", "线宽", "显示位置", "size", "stroke", "placement", "menubar"]
        ),
        OmniSettingsSearchItem(
            id: "slot-mapping",
            channel: .menuBarAndIcons,
            segmentID: OmniSettingsMenuBarSegment.primaryIcon.rawValue,
            segmentL10nKey: OmniSettingsMenuBarSegment.primaryIcon.l10nKey,
            titleKey: "settings.section.ringBattery",
            subtitleKey: "settings.hint.ringBattery",
            keywords: ["外环", "中心", "底部", "圆点", "音量指示", "槽位", "slot", "outer ring", "center", "dots"]
        ),
        OmniSettingsSearchItem(
            id: "multi-capsules",
            channel: .menuBarAndIcons,
            segmentID: OmniSettingsMenuBarSegment.capsules.rawValue,
            segmentL10nKey: OmniSettingsMenuBarSegment.capsules.l10nKey,
            titleKey: "settings.section.multiCapsule",
            subtitleKey: "settings.hint.multiCapsule",
            keywords: ["多胶囊", "刘海", "排序", "cpu", "gpu", "ram", "悬停", "右键", "capsule", "notch", "hover"]
        ),
        OmniSettingsSearchItem(
            id: "icon-designer-guide",
            channel: .menuBarAndIcons,
            segmentID: OmniSettingsMenuBarSegment.paletteAndGuide.rawValue,
            segmentL10nKey: OmniSettingsMenuBarSegment.paletteAndGuide.l10nKey,
            titleKey: "designer.stage.title",
            subtitleKey: "settings.toolbar.iconGuide",
            keywords: ["调色板", "自定义颜色", "hex", "图标设计器", "图标指南", "图鉴", "palette", "designer", "guide"]
        ),

        // 2. 主题与控制台
        OmniSettingsSearchItem(
            id: "visual-themes",
            channel: .themeAndConsole,
            segmentID: OmniSettingsThemeConsoleSegment.theme.rawValue,
            segmentL10nKey: OmniSettingsThemeConsoleSegment.theme.l10nKey,
            titleKey: "settings.general.section.visualTheme",
            subtitleKey: "settings.hint.visualTheme",
            keywords: ["主题", "液态玻璃", "强调色", "背景材质", "经典", "极光", "theme", "liquid glass", "accent", "backdrop"]
        ),
        OmniSettingsSearchItem(
            id: "console-panel-layout",
            channel: .themeAndConsole,
            segmentID: OmniSettingsThemeConsoleSegment.console.rawValue,
            segmentL10nKey: OmniSettingsThemeConsoleSegment.console.l10nKey,
            titleKey: "settings.panel.section.sizePreset",
            subtitleKey: "settings.hint.panelSizePreset",
            keywords: ["控制台", "面板尺寸", "模块排序", "记住路由", "panel", "size", "order", "route"]
        ),
        OmniSettingsSearchItem(
            id: "scroll-wheel-volume",
            channel: .themeAndConsole,
            segmentID: OmniSettingsThemeConsoleSegment.console.rawValue,
            segmentL10nKey: OmniSettingsThemeConsoleSegment.console.l10nKey,
            titleKey: "settings.panel.section.scroll",
            subtitleKey: "settings.hint.panelScroll",
            keywords: ["滚轮", "音量", "步长", "反转", "提示音", "scroll", "wheel", "volume", "step"]
        ),

        // 3. 电源与防休眠
        OmniSettingsSearchItem(
            id: "battery-awake",
            channel: .powerAndAwake,
            titleKey: "settings.battery.section.detailsAndAwake",
            subtitleKey: "settings.hint.powerFlowSection",
            keywords: ["电池", "防休眠", "保活", "合盖", "低电量", "电源流向", "awake", "battery", "clamshell", "power"]
        ),
        OmniSettingsSearchItem(
            id: "hardware-charge-limit",
            channel: .powerAndAwake,
            titleKey: "settings.battery.section.chargeLimit",
            subtitleKey: "settings.hint.chargeLimit",
            keywords: ["充电上限", "充电保护", "80%", "smc", "充满", "charge limit", "protection"]
        ),
        OmniSettingsSearchItem(
            id: "power-helper-daemon",
            channel: .powerAndAwake,
            titleKey: "settings.powerHelper.section",
            subtitleKey: "settings.powerHelper.hint",
            keywords: ["特权", "守护进程", "helper", "powerhelper", "smappservice", "低电量模式", "高功率", "low power"]
        ),
        OmniSettingsSearchItem(
            id: "refresh-cadence-battery",
            channel: .powerAndAwake,
            titleKey: "settings.general.section.refresh",
            subtitleKey: "settings.hint.refreshInterval",
            keywords: ["刷新", "采样间隔", "功耗", "refresh", "interval", "polling"]
        ),

        // 4. 外设、显示与网络
        OmniSettingsSearchItem(
            id: "bluetooth-audio",
            channel: .hardwareAndNetwork,
            segmentID: OmniSettingsHardwareNetworkSegment.audioBluetooth.rawValue,
            segmentL10nKey: OmniSettingsHardwareNetworkSegment.audioBluetooth.l10nKey,
            titleKey: "settings.section.bluetoothAudio",
            subtitleKey: "settings.hint.bluetoothAudio",
            keywords: ["蓝牙", "耳机", "airpods", "接管", "音频输出", "麦克风", "音量", "bluetooth", "audio", "mic", "output"]
        ),
        OmniSettingsSearchItem(
            id: "external-displays-ddc",
            channel: .hardwareAndNetwork,
            segmentID: OmniSettingsHardwareNetworkSegment.displays.rawValue,
            segmentL10nKey: OmniSettingsHardwareNetworkSegment.displays.l10nKey,
            titleKey: "settings.section.displays",
            subtitleKey: "settings.hint.displays",
            keywords: ["显示器", "外接屏", "ddc", "亮度", "对比度", "gamma", "betterdisplay", "display", "monitor", "brightness"]
        ),
        OmniSettingsSearchItem(
            id: "network-wifi-proxy",
            channel: .hardwareAndNetwork,
            segmentID: OmniSettingsHardwareNetworkSegment.network.rawValue,
            segmentL10nKey: OmniSettingsHardwareNetworkSegment.network.l10nKey,
            titleKey: "section.network",
            subtitleKey: "settings.hint.localIP",
            keywords: ["网络", "wifi", "wi-fi", "定位权限", "vpn", "代理", "测速", "ip", "network", "proxy", "location"]
        ),

        // 5. 性能与传感器
        OmniSettingsSearchItem(
            id: "system-vitals-sensors",
            channel: .performanceAndSensors,
            titleKey: "section.systemVitals",
            subtitleKey: "settings.hint.temperatureMonitoring",
            keywords: ["性能", "遥测", "传感器", "cpu", "gpu", "内存", "温度", "applesmc", "fps", "磁盘", "vitals", "sensor", "temperature"]
        ),
        OmniSettingsSearchItem(
            id: "input-source-speed-unit",
            channel: .performanceAndSensors,
            titleKey: "settings.input.section.label",
            subtitleKey: "settings.hint.pinyinLabel",
            keywords: ["输入法", "拼音", "中", "网速单位", "input", "keyboard", "speed", "unit"]
        ),

        // 6. 剪贴板
        OmniSettingsSearchItem(
            id: "clipboard-storage-preview",
            channel: .clipboard,
            segmentID: OmniSettingsClipboardSegment.generalAndUI.rawValue,
            segmentL10nKey: OmniSettingsClipboardSegment.generalAndUI.l10nKey,
            titleKey: "settings.clipboard.card.storage",
            subtitleKey: "settings.clipboard.card.appearance",
            keywords: ["剪贴板", "历史", "sqlite", "容量", "悬浮", "预览", "清空", "clipboard", "history", "preview"]
        ),
        OmniSettingsSearchItem(
            id: "clipboard-shortcuts-ignore",
            channel: .clipboard,
            segmentID: OmniSettingsClipboardSegment.shortcutsAndPrivacy.rawValue,
            segmentL10nKey: OmniSettingsClipboardSegment.shortcutsAndPrivacy.l10nKey,
            titleKey: "settings.clipboard.card.ignore",
            subtitleKey: "settings.clipboard.card.general",
            keywords: ["剪贴板", "忽略", "正则", "隐私", "纯文本", "粘贴", "1password", "clipboard", "ignore", "regex", "privacy"]
        ),

        // 7. 场景、自动化与 AI
        OmniSettingsSearchItem(
            id: "scenes-desk-profiles",
            channel: .automationAndAI,
            segmentID: OmniSettingsAutomationAISegment.scenesAndRules.rawValue,
            segmentL10nKey: OmniSettingsAutomationAISegment.scenesAndRules.l10nKey,
            titleKey: "settings.deskProfile.sectionTitle",
            subtitleKey: "settings.deskProfile.hint",
            keywords: ["场景", "工位", "办公", "居家", "演示", "自动切换", "scene", "profile", "desk"]
        ),
        OmniSettingsSearchItem(
            id: "automation-rules",
            channel: .automationAndAI,
            segmentID: OmniSettingsAutomationAISegment.scenesAndRules.rawValue,
            segmentL10nKey: OmniSettingsAutomationAISegment.scenesAndRules.l10nKey,
            titleKey: "settings.automation.sectionTitle",
            subtitleKey: "settings.automation.hint",
            keywords: ["自动化", "触发", "规则", "联动", "automation", "trigger", "rule"]
        ),
        OmniSettingsSearchItem(
            id: "work-break-reminder",
            channel: .automationAndAI,
            segmentID: OmniSettingsAutomationAISegment.workBreak.rawValue,
            segmentL10nKey: OmniSettingsAutomationAISegment.workBreak.l10nKey,
            titleKey: "workBreak.title",
            subtitleKey: "workBreak.subtitle",
            keywords: ["工作休息提醒", "休息", "久坐", "护眼", "饮水", "通知", "提醒", "break", "rest", "water", "eye", "reminder", "sedentary"]
        ),
        OmniSettingsSearchItem(
            id: "apple-intelligence",
            channel: .automationAndAI,
            segmentID: OmniSettingsAutomationAISegment.aiAndPlugins.rawValue,
            segmentL10nKey: OmniSettingsAutomationAISegment.aiAndPlugins.l10nKey,
            titleKey: "settings.ai.sectionTitle",
            subtitleKey: "settings.ai.hint",
            keywords: ["ai", "苹果智能", "apple intelligence", "foundationmodels", "快捷指令", "shortcuts", "appintents"]
        ),
        OmniSettingsSearchItem(
            id: "local-json-plugins",
            channel: .automationAndAI,
            segmentID: OmniSettingsAutomationAISegment.aiAndPlugins.rawValue,
            segmentL10nKey: OmniSettingsAutomationAISegment.aiAndPlugins.l10nKey,
            titleKey: "settings.section.localPlugin",
            subtitleKey: "settings.hint.localPlugin",
            keywords: ["json", "插件", "自定义", "模板", "git", "docker", "pomodoro", "ci", "llm", "plugin"]
        ),

        // 8. 通用、快捷键与关于
        OmniSettingsSearchItem(
            id: "language-launch-startup",
            channel: .generalAndAbout,
            segmentID: OmniSettingsGeneralAboutSegment.preferences.rawValue,
            segmentL10nKey: OmniSettingsGeneralAboutSegment.preferences.l10nKey,
            titleKey: "settings.general.section.startup",
            subtitleKey: "settings.section.language",
            keywords: ["语言", "开机", "自启", "新手引导", "系统设置", "language", "launch", "login", "onboarding"]
        ),
        OmniSettingsSearchItem(
            id: "global-hotkeys",
            channel: .generalAndAbout,
            segmentID: OmniSettingsGeneralAboutSegment.hotKeys.rawValue,
            segmentL10nKey: OmniSettingsGeneralAboutSegment.hotKeys.l10nKey,
            titleKey: "settings.general.section.hotKeys",
            subtitleKey: "settings.hint.hotKeys",
            keywords: ["快捷键", "热键", "截图", "ocr", "静音", "hotkey", "shortcut", "keybinding"]
        ),
        OmniSettingsSearchItem(
            id: "backup-import-export-about",
            channel: .generalAndAbout,
            segmentID: OmniSettingsGeneralAboutSegment.backupAndAbout.rawValue,
            segmentL10nKey: OmniSettingsGeneralAboutSegment.backupAndAbout.l10nKey,
            titleKey: "settings.section.about",
            subtitleKey: "settings.about.section.transfer",
            keywords: ["导出", "导入", "备份", "关于", "版本", "更新", "官网", "网站", "隐私", "隐私政策", "服务条款", "开源协议", "apache", "sparkle", "export", "import", "about", "update", "website", "privacy", "terms", "license", "torus.lunvexai.com"]
        )
    ]

    /// 基于当前语言本地化标题与多关键词进行大小写不敏感检索（多词按 AND 匹配）
    public static func search(
        _ rawQuery: String,
        localize: (String) -> String
    ) -> [OmniSettingsSearchItem] {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return [] }
        let tokens = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !tokens.isEmpty else { return [] }

        return catalog.compactMap { item -> (item: OmniSettingsSearchItem, score: Int)? in
            let title = localize(item.titleKey).lowercased()
            let subtitle = item.subtitleKey.map { localize($0).lowercased() } ?? ""
            let channelName = localize(item.channel.l10nKey).lowercased()
            let segmentName = item.segmentL10nKey.map { localize($0).lowercased() } ?? ""
            let joinedKeywords = item.keywords.joined(separator: " ").lowercased()
            let haystack = "\(title) \(subtitle) \(channelName) \(segmentName) \(joinedKeywords)"

            for token in tokens where !haystack.contains(token) {
                return nil
            }

            var score = 0
            for token in tokens {
                if title.contains(token) { score += 10 }
                if channelName.contains(token) { score += 5 }
                if joinedKeywords.contains(token) { score += 3 }
                if subtitle.contains(token) { score += 2 }
            }
            return (item, score)
        }
        .sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.item.id < rhs.item.id
        }
        .map(\.item)
    }
}
