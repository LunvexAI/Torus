import Foundation
import Darwin
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple Intelligence 端侧运行环境诊断快照（用于真实排查架构/系统/区域资格问题）
public struct OmniAppleIntelligenceDiagnostics: Sendable, Equatable, Hashable {
    public let osVersionString: String
    public let hardwareModel: String
    public let cpuArchitecture: String
    public let isRosettaTranslated: Bool
    public let isVirtualMachine: Bool
    public let localeIdentifier: String
    public let supportsCurrentLocale: Bool
    public let rawAvailability: String
    public let runtimeProbeVerified: Bool
    public let permissiveAvailability: String
    public let contentTaggingAvailable: Bool
    public let lastProbeError: String?

    public init(
        osVersionString: String,
        hardwareModel: String = "unknown",
        cpuArchitecture: String,
        isRosettaTranslated: Bool,
        isVirtualMachine: Bool = false,
        localeIdentifier: String,
        supportsCurrentLocale: Bool = false,
        rawAvailability: String,
        runtimeProbeVerified: Bool,
        permissiveAvailability: String = "unknown",
        contentTaggingAvailable: Bool = false,
        lastProbeError: String? = nil
    ) {
        self.osVersionString = osVersionString
        self.hardwareModel = hardwareModel
        self.cpuArchitecture = cpuArchitecture
        self.isRosettaTranslated = isRosettaTranslated
        self.isVirtualMachine = isVirtualMachine
        self.localeIdentifier = localeIdentifier
        self.supportsCurrentLocale = supportsCurrentLocale
        self.rawAvailability = rawAvailability
        self.runtimeProbeVerified = runtimeProbeVerified
        self.permissiveAvailability = permissiveAvailability
        self.contentTaggingAvailable = contentTaggingAvailable
        self.lastProbeError = lastProbeError
    }

    public var summaryLine: String {
        let archDisplay = isRosettaTranslated ? "\(cpuArchitecture)/Rosetta2" : cpuArchitecture
        let vmTag = isVirtualMachine ? " · VM" : ""
        let probeSuffix = runtimeProbeVerified ? " · probe:OK" : ""
        let errSuffix = lastProbeError.flatMap { $0.isEmpty ? nil : " · lastErr:\($0)" } ?? ""
        return "macOS \(osVersionString) · \(hardwareModel) · \(archDisplay)\(vmTag) · \(localeIdentifier) · localeOK:\(supportsCurrentLocale) · raw:\(rawAvailability) · permissive:\(permissiveAvailability) · tagging:\(contentTaggingAvailable)\(probeSuffix)\(errSuffix)"
    }
}

/// Apple Intelligence 端侧大语言模型实时可用性状态（绝不伪造，严格映射系统状态）
public enum OmniAppleIntelligenceStatus: Sendable, Equatable, Hashable {
    case available
    case requiresMacOS26
    case deviceNotEligible
    case notEnabled
    case modelNotReady
    case unavailable(String)

    public var isAvailable: Bool {
        self == .available
    }
}

/// Apple Intelligence 端侧调用错误
public enum OmniAppleIntelligenceError: Error, Sendable, Equatable {
    case unavailable(OmniAppleIntelligenceStatus)
    case emptyInput
    case contextTooLong
    case guardrailBlocked
    case modelBusy
    case timedOut
    case generationFailed(String)

    public var localizedDiagnosticKey: String {
        switch self {
        case .unavailable, .emptyInput:
            return "toast.aiUnavailable"
        case .contextTooLong:
            return "settings.ai.error.contextTooLong"
        case .guardrailBlocked:
            return "settings.ai.error.guardrailBlocked"
        case .modelBusy:
            return "settings.ai.status.modelNotReady"
        case .timedOut:
            return "settings.ai.selfTest.timeout"
        case .generationFailed:
            return "settings.ai.error.generationFailedFormat"
        }
    }
}

/// `⌘K` 自然语言意图解析结构化结果
public struct OmniAICommandIntentPlan: Sendable, Equatable, Hashable {
    public let profile: OmniSceneProfile?
    public let awakeHours: Int?
    public let awakeMode: OmniAwakeMode?
    public let disengageAwake: Bool
    public let muteOutput: Bool?
    public let muteMicrophone: Bool?
    public let targetAudioKeyword: String?
    public let brightnessPercent: Int?
    public let runHardwareDiagnosis: Bool
    public let toggleNightShift: Bool
    public let toggleDarkMode: Bool
    public let startScreenCleaning: Bool
    public let targetInputSource: OmniDDCInputSource?
    public let summary: String

    public init(
        profile: OmniSceneProfile? = nil,
        awakeHours: Int? = nil,
        awakeMode: OmniAwakeMode? = nil,
        disengageAwake: Bool = false,
        muteOutput: Bool? = nil,
        muteMicrophone: Bool? = nil,
        targetAudioKeyword: String? = nil,
        brightnessPercent: Int? = nil,
        runHardwareDiagnosis: Bool = false,
        toggleNightShift: Bool = false,
        toggleDarkMode: Bool = false,
        startScreenCleaning: Bool = false,
        targetInputSource: OmniDDCInputSource? = nil,
        summary: String = ""
    ) {
        self.profile = profile
        self.awakeHours = awakeHours
        self.awakeMode = awakeMode
        self.disengageAwake = disengageAwake
        self.muteOutput = muteOutput
        self.muteMicrophone = muteMicrophone
        self.targetAudioKeyword = targetAudioKeyword
        self.brightnessPercent = brightnessPercent
        self.runHardwareDiagnosis = runHardwareDiagnosis
        self.toggleNightShift = toggleNightShift
        self.toggleDarkMode = toggleDarkMode
        self.startScreenCleaning = startScreenCleaning
        self.targetInputSource = targetInputSource
        self.summary = summary
    }

    /// 将 AI 结构化意图映射为确定性的本地强类型控制动作
    public func toCommandActions(scene: OmniSceneState) -> [OmniCommandAction] {
        var resolved: [OmniCommandAction] = []
        if let profile {
            resolved.append(.applySceneProfile(profile))
        }
        if disengageAwake {
            if scene.isAwakeEngaged {
                resolved.append(.disengageAwake)
            }
        } else if (awakeHours ?? 0) > 0 || awakeMode != nil {
            let clampedHours = max(1, min(8, awakeHours ?? 1))
            let mode: OmniAwakeMode = awakeMode ?? (profile == .presentation ? .displayAlwaysOn : .lockScreenAllowed)
            resolved.append(.engageAwake(mode: mode, durationSeconds: clampedHours * 3600))
        }
        if let muteOutput, muteOutput != scene.isMuted {
            resolved.append(.toggleOutputMute)
        }
        if let muteMicrophone, muteMicrophone != scene.isInputMuted {
            resolved.append(.toggleInputMute)
        }
        if let audioKw = targetAudioKeyword?.trimmingCharacters(in: .whitespacesAndNewlines),
           !audioKw.isEmpty {
            let lowerKw = audioKw.lowercased()
            let hidden = Set(scene.hiddenAudioOutputUIDs)
            if let match = scene.outputDevices.first(where: { !hidden.contains($0.uid) && $0.name.lowercased().contains(lowerKw) }) {
                resolved.append(.selectOutputDevice(match.id))
            }
        }
        if let brightnessPercent {
            let clamped = max(5, min(100, brightnessPercent))
            let hiddenDisplays = Set(scene.hiddenDisplayIDs)
            if let display = scene.ddcDisplays.first(where: { $0.isControlSupported && !hiddenDisplays.contains($0.id) }) {
                resolved.append(.setDisplayBrightness(displayID: display.id, brightness: Double(clamped) / 100.0))
            }
        }
        if let targetInputSource {
            let hiddenDisplays = Set(scene.hiddenDisplayIDs)
            if let display = scene.ddcDisplays.first(where: { $0.isControlSupported && !$0.isSoftwareDimming && !hiddenDisplays.contains($0.id) }) {
                resolved.append(.setDisplayInputSource(displayID: display.id, inputSource: targetInputSource))
            }
        }
        if toggleNightShift {
            resolved.append(.toggleNightShift)
        }
        if toggleDarkMode {
            resolved.append(.toggleSystemDarkMode)
        }
        if startScreenCleaning {
            resolved.append(.startScreenCleaning)
        }
        if runHardwareDiagnosis {
            resolved.append(.runHardwareAIDiagnosis)
        }
        return resolved
    }
}

/// 剪贴板文本端侧智能处理模式
public enum OmniAIClipboardTransformMode: String, Sendable, Equatable, Hashable, CaseIterable {
    case summarize
    case translateBilingual
    case redactSecrets
    case cleanFormat
}

/// 智能生成剪贴板常用片段元数据
public struct OmniAISnippetSuggestion: Sendable, Equatable, Hashable {
    public let title: String
    public let keyword: String

    public init(title: String, keyword: String) {
        self.title = title
        self.keyword = keyword
    }
}

/// 确定性本地敏感凭据与隐私字段脱敏引擎（不依赖模型护栏，100% 稳定保留文本结构）
public enum OmniSecretRedactor: Sendable {
    private static let replacementRules: [(pattern: String, options: NSRegularExpression.Options, template: String)] = [
        // PEM 私钥整段脱敏
        (
            "-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\\s\\S]*?-----END [A-Z0-9 ]*PRIVATE KEY-----",
            [],
            "[REDACTED_PRIVATE_KEY]"
        ),
        // Bearer / Authorization Token
        (
            "(?i)\\b(Authorization\\s*[:=]\\s*Bearer\\s+|Bearer\\s+)[A-Za-z0-9._\\-~+/]+=*",
            [],
            "$1[REDACTED]"
        ),
        // JWT 三段令牌
        (
            "\\beyJ[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]{8,}\\b",
            [],
            "[REDACTED]"
        ),
        // 常见平台 API Key / Token 前缀
        (
            "\\b(?:sk-[A-Za-z0-9\\-_]{16,}|ghp_[A-Za-z0-9]{20,}|gho_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z\\-_]{20,}|xox[baprs]-[0-9A-Za-z\\-]{10,}|(?:rk|sk)_(?:live|test)_[0-9A-Za-z]{16,})\\b",
            [],
            "[REDACTED]"
        ),
        // key=value / key: value 形式凭据赋值
        (
            "(?i)\\b((?:password|passwd|pwd|secret|token|api_?key|apikey|access_?key|client_?secret|private_?key|auth_?token)\\s*[:=]\\s*)(?:\"[^\"\\n]+\"|'[^'\\n]+'|[^\\s,;]+)",
            [],
            "$1[REDACTED]"
        ),
        // 电子邮箱
        (
            "(?i)\\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}\\b",
            [],
            "[REDACTED]"
        ),
        // IPv4 地址
        (
            "\\b(?:(?:25[0-5]|2[0-4]\\d|1?\\d?\\d)\\.){3}(?:25[0-5]|2[0-4]\\d|1?\\d?\\d)\\b",
            [],
            "[REDACTED]"
        ),
        // 中国大陆 11 位手机号
        (
            "(?<!\\d)1[3-9]\\d{9}(?!\\d)",
            [],
            "[REDACTED]"
        )
    ]

    public static func redact(_ input: String) -> String {
        var result = input
        for rule in replacementRules {
            guard let regex = try? NSRegularExpression(pattern: rule.pattern, options: rule.options) else {
                continue
            }
            let fullRange = NSRange(result.startIndex..<result.endIndex, in: result)
            result = regex.stringByReplacingMatches(in: result, options: [], range: fullRange, withTemplate: rule.template)
        }
        return result
    }
}

/// 原生 Apple Intelligence（`FoundationModels.framework`）端侧推理服务
/// 全部运行于 Apple Neural Engine 本地模型，零网络请求、零隐私外泄；低版本或未启用时诚实降级。
public enum OmniAppleIntelligenceService: Sendable {
    private static let maxTransformInputChars = 1800
    private static let fallbackTransformInputChars = 900

    private final class RuntimeProbeState: @unchecked Sendable {
        static let shared = RuntimeProbeState()
        private let lock = NSLock()
        private var verified = false
        private var hasAutoProbed = false
        private var lastError: String? = nil

        func isVerified() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return verified
        }

        func setVerified(_ value: Bool) {
            lock.lock()
            verified = value
            lock.unlock()
        }

        func lastErrorSummary() -> String? {
            lock.lock()
            defer { lock.unlock() }
            return lastError
        }

        func setLastError(_ summary: String?) {
            lock.lock()
            lastError = summary
            lock.unlock()
        }

        func canRunAutoProbe(force: Bool = false) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return force || !hasAutoProbed
        }

        func claimAutoProbe(force: Bool = false) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if force {
                hasAutoProbed = true
                return true
            }
            guard !hasAutoProbed else { return false }
            hasAutoProbed = true
            return true
        }

        func reset() {
            lock.lock()
            verified = false
            hasAutoProbed = false
            lastError = nil
            lock.unlock()
        }
    }

    private static let refusalIndicators: [String] = [
        "无法按照",
        "无法完成这个请求",
        "无法满足",
        "抱歉，我无法",
        "作为人工智能",
        "作为ai",
        "安全和隐私规定",
        "i cannot",
        "i can't help",
        "i'm sorry, but i cannot",
        "violate"
    ]

    /// 识别模型因安全护栏吐出的拒答话术，防止拒答文本污染脱敏结果
    public static func isModelRefusalText(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let lower = trimmed.lowercased()
        return refusalIndicators.contains { lower.contains($0) }
    }

    public static func currentAvailability() -> OmniAppleIntelligenceStatus {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let defaultModel = SystemLanguageModel.default
            if defaultModel.isAvailable {
                return .available
            }
            // 重新构造实例检查，避免静态 `.default` 在系统开关刚切换或主应用进程中残留旧资格缓存
            let permissiveModel = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
            if permissiveModel.isAvailable {
                return .available
            }
            if RuntimeProbeState.shared.isVerified() {
                return .available
            }
            switch defaultModel.availability {
            case .available:
                return .available
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible:
                    return .deviceNotEligible
                case .appleIntelligenceNotEnabled:
                    return .notEnabled
                case .modelNotReady:
                    return .modelNotReady
                @unknown default:
                    return .unavailable("\(reason)")
                }
            }
        } else {
            return .requiresMacOS26
        }
        #else
        return .requiresMacOS26
        #endif
    }

    /// 只读判断当前进程是否需要触发一次自动端侧探针（调用方据此决定是否进入 UI「检测中」状态，避免门禁拒绝时 UI 永远挂起）
    public static func shouldRunAutoProbe(force: Bool = false) -> Bool {
        let status = currentAvailability()
        guard status != .available, status != .requiresMacOS26 else {
            return false
        }
        return RuntimeProbeState.shared.canRunAutoProbe(force: force)
    }

    /// 重置当前进程的端侧探针与错误缓存，供用户手动点击「重新检测」时立即重新评估系统真实状态
    public static func resetRuntimeProbeCache() {
        RuntimeProbeState.shared.reset()
    }

    /// 采集真实运行期环境与模型资格诊断信息（OS 版本、机型、原生/Rosetta/VM、Locale 支持、多 UseCase 可用性与探针状态）
    public static func runtimeDiagnostics() -> OmniAppleIntelligenceDiagnostics {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let osVersion = "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
        #if arch(arm64)
        let arch = "arm64"
        #elseif arch(x86_64)
        let arch = "x86_64"
        #else
        let arch = "unknown"
        #endif
        return OmniAppleIntelligenceDiagnostics(
            osVersionString: osVersion,
            hardwareModel: detectHardwareModel(),
            cpuArchitecture: arch,
            isRosettaTranslated: detectRosettaTranslated(),
            isVirtualMachine: detectVirtualMachine(),
            localeIdentifier: Locale.current.identifier,
            supportsCurrentLocale: detectLocaleSupported(),
            rawAvailability: rawAvailabilityLabel(),
            runtimeProbeVerified: RuntimeProbeState.shared.isVerified(),
            permissiveAvailability: rawPermissiveAvailabilityLabel(),
            contentTaggingAvailable: detectContentTaggingAvailable(),
            lastProbeError: RuntimeProbeState.shared.lastErrorSummary()
        )
    }

    private static func detectHardwareModel() -> String {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 1 else {
            return "unknown"
        }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &buffer, &size, nil, 0) == 0 else {
            return "unknown"
        }
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func detectRosettaTranslated() -> Bool {
        var ret: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let res = sysctlbyname("sysctl.proc_translated", &ret, &size, nil, 0)
        return res == 0 && ret == 1
    }

    private static func detectVirtualMachine() -> Bool {
        var vmm: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let res = sysctlbyname("kern.hv_vmm_present", &vmm, &size, nil, 0)
        return res == 0 && vmm == 1
    }

    private static func detectLocaleSupported() -> Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            return SystemLanguageModel.default.supportsLocale(Locale.current)
        }
        #endif
        return false
    }

    #if canImport(FoundationModels)
    @available(macOS 26.0, *)
    private static func formatAvailabilityLabel(_ availability: SystemLanguageModel.Availability) -> String {
        switch availability {
        case .available:
            return "available"
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible:
                return "deviceNotEligible"
            case .appleIntelligenceNotEnabled:
                return "appleIntelligenceNotEnabled"
            case .modelNotReady:
                return "modelNotReady"
            @unknown default:
                return "unknown(\(reason))"
            }
        }
    }
    #endif

    private static func rawAvailabilityLabel() -> String {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            return formatAvailabilityLabel(SystemLanguageModel.default.availability)
        } else {
            return "requiresMacOS26"
        }
        #else
        return "noFoundationModels"
        #endif
    }

    private static func rawPermissiveAvailabilityLabel() -> String {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let permissive = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
            return formatAvailabilityLabel(permissive.availability)
        } else {
            return "requiresMacOS26"
        }
        #else
        return "noFoundationModels"
        #endif
    }

    private static func detectContentTaggingAvailable() -> Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            return SystemLanguageModel(useCase: .contentTagging).isAvailable
        }
        #endif
        return false
    }

    /// 端侧自检：在 macOS 26+ 上直接发送温和摘要推理探针验证 `FoundationModels` 实际连通性（带超时保护）
    /// 采用 `.permissiveContentTransformations` 与中性日常语料，避免触发 Apple 安全护栏误拒；超时自动中止防界面卡死。
    public static func runSelfTest(timeoutSeconds: TimeInterval = 12.0) async -> Result<TimeInterval, OmniAppleIntelligenceError> {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let start = Date()
            let boundedTimeout = max(1.0, timeoutSeconds)
            do {
                let output = try await withThrowingTaskGroup(of: String.self) { group in
                    group.addTask {
                        let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
                        let session = LanguageModelSession(
                            model: model,
                            instructions: "用不超过12个字的简体中文提炼一句要点。"
                        )
                        let response = try await session.respond(to: "今天晴空万里，适合外出散步与阅读。")
                        return response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    group.addTask {
                        try await Task.sleep(nanoseconds: UInt64(boundedTimeout * 1_000_000_000))
                        throw OmniAppleIntelligenceError.timedOut
                    }
                    guard let first = try await group.next() else {
                        throw OmniAppleIntelligenceError.generationFailed("empty")
                    }
                    group.cancelAll()
                    return first
                }
                if output.isEmpty || isModelRefusalText(output) {
                    RuntimeProbeState.shared.setVerified(false)
                    RuntimeProbeState.shared.setLastError("guardrailBlocked")
                    return .failure(.guardrailBlocked)
                }
                RuntimeProbeState.shared.setVerified(true)
                RuntimeProbeState.shared.setLastError(nil)
                return .success(max(0.01, Date().timeIntervalSince(start)))
            } catch let aiError as OmniAppleIntelligenceError {
                RuntimeProbeState.shared.setVerified(false)
                RuntimeProbeState.shared.setLastError("\(aiError)")
                return .failure(aiError)
            } catch {
                RuntimeProbeState.shared.setVerified(false)
                let mapped = mapGenerationError(error)
                RuntimeProbeState.shared.setLastError("\(mapped)")
                return .failure(mapped)
            }
        }
        #endif
        let fallbackStatus = currentAvailability()
        RuntimeProbeState.shared.setLastError("\(fallbackStatus)")
        return .failure(.unavailable(fallbackStatus))
    }

    /// 若系统 availability 报告异常，每进程生命周期自动执行一次真实端侧探针（或通过 force 强制重测），避免误判阻塞用户
    public static func autoProbeIfNeeded(force: Bool = false) async -> Result<TimeInterval, OmniAppleIntelligenceError>? {
        let status = currentAvailability()
        guard status != .available, status != .requiresMacOS26 else {
            return nil
        }
        guard RuntimeProbeState.shared.claimAutoProbe(force: force) else {
            return nil
        }
        return await runSelfTest()
    }

    /// 端侧解析用户自然语言指令为多步系统控制意图
    public static func parseCommandIntent(
        query: String,
        availableAudioNames: [String],
        availableDisplayNames: [String]
    ) async throws -> OmniAICommandIntentPlan {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw OmniAppleIntelligenceError.emptyInput }
        let status = currentAvailability()
        guard status.isAvailable else { throw OmniAppleIntelligenceError.unavailable(status) }

        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            do {
                let session = LanguageModelSession(
                    instructions: """
                    你是 Torus macOS 系统控制意图解析器，必须严格将用户指令映射为结构化字段：
                    1. 仅填写用户明确要求的动作，未提及的字段一律填 "none"、0、null/nil 或 false。
                    2. 除非用户明确说出“关闭/停止/取消防休眠”，否则绝不可将 awakeAction 设为 "stop"。
                    3. 当用户说开启防休眠/常亮时：仅屏幕常亮填 "keep_display"，普通防休眠/锁屏保活填 "keep_lock"，并在 awakeHours 填 1 到 8（未指定时长则填 1）。
                    4. 当用户说“静音”或“打开静音”时 outputMuteAction="mute"；“闭麦/静音麦克风”时 micMuteAction="mute"。
                    5. audioDeviceKeyword 只能取自可用音频列表，未要求切换设备时填空字符串 ""。
                    6. toggleNightShift 仅在用户要求切换/开启/关闭夜览或护眼模式时为 true；toggleDarkMode 仅在切换深色/浅色外观时为 true；startScreenCleaning 仅在要求清洁屏幕/锁屏擦屏时为 true。
                    7. displayInputSource 仅在要求切换外接屏信号输入源时填写（hdmi1/hdmi2/dp1/dp2/usbc），其余一律填 "none"。
                    8. summary 使用简短的简体中文描述。
                    """
                )
                let audioList = availableAudioNames.isEmpty ? "无" : availableAudioNames.joined(separator: ", ")
                let displayList = availableDisplayNames.isEmpty ? "无" : availableDisplayNames.joined(separator: ", ")
                let prompt = """
                用户指令：\(trimmed)
                可用音频输出设备：\(audioList)
                可用外接显示器：\(displayList)
                """
                let response = try await session.respond(to: prompt, generating: GeneratedCommandPlan.self)
                let g = response.content
                return mapGeneratedCommandPlan(
                    g,
                    query: trimmed,
                    availableAudioNames: availableAudioNames,
                    availableDisplayNames: availableDisplayNames
                )
            } catch {
                throw mapGenerationError(error)
            }
        }
        #endif
        throw OmniAppleIntelligenceError.unavailable(status)
    }

    private static func buildTelemetrySummary(scene: OmniSceneState) -> String {
        let vitals = scene.systemVitals
        let topApps = scene.highEnergyApps.prefix(5).map { app in
            String(format: "%@(CPU %.0f%%)", app.name, app.cpuPercent)
        }.joined(separator: ", ")
        let tempDesc = vitals.primaryTemperatureCelsius.map { String(format: "%.0f°C", $0) } ?? "暂无"
        let gpuDesc = vitals.gpuUsagePercent.map { String(format: "%.0f%%", $0) } ?? "暂无"
        let wattDesc = scene.wattage.map { String(format: "%.1fW", $0) } ?? "暂无"
        return """
        CPU 占用：\(Int(vitals.cpuUsagePercent.rounded()))%，1分钟负载：\(String(format: "%.2f", vitals.loadAverage1m))
        内存已用：\(Int((vitals.memoryUsedFraction * 100.0).rounded()))%（压力：\(vitals.memoryPressure.rawValue)）
        GPU：\(gpuDesc)，温度：\(tempDesc)，整机功耗：\(wattDesc)，插电：\(scene.isPluggedIn ? "是" : "否")，电量：\(Int((scene.batteryLevel * 100.0).rounded()))%
        高耗能进程：\(topApps.isEmpty ? "暂无明显高耗能应用" : topApps)
        """
    }

    private static let systemHealthDiagnosisInstructions = """
    你是 macOS 性能与功耗顾问。请严格依据提供的本机真实遥测，用简体中文给出最多 3 条极简可执行的排查建议（总字数不超过 160 字）。
    严禁编造输入中不存在的软件名或 Windows 工具（如 Task Manager / 优化版），仅使用 macOS 原生工具（如活动监视器、系统设置）。
    """

    /// 端侧离线分析当前硬件负载与高耗能进程并给出 3 条简洁中文排查建议
    public static func diagnoseSystemHealth(scene: OmniSceneState) async throws -> String {
        try await streamDiagnoseSystemHealth(scene: scene, onPartialText: { _ in })
    }

    /// 流式端侧离线分析当前硬件负载与高耗能进程（使用 prewarm 预热与 streamResponse 实时吐字）
    public static func streamDiagnoseSystemHealth(
        scene: OmniSceneState,
        onPartialText: @escaping @Sendable (String) async -> Void
    ) async throws -> String {
        let status = currentAvailability()
        guard status.isAvailable else { throw OmniAppleIntelligenceError.unavailable(status) }

        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let telemetrySummary = buildTelemetrySummary(scene: scene)
            do {
                let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
                let session = LanguageModelSession(
                    model: model,
                    instructions: systemHealthDiagnosisInstructions
                )
                session.prewarm()
                var latest = ""
                for try await snapshot in session.streamResponse(to: telemetrySummary) {
                    let text = snapshot.content.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty && text != latest {
                        latest = text
                        await onPartialText(latest)
                    }
                }
                if !latest.isEmpty {
                    return latest
                }
                let fallback = try await session.respond(to: telemetrySummary)
                return fallback.content.trimmingCharacters(in: .whitespacesAndNewlines)
            } catch {
                throw mapGenerationError(error)
            }
        }
        #endif
        throw OmniAppleIntelligenceError.unavailable(status)
    }

    /// 判断待翻译文本是否应由中文翻译为英文（依据 CJK 统一表意文字占比，大于 20% 时译为英文，否则译为简体中文）
    public static func shouldTranslateToEnglish(_ text: String) -> Bool {
        var cjkCount = 0
        var nonSpaceCount = 0
        for scalar in text.unicodeScalars {
            if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                continue
            }
            nonSpaceCount += 1
            if (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value) {
                cjkCount += 1
            }
        }
        guard nonSpaceCount > 0 else { return false }
        return Double(cjkCount) / Double(nonSpaceCount) > 0.20
    }

    /// 规范化端侧提取的剪贴板语义标签（去除 `#`、空白与标点，截断过长文本，大小写无关去重并限制数量）
    public static func normalizeExtractedTags(_ raw: [String], maxCount: Int = 4) -> [String] {
        let limit = max(1, maxCount)
        let trimSet = CharacterSet.whitespacesAndNewlines
            .union(CharacterSet(charactersIn: "#·,，、.;；:：\"'“”‘’[]()（）【】"))
        var result: [String] = []
        var seen = Set<String>()
        for item in raw {
            let cleaned = String(item.trimmingCharacters(in: trimSet).prefix(14))
                .trimmingCharacters(in: trimSet)
            guard cleaned.count >= 2 else { continue }
            let dedupKey = cleaned.lowercased()
            guard seen.insert(dedupKey).inserted else { continue }
            result.append(cleaned)
            if result.count >= limit {
                break
            }
        }
        return result
    }

    /// 端侧使用 `SystemLanguageModel(useCase: .contentTagging)` 提取剪贴板文本语义标签（支持通用模型降级）
    public static func extractClipboardTags(for text: String) async throws -> [String] {
        let clipped = String(text.prefix(1200)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clipped.isEmpty else { throw OmniAppleIntelligenceError.emptyInput }
        let status = currentAvailability()
        guard status.isAvailable else { throw OmniAppleIntelligenceError.unavailable(status) }

        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            do {
                let taggingModel = SystemLanguageModel(useCase: .contentTagging)
                let model = taggingModel.isAvailable
                    ? taggingModel
                    : SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
                let session = LanguageModelSession(
                    model: model,
                    instructions: "为下面这段文本提取 2 到 4 个简短精准的分类主题标签（例如：SSH、Docker、会议纪要、账单、代码、链接），每个标签不超过 10 个字。"
                )
                let response = try await session.respond(to: clipped, generating: GeneratedClipboardTags.self)
                return normalizeExtractedTags(response.content.tags, maxCount: 4)
            } catch {
                throw mapGenerationError(error)
            }
        }
        #endif
        throw OmniAppleIntelligenceError.unavailable(status)
    }

    /// 端侧处理剪贴板文本（摘要 / 中英互译 / 敏感凭据脱敏 / 整理排版）
    public static func transformClipboardText(
        _ text: String,
        mode: OmniAIClipboardTransformMode
    ) async throws -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw OmniAppleIntelligenceError.emptyInput }

        if mode == .redactSecrets {
            let deterministicRedacted = OmniSecretRedactor.redact(String(trimmed.prefix(8000)))
            guard deterministicRedacted.count <= 1600, currentAvailability().isAvailable else {
                return deterministicRedacted
            }
            #if canImport(FoundationModels)
            if #available(macOS 26.0, *) {
                do {
                    let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
                    let session = LanguageModelSession(
                        model: model,
                        instructions: "请帮我将下面文本中尚未遮盖的自然人姓名、具体门牌住址或身份证件号替换为 [REDACTED]，已经标注 [REDACTED] 的字段和原有代码格式必须原样保留。"
                    )
                    let response = try await session.respond(to: deterministicRedacted)
                    let output = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                    if output.isEmpty || isModelRefusalText(output) {
                        return deterministicRedacted
                    }
                    return OmniSecretRedactor.redact(output)
                } catch {
                    // 即使端侧安全护栏拒绝处理凭据上下文，确定性本地脱敏已完整脱敏，绝不失败或输出拒答废话
                    return deterministicRedacted
                }
            }
            #endif
            return deterministicRedacted
        }

        let status = currentAvailability()
        guard status.isAvailable else { throw OmniAppleIntelligenceError.unavailable(status) }

        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            let clipped = String(trimmed.prefix(maxTransformInputChars))
            let instructions: String = {
                switch mode {
                case .summarize:
                    return "用简体中文提炼以下剪贴板内容的 3 条核心要点，直接输出精炼条目，不加寒暄。"
                case .translateBilingual:
                    if shouldTranslateToEnglish(clipped) {
                        return "将下面文本准确翻译为自然流畅的英文，保留代码标识符、URL 与专有名词，直接输出译文，不加任何解释或寒暄。"
                    } else {
                        return "将下面文本准确翻译为自然流畅的简体中文，保留代码标识符、URL 与专有名词，直接输出译文，不加任何解释或寒暄。"
                    }
                case .redactSecrets:
                    return ""
                case .cleanFormat:
                    return "整理下面文本或日志的混乱换行与冗余空白，使其清晰可读，保留全部事实与代码细节。"
                }
            }()

            do {
                let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
                let session = LanguageModelSession(model: model, instructions: instructions)
                let response = try await session.respond(to: clipped)
                return response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            } catch let genError as LanguageModelSession.GenerationError {
                if case .exceededContextWindowSize = genError {
                    let shorter = String(trimmed.prefix(fallbackTransformInputChars))
                    do {
                        let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
                        let retrySession = LanguageModelSession(model: model, instructions: instructions)
                        let retryResponse = try await retrySession.respond(to: shorter)
                        return retryResponse.content.trimmingCharacters(in: .whitespacesAndNewlines)
                    } catch {
                        throw mapGenerationError(error)
                    }
                }
                throw mapGenerationError(genError)
            } catch {
                throw mapGenerationError(error)
            }
        }
        #endif
        throw OmniAppleIntelligenceError.unavailable(status)
    }

    /// 基于剪贴板正文端侧生成常用片段标题与 `/` 简码建议
    public static func suggestSnippetMetadata(for text: String) async throws -> OmniAISnippetSuggestion {
        let clipped = String(text.prefix(1200)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clipped.isEmpty else { throw OmniAppleIntelligenceError.emptyInput }
        let status = currentAvailability()
        guard status.isAvailable else { throw OmniAppleIntelligenceError.unavailable(status) }

        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            do {
                let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
                let session = LanguageModelSession(
                    model: model,
                    instructions: "为用户的剪贴板代码或文本生成一个简短中文标题（<= 14 字）和一个以斜杠开头的英文简码（例如 /ssh）。"
                )
                let response = try await session.respond(to: clipped, generating: GeneratedSnippetSuggestion.self)
                let rawKeyword = response.content.keyword.trimmingCharacters(in: .whitespacesAndNewlines)
                let normalizedKeyword = rawKeyword.hasPrefix("/") ? rawKeyword : "/\(rawKeyword)"
                return OmniAISnippetSuggestion(
                    title: String(response.content.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24)),
                    keyword: String(normalizedKeyword.prefix(16))
                )
            } catch {
                throw mapGenerationError(error)
            }
        }
        #endif
        throw OmniAppleIntelligenceError.unavailable(status)
    }

    #if canImport(FoundationModels)
    @available(macOS 26.0, *)
    private static func mapGeneratedCommandPlan(
        _ g: GeneratedCommandPlan,
        query: String,
        availableAudioNames: [String],
        availableDisplayNames: [String]
    ) -> OmniAICommandIntentPlan {
        let lowerQuery = query.lowercased()
        let normalizedProfile: OmniSceneProfile? = {
            switch g.sceneProfile.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "desk": return .desk
            case "batterysaver", "battery_saver", "eco": return .batterySaver
            case "presentation", "meeting": return .presentation
            default: return nil
            }
        }()

        let normalizedAwake = g.awakeAction.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let disengageAwake = (normalizedAwake == "stop")
        let awakeMode: OmniAwakeMode? = {
            switch normalizedAwake {
            case "keep_display", "display": return .displayAlwaysOn
            case "keep_lock", "keep", "lock": return .lockScreenAllowed
            default: return nil
            }
        }()
        let awakeHours: Int? = (!disengageAwake && g.awakeHours > 0) ? min(8, g.awakeHours) : (awakeMode != nil ? 1 : nil)

        let muteOutput: Bool? = {
            switch g.outputMuteAction.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "mute": return true
            case "unmute": return false
            default: return nil
            }
        }()

        let muteMic: Bool? = {
            switch g.micMuteAction.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "mute": return true
            case "unmute": return false
            default: return nil
            }
        }()

        let audioKwRaw = g.audioDeviceKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        let mentionsAudioSwitch = lowerQuery.contains("切换")
            || lowerQuery.contains("耳机")
            || lowerQuery.contains("音箱")
            || lowerQuery.contains("扬声器")
            || lowerQuery.contains("airpods")
            || lowerQuery.contains("switch")
            || lowerQuery.contains("speaker")
            || lowerQuery.contains("headphone")
            || (!audioKwRaw.isEmpty && lowerQuery.contains(audioKwRaw.lowercased()))
        let isKnownAudio = !audioKwRaw.isEmpty && availableAudioNames.contains {
            $0.localizedCaseInsensitiveContains(audioKwRaw)
        }
        let resolvedAudioKw: String? = (mentionsAudioSwitch && isKnownAudio) ? audioKwRaw : nil
        let mentionsBrightness = lowerQuery.contains("亮度")
            || lowerQuery.contains("bright")
            || lowerQuery.contains("dim")
            || lowerQuery.contains("调亮")
            || lowerQuery.contains("调暗")
        let brightness: Int? = (mentionsBrightness && !availableDisplayNames.isEmpty)
            ? g.displayBrightnessPercent.flatMap { (5...100).contains($0) ? $0 : nil }
            : nil
        let mentionsDiagnosis = lowerQuery.contains("诊断")
            || lowerQuery.contains("卡顿")
            || lowerQuery.contains("慢")
            || lowerQuery.contains("耗电")
            || lowerQuery.contains("diagnos")
            || lowerQuery.contains("cpu")
            || lowerQuery.contains("heat")
        let mentionsNightShift = lowerQuery.contains("夜览")
            || lowerQuery.contains("护眼")
            || lowerQuery.contains("night shift")
            || lowerQuery.contains("nightshift")
        let mentionsDarkMode = lowerQuery.contains("深色")
            || lowerQuery.contains("暗黑")
            || lowerQuery.contains("浅色")
            || lowerQuery.contains("夜间模式")
            || lowerQuery.contains("dark mode")
            || lowerQuery.contains("light mode")
        let mentionsCleanScreen = lowerQuery.contains("清洁")
            || lowerQuery.contains("擦屏")
            || lowerQuery.contains("擦拭")
            || lowerQuery.contains("clean screen")
        let mentionsInputSource = lowerQuery.contains("输入源")
            || lowerQuery.contains("信号源")
            || lowerQuery.contains("hdmi")
            || lowerQuery.contains("displayport")
            || lowerQuery.contains("usb-c")
            || lowerQuery.contains("usbc")
            || lowerQuery.contains("dp")
        let resolvedInputSource: OmniDDCInputSource? = {
            guard mentionsInputSource, !availableDisplayNames.isEmpty else { return nil }
            switch g.displayInputSource.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "hdmi1": return .hdmi1
            case "hdmi2": return .hdmi2
            case "dp1": return .displayPort1
            case "dp2": return .displayPort2
            case "usbc", "usbc1", "usb_c": return .usbC1
            default: return nil
            }
        }()

        return OmniAICommandIntentPlan(
            profile: normalizedProfile,
            awakeHours: awakeHours,
            awakeMode: awakeMode,
            disengageAwake: disengageAwake,
            muteOutput: muteOutput,
            muteMicrophone: muteMic,
            targetAudioKeyword: resolvedAudioKw,
            brightnessPercent: brightness,
            runHardwareDiagnosis: g.diagnoseHardware && mentionsDiagnosis,
            toggleNightShift: g.toggleNightShift && mentionsNightShift,
            toggleDarkMode: g.toggleDarkMode && mentionsDarkMode,
            startScreenCleaning: g.startScreenCleaning && mentionsCleanScreen,
            targetInputSource: resolvedInputSource,
            summary: g.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    @available(macOS 26.0, *)
    private static func mapGenerationError(_ error: Error) -> OmniAppleIntelligenceError {
        let nsErr = error as NSError
        let annotatedDetail = "\(error.localizedDescription) [\(nsErr.domain):\(nsErr.code)]"
        if let genError = error as? LanguageModelSession.GenerationError {
            switch genError {
            case .exceededContextWindowSize:
                return .contextTooLong
            case .guardrailViolation, .refusal:
                return .guardrailBlocked
            case .rateLimited, .concurrentRequests, .assetsUnavailable:
                return .modelBusy
            case .decodingFailure, .unsupportedGuide, .unsupportedLanguageOrLocale:
                return .generationFailed(annotatedDetail)
            @unknown default:
                return .generationFailed(annotatedDetail)
            }
        }
        return .generationFailed(annotatedDetail)
    }
    #endif
}

#if canImport(FoundationModels)
@available(macOS 26.0, *)
@Generable
private struct GeneratedCommandPlan {
    @Guide(description: "Allowed values: none, keep_lock, keep_display, stop. Set stop ONLY when user explicitly asks to turn off keep-awake.")
    var awakeAction: String
    @Guide(description: "Keep-awake duration in hours (1 to 8), or 0 if not requested.")
    var awakeHours: Int
    @Guide(description: "Allowed values: none, mute, unmute.")
    var outputMuteAction: String
    @Guide(description: "Allowed values: none, mute, unmute.")
    var micMuteAction: String
    @Guide(description: "Allowed values: none, desk, batterySaver, presentation.")
    var sceneProfile: String
    @Guide(description: "Exact keyword of target audio output device from available list, or empty string.")
    var audioDeviceKeyword: String
    @Guide(description: "Optional external display brightness percentage (5 to 100) ONLY if user asks to change brightness; nil otherwise.")
    var displayBrightnessPercent: Int?
    @Guide(description: "True only when user explicitly asks to diagnose lag, heat, power drain, or CPU usage.")
    var diagnoseHardware: Bool
    @Guide(description: "True only when user explicitly asks to toggle Night Shift / eye comfort mode.")
    var toggleNightShift: Bool
    @Guide(description: "True only when user explicitly asks to toggle Dark or Light appearance.")
    var toggleDarkMode: Bool
    @Guide(description: "True only when user explicitly asks to start screen cleaning lock mode.")
    var startScreenCleaning: Bool
    @Guide(description: "Allowed values: none, hdmi1, hdmi2, dp1, dp2, usbc.")
    var displayInputSource: String
    @Guide(description: "Short Simplified Chinese confirmation summary.")
    var summary: String
}

@available(macOS 26.0, *)
@Generable
private struct GeneratedSnippetSuggestion {
    @Guide(description: "Concise Chinese title under 14 characters")
    var title: String
    @Guide(description: "Short ASCII slash trigger keyword like /ssh or /mail")
    var keyword: String
}

@available(macOS 26.0, *)
@Generable
private struct GeneratedClipboardTags {
    @Guide(description: "2 to 4 concise Simplified Chinese or technical topic tags")
    var tags: [String]
}
#endif
