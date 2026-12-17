import Foundation
#if canImport(Security)
import Security
#endif

/// launchd 启动项作用域
public enum OmniStartupItemDomain: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case userAgent
    case globalAgent
    case systemDaemon

    public var id: String { rawValue }

    /// 仅当前用户目录 LaunchAgents 支持非特权直接启停/移入废纸篓；系统级项诚实标注受限
    public var canModifyWithoutRoot: Bool {
        self == .userAgent
    }
}

/// 代码签名开发者信任分级（基于 Security.framework 证书链锚点真实核验）
public enum OmniCodeSignatureTrust: String, Sendable, Equatable, Codable, Hashable {
    case apple
    case appStore
    case signedThirdParty
    case untrustedCertificate
    case invalid
    case adhocOrUnsigned
    case unknown

    /// 是否由 Apple 原生根锚点签署（`anchor apple`），用于识别 `com.apple.*` 伪装行为
    public var isVerifiedApple: Bool {
        self == .apple
    }

    /// 是否属于高关注风险签名（未签名 / Ad-hoc / 不可信第三方证书 / 签名损坏）
    public var isRiskyOrUnverified: Bool {
        switch self {
        case .adhocOrUnsigned, .untrustedCertificate, .invalid:
            return true
        case .apple, .appStore, .signedThirdParty, .unknown:
            return false
        }
    }
}

/// 启动项运行时三维状态（运行中 / 已加载但空闲 / 未加载）
public enum OmniStartupRunState: Sendable, Equatable, Hashable, Codable {
    case running(pid: Int32)
    case loadedIdle
    case notLoaded
}

/// 启动项列表快筛模式
public enum OmniStartupFilterMode: String, CaseIterable, Identifiable, Sendable, Equatable, Hashable {
    case all
    case running
    case alerts

    public var id: String { rawValue }
}

/// 单条 macOS 启动项 / 后台常驻代理审计条目
public struct OmniStartupItem: Identifiable, Sendable, Equatable, Hashable {
    public var id: String { "\(domain.rawValue):\(plistPath)" }
    public let label: String
    public let displayName: String
    public let plistPath: String
    public let executablePath: String?
    public let domain: OmniStartupItemDomain
    public let isRunning: Bool
    public let pid: Int32?
    public let runState: OmniStartupRunState
    public let isDisabled: Bool
    public let runAtLoad: Bool
    public let keepAlive: Bool
    public let scheduleSummary: String?
    public let signatureTrust: OmniCodeSignatureTrust
    public let signingAuthority: String?
    public let isExecutableMissing: Bool

    /// 声称 `com.apple.*` 命名空间但未锚定 Apple 官方签名链的伪装项
    public var isMasquerading: Bool {
        guard label.hasPrefix("com.apple."), signatureTrust != .unknown else { return false }
        return !signatureTrust.isVerifiedApple
    }

    /// 是否触发任意安全或孤儿审计告警
    public var hasSecurityAlert: Bool {
        isMasquerading || signatureTrust.isRiskyOrUnverified || isExecutableMissing
    }

    public init(
        label: String,
        displayName: String,
        plistPath: String,
        executablePath: String?,
        domain: OmniStartupItemDomain,
        isRunning: Bool,
        pid: Int32?,
        runState: OmniStartupRunState? = nil,
        isDisabled: Bool,
        runAtLoad: Bool,
        keepAlive: Bool,
        scheduleSummary: String? = nil,
        signatureTrust: OmniCodeSignatureTrust,
        signingAuthority: String?,
        isExecutableMissing: Bool = false
    ) {
        self.label = label
        self.displayName = displayName
        self.plistPath = plistPath
        self.executablePath = executablePath
        self.domain = domain
        self.isRunning = isRunning
        self.pid = pid
        if let runState {
            self.runState = runState
        } else if isRunning, let pid, pid > 0 {
            self.runState = .running(pid: pid)
        } else {
            self.runState = isRunning ? .loadedIdle : .notLoaded
        }
        self.isDisabled = isDisabled
        self.runAtLoad = runAtLoad
        self.keepAlive = keepAlive
        self.scheduleSummary = scheduleSummary
        self.signatureTrust = signatureTrust
        self.signingAuthority = signingAuthority
        self.isExecutableMissing = isExecutableMissing
    }
}

/// 启动项切换/清理操作结果（诚实报告成功或受限原因，严禁伪成功）
public enum OmniStartupActionResult: Sendable, Equatable {
    case succeeded
    case succeededStillRunning
    case requiresAdministrator(String)
    case failed(String)
}

/// 启动项解析后的 plist 字段
public struct OmniParsedLaunchPlist: Sendable, Equatable {
    public let label: String
    public let executablePath: String?
    public let runAtLoad: Bool
    public let keepAlive: Bool
    public let scheduleSummary: String?

    public init(
        label: String,
        executablePath: String?,
        runAtLoad: Bool,
        keepAlive: Bool,
        scheduleSummary: String? = nil
    ) {
        self.label = label
        self.executablePath = executablePath
        self.runAtLoad = runAtLoad
        self.keepAlive = keepAlive
        self.scheduleSummary = scheduleSummary
    }
}

/// 纯函数解析器：解析 `launchctl list`、`launchctl print-disabled` 及 `.plist` 内容（可独立单测）
public enum OmniStartupItemsParser: Sendable {
    /// 解析 `launchctl list` 输出为 `[label: pid?]`（若第一列为数字则视为正在运行的 PID，`-` 表示未运行但已加载）
    public static func parseLaunchctlList(_ output: String) -> [String: Int32?] {
        var result: [String: Int32?] = [:]
        for line in output.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("PID") else { continue }
            let columns = trimmed.split(maxSplits: 2, omittingEmptySubsequences: true, whereSeparator: { $0 == "\t" || $0 == " " })
            guard columns.count == 3 else { continue }
            let pidToken = String(columns[0])
            let label = String(columns[2])
            guard !label.isEmpty else { continue }
            if let pid = Int32(pidToken), pid > 0 {
                result[label] = pid
            } else {
                result[label] = Optional<Int32>.none
            }
        }
        return result
    }

    /// 解析 `launchctl print-disabled gui/<uid>` 或 `system` 输出为 `[label: isDisabled]`
    public static func parseDisabledOverrides(_ output: String) -> [String: Bool] {
        var result: [String: Bool] = [:]
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("\""),
                  let arrowRange = line.range(of: "\" => ") else {
                continue
            }
            let start = line.index(after: line.startIndex)
            let label = String(line[start..<arrowRange.lowerBound])
            let valueToken = line[arrowRange.upperBound...].trimmingCharacters(in: .whitespaces).lowercased()
            if valueToken == "disabled" || valueToken == "true" {
                result[label] = true
            } else if valueToken == "enabled" || valueToken == "false" {
                result[label] = false
            }
        }
        return result
    }

    /// 解析单个 LaunchAgent / LaunchDaemon 的 `.plist` 二进制或 XML 数据
    public static func parsePlistData(
        _ data: Data,
        plistPath: String,
        domain: OmniStartupItemDomain
    ) -> OmniParsedLaunchPlist? {
        let _ = domain
        guard let rawObj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = rawObj as? [String: Any] else {
            return nil
        }
        let fallbackLabel = URL(fileURLWithPath: plistPath).deletingPathExtension().lastPathComponent
        let rawLabel = (dict["Label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = (rawLabel?.isEmpty == false) ? rawLabel! : fallbackLabel

        let executable: String? = {
            if let prog = dict["Program"] as? String, !prog.isEmpty {
                return prog
            }
            if let args = dict["ProgramArguments"] as? [String], let first = args.first, !first.isEmpty {
                return first
            }
            return nil
        }()

        let runAtLoad = (dict["RunAtLoad"] as? Bool) ?? false
        let keepAlive: Bool = {
            if let flag = dict["KeepAlive"] as? Bool { return flag }
            if let subDict = dict["KeepAlive"] as? [String: Any] { return !subDict.isEmpty }
            return false
        }()

        return OmniParsedLaunchPlist(
            label: label,
            executablePath: executable,
            runAtLoad: runAtLoad,
            keepAlive: keepAlive,
            scheduleSummary: formatScheduleSummary(from: dict)
        )
    }

    /// 解析 `launchctl print <domain>` 的 `services = { ... }` 块（补齐 `/Library/LaunchDaemons` 系统守护进程真实 PID 与已加载待命状态）
    public static func parseLaunchctlPrintServices(_ output: String) -> [String: Int32?] {
        var result: [String: Int32?] = [:]
        var inServicesBlock = false
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if !inServicesBlock {
                if trimmed == "services = {" {
                    inServicesBlock = true
                }
                continue
            }
            if trimmed == "}" {
                break
            }
            let fields = trimmed.split(whereSeparator: \.isWhitespace)
            guard fields.count >= 3, let rawPID = Int32(fields[0]) else { continue }
            let label = fields[2...].joined(separator: " ")
            guard !label.isEmpty else { continue }
            result[label] = rawPID > 0 ? rawPID : Optional<Int32>.none
        }
        return result
    }

    /// 清洗开发者证书名称：剥离证书用途前缀及末尾 `(TEAMID1234)` 括注
    public static func cleanDeveloperName(from rawSummary: String?) -> String? {
        guard var name = rawSummary?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            return nil
        }
        let prefixes = [
            "Developer ID Application: ",
            "Developer ID Installer: ",
            "Apple Development: ",
            "3rd Party Mac Developer Application: "
        ]
        for prefix in prefixes where name.hasPrefix(prefix) {
            name = String(name.dropFirst(prefix.count))
            break
        }
        if name.hasSuffix(")"),
           let openParen = name.lastIndex(of: "(") {
            let suffix = name[name.index(after: openParen)..<name.index(before: name.endIndex)]
            if suffix.count == 10 && suffix.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) {
                name = String(name[..<openParen]).trimmingCharacters(in: .whitespaces)
            }
        }
        return name.isEmpty ? nil : name
    }

    /// 提取 LaunchAgent / LaunchDaemon 定时调度摘要（StartInterval / StartCalendarInterval）
    public static func formatScheduleSummary(from dict: [String: Any]) -> String? {
        if let rawInterval = dict["StartInterval"] as? NSNumber {
            let sec = rawInterval.intValue
            if sec > 0 {
                if sec >= 3600 && sec % 3600 == 0 {
                    return "每 \(sec / 3600)h"
                }
                if sec >= 60 && sec % 60 == 0 {
                    return "每 \(sec / 60)m"
                }
                return "每 \(sec)s"
            }
        }
        if let calDict = dict["StartCalendarInterval"] as? [String: Any], !calDict.isEmpty {
            return "定时计划"
        }
        if let calArr = dict["StartCalendarInterval"] as? [Any], !calArr.isEmpty {
            return "定时计划"
        }
        return nil
    }

    /// 将二进制或 XML `.plist` 原始字节渲染为 UTF-8 可读 XML 文本
    public static func renderReadablePlistXML(from data: Data) -> String? {
        guard let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let xmlData = try? PropertyListSerialization.data(fromPropertyList: obj, format: .xml, options: 0),
              let xml = String(data: xmlData, encoding: .utf8) else {
            return nil
        }
        return xml
    }

    /// 多维筛选启动项：支持域名、快筛模式（全部 / 运行中 / 风险告警）与关键词或纯数字 PID 精确反查
    public static func filterItems(
        _ items: [OmniStartupItem],
        query: String,
        domain: OmniStartupItemDomain?,
        mode: OmniStartupFilterMode
    ) -> [OmniStartupItem] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let numericPID: Int32? = trimmedQuery.allSatisfy(\.isNumber) && !trimmedQuery.isEmpty
            ? Int32(trimmedQuery)
            : nil
        let lowerQuery = trimmedQuery.lowercased()

        return items.filter { item in
            if let domain, item.domain != domain {
                return false
            }
            switch mode {
            case .all:
                break
            case .running:
                guard item.isRunning else { return false }
            case .alerts:
                guard item.hasSecurityAlert else { return false }
            }
            guard !lowerQuery.isEmpty else { return true }
            if let numericPID, item.pid == numericPID {
                return true
            }
            if item.label.lowercased().contains(lowerQuery)
                || item.displayName.lowercased().contains(lowerQuery)
                || item.plistPath.lowercased().contains(lowerQuery) {
                return true
            }
            if let auth = item.signingAuthority?.lowercased(), auth.contains(lowerQuery) {
                return true
            }
            if let exec = item.executablePath?.lowercased(), exec.contains(lowerQuery) {
                return true
            }
            return false
        }
    }
}

/// 借鉴 `Birth` 设计：统一审计 LaunchAgents / LaunchDaemons、证书链锚点验证、恶意伪装检测与用户代理安全删前备份
public actor OmniStartupItemsProvider {
    public static var backupDirectoryURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("Torus", isDirectory: true)
            .appendingPathComponent("StartupBackups", isDirectory: true)
    }

    public init() {}

    /// 在执行禁用/移入废纸篓前将原 `.plist` 按时间戳拷贝到本地备份目录
    @discardableResult
    public static func backupPlist(atPath plistPath: String, into rootDir: URL = backupDirectoryURL) throws -> URL {
        let sourceURL = URL(fileURLWithPath: plistPath)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stampedDir = rootDir.appendingPathComponent(formatter.string(from: Date()), isDirectory: true)
        try FileManager.default.createDirectory(at: stampedDir, withIntermediateDirectories: true)
        var destURL = stampedDir.appendingPathComponent(sourceURL.lastPathComponent)
        if FileManager.default.fileExists(atPath: destURL.path) {
            let uniqueName = "\(sourceURL.deletingPathExtension().lastPathComponent)-\(UUID().uuidString.prefix(6)).\(sourceURL.pathExtension)"
            destURL = stampedDir.appendingPathComponent(uniqueName)
        }
        try FileManager.default.copyItem(at: sourceURL, to: destURL)
        return destURL
    }

    /// 读取并解码二进制或 XML `.plist` 文件供 UI 只读查看
    public static func loadReadablePlistXML(atPath path: String) -> String? {
        let url = URL(fileURLWithPath: path)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return OmniStartupItemsParser.renderReadablePlistXML(from: data)
            ?? String(data: data, encoding: .utf8)
    }

    public func scanAllItems() async -> [OmniStartupItem] {
        let uid = getuid()
        let userListOutput = await runCommand("/bin/launchctl", arguments: ["list"])
        let guiPrintOutput = await runCommand("/bin/launchctl", arguments: ["print", "gui/\(uid)"])
        let systemPrintOutput = await runCommand("/bin/launchctl", arguments: ["print", "system"])
        let guiServices = OmniStartupItemsParser.parseLaunchctlList(userListOutput)
            .merging(OmniStartupItemsParser.parseLaunchctlPrintServices(guiPrintOutput)) { listVal, printVal in
                listVal ?? printVal
            }
        let systemServices = OmniStartupItemsParser.parseLaunchctlPrintServices(systemPrintOutput)

        let guiDisabledOutput = await runCommand("/bin/launchctl", arguments: ["print-disabled", "gui/\(uid)"])
        let systemDisabledOutput = await runCommand("/bin/launchctl", arguments: ["print-disabled", "system"])
        let systemDisabledMap = OmniStartupItemsParser.parseDisabledOverrides(systemDisabledOutput)
        let guiDisabledMap = OmniStartupItemsParser.parseDisabledOverrides(guiDisabledOutput)

        let home = FileManager.default.homeDirectoryForCurrentUser
        let scanRoots: [(URL, OmniStartupItemDomain)] = [
            (home.appendingPathComponent("Library/LaunchAgents", isDirectory: true), .userAgent),
            (URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true), .globalAgent),
            (URL(fileURLWithPath: "/Library/LaunchDaemons", isDirectory: true), .systemDaemon)
        ]

        var items: [OmniStartupItem] = []
        let fm = FileManager.default
        for (dir, domain) in scanRoots {
            guard let files = try? fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
            ) else {
                continue
            }
            for fileURL in files where fileURL.pathExtension.lowercased() == "plist" {
                guard let data = try? Data(contentsOf: fileURL),
                      let parsed = OmniStartupItemsParser.parsePlistData(
                          data,
                          plistPath: fileURL.path,
                          domain: domain
                      ) else {
                    continue
                }
                let serviceMap = (domain == .systemDaemon) ? systemServices : guiServices
                let isLoadedInDomain = serviceMap.keys.contains(parsed.label)
                let pid: Int32? = serviceMap[parsed.label] ?? nil
                let isRunning = (pid ?? 0) > 0
                let runState: OmniStartupRunState = {
                    if let pid, pid > 0 { return .running(pid: pid) }
                    return isLoadedInDomain ? .loadedIdle : .notLoaded
                }()
                let isDisabled = (domain == .systemDaemon)
                    ? (systemDisabledMap[parsed.label] ?? false)
                    : (guiDisabledMap[parsed.label] ?? systemDisabledMap[parsed.label] ?? false)
                let sigInspection = inspectSignature(forExecutablePath: parsed.executablePath)
                let friendly = Self.friendlyName(forLabel: parsed.label, executablePath: parsed.executablePath)

                items.append(
                    OmniStartupItem(
                        label: parsed.label,
                        displayName: friendly,
                        plistPath: fileURL.path,
                        executablePath: parsed.executablePath,
                        domain: domain,
                        isRunning: isRunning,
                        pid: pid,
                        runState: runState,
                        isDisabled: isDisabled,
                        runAtLoad: parsed.runAtLoad,
                        keepAlive: parsed.keepAlive,
                        scheduleSummary: parsed.scheduleSummary,
                        signatureTrust: sigInspection.trust,
                        signingAuthority: sigInspection.authority,
                        isExecutableMissing: sigInspection.isMissing
                    )
                )
            }
        }

        return items.sorted { lhs, rhs in
            if lhs.isMasquerading != rhs.isMasquerading {
                return lhs.isMasquerading && !rhs.isMasquerading
            }
            if lhs.domain != rhs.domain {
                return domainSortRank(lhs.domain) < domainSortRank(rhs.domain)
            }
            if lhs.isRunning != rhs.isRunning {
                return lhs.isRunning && !rhs.isRunning
            }
            return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
        }
    }

    /// 启用或禁用指定启动项；仅支持当前用户目录代理，系统级直接返回诚实只读提示
    public func setItemEnabled(_ item: OmniStartupItem, enabled: Bool) async -> OmniStartupActionResult {
        guard item.domain.canModifyWithoutRoot else {
            return .requiresAdministrator(item.plistPath)
        }
        let uid = getuid()
        let serviceTarget = "gui/\(uid)/\(item.label)"
        let domainTarget = "gui/\(uid)"

        if enabled {
            let enableRes = await runCommandWithStatus("/bin/launchctl", arguments: ["enable", serviceTarget])
            let bootRes = await runCommandWithStatus("/bin/launchctl", arguments: ["bootstrap", domainTarget, item.plistPath])
            if enableRes.exitCode == 0 || bootRes.exitCode == 0 {
                return .succeeded
            }
            return .failed(bootRes.output.isEmpty ? enableRes.output : bootRes.output)
        } else {
            let disableRes = await runCommandWithStatus("/bin/launchctl", arguments: ["disable", serviceTarget])
            let bootoutRes = await runCommandWithStatus("/bin/launchctl", arguments: ["bootout", domainTarget, item.plistPath])
            if disableRes.exitCode == 0 || bootoutRes.exitCode == 0 {
                let verifyRes = await runCommandWithStatus("/bin/launchctl", arguments: ["print", serviceTarget])
                return verifyRes.exitCode == 0 ? .succeededStillRunning : .succeeded
            }
            return .failed(bootoutRes.output.isEmpty ? disableRes.output : bootoutRes.output)
        }
    }

    /// 停用、自动本地备份并安全移入废纸篓（仅限用户代理），删后通过 `launchctl print` 诚实核验退出状态
    public func moveItemToTrash(_ item: OmniStartupItem) async -> OmniStartupActionResult {
        guard item.domain.canModifyWithoutRoot else {
            return .requiresAdministrator(item.plistPath)
        }
        do {
            _ = try Self.backupPlist(atPath: item.plistPath)
        } catch {
            return .failed(error.localizedDescription)
        }

        let uid = getuid()
        let serviceTarget = "gui/\(uid)/\(item.label)"
        let domainTarget = "gui/\(uid)"
        _ = await runCommandWithStatus("/bin/launchctl", arguments: ["disable", serviceTarget])
        _ = await runCommandWithStatus("/bin/launchctl", arguments: ["bootout", domainTarget, item.plistPath])

        let url = URL(fileURLWithPath: item.plistPath)
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            let verifyRes = await runCommandWithStatus("/bin/launchctl", arguments: ["print", serviceTarget])
            return verifyRes.exitCode == 0 ? .succeededStillRunning : .succeeded
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    private func domainSortRank(_ domain: OmniStartupItemDomain) -> Int {
        switch domain {
        case .userAgent: return 0
        case .globalAgent: return 1
        case .systemDaemon: return 2
        }
    }

    private static func friendlyName(forLabel label: String, executablePath: String?) -> String {
        if let exec = executablePath {
            let execName = URL(fileURLWithPath: exec).deletingPathExtension().lastPathComponent
            if !execName.isEmpty && execName != "sh" && execName != "bash" && execName != "zsh" {
                return execName
            }
        }
        let parts = label.split(separator: ".")
        if let last = parts.last, !last.isEmpty {
            return String(last)
        }
        return label
    }

    private func inspectSignature(forExecutablePath rawPath: String?) -> (trust: OmniCodeSignatureTrust, authority: String?, isMissing: Bool) {
        #if canImport(Security)
        guard let rawPath, !rawPath.isEmpty else {
            return (.unknown, nil, false)
        }
        let expanded = (rawPath as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: expanded) else {
            return (.unknown, nil, true)
        }
        let url = URL(fileURLWithPath: expanded)
        var staticCode: SecStaticCode?
        let createStatus = SecStaticCodeCreateWithPath(url as CFURL, [], &staticCode)
        guard createStatus == errSecSuccess, let staticCode else {
            return (.adhocOrUnsigned, nil, false)
        }

        // 仅校验签名链身份（跳过整包哈希），在数十毫秒内完成全部启动项审计
        let identityOnlyFlags = SecCSFlags(rawValue: UInt32(kSecCSDoNotValidateExecutable | kSecCSDoNotValidateResources))
        let validity = SecStaticCodeCheckValidity(staticCode, identityOnlyFlags, nil)
        if validity == errSecCSUnsigned {
            return (.adhocOrUnsigned, nil, false)
        }

        var infoCF: CFDictionary?
        let copyStatus = SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &infoCF)
        guard copyStatus == errSecSuccess, let info = infoCF as? [String: Any] else {
            return (validity == errSecSuccess ? .adhocOrUnsigned : .invalid, nil, false)
        }

        let teamID = info[kSecCodeInfoTeamIdentifier as String] as? String
        let certs = info[kSecCodeInfoCertificates as String] as? [SecCertificate]
        let leafSummary = certs?.first.flatMap { SecCertificateCopySubjectSummary($0) as String? }
        let cleanedDevName = OmniStartupItemsParser.cleanDeveloperName(from: leafSummary)

        if validity != errSecSuccess {
            return (.invalid, cleanedDevName ?? teamID, false)
        }

        let flagsVal = (info[kSecCodeInfoFlags as String] as? UInt32) ?? 0
        if (flagsVal & SecCodeSignatureFlags.adhoc.rawValue) != 0 || leafSummary == nil {
            return (.adhocOrUnsigned, nil, false)
        }

        if Self.satisfiesRequirement(staticCode, requirementText: "anchor apple", flags: identityOnlyFlags) {
            return (.apple, "Apple", false)
        }
        if Self.satisfiesRequirement(staticCode, requirementText: "anchor apple generic", flags: identityOnlyFlags) {
            if let leafSummary, leafSummary.contains("Apple Mac OS Application Signing") {
                return (.appStore, "App Store", false)
            }
            return (.signedThirdParty, cleanedDevName ?? (teamID.map { "Team \($0)" }), false)
        }

        // 带证书链但不锚定于 Apple 根 CA（如自签 / 第三方 CA），绝不可误标为可信 Apple
        return (.untrustedCertificate, cleanedDevName ?? leafSummary, false)
        #else
        return (.unknown, nil, false)
        #endif
    }

    #if canImport(Security)
    private static func satisfiesRequirement(_ code: SecStaticCode, requirementText: String, flags: SecCSFlags) -> Bool {
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(requirementText as CFString, [], &requirement) == errSecSuccess,
              let requirement else {
            return false
        }
        return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }
    #endif

    private func runCommand(_ path: String, arguments: [String]) async -> String {
        await runCommandWithStatus(path, arguments: arguments).output
    }

    private func runCommandWithStatus(_ path: String, arguments: [String]) async -> (exitCode: Int32, output: String) {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let res = OmniBoundedProcessRunner.runWithStatus(
                    executablePath: path,
                    arguments: arguments,
                    timeout: 5.0,
                    mergeStderr: true
                )
                if res.timedOut {
                    continuation.resume(returning: (-1, "Command timed out"))
                    return
                }
                let text = String(data: res.output, encoding: .utf8) ?? ""
                continuation.resume(returning: (res.exitCode, text.trimmingCharacters(in: .whitespacesAndNewlines)))
            }
        }
    }
}
