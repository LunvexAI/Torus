import Foundation

/// `⌘K` 快捷命令分类
public enum OmniCommandCategory: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case audio
    case bluetooth
    case awake
    case display
    case profile
    case capsule
    case snippet
    case system
    case ai

    public var id: String { rawValue }
}

/// 可在控制台 `⌘K` 命令栏直接执行的强类型动作
public enum OmniCommandAction: Sendable, Equatable, Hashable {
    case selectOutputDevice(UInt32)
    case toggleOutputMute
    case selectInputDevice(UInt32)
    case toggleInputMute
    case toggleBluetoothPeripheral(id: String, connect: Bool)
    case engageAwake(mode: OmniAwakeMode, durationSeconds: Int?)
    case disengageAwake
    case setDisplayBrightness(displayID: UInt32, brightness: Double)
    case setDisplayInputSource(displayID: UInt32, inputSource: OmniDDCInputSource)
    case applySceneProfile(OmniSceneProfile)
    case applyDeskProfile(id: UUID)
    case toggleCapsule(OmniMenuBarCapsuleKind)
    case pasteSnippet(id: UUID)
    case openClipboardPanel
    case openSettings
    case lockScreen
    case toggleSystemDarkMode
    case toggleNightShift
    case startScreenCleaning
    case runHardwareAIDiagnosis
}

/// 命令面板条目
public struct OmniCommandItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let category: OmniCommandCategory
    public let keywords: [String]
    public let symbolName: String
    public let action: OmniCommandAction

    public init(
        id: String,
        title: String,
        subtitle: String,
        category: OmniCommandCategory,
        keywords: [String] = [],
        symbolName: String,
        action: OmniCommandAction
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.category = category
        self.keywords = keywords
        self.symbolName = symbolName
        self.action = action
    }
}

/// 控制台内 `⌘K` / `/` 快捷命令索引、模糊匹配与确定性自然语言解析引擎
public enum OmniCommandPaletteEngine: Sendable {
    /// 基于当前系统实时硬件状态与常用片段构建命令目录
    public static func buildCatalog(
        scene: OmniSceneState,
        snippets: [OmniClipboardSnippet] = [],
        aiAvailable: Bool = false
    ) -> [OmniCommandItem] {
        var items: [OmniCommandItem] = []

        // 1. 情境模式
        items.append(OmniCommandItem(
            id: "profile.desk",
            title: "工作台插电模式",
            subtitle: "切换桌面高性能响应采样并恢复工作台音频",
            category: .profile,
            keywords: ["desk", "work", "profile", "情境", "工作台", "插电"],
            symbolName: "desktopcomputer",
            action: .applySceneProfile(.desk)
        ))
        items.append(OmniCommandItem(
            id: "profile.batterySaver",
            title: "移动省电模式",
            subtitle: "降频后台传感器采集并关闭防休眠以延长续航",
            category: .profile,
            keywords: ["battery", "saver", "eco", "省电", "移动", "续航"],
            symbolName: "leaf.fill",
            action: .applySceneProfile(.batterySaver)
        ))
        items.append(OmniCommandItem(
            id: "profile.presentation",
            title: "演示会议模式",
            subtitle: "屏幕常亮防休眠、静音麦克风并暂停剪贴板隐私记录",
            category: .profile,
            keywords: ["presentation", "meeting", "conference", "演示", "会议", "隐私"],
            symbolName: "person.2.wave.2.fill",
            action: .applySceneProfile(.presentation)
        ))

        for desk in scene.deskProfiles {
            var kws = ["desk", "workspace", "profile", "工作台", "快照", desk.name]
            if let audioName = desk.audioOutputName { kws.append(audioName) }
            for disp in desk.displayBrightnesses { kws.append(disp.displayName) }
            let dispCountDesc = desk.displayBrightnesses.isEmpty ? "当前音频环境" : "\(desk.displayBrightnesses.count) 台外接屏"
            let audioDesc = desk.audioOutputName ?? "默认音频"
            items.append(OmniCommandItem(
                id: "deskProfile.\(desk.id.uuidString)",
                title: "工作台快照：\(desk.name)",
                subtitle: "\(dispCountDesc) · \(audioDesc)",
                category: .profile,
                keywords: kws,
                symbolName: "display.2",
                action: .applyDeskProfile(id: desk.id)
            ))
        }

        // 2. 防休眠控制
        if scene.isAwakeEngaged {
            items.append(OmniCommandItem(
                id: "awake.disengage",
                title: "停止防休眠保活",
                subtitle: "恢复系统正常休眠与熄屏策略",
                category: .awake,
                keywords: ["sleep", "awake", "stop", "cancel", "关闭防休眠", "停止保活"],
                symbolName: "moon.zzz.fill",
                action: .disengageAwake
            ))
        }
        items.append(OmniCommandItem(
            id: "awake.lock.1h",
            title: "开启锁屏保活 1 小时",
            subtitle: "允许显示器息屏同时保持后台任务不休眠",
            category: .awake,
            keywords: ["awake", "1h", "keep", "coffee", "防休眠", "锁屏保活", "1小时"],
            symbolName: "cup.and.saucer.fill",
            action: .engageAwake(mode: .lockScreenAllowed, durationSeconds: 3600)
        ))
        items.append(OmniCommandItem(
            id: "awake.display.2h",
            title: "开启屏幕常亮 2 小时",
            subtitle: "2 小时内阻止系统休眠与屏幕自动熄灭",
            category: .awake,
            keywords: ["awake", "2h", "display", "always", "屏幕常亮", "2小时", "不锁屏"],
            symbolName: "sun.max.fill",
            action: .engageAwake(mode: .displayAlwaysOn, durationSeconds: 7200)
        ))
        items.append(OmniCommandItem(
            id: "awake.lock.indefinite",
            title: "开启无限期防休眠",
            subtitle: "持续保活直至手动关闭或触发低电量安全阈值",
            category: .awake,
            keywords: ["awake", "forever", "infinite", "无限期", "防休眠", "常亮"],
            symbolName: "infinity",
            action: .engageAwake(mode: .lockScreenAllowed, durationSeconds: nil)
        ))

        // 3. 音频与静音
        items.append(OmniCommandItem(
            id: "audio.mute.output",
            title: scene.isMuted ? "取消主音频静音" : "静音系统音频输出",
            subtitle: scene.currentOutputDeviceName,
            category: .audio,
            keywords: ["mute", "sound", "volume", "speaker", "静音", "音量", "外放"],
            symbolName: scene.isMuted ? "speaker.wave.2.fill" : "speaker.slash.fill",
            action: .toggleOutputMute
        ))
        items.append(OmniCommandItem(
            id: "audio.mute.mic",
            title: scene.isInputMuted ? "开启麦克风拾音" : "静音系统麦克风",
            subtitle: scene.currentInputDeviceName,
            category: .audio,
            keywords: ["mic", "microphone", "mute", "会议", "麦克风", "闭麦", "静音"],
            symbolName: scene.isInputMuted ? "mic.fill" : "mic.slash.fill",
            action: .toggleInputMute
        ))

        let hiddenOutputs = Set(scene.hiddenAudioOutputUIDs)
        for dev in scene.outputDevices where !hiddenOutputs.contains(dev.uid) && !dev.isCurrent {
            items.append(OmniCommandItem(
                id: "audio.out.\(dev.uid)",
                title: "切换音频输出：\(dev.name)",
                subtitle: dev.isBluetooth ? "蓝牙音频输出设备" : "本地/外接音频输出",
                category: .audio,
                keywords: ["audio", "output", "speaker", "headphone", "airpods", "切换", "音频", dev.name],
                symbolName: dev.isBluetooth ? "headphones" : "hifispeaker.fill",
                action: .selectOutputDevice(dev.id)
            ))
        }

        let hiddenInputs = Set(scene.hiddenAudioInputUIDs)
        for dev in scene.inputDevices where !hiddenInputs.contains(dev.uid) && !dev.isCurrent {
            items.append(OmniCommandItem(
                id: "audio.in.\(dev.uid)",
                title: "切换麦克风输入：\(dev.name)",
                subtitle: "设为系统默认音频输入设备",
                category: .audio,
                keywords: ["mic", "input", "microphone", "输入", "麦克风", dev.name],
                symbolName: "mic.circle.fill",
                action: .selectInputDevice(dev.id)
            ))
        }

        // 4. 蓝牙外设快连/断开
        let hiddenBT = Set(scene.hiddenBluetoothDeviceIDs)
        for peripheral in scene.connectedPeripherals where !hiddenBT.contains(peripheral.id) {
            let nextConnect = !peripheral.isConnected
            items.append(OmniCommandItem(
                id: "bt.\(peripheral.id)",
                title: "\(nextConnect ? "连接" : "断开")蓝牙设备：\(peripheral.name)",
                subtitle: peripheral.batteryPercent.map { "电量 \($0)%" } ?? (peripheral.isConnected ? "已连接" : "已配对"),
                category: .bluetooth,
                keywords: ["bluetooth", "bt", "connect", "disconnect", "airpods", "蓝牙", peripheral.name],
                symbolName: "dot.radiowaves.left.and.right",
                action: .toggleBluetoothPeripheral(id: peripheral.id, connect: nextConnect)
            ))
        }

        // 5. 外接显示器 DDC/CI 亮度与输入源快捷调节
        let hiddenDisplays = Set(scene.hiddenDisplayIDs)
        for display in scene.ddcDisplays where display.isControlSupported && !hiddenDisplays.contains(display.id) {
            for targetPercent in [30, 50, 70, 100] {
                items.append(OmniCommandItem(
                    id: "ddc.\(display.id).\(targetPercent)",
                    title: "\(display.name) 亮度设为 \(targetPercent)%",
                    subtitle: display.isSoftwareDimming ? "软件 Gamma 调光" : "硬件 DDC/CI 控制",
                    category: .display,
                    keywords: ["display", "brightness", "ddc", "monitor", "显示器", "亮度", display.name, "\(targetPercent)"],
                    symbolName: "sun.min.fill",
                    action: .setDisplayBrightness(displayID: display.id, brightness: Double(targetPercent) / 100.0)
                ))
            }
            if !display.isSoftwareDimming {
                let quickSources: [OmniDDCInputSource] = [.hdmi1, .hdmi2, .displayPort1, .usbC1]
                for src in quickSources {
                    items.append(OmniCommandItem(
                        id: "ddc.input.\(display.id).\(src.rawValue)",
                        title: "\(display.name) 输入源切至 \(src.displayName)",
                        subtitle: "硬件 DDC/CI VCP 0x60 切换信号源",
                        category: .display,
                        keywords: ["display", "input", "source", "ddc", "hdmi", "dp", "usbc", "输入源", "信号源", display.name, src.displayName],
                        symbolName: "cable.connector",
                        action: .setDisplayInputSource(displayID: display.id, inputSource: src)
                    ))
                }
            }
        }

        // 6. Apple Intelligence 本地硬件诊断（仅在可用时出现）
        if aiAvailable {
            items.append(OmniCommandItem(
                id: "ai.diagnose.hardware",
                title: "Apple Intelligence 硬件耗电与卡顿诊断",
                subtitle: "端侧离线分析当前 CPU、内存与高耗能进程",
                category: .ai,
                keywords: ["ai", "apple intelligence", "diagnose", "cpu", "battery", "诊断", "卡顿", "耗电", "智能"],
                symbolName: "sparkles",
                action: .runHardwareAIDiagnosis
            ))
        }

        // 7. 菜单栏多胶囊快速显隐切换
        for kind in OmniMenuBarCapsuleKind.optionalKinds {
            let enabled = scene.isCapsuleEnabled(kind)
            items.append(OmniCommandItem(
                id: "capsule.\(kind.rawValue)",
                title: "\(enabled ? "隐藏" : "显示")菜单栏「\(kind.rawValue)」胶囊",
                subtitle: enabled ? "当前已在菜单栏展示" : "当前已隐藏，一键添加到菜单栏",
                category: .capsule,
                keywords: ["capsule", "menubar", "toggle", "胶囊", "菜单栏", kind.rawValue],
                symbolName: "menubar.rectangle",
                action: .toggleCapsule(kind)
            ))
        }

        // 8. 剪贴板常用片段直贴
        for snippet in snippets.prefix(24) {
            let kwSuffix = snippet.keyword.isEmpty ? "" : " · \(snippet.keyword)"
            items.append(OmniCommandItem(
                id: "snippet.\(snippet.id.uuidString)",
                title: "粘贴片段：\(snippet.displayTitle)",
                subtitle: "\(snippet.content.prefix(44))\(kwSuffix)",
                category: .snippet,
                keywords: ["snippet", "paste", "clipboard", "片段", "粘贴", snippet.title, snippet.keyword, snippet.content],
                symbolName: "text.badge.plus",
                action: .pasteSnippet(id: snippet.id)
            ))
        }

        // 9. 系统与效率窗口快捷操作
        items.append(OmniCommandItem(
            id: "system.clipboard",
            title: "打开独立剪贴板工作台",
            subtitle: "搜索剪贴板历史、OCR 识字与常用片段",
            category: .system,
            keywords: ["clipboard", "paste", "ocr", "剪贴板", "历史"],
            symbolName: "doc.on.clipboard",
            action: .openClipboardPanel
        ))
        items.append(OmniCommandItem(
            id: "system.darkmode",
            title: "切换系统深色 / 浅色外观",
            subtitle: "立即切换 macOS 全局外观主题",
            category: .system,
            keywords: ["dark", "light", "appearance", "theme", "深色", "浅色", "夜间"],
            symbolName: "circle.lefthalf.filled",
            action: .toggleSystemDarkMode
        ))
        items.append(OmniCommandItem(
            id: "system.nightshift",
            title: "切换夜览 (Night Shift)",
            subtitle: "开启或关闭 macOS 护眼暖色夜览滤镜",
            category: .system,
            keywords: ["night", "shift", "nightshift", "护眼", "夜览", "暖色"],
            symbolName: "sun.haze.fill",
            action: .toggleNightShift
        ))
        items.append(OmniCommandItem(
            id: "system.cleanscreen",
            title: "开启清洁屏幕模式",
            subtitle: "全屏黑屏遮罩并锁定误触按键，方便擦拭屏幕与键盘",
            category: .system,
            keywords: ["clean", "screen", "keyboard", "wipe", "清洁", "擦屏", "锁键盘", "黑屏"],
            symbolName: "sparkles.rectangle.stack.fill",
            action: .startScreenCleaning
        ))
        items.append(OmniCommandItem(
            id: "system.lock",
            title: "立即锁定屏幕",
            subtitle: "触发 macOS 锁屏保护",
            category: .system,
            keywords: ["lock", "screen", "锁屏", "离开"],
            symbolName: "lock.fill",
            action: .lockScreen
        ))
        items.append(OmniCommandItem(
            id: "system.settings",
            title: "打开 Torus 设置中心",
            subtitle: "配置图标样式、自动化规则与硬件选项",
            category: .system,
            keywords: ["settings", "preferences", "设置", "偏好"],
            symbolName: "gearshape.fill",
            action: .openSettings
        ))

        return items
    }

    /// 多词令牌 + 前缀/包含混合打分检索
    public static func search(
        query: String,
        in items: [OmniCommandItem],
        limit: Int = 8
    ) -> [OmniCommandItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return Array(items.prefix(max(1, limit)))
        }
        let tokens = trimmed
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
        guard !tokens.isEmpty else {
            return Array(items.prefix(max(1, limit)))
        }

        var scored: [(item: OmniCommandItem, score: Int)] = []
        scored.reserveCapacity(items.count)

        for item in items {
            let lowerTitle = item.title.lowercased()
            let lowerSub = item.subtitle.lowercased()
            let lowerKeys = item.keywords.map { $0.lowercased() }

            var totalScore = 0
            var matchedAllTokens = true

            for token in tokens {
                var tokenScore = 0
                if lowerTitle == token {
                    tokenScore = 120
                } else if lowerTitle.hasPrefix(token) {
                    tokenScore = 95
                } else if lowerTitle.contains(token) {
                    tokenScore = 72
                } else if lowerKeys.contains(where: { $0 == token }) {
                    tokenScore = 88
                } else if lowerKeys.contains(where: { $0.hasPrefix(token) }) {
                    tokenScore = 66
                } else if lowerKeys.contains(where: { $0.contains(token) }) {
                    tokenScore = 48
                } else if lowerSub.contains(token) {
                    tokenScore = 30
                } else {
                    matchedAllTokens = false
                    break
                }
                totalScore += tokenScore
            }

            if matchedAllTokens && totalScore > 0 {
                scored.append((item, totalScore))
            }
        }

        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.item.title < rhs.item.title
            }
            .prefix(max(1, limit))
            .map(\.item)
    }

    /// 端侧未启用 Apple Intelligence 时的确定性本地自然语言意图解析兜底（支持常见中英文多指令）
    public static func parseNaturalLanguageFallback(
        query: String,
        scene: OmniSceneState
    ) -> [OmniCommandAction] {
        let lower = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return [] }

        var actions: [OmniCommandAction] = []

        if lower.contains("开会") || lower.contains("会议") || lower.contains("演示") || lower.contains("meeting") || lower.contains("presentation") {
            actions.append(.applySceneProfile(.presentation))
        } else if lower.contains("省电") || lower.contains("续航") || lower.contains("battery saver") {
            actions.append(.applySceneProfile(.batterySaver))
        } else if lower.contains("工作台") || lower.contains("desk mode") {
            actions.append(.applySceneProfile(.desk))
        }

        if lower.contains("取消闭麦") || lower.contains("开启麦克风") || lower.contains("打开麦克风") || lower.contains("解除闭麦") || lower.contains("unmute mic") {
            if scene.isInputMuted { actions.append(.toggleInputMute) }
        } else if lower.contains("闭麦") || lower.contains("静音麦克风") || lower.contains("关麦") || lower.contains("mute mic") {
            if !scene.isInputMuted { actions.append(.toggleInputMute) }
        }

        if lower.contains("取消静音") || lower.contains("解除静音") || lower.contains("打开声音") || lower.contains("unmute") {
            if scene.isMuted { actions.append(.toggleOutputMute) }
        } else if (lower.contains("静音") && !lower.contains("静音麦克风")) || (lower.contains("mute") && !lower.contains("mute mic")) {
            if !scene.isMuted { actions.append(.toggleOutputMute) }
        }

        if lower.contains("取消防休眠") || lower.contains("关闭防休眠") || lower.contains("停止防休眠") || lower.contains("停止保活") || lower.contains("stop awake") || lower.contains("disable awake") {
            if scene.isAwakeEngaged { actions.append(.disengageAwake) }
        } else if lower.contains("防休眠") || lower.contains("保活") || lower.contains("常亮") || lower.contains("别锁屏") || lower.contains("不锁屏") || lower.contains("keep awake") {
            let duration: Int? = {
                if lower.contains("无限期") || lower.contains("永久") || lower.contains("indefinite") { return nil }
                if lower.contains("30分") || lower.contains("30m") || lower.contains("半小时") { return 1800 }
                if lower.contains("8小时") || lower.contains("8h") { return 28800 }
                if lower.contains("6小时") || lower.contains("6h") { return 21600 }
                if lower.contains("5小时") || lower.contains("5h") { return 18000 }
                if lower.contains("4小时") || lower.contains("4h") { return 14400 }
                if lower.contains("3小时") || lower.contains("3h") { return 10800 }
                if lower.contains("2小时") || lower.contains("2h") { return 7200 }
                if lower.contains("1小时") || lower.contains("1h") { return 3600 }
                return 3600
            }()
            let mode: OmniAwakeMode = (lower.contains("常亮") || lower.contains("不息屏") || lower.contains("不熄屏")) ? .displayAlwaysOn : .lockScreenAllowed
            actions.append(.engageAwake(mode: mode, durationSeconds: duration))
        }

        // 外接显示器亮度与输入源快捷调节
        let hiddenDisplays = Set(scene.hiddenDisplayIDs)
        if let display = scene.ddcDisplays.first(where: { $0.isControlSupported && !hiddenDisplays.contains($0.id) }) {
            if lower.contains("亮度") || lower.contains("brightness") || lower.contains("调亮") || lower.contains("调暗") {
                if let pct = extractFirstPercentage(in: lower) {
                    let clamped = max(5, min(100, pct))
                    actions.append(.setDisplayBrightness(displayID: display.id, brightness: Double(clamped) / 100.0))
                } else if lower.contains("调亮") || lower.contains("brighter") {
                    let next = min(1.0, max(0.05, display.brightness + 0.15))
                    actions.append(.setDisplayBrightness(displayID: display.id, brightness: next))
                } else if lower.contains("调暗") || lower.contains("dim") {
                    let next = max(0.05, display.brightness - 0.15)
                    actions.append(.setDisplayBrightness(displayID: display.id, brightness: next))
                }
            }
            if !display.isSoftwareDimming && (lower.contains("输入源") || lower.contains("信号源") || lower.contains("切到") || lower.contains("switch input")) {
                if lower.contains("hdmi 2") || lower.contains("hdmi2") {
                    actions.append(.setDisplayInputSource(displayID: display.id, inputSource: .hdmi2))
                } else if lower.contains("hdmi") {
                    actions.append(.setDisplayInputSource(displayID: display.id, inputSource: .hdmi1))
                } else if lower.contains("dp 2") || lower.contains("dp2") || lower.contains("displayport 2") {
                    actions.append(.setDisplayInputSource(displayID: display.id, inputSource: .displayPort2))
                } else if lower.contains("dp") || lower.contains("displayport") {
                    actions.append(.setDisplayInputSource(displayID: display.id, inputSource: .displayPort1))
                } else if lower.contains("usb-c") || lower.contains("type-c") || lower.contains("usbc") {
                    actions.append(.setDisplayInputSource(displayID: display.id, inputSource: .usbC1))
                }
            }
        }

        // 匹配音频输出设备切换（如 AirPods / 扬声器 / 设备原名）
        let hiddenOutputs = Set(scene.hiddenAudioOutputUIDs)
        if lower.contains("切换") || lower.contains("声音") || lower.contains("音频") || lower.contains("airpods") || lower.contains("耳机") || lower.contains("扬声器") || lower.contains("switch") {
            let candidates = scene.outputDevices.filter { !hiddenOutputs.contains($0.uid) && !$0.isCurrent }
            if let matched = candidates.first(where: { lower.contains($0.name.lowercased()) })
                ?? (lower.contains("airpods") ? candidates.first(where: { $0.name.lowercased().contains("airpods") }) : nil)
                ?? ((lower.contains("扬声器") || lower.contains("外放")) ? candidates.first(where: { $0.name.lowercased().contains("speaker") || $0.name.contains("扬声器") }) : nil) {
                actions.append(.selectOutputDevice(matched.id))
            }
        }

        if lower.contains("夜览") || lower.contains("护眼") || lower.contains("night shift") || lower.contains("nightshift") {
            actions.append(.toggleNightShift)
        }

        if lower.contains("深色模式") || lower.contains("暗黑模式") || lower.contains("浅色模式") || lower.contains("夜间模式") || lower.contains("dark mode") || lower.contains("light mode") {
            actions.append(.toggleSystemDarkMode)
        }

        if lower.contains("清洁屏幕") || lower.contains("擦屏幕") || lower.contains("clean screen") {
            actions.append(.startScreenCleaning)
        }

        if lower.contains("诊断") || lower.contains("卡顿") || lower.contains("为什么这么慢") || lower.contains("diagnose") {
            actions.append(.runHardwareAIDiagnosis)
        }

        if lower.contains("锁屏") && !lower.contains("别锁屏") && !lower.contains("不锁屏") && !lower.contains("锁屏保活") {
            actions.append(.lockScreen)
        }

        return actions
    }

    private static func extractFirstPercentage(in text: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: "(100|[1-9]?\\d)\\s*%?", options: []) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        for match in regex.matches(in: text, options: [], range: range) {
            if let r = Range(match.range(at: 1), in: text), let value = Int(text[r]) {
                if value >= 5 && value <= 100 {
                    return value
                }
            }
        }
        return nil
    }
}
