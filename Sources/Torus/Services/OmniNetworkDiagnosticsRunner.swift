import Foundation
import TorusCore

/// 网络微诊断后台执行器（全部按需触发，绝不在后台静默请求公网）
public enum OmniNetworkDiagnosticsRunner: Sendable {
    public static func runPing(host: String) async -> Double? {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains(where: { $0.isWhitespace }),
              let output = await runCommand(executable: "/sbin/ping", arguments: ["-c", "2", "-W", "1500", trimmed]) else {
            return nil
        }
        return OmniNetworkDiagnosticsParser.parsePingLatencyMs(from: output)
    }

    public static func fetchPublicIP() async -> Result<(ip: String, location: String?), Error> {
        let endpoints = [
            "https://api.ip.sb/geoip",
            "https://api.ipify.org?format=json"
        ]
        var lastError: Error = NSError(
            domain: "com.torus.networkDiagnostics",
            code: -1,
            userInfo: [NSLocalizedDescriptionKey: "Unavailable"]
        )
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6
        config.timeoutIntervalForResource = 8
        let session = URLSession(configuration: config)

        for rawURL in endpoints {
            guard let url = URL(string: rawURL) else { continue }
            var request = URLRequest(url: url)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("Torus/1.0", forHTTPHeaderField: "User-Agent")
            do {
                let (data, response) = try await session.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? -1
                guard (200...299).contains(status) else {
                    lastError = NSError(
                        domain: "com.torus.networkDiagnostics",
                        code: status,
                        userInfo: [NSLocalizedDescriptionKey: "HTTP \(status)"]
                    )
                    continue
                }
                if let parsed = OmniNetworkDiagnosticsParser.parsePublicIPJSON(from: data) {
                    return .success(parsed)
                }
            } catch {
                lastError = error
            }
        }
        return .failure(lastError)
    }

    public static func flushDNSCache() async -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/dscacheutil")
                process.arguments = ["-flushcache"]
                process.standardOutput = Pipe()
                process.standardError = Pipe()
                do {
                    try process.run()
                    process.waitUntilExit()
                    continuation.resume(returning: process.terminationStatus == 0)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    private static func runCommand(executable: String, arguments: [String]) async -> String? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                let outPipe = Pipe()
                process.standardOutput = outPipe
                process.standardError = Pipe()
                do {
                    try process.run()
                    let data = outPipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    let output = String(data: data, encoding: .utf8)
                    continuation.resume(returning: output)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}
