import Foundation

/// 单行带时间轴歌词
public struct OmniSyncedLyricLine: Identifiable, Sendable, Equatable, Hashable, Codable {
    public let id: Int
    public let timeSeconds: Double
    public let text: String

    public init(id: Int, timeSeconds: Double, text: String) {
        self.id = id
        self.timeSeconds = max(0, timeSeconds)
        self.text = text
    }
}

/// 完整曲目同步歌词文档
public struct OmniSyncedLyricsDocument: Sendable, Equatable, Codable {
    public let trackKey: String
    public let lines: [OmniSyncedLyricLine]
    public let isPlainFallback: Bool

    public init(trackKey: String, lines: [OmniSyncedLyricLine], isPlainFallback: Bool = false) {
        self.trackKey = trackKey
        self.lines = lines
        self.isPlainFallback = isPlainFallback
    }

    /// 二分查找当前播放进度命中的歌词行索引
    public func activeLineIndex(at positionSeconds: Double) -> Int? {
        guard !lines.isEmpty else { return nil }
        if isPlainFallback { return 0 }
        let target = max(0, positionSeconds)
        var low = 0
        var high = lines.count - 1
        var matched: Int? = nil

        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].timeSeconds <= target {
                matched = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return matched
    }
}

/// 标准 `[mm:ss.xx]` / `[mm:ss.xxx]` LRC 歌词解析器（纯函数，支持多标签行与排序）
public enum OmniLRCParser: Sendable {
    public static func parse(lrcText: String, trackKey: String) -> OmniSyncedLyricsDocument? {
        let trimmed = lrcText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        guard let tagRegex = try? NSRegularExpression(pattern: "\\[(\\d{1,3}):(\\d{2})(?:\\.(\\d{1,3}))?\\]", options: []) else {
            return nil
        }

        var timedEntries: [(time: Double, text: String)] = []
        var plainLines: [String] = []

        for rawLine in trimmed.split(whereSeparator: \.isNewline) {
            let line = String(rawLine).trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let nsLine = line as NSString
            let fullRange = NSRange(location: 0, length: nsLine.length)
            let matches = tagRegex.matches(in: line, options: [], range: fullRange)

            if matches.isEmpty {
                if !line.hasPrefix("[") {
                    plainLines.append(line)
                }
                continue
            }

            let lyricBody: String = {
                guard let lastMatch = matches.last else { return "" }
                let bodyStart = lastMatch.range.location + lastMatch.range.length
                guard bodyStart <= nsLine.length else { return "" }
                return nsLine.substring(from: bodyStart).trimmingCharacters(in: .whitespaces)
            }()
            guard !lyricBody.isEmpty else { continue }

            for match in matches {
                guard match.numberOfRanges >= 3,
                      let minRange = Range(match.range(at: 1), in: line),
                      let secRange = Range(match.range(at: 2), in: line),
                      let mins = Double(line[minRange]),
                      let secs = Double(line[secRange]) else {
                    continue
                }
                var fracSeconds = 0.0
                if match.numberOfRanges >= 4,
                   match.range(at: 3).location != NSNotFound,
                   let msRange = Range(match.range(at: 3), in: line) {
                    let fracStr = String(line[msRange])
                    let denominator = pow(10.0, Double(fracStr.count))
                    fracSeconds = (Double(fracStr) ?? 0.0) / denominator
                }
                let totalSeconds = mins * 60.0 + secs + fracSeconds
                timedEntries.append((time: totalSeconds, text: lyricBody))
            }
        }

        if !timedEntries.isEmpty {
            let sorted = timedEntries.sorted { lhs, rhs in
                if lhs.time != rhs.time { return lhs.time < rhs.time }
                return lhs.text < rhs.text
            }
            let lines = sorted.enumerated().map { idx, pair in
                OmniSyncedLyricLine(id: idx, timeSeconds: pair.time, text: pair.text)
            }
            return OmniSyncedLyricsDocument(trackKey: trackKey, lines: lines, isPlainFallback: false)
        }

        if !plainLines.isEmpty {
            let lines = plainLines.enumerated().map { idx, text in
                OmniSyncedLyricLine(id: idx, timeSeconds: 0, text: text)
            }
            return OmniSyncedLyricsDocument(trackKey: trackKey, lines: lines, isPlainFallback: true)
        }

        return nil
    }
}
