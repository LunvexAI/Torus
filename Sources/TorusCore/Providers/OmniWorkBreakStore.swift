import Foundation

/// 工作休息提醒本地持久化存储（原子 JSON 写入 Application Support，零云端上传）
public final class OmniWorkBreakStore: Sendable {
    private let configURL: URL
    private let recordsURL: URL

    public init(directory: URL? = nil) {
        let baseDir: URL
        if let directory {
            baseDir = directory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            baseDir = appSupport.appendingPathComponent("Torus", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
        self.configURL = baseDir.appendingPathComponent("work_break_config.json")
        self.recordsURL = baseDir.appendingPathComponent("work_break_records.json")
    }

    public func loadConfig() -> OmniWorkBreakConfig {
        guard let data = try? Data(contentsOf: configURL) else { return .default }
        let decoder = JSONDecoder()
        return (try? decoder.decode(OmniWorkBreakConfig.self, from: data)) ?? .default
    }

    public func saveConfig(_ config: OmniWorkBreakConfig) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(config) else { return }
        try? data.write(to: configURL, options: [.atomic])
    }

    public func loadRecords() -> [OmniWorkBreakRecord] {
        guard let data = try? Data(contentsOf: recordsURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([OmniWorkBreakRecord].self, from: data)) ?? []
    }

    public func saveRecords(_ records: [OmniWorkBreakRecord]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(records) else { return }
        try? data.write(to: recordsURL, options: [.atomic])
    }
}
