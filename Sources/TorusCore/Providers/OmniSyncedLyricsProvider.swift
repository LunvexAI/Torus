import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

/// 可选正在播放同步歌词提供者（默认严格关闭不联网，开启后优先查本地磁盘缓存再按需查 lrclib.net）
public actor OmniSyncedLyricsProvider {
    private struct LRCLibResponse: Decodable {
        let syncedLyrics: String?
        let plainLyrics: String?
    }

    public static var defaultCacheDirectory: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Torus", isDirectory: true)
            .appendingPathComponent("LyricsCache", isDirectory: true)
    }

    private let cacheDirectory: URL?
    private let session: URLSession

    public init(cacheDirectory: URL? = OmniSyncedLyricsProvider.defaultCacheDirectory) {
        self.cacheDirectory = cacheDirectory
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5.0
        config.timeoutIntervalForResource = 5.0
        self.session = URLSession(configuration: config)
    }

    public static func trackKey(title: String, artist: String) -> String {
        "\(title.trimmingCharacters(in: .whitespacesAndNewlines))::\(artist.trimmingCharacters(in: .whitespacesAndNewlines))".lowercased()
    }

    public func fetchLyrics(title: String, artist: String, durationSeconds: Double? = nil) async -> OmniSyncedLyricsDocument? {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return nil }
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = Self.trackKey(title: cleanTitle, artist: cleanArtist)

        if let cached = readCachedLRC(forKey: key),
           let doc = OmniLRCParser.parse(lrcText: cached, trackKey: key) {
            return doc
        }

        guard var comps = URLComponents(string: "https://lrclib.net/api/get") else {
            return nil
        }
        var items = [URLQueryItem(name: "track_name", value: cleanTitle)]
        if !cleanArtist.isEmpty {
            items.append(URLQueryItem(name: "artist_name", value: cleanArtist))
        }
        if let durationSeconds, durationSeconds > 1 {
            items.append(URLQueryItem(name: "duration", value: String(Int(durationSeconds.rounded()))))
        }
        comps.queryItems = items
        guard let url = comps.url else { return nil }

        var request = URLRequest(url: url, timeoutInterval: 5.0)
        request.setValue("Torus/1.0 (+https://torus.lunvexai.com)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            let decoded = try JSONDecoder().decode(LRCLibResponse.self, from: data)
            let rawText = (decoded.syncedLyrics?.isEmpty == false) ? decoded.syncedLyrics : decoded.plainLyrics
            guard let rawText,
                  let doc = OmniLRCParser.parse(lrcText: rawText, trackKey: key) else {
                return nil
            }
            writeCachedLRC(rawText, forKey: key)
            return doc
        } catch {
            return nil
        }
    }

    private func cacheFileURL(forKey key: String) -> URL? {
        guard let cacheDirectory else { return nil }
        let digestName: String
        #if canImport(CryptoKit)
        let hash = SHA256.hash(data: Data(key.utf8))
        digestName = hash.map { String(format: "%02x", $0) }.joined()
        #else
        digestName = String(abs(key.hashValue))
        #endif
        return cacheDirectory.appendingPathComponent("\(digestName).lrc", isDirectory: false)
    }

    private func readCachedLRC(forKey key: String) -> String? {
        guard let fileURL = cacheFileURL(forKey: key),
              let content = try? String(contentsOf: fileURL, encoding: .utf8),
              !content.isEmpty else {
            return nil
        }
        return content
    }

    private func writeCachedLRC(_ content: String, forKey key: String) {
        guard let cacheDirectory, let fileURL = cacheFileURL(forKey: key) else { return }
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        try? content.write(to: fileURL, atomically: true, encoding: .utf8)
    }
}
