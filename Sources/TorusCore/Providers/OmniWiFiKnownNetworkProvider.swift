import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// 有界外部进程执行结果：包含真实退出码、捕获数据与是否超时标志。
public struct OmniProcessRunResult: Sendable, Equatable {
    public let exitCode: Int32
    public let output: Data
    public let timedOut: Bool

    public init(exitCode: Int32, output: Data, timedOut: Bool) {
        self.exitCode = exitCode
        self.output = output
        self.timedOut = timedOut
    }
}

/// 统一的有界外部进程执行器：独立后台线程排空 stdout 防止 64KB Pipe 写满死锁，
/// 主调用方带超时等待，超时即 terminate 子进程并安全返回 nil / 超时状态。
public enum OmniBoundedProcessRunner: Sendable {
    private final class OutputBox: @unchecked Sendable {
        var data = Data()
    }

    public static func run(
        executablePath: String,
        arguments: [String],
        timeout: TimeInterval
    ) -> Data? {
        let result = runWithStatus(
            executablePath: executablePath,
            arguments: arguments,
            timeout: timeout,
            mergeStderr: false
        )
        guard !result.timedOut, result.exitCode == 0 else { return nil }
        return result.output
    }

    public static func runWithStatus(
        executablePath: String,
        arguments: [String],
        timeout: TimeInterval,
        mergeStderr: Bool = false
    ) -> OmniProcessRunResult {
        guard FileManager.default.isExecutableFile(atPath: executablePath) else {
            return OmniProcessRunResult(exitCode: -1, output: Data(), timedOut: false)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = mergeStderr ? stdout : FileHandle.nullDevice

        let exitSignal = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exitSignal.signal() }

        let readGroup = DispatchGroup()
        let outputBox = OutputBox()

        do {
            try process.run()
        } catch {
            return OmniProcessRunResult(exitCode: -1, output: Data(), timedOut: false)
        }

        // 先启动后台读线程排空 stdout，避免输出超过 64KB 时子进程阻塞在 write()
        readGroup.enter()
        let readHandle = stdout.fileHandleForReading
        DispatchQueue.global(qos: .utility).async {
            outputBox.data = readHandle.readDataToEndOfFile()
            readGroup.leave()
        }

        if exitSignal.wait(timeout: .now() + max(0.01, timeout)) == .timedOut {
            process.terminate()
            try? readHandle.close()
            _ = readGroup.wait(timeout: .now() + 0.25)
            return OmniProcessRunResult(exitCode: -1, output: Data(), timedOut: true)
        }

        _ = readGroup.wait(timeout: .now() + 0.5)
        return OmniProcessRunResult(exitCode: process.terminationStatus, output: outputBox.data, timedOut: false)
    }
}

/// 读取系统「首选网络」名称，供 Wi-Fi 列表区分「已知网络」与「其他网络」。
///
/// 基于 `/usr/sbin/networksetup` 读取系统已知无线网络名称，并强制**有界等待**：
/// 调用 `-listpreferredwirelessnetworks <iface>` 防止异常网络栈导致永久阻塞。
/// networksetup 可能卡在异常的网络栈后面，一个无超时的同步读会永久占住工作线程。
/// 超时/失败一律降级为「无已知网络」，与命令本身读不到时的行为一致。
///
/// 隐私边界：仅读取网络 SSID 名称，绝不查询或缓存已保存的 Wi-Fi 密码与钥匙串凭据。
public enum OmniWiFiKnownNetworkProvider {
    public static let defaultTimeout: TimeInterval = 3.0
    public static let executablePath = "/usr/sbin/networksetup"

    public static func preferredSSIDs(
        interfaceName: String,
        timeout: TimeInterval = defaultTimeout,
        executablePath: String = OmniWiFiKnownNetworkProvider.executablePath
    ) -> Set<String> {
        guard !interfaceName.isEmpty,
              let data = OmniBoundedProcessRunner.run(
                executablePath: executablePath,
                arguments: ["-listpreferredwirelessnetworks", interfaceName],
                timeout: timeout
              ),
              let text = String(data: data, encoding: .utf8) else {
            return []
        }
        return OmniWiFiPreferredNetworkParser.parse(text)
    }
}
