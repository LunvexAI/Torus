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
    public var loadedAt: Date

    public init(
        pluginID: String,
        pluginName: String,
        topLabel: String,
        bottomValue: String,
        accentHex: String? = nil,
        tooltip: String? = nil,
        loadedAt: Date = Date()
    ) {
        self.pluginID = pluginID
        self.pluginName = pluginName
        self.topLabel = String(topLabel.prefix(6)).uppercased()
        self.bottomValue = String(bottomValue.prefix(8))
        self.accentHex = OmniHexColor.normalize(accentHex)
        self.tooltip = tooltip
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

/// 本地只读插件目录巡检结果
public struct OmniLocalIconPluginInspection: Equatable, Hashable, Sendable {
    public let snapshot: OmniLocalIconPluginSnapshot?
    public let diagnostic: OmniLocalIconPluginDiagnostic

    public init(
        snapshot: OmniLocalIconPluginSnapshot?,
        diagnostic: OmniLocalIconPluginDiagnostic
    ) {
        self.snapshot = snapshot
        self.diagnostic = diagnostic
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

    public static func loadFirstEnabledPlugin(in baseDirectory: URL) -> OmniLocalIconPluginSnapshot? {
        inspectPlugins(in: baseDirectory).snapshot
    }

    public static func inspectPlugins(in baseDirectory: URL) -> OmniLocalIconPluginInspection {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: baseDirectory.path, isDirectory: &isDir), isDir.boolValue else {
            return OmniLocalIconPluginInspection(snapshot: nil, diagnostic: .directoryEmpty)
        }

        let resolvedBase = baseDirectory.resolvingSymlinksInPath()
        let basePrefix = resolvedBase.path.hasSuffix("/") ? resolvedBase.path : (resolvedBase.path + "/")

        guard let children = try? fm.contentsOfDirectory(
            at: baseDirectory,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return OmniLocalIconPluginInspection(snapshot: nil, diagnostic: .directoryEmpty)
        }

        let sortedDirs = children.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        var firstSnapshot: OmniLocalIconPluginSnapshot?
        var validCount = 0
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

            validCount += 1
            if firstSnapshot == nil {
                firstSnapshot = OmniLocalIconPluginSnapshot(
                    pluginID: manifest.id,
                    pluginName: manifest.name,
                    topLabel: resolvedTop,
                    bottomValue: resolvedValue,
                    accentHex: payload.accentHex,
                    tooltip: payload.tooltip
                )
            }
        }

        if let firstSnapshot {
            return OmniLocalIconPluginInspection(
                snapshot: firstSnapshot,
                diagnostic: .loaded(activeName: firstSnapshot.pluginName, totalDetected: validCount)
            )
        }
        return OmniLocalIconPluginInspection(
            snapshot: nil,
            diagnostic: lastError ?? .directoryEmpty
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
        mustStayInsidePrefix: String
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
        if let fileSize = values.fileSize, fileSize > maxJSONFileBytes {
            return .failure(.exceededMaxSize)
        }
        let resolved = url.resolvingSymlinksInPath()
        guard resolved.path.hasPrefix(mustStayInsidePrefix) else {
            return .failure(.unsafePathOrSymlink)
        }
        guard let data = try? Data(contentsOf: resolved, options: [.mappedIfSafe]) else {
            return .failure(.unreadable)
        }
        if data.count > maxJSONFileBytes {
            return .failure(.exceededMaxSize)
        }
        return .success(data)
    }
}
