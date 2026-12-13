import Foundation

/// 外接显示器控制后端模式（自动发现 BetterDisplay / 仅原生 DDC / 仅 BetterDisplay）
public enum OmniExternalDisplayBackendMode: String, CaseIterable, Identifiable, Codable, Sendable, Equatable, Hashable {
    case auto
    case ddcOnly
    case betterDisplayOnly

    public var id: String { rawValue }
}

/// BetterDisplay CLI 受控桥接器：仅当用户已主动运行 BetterDisplay 时才会调用 CLI，绝不主动拉起第三方进程。
public enum OmniBetterDisplayClient: Sendable {
    public static let candidateCLIPaths: [String] = [
        "/opt/homebrew/bin/betterdisplaycli",
        "/usr/local/bin/betterdisplaycli",
        "/Applications/BetterDisplay.app/Contents/MacOS/BetterDisplay"
    ]

    public static func resolvedExecutablePath(fileExists: (String) -> Bool = {
        FileManager.default.isExecutableFile(atPath: $0)
    }) -> String? {
        candidateCLIPaths.first(where: fileExists)
    }

    /// 只有在 BetterDisplay 已经在运行且 CLI 存在时才允许桥接调用
    public static func isBackendUsable(
        executablePath: String?,
        betterDisplayRunning: Bool
    ) -> Bool {
        guard betterDisplayRunning, let executablePath, !executablePath.isEmpty else {
            return false
        }
        return true
    }

    /// 解析 CLI 输出中的标量亮度/音量值（支持 `"0.75"`, `"75"`, `"75%"`, `"brightness: 0.72"` 等格式），返回 0.0...1.0
    public static func parseNormalizedScalar(_ output: String) -> Double? {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // 优先匹配首个合法数字（可带百分号）
        let pattern = #"([0-9]+(?:\.[0-9]+)?)\s*(%)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
              let numRange = Range(match.range(at: 1), in: trimmed),
              let raw = Double(trimmed[numRange]),
              raw.isFinite else {
            return nil
        }
        let hasPercent = match.range(at: 2).location != NSNotFound
        if hasPercent || raw > 1.0 {
            return max(0.0, min(1.0, raw / 100.0))
        }
        return max(0.0, min(1.0, raw))
    }

    public static func readFeatureScalar(
        displayID: UInt32,
        feature: String,
        betterDisplayRunning: Bool
    ) -> Double? {
        guard let execPath = resolvedExecutablePath(),
              isBackendUsable(executablePath: execPath, betterDisplayRunning: betterDisplayRunning),
              let data = OmniBoundedProcessRunner.run(
                  executablePath: execPath,
                  arguments: ["get", "-displayID=\(displayID)", "-\(feature)"],
                  timeout: 1.5
              ),
              let output = String(data: data, encoding: .utf8) else {
            return nil
        }
        return parseNormalizedScalar(output)
    }

    public static func setFeatureScalar(
        displayID: UInt32,
        feature: String,
        value: Double,
        betterDisplayRunning: Bool
    ) -> Double? {
        let clamped = max(0.0, min(1.0, value))
        guard let execPath = resolvedExecutablePath(),
              isBackendUsable(executablePath: execPath, betterDisplayRunning: betterDisplayRunning),
              let _ = OmniBoundedProcessRunner.run(
                  executablePath: execPath,
                  arguments: ["set", "-displayID=\(displayID)", "-\(feature)=\(String(format: "%.3f", clamped))"],
                  timeout: 1.5
              ) else {
            return nil
        }
        // 写后回读确认，读不到则至少回传写入请求值；若 CLI 失败已在上面返回 nil
        return readFeatureScalar(displayID: displayID, feature: feature, betterDisplayRunning: betterDisplayRunning) ?? clamped
    }
}
