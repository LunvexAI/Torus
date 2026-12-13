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

/// 代码签名开发者信任分级（基于 Security.framework 真实核验）
public enum OmniCodeSignatureTrust: String, Sendable, Equatable, Codable, Hashable {
    case apple
    case signedThirdParty
    case adhocOrUnsigned
    case unknown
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
    public let isDisabled: Bool
    public let runAtLoad: Bool
    public let keepAlive: Bool
    public let signatureTrust: OmniCodeSignatureTrust
    public let signingAuthority: String?

    public init(
        label: String,
        displayName: String,
        plistPath: String,
        executablePath: String?,
        domain: OmniStartupItemDomain,
        isRunning: Bool,
        pid: Int32?,
        isDisabled: Bool,
        runAtLoad: Bool,
        keepAlive: Bool,
        signatureTrust: OmniCodeSignatureTrust,
        signingAuthority: String?
    ) {
        self.label = label
        self.displayName = displayName
        self.plistPath = plistPath
        self.executablePath = executablePath
        self.domain = domain
        self.isRunning = isRunning
        self.pid = pid
        self.isDisabled = isDisabled
        self.runAtLoad = runAtLoad
        self.keepAlive = keepAlive
        self.signatureTrust = signatureTrust
        self.signingAuthority = signingAuthority
    }
}

/// 启动项切换/清理操作结果（诚实报告成功或受限原因，严禁伪成功）
public enum OmniStartupActionResult: Sendable, Equatable {
    case succeeded
    case requiresAdministrator(String)
    case failed(String)
}

/// 启动项解析后的 plist 字段
public struct OmniParsedLaunchPlist: Sendable, Equatable {
    public let label: String
    public let executablePath: String?
    public let runAtLoad: Bool
    public let keepAlive: Bool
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
            keepAlive: keepAlive
        )
    }
}

/// 借鉴 `Birth` 设计：统一审计 LaunchAgents / LaunchDaemons、代码签名身份验证与用户代理启停
public actor OmniStartupItemsProvider {
    public init() {}

    public func scanAllItems() async -> [OmniStartupItem] {
        let uid = getuid()
        let userListOutput = runCommand("/bin/launchctl", arguments: ["list"])
        let runningPIDs = OmniStartupItemsParser.parseLaunchctlList(userListOutput)
        let guiDisabledOutput = runCommand("/bin/launchctl", arguments: ["print-disabled", "gui/\(uid)"])
        let systemDisabledOutput = runCommand("/bin/launchctl", arguments: ["print-disabled", "system"])
        let disabledMap = OmniStartupItemsParser.parseDisabledOverrides(systemDisabledOutput)
            .merging(OmniStartupItemsParser.parseDisabledOverrides(guiDisabledOutput)) { _, guiVal in guiVal }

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
                let pidEntry = runningPIDs[parsed.label]
                let pid = pidEntry ?? nil
                let isRunning = (pid ?? 0) > 0
                let isDisabled = disabledMap[parsed.label] ?? false
                let (trust, authority) = inspectSignature(forExecutablePath: parsed.executablePath)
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
                        isDisabled: isDisabled,
                        runAtLoad: parsed.runAtLoad,
                        keepAlive: parsed.keepAlive,
                        signatureTrust: trust,
                        signingAuthority: authority
                    )
                )
            }
        }

        return items.sorted { lhs, rhs in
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
            let enableRes = runCommandWithStatus("/bin/launchctl", arguments: ["enable", serviceTarget])
            let bootRes = runCommandWithStatus("/bin/launchctl", arguments: ["bootstrap", domainTarget, item.plistPath])
            if enableRes.exitCode == 0 || bootRes.exitCode == 0 {
                return .succeeded
            }
            return .failed(bootRes.output.isEmpty ? enableRes.output : bootRes.output)
        } else {
            let disableRes = runCommandWithStatus("/bin/launchctl", arguments: ["disable", serviceTarget])
            let bootoutRes = runCommandWithStatus("/bin/launchctl", arguments: ["bootout", domainTarget, item.plistPath])
            if disableRes.exitCode == 0 || bootoutRes.exitCode == 0 {
                return .succeeded
            }
            return .failed(bootoutRes.output.isEmpty ? disableRes.output : bootoutRes.output)
        }
    }

    /// 停用并安全移入废纸篓（仅限用户代理）
    public func moveItemToTrash(_ item: OmniStartupItem) async -> OmniStartupActionResult {
        guard item.domain.canModifyWithoutRoot else {
            return .requiresAdministrator(item.plistPath)
        }
        _ = await setItemEnabled(item, enabled: false)
        let url = URL(fileURLWithPath: item.plistPath)
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            return .succeeded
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

    private func inspectSignature(forExecutablePath rawPath: String?) -> (OmniCodeSignatureTrust, String?) {
        #if canImport(Security)
        guard let rawPath, !rawPath.isEmpty else {
            return (.unknown, nil)
        }
        let expanded = (rawPath as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: expanded) else {
            return (.unknown, nil)
        }
        let url = URL(fileURLWithPath: expanded)
        var staticCode: SecStaticCode?
        let createStatus = SecStaticCodeCreateWithPath(url as CFURL, [], &staticCode)
        guard createStatus == errSecSuccess, let staticCode else {
            return (.adhocOrUnsigned, nil)
        }
        var infoCF: CFDictionary?
        let copyStatus = SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &infoCF)
        guard copyStatus == errSecSuccess, let info = infoCF as? [String: Any] else {
            return (.adhocOrUnsigned, nil)
        }

        let flagsVal = (info[kSecCodeInfoFlags as String] as? UInt32) ?? 0
        if (flagsVal & SecCodeSignatureFlags.adhoc.rawValue) != 0 {
            return (.adhocOrUnsigned, nil)
        }

        if let certs = info[kSecCodeInfoCertificates as String] as? [SecCertificate],
           let leaf = certs.first {
            var summaryCF: CFString?
            summaryCF = SecCertificateCopySubjectSummary(leaf)
            let authority = summaryCF as String?
            if let authority {
                if authority.contains("Apple") || authority.contains("Software Signing") {
                    return (.apple, authority)
                }
                return (.signedThirdParty, authority)
            }
        }
        if let teamID = info[kSecCodeInfoTeamIdentifier as String] as? String, !teamID.isEmpty {
            return (.signedThirdParty, "Team \(teamID)")
        }
        if let identifier = info[kSecCodeInfoIdentifier as String] as? String, identifier.hasPrefix("com.apple.") {
            return (.apple, "Apple OS")
        }
        return (.adhocOrUnsigned, nil)
        #else
        return (.unknown, nil)
        #endif
    }

    private func runCommand(_ path: String, arguments: [String]) -> String {
        runCommandWithStatus(path, arguments: arguments).output
    }

    private func runCommandWithStatus(_ path: String, arguments: [String]) -> (exitCode: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let outPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = outPipe
        do {
            try process.run()
            let data = outPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let text = String(data: data, encoding: .utf8) ?? ""
            return (process.terminationStatus, text.trimmingCharacters(in: .whitespacesAndNewlines))
        } catch {
            return (-1, error.localizedDescription)
        }
    }
}
