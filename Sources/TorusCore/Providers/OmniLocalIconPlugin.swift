import Foundation

/// 本地只读 JSON 图标插件清单（manifest.json）
public struct OmniLocalIconPluginManifest: Codable, Equatable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var label: String
    public var refreshIntervalSeconds: Int
    public var dataFile: String

    public init(
        id: String,
        name: String,
        label: String,
        refreshIntervalSeconds: Int = 5,
        dataFile: String = "data.json"
    ) {
        self.id = id
        self.name = name
        self.label = label
        self.refreshIntervalSeconds = max(2, min(300, refreshIntervalSeconds))
        self.dataFile = dataFile
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case label
        case refreshIntervalSeconds
        case dataFile
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawId = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        let rawName = try c.decodeIfPresent(String.self, forKey: .name) ?? rawId
        let rawLabel = try c.decodeIfPresent(String.self, forKey: .label) ?? "PLG"
        let rawInterval = try c.decodeIfPresent(Int.self, forKey: .refreshIntervalSeconds) ?? 5
        let rawFile = try c.decodeIfPresent(String.self, forKey: .dataFile) ?? "data.json"
        self.init(
            id: rawId,
            name: rawName,
            label: rawLabel,
            refreshIntervalSeconds: rawInterval,
            dataFile: rawFile
        )
    }
}

/// 本地插件输出数据载荷（data.json，严格只读且不含脚本执行）
public struct OmniLocalIconPluginData: Codable, Equatable, Hashable, Sendable {
    public var title: String?
    public var value: String
    public var accentHex: String?
    public var tooltip: String?
    public var updatedAt: String?

    public init(
        title: String? = nil,
        value: String,
        accentHex: String? = nil,
        tooltip: String? = nil,
        updatedAt: String? = nil
    ) {
        self.title = title
        self.value = value
        self.accentHex = OmniHexColor.normalize(accentHex)
        self.tooltip = tooltip
        self.updatedAt = updatedAt
    }
}

/// 供菜单栏胶囊与设置页消费的只读插件渲染快照
public struct OmniLocalIconPluginSnapshot: Equatable, Hashable, Sendable {
    public var pluginID: String
    public var pluginName: String
    public var topLabel: String
    public var bottomValue: String
    public var accentHex: String?
    public var tooltip: String?
    public var folderName: String?
    public var loadedAt: Date

    public init(
        pluginID: String,
        pluginName: String,
        topLabel: String,
        bottomValue: String,
        accentHex: String? = nil,
        tooltip: String? = nil,
        folderName: String? = nil,
        loadedAt: Date = Date()
    ) {
        self.pluginID = pluginID
        self.pluginName = pluginName
        self.topLabel = String(topLabel.prefix(6)).uppercased()
        self.bottomValue = String(bottomValue.prefix(8))
        self.accentHex = OmniHexColor.normalize(accentHex)
        self.tooltip = tooltip
        self.folderName = folderName
        self.loadedAt = loadedAt
    }
}

/// 本地只读插件加载诊断态（供设置页精确展示加载数量与安全/格式拦截原因）
public enum OmniLocalIconPluginDiagnostic: Equatable, Hashable, Sendable {
    case loaded(activeName: String, totalDetected: Int)
    case directoryEmpty
    case invalidJSON(pluginFolder: String)
    case exceededMaxSize(pluginFolder: String)
    case blockedUnsafePath(pluginFolder: String)
}

/// 本地只读 JSON 图标插件模板定义（用于设置页模板画廊与一键安装）
public struct OmniLocalIconPluginTemplate: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let folderName: String
    public let symbolName: String
    public let titleKey: String
    public let descriptionKey: String
    public let manifest: OmniLocalIconPluginManifest
    public let initialData: OmniLocalIconPluginData
    public let shellUpdateExample: String

    public init(
        folderName: String,
        symbolName: String,
        titleKey: String,
        descriptionKey: String,
        manifest: OmniLocalIconPluginManifest,
        initialData: OmniLocalIconPluginData,
        shellUpdateExample: String
    ) {
        self.id = manifest.id
        self.folderName = folderName
        self.symbolName = symbolName
        self.titleKey = titleKey
        self.descriptionKey = descriptionKey
        self.manifest = manifest
        self.initialData = initialData
        self.shellUpdateExample = shellUpdateExample
    }

    /// 5 套开箱即用的只读 JSON 插件模板（严格只读，由外部脚本或 CI Hook 更新 data.json）
    public static let builtInTemplates: [OmniLocalIconPluginTemplate] = [
        OmniLocalIconPluginTemplate(
            folderName: "git-branch",
            symbolName: "arrow.triangle.branch",
            titleKey: "settings.plugin.template.git.title",
            descriptionKey: "settings.plugin.template.git.desc",
            manifest: OmniLocalIconPluginManifest(
                id: "git-branch",
                name: "Git Active Branch",
                label: "GIT",
                refreshIntervalSeconds: 3,
                dataFile: "data.json"
            ),
            initialData: OmniLocalIconPluginData(
                title: "GIT",
                value: "main",
                accentHex: "#10B981",
                tooltip: "Git Active Branch (updated by shell hook)"
            ),
            shellUpdateExample: #"""
branch=$(git branch --show-current 2>/dev/null || echo detached); cat <<EOF > "$HOME/Library/Application Support/Torus/IconPlugins/git-branch/data.json"
{"title":"GIT","value":"$branch","accentHex":"#10B981","tooltip":"Git: $branch"}
EOF
"""#
        ),
        OmniLocalIconPluginTemplate(
            folderName: "docker-containers",
            symbolName: "shippingbox.fill",
            titleKey: "settings.plugin.template.docker.title",
            descriptionKey: "settings.plugin.template.docker.desc",
            manifest: OmniLocalIconPluginManifest(
                id: "docker-containers",
                name: "Docker Containers",
                label: "DOCK",
                refreshIntervalSeconds: 5,
                dataFile: "data.json"
            ),
            initialData: OmniLocalIconPluginData(
                title: "DOCK",
                value: "3 UP",
                accentHex: "#0EA5E9",
                tooltip: "Running Docker containers count"
            ),
            shellUpdateExample: #"""
cnt=$(docker ps -q 2>/dev/null | wc -l | tr -d ' '); cat <<EOF > "$HOME/Library/Application Support/Torus/IconPlugins/docker-containers/data.json"
{"title":"DOCK","value":"${cnt} UP","accentHex":"#0EA5E9","tooltip":"Docker running: $cnt"}
EOF
"""#
        ),
        OmniLocalIconPluginTemplate(
            folderName: "pomodoro-focus",
            symbolName: "timer",
            titleKey: "settings.plugin.template.pomodoro.title",
            descriptionKey: "settings.plugin.template.pomodoro.desc",
            manifest: OmniLocalIconPluginManifest(
                id: "pomodoro-focus",
                name: "Pomodoro Focus",
                label: "POMO",
                refreshIntervalSeconds: 2,
                dataFile: "data.json"
            ),
            initialData: OmniLocalIconPluginData(
                title: "POMO",
                value: "25:00",
                accentHex: "#F59E0B",
                tooltip: "Focus timer countdown (25m)"
            ),
            shellUpdateExample: #"""
cat <<'EOF' > "$HOME/Library/Application Support/Torus/IconPlugins/pomodoro-focus/data.json"
{"title":"POMO","value":"18:45","accentHex":"#F59E0B","tooltip":"Pomodoro Deep Work"}
EOF
"""#
        ),
        OmniLocalIconPluginTemplate(
            folderName: "ci-build-status",
            symbolName: "checkmark.seal.fill",
            titleKey: "settings.plugin.template.ci.title",
            descriptionKey: "settings.plugin.template.ci.desc",
            manifest: OmniLocalIconPluginManifest(
                id: "ci-build-status",
                name: "CI Build Status",
                label: "CI",
                refreshIntervalSeconds: 10,
                dataFile: "data.json"
            ),
            initialData: OmniLocalIconPluginData(
                title: "CI",
                value: "PASS",
                accentHex: "#22C55E",
                tooltip: "Latest pipeline status: PASS"
            ),
            shellUpdateExample: #"""
cat <<'EOF' > "$HOME/Library/Application Support/Torus/IconPlugins/ci-build-status/data.json"
{"title":"CI","value":"PASS","accentHex":"#22C55E","tooltip":"Pipeline build passed"}
EOF
"""#
        ),
        OmniLocalIconPluginTemplate(
            folderName: "ai-token-quota",
            symbolName: "sparkles",
            titleKey: "settings.plugin.template.llm.title",
            descriptionKey: "settings.plugin.template.llm.desc",
            manifest: OmniLocalIconPluginManifest(
                id: "ai-token-quota",
                name: "LLM Quota Meter",
                label: "LLM",
                refreshIntervalSeconds: 15,
                dataFile: "data.json"
            ),
            initialData: OmniLocalIconPluginData(
                title: "LLM",
                value: "82%",
                accentHex: "#8B5CF6",
                tooltip: "Remaining daily AI token quota"
            ),
            shellUpdateExample: #"""
cat <<'EOF' > "$HOME/Library/Application Support/Torus/IconPlugins/ai-token-quota/data.json"
{"title":"LLM","value":"82%","accentHex":"#8B5CF6","tooltip":"Daily token quota remaining: 82%"}
EOF
"""#
        )
    ]
}

/// 本地只读插件目录巡检结果
public struct OmniLocalIconPluginInspection: Equatable, Hashable, Sendable {
    public let snapshot: OmniLocalIconPluginSnapshot?
    public let diagnostic: OmniLocalIconPluginDiagnostic
    public let availableSnapshots: [OmniLocalIconPluginSnapshot]

    public init(
        snapshot: OmniLocalIconPluginSnapshot?,
        diagnostic: OmniLocalIconPluginDiagnostic,
        availableSnapshots: [OmniLocalIconPluginSnapshot] = []
    ) {
        self.snapshot = snapshot
        self.diagnostic = diagnostic
        self.availableSnapshots = availableSnapshots
    }
}

/// 安全只读本地 JSON 图标插件加载器（强制单文件 64 KB 上限与路径逃逸拦截）
public enum OmniLocalIconPluginLoader: Sendable {
    public static let maxJSONFileBytes = 64 * 1024

    private enum ReadFailureReason: Error {
        case missing
        case unsafePathOrSymlink
        case exceededMaxSize
        case unreadable
    }

    public static var defaultPluginsDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport.appendingPathComponent("Torus/IconPlugins", isDirectory: true)
    }

    public static var defaultHUDPushFileURL: URL {
        defaultPluginsDirectory.appendingPathComponent("live-hud-push.json", isDirectory: false)
    }

    public static func loadHUDPushPayload(at fileURL: URL = defaultHUDPushFileURL) -> OmniLocalHUDPushPayload? {
        let baseDir = fileURL.deletingLastPathComponent().resolvingSymlinksInPath()
        var basePrefix = baseDir.path
        if !basePrefix.hasSuffix("/") { basePrefix += "/" }
        guard case .success(let data) = safeReadBoundedJSONFile(
            at: fileURL,
            mustStayInsidePrefix: basePrefix,
            maxBytes: OmniLocalHUDPushPayload.maxFileBytes
        ) else {
            return nil
        }
        guard let raw = try? JSONDecoder().decode(OmniLocalHUDPushPayload.self, from: data),
              let sanitized = raw.sanitized() else {
            return nil
        }
        return sanitized
    }

    public static func loadFirstEnabledPlugin(in baseDirectory: URL) -> OmniLocalIconPluginSnapshot? {
        inspectPlugins(in: baseDirectory, preferredPluginID: nil).snapshot
    }

    public static func inspectPlugins(
        in baseDirectory: URL,
        preferredPluginID: String? = nil
    ) -> OmniLocalIconPluginInspection {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: baseDirectory.path, isDirectory: &isDir), isDir.boolValue else {
            return OmniLocalIconPluginInspection(snapshot: nil, diagnostic: .directoryEmpty, availableSnapshots: [])
        }

        let resolvedBase = baseDirectory.resolvingSymlinksInPath()
        let basePrefix = resolvedBase.path.hasSuffix("/") ? resolvedBase.path : (resolvedBase.path + "/")

        guard let children = try? fm.contentsOfDirectory(
            at: baseDirectory,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return OmniLocalIconPluginInspection(snapshot: nil, diagnostic: .directoryEmpty, availableSnapshots: [])
        }

        let sortedDirs = children.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        var validSnapshots: [OmniLocalIconPluginSnapshot] = []
        var lastError: OmniLocalIconPluginDiagnostic?

        for pluginDir in sortedDirs {
            let folderName = pluginDir.lastPathComponent
            guard let resVals = try? pluginDir.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  resVals.isDirectory == true else {
                continue
            }
            if resVals.isSymbolicLink == true {
                lastError = .blockedUnsafePath(pluginFolder: folderName)
                continue
            }

            let resolvedPluginDir = pluginDir.resolvingSymlinksInPath()
            let pluginPrefix = resolvedPluginDir.path.hasSuffix("/") ? resolvedPluginDir.path : (resolvedPluginDir.path + "/")
            guard resolvedPluginDir.path.hasPrefix(basePrefix) else {
                lastError = .blockedUnsafePath(pluginFolder: folderName)
                continue
            }

            let manifestURL = pluginDir.appendingPathComponent("manifest.json", isDirectory: false)
            let manifestBytes: Data
            switch safeReadBoundedJSONFile(at: manifestURL, mustStayInsidePrefix: pluginPrefix) {
            case .success(let data):
                manifestBytes = data
            case .failure(let reason):
                lastError = mapDiagnostic(reason: reason, folderName: folderName) ?? lastError
                continue
            }

            guard let manifest = try? JSONDecoder().decode(OmniLocalIconPluginManifest.self, from: manifestBytes) else {
                lastError = .invalidJSON(pluginFolder: folderName)
                continue
            }

            let sanitizedRelPath = manifest.dataFile.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !sanitizedRelPath.isEmpty,
                  !sanitizedRelPath.hasPrefix("/"),
                  !sanitizedRelPath.contains("..") else {
                lastError = .blockedUnsafePath(pluginFolder: folderName)
                continue
            }

            let dataURL = pluginDir.appendingPathComponent(sanitizedRelPath, isDirectory: false)
            let payloadBytes: Data
            switch safeReadBoundedJSONFile(at: dataURL, mustStayInsidePrefix: pluginPrefix) {
            case .success(let data):
                payloadBytes = data
            case .failure(let reason):
                lastError = mapDiagnostic(reason: reason, folderName: folderName) ?? lastError
                continue
            }

            guard let payload = try? JSONDecoder().decode(OmniLocalIconPluginData.self, from: payloadBytes) else {
                lastError = .invalidJSON(pluginFolder: folderName)
                continue
            }

            let resolvedTop = (payload.title?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
                ?? manifest.label
            let resolvedValue = payload.value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !resolvedTop.isEmpty, !resolvedValue.isEmpty else {
                lastError = .invalidJSON(pluginFolder: folderName)
                continue
            }

            validSnapshots.append(OmniLocalIconPluginSnapshot(
                pluginID: manifest.id,
                pluginName: manifest.name,
                topLabel: resolvedTop,
                bottomValue: resolvedValue,
                accentHex: payload.accentHex,
                tooltip: payload.tooltip,
                folderName: folderName
            ))
        }

        let normalizedPreferredID = preferredPluginID?.trimmingCharacters(in: .whitespacesAndNewlines)
        let activeSnapshot: OmniLocalIconPluginSnapshot? = {
            if let targetID = normalizedPreferredID, !targetID.isEmpty,
               let matched = validSnapshots.first(where: { $0.pluginID == targetID }) {
                return matched
            }
            return validSnapshots.first
        }()

        if let activeSnapshot {
            return OmniLocalIconPluginInspection(
                snapshot: activeSnapshot,
                diagnostic: .loaded(activeName: activeSnapshot.pluginName, totalDetected: validSnapshots.count),
                availableSnapshots: validSnapshots
            )
        }
        return OmniLocalIconPluginInspection(
            snapshot: nil,
            diagnostic: lastError ?? .directoryEmpty,
            availableSnapshots: []
        )
    }

    private static func mapDiagnostic(reason: ReadFailureReason, folderName: String) -> OmniLocalIconPluginDiagnostic? {
        switch reason {
        case .missing:
            return nil
        case .unsafePathOrSymlink:
            return .blockedUnsafePath(pluginFolder: folderName)
        case .exceededMaxSize:
            return .exceededMaxSize(pluginFolder: folderName)
        case .unreadable:
            return .invalidJSON(pluginFolder: folderName)
        }
    }

    /// 将内置插件模板安全写入插件根目录（强制校验目录名防路径逃逸，单文件 <= 64 KB）
    @discardableResult
    public static func installTemplate(
        _ template: OmniLocalIconPluginTemplate,
        in baseDirectory: URL,
        overwrite: Bool = false
    ) -> Bool {
        let folder = template.folderName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !folder.isEmpty, !folder.contains("/"), !folder.contains("..") else {
            return false
        }
        let relDataFile = template.manifest.dataFile.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !relDataFile.isEmpty, !relDataFile.hasPrefix("/"), !relDataFile.contains("..") else {
            return false
        }

        let fm = FileManager.default
        let targetDir = baseDirectory.appendingPathComponent(folder, isDirectory: true)
        let manifestURL = targetDir.appendingPathComponent("manifest.json", isDirectory: false)
        let dataURL = targetDir.appendingPathComponent(relDataFile, isDirectory: false)
        do {
            try fm.createDirectory(at: targetDir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

            if overwrite || !fm.fileExists(atPath: manifestURL.path) {
                let manifestData = try encoder.encode(template.manifest)
                guard manifestData.count <= maxJSONFileBytes else { return false }
                try manifestData.write(to: manifestURL, options: .atomic)
            }
            if overwrite || !fm.fileExists(atPath: dataURL.path) {
                let payloadData = try encoder.encode(template.initialData)
                guard payloadData.count <= maxJSONFileBytes else { return false }
                try payloadData.write(to: dataURL, options: .atomic)
            }
            return true
        } catch {
            return false
        }
    }

    /// 安全更新已安装插件的 `data.json` 展示值（严格校验路径不逃逸且总长 <= 64 KB）
    @discardableResult
    public static func updatePluginValue(
        pluginID: String,
        newValue: String,
        in baseDirectory: URL
    ) -> Bool {
        let trimmedValue = String(newValue.trimmingCharacters(in: .whitespacesAndNewlines).prefix(16))
        guard !trimmedValue.isEmpty else { return false }

        let fm = FileManager.default
        let resolvedBase = baseDirectory.resolvingSymlinksInPath()
        let basePrefix = resolvedBase.path.hasSuffix("/") ? resolvedBase.path : (resolvedBase.path + "/")
        guard let children = try? fm.contentsOfDirectory(
            at: baseDirectory,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return false
        }

        for pluginDir in children {
            guard let resVals = try? pluginDir.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  resVals.isDirectory == true,
                  resVals.isSymbolicLink != true else {
                continue
            }
            let resolvedPluginDir = pluginDir.resolvingSymlinksInPath()
            let pluginPrefix = resolvedPluginDir.path.hasSuffix("/") ? resolvedPluginDir.path : (resolvedPluginDir.path + "/")
            guard resolvedPluginDir.path.hasPrefix(basePrefix) else { continue }

            let manifestURL = pluginDir.appendingPathComponent("manifest.json", isDirectory: false)
            guard case .success(let manifestBytes) = safeReadBoundedJSONFile(at: manifestURL, mustStayInsidePrefix: pluginPrefix),
                  let manifest = try? JSONDecoder().decode(OmniLocalIconPluginManifest.self, from: manifestBytes),
                  manifest.id == pluginID else {
                continue
            }

            let sanitizedRelPath = manifest.dataFile.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !sanitizedRelPath.isEmpty,
                  !sanitizedRelPath.hasPrefix("/"),
                  !sanitizedRelPath.contains("..") else {
                return false
            }

            let dataURL = pluginDir.appendingPathComponent(sanitizedRelPath, isDirectory: false)
            let existingPayload: OmniLocalIconPluginData? = {
                guard case .success(let dataBytes) = safeReadBoundedJSONFile(at: dataURL, mustStayInsidePrefix: pluginPrefix) else {
                    return nil
                }
                return try? JSONDecoder().decode(OmniLocalIconPluginData.self, from: dataBytes)
            }()

            let updated = OmniLocalIconPluginData(
                title: existingPayload?.title ?? manifest.label,
                value: trimmedValue,
                accentHex: existingPayload?.accentHex,
                tooltip: existingPayload?.tooltip,
                updatedAt: ISO8601DateFormatter().string(from: Date())
            )
            do {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                let data = try encoder.encode(updated)
                guard data.count <= maxJSONFileBytes else { return false }
                try data.write(to: dataURL, options: .atomic)
                return true
            } catch {
                return false
            }
        }
        return false
    }

    @discardableResult
    public static func installExamplePluginIfNeeded(in baseDirectory: URL) -> Bool {
        let fm = FileManager.default
        let exampleDir = baseDirectory.appendingPathComponent("latency-demo", isDirectory: true)
        let manifestURL = exampleDir.appendingPathComponent("manifest.json", isDirectory: false)
        let dataURL = exampleDir.appendingPathComponent("data.json", isDirectory: false)
        do {
            try fm.createDirectory(at: exampleDir, withIntermediateDirectories: true)
            if !fm.fileExists(atPath: manifestURL.path) {
                let manifest = OmniLocalIconPluginManifest(
                    id: "latency-demo",
                    name: "Local Metric Demo",
                    label: "PING",
                    refreshIntervalSeconds: 5,
                    dataFile: "data.json"
                )
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                let data = try encoder.encode(manifest)
                try data.write(to: manifestURL, options: .atomic)
            }
            if !fm.fileExists(atPath: dataURL.path) {
                let payload = OmniLocalIconPluginData(
                    title: "PING",
                    value: "12ms",
                    accentHex: "#10B981",
                    tooltip: "Static sample plugin (write any JSON to data.json to update)"
                )
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                let data = try encoder.encode(payload)
                try data.write(to: dataURL, options: .atomic)
            }
            return true
        } catch {
            return false
        }
    }

    private static func safeReadBoundedJSONFile(
        at url: URL,
        mustStayInsidePrefix: String,
        maxBytes: Int = maxJSONFileBytes
    ) -> Result<Data, ReadFailureReason> {
        let fm = FileManager.default
        if let linkVals = try? url.resourceValues(forKeys: [.isSymbolicLinkKey]),
           linkVals.isSymbolicLink == true {
            return .failure(.unsafePathOrSymlink)
        }
        guard fm.fileExists(atPath: url.path) else {
            return .failure(.missing)
        }
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
              values.isSymbolicLink != true,
              values.isRegularFile == true else {
            return .failure(.unsafePathOrSymlink)
        }
        if let fileSize = values.fileSize, fileSize > maxBytes {
            return .failure(.exceededMaxSize)
        }
        let resolved = url.resolvingSymlinksInPath()
        guard resolved.path.hasPrefix(mustStayInsidePrefix) else {
            return .failure(.unsafePathOrSymlink)
        }
        guard let data = try? Data(contentsOf: resolved, options: [.mappedIfSafe]) else {
            return .failure(.unreadable)
        }
        if data.count > maxBytes {
            return .failure(.exceededMaxSize)
        }
        return .success(data)
    }
}

/// 本地外部脚本推送顶部 Live HUD 状态载荷（`IconPlugins/live-hud-push.json` 或 `torus://hud/show?...`）
public struct OmniLocalHUDPushPayload: Codable, Equatable, Hashable, Sendable {
    public static let maxFileBytes = 16 * 1024

    public var id: String?
    public var symbolName: String?
    public var title: String
    public var detail: String?
    public var tint: String?
    public var progress: Double?
    public var durationSeconds: Double?
    public var timestamp: TimeInterval?

    public init(
        id: String? = nil,
        symbolName: String? = nil,
        title: String,
        detail: String? = nil,
        tint: String? = nil,
        progress: Double? = nil,
        durationSeconds: Double? = nil,
        timestamp: TimeInterval? = nil
    ) {
        self.id = id
        self.symbolName = symbolName
        self.title = title
        self.detail = detail
        self.tint = tint
        self.progress = progress
        self.durationSeconds = durationSeconds
        self.timestamp = timestamp
    }

    public func deduplicationToken() -> String {
        if let id = id?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty {
            return "id:\(id):\(timestamp ?? 0)"
        }
        return "body:\(title):\(detail ?? ""):\(timestamp ?? 0)"
    }

    public func sanitized() -> OmniLocalHUDPushPayload? {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return nil }
        return OmniLocalHUDPushPayload(
            id: id?.trimmingCharacters(in: .whitespacesAndNewlines),
            symbolName: symbolName?.trimmingCharacters(in: .whitespacesAndNewlines),
            title: String(trimmedTitle.prefix(80)),
            detail: detail?.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120).description,
            tint: tint?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
            progress: progress.map { max(0.0, min(1.0, $0.isFinite ? $0 : 0.0)) },
            durationSeconds: durationSeconds.map { max(0.8, min(5.0, $0.isFinite ? $0 : 1.8)) },
            timestamp: timestamp
        )
    }

    public func toHUDNotice() -> OmniLiveHUDNotice {
        let resolvedTint: OmniLiveHUDTint = {
            switch tint?.lowercased() {
            case "green": return .green
            case "orange": return .orange
            case "red": return .red
            case "blue": return .blue
            default: return .brand
            }
        }()
        let resolvedSymbol = (symbolName?.isEmpty == false) ? symbolName! : "bell.badge.fill"
        return OmniLiveHUDNotice(
            symbolName: resolvedSymbol,
            title: title,
            detail: detail,
            tint: resolvedTint,
            progress: progress,
            durationSeconds: durationSeconds ?? 2.2
        )
    }
}
