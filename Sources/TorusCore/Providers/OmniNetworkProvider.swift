import Foundation
import TorusHardwareBridge

/// 速率单位样式（统一应用于菜单栏网速胶囊与状态面板读数）
public enum OmniSpeedUnitStyle: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case standard   // 标准: 2.4 MB/s, 84 KB/s
    case compact    // 紧凑: 2.4M/s, 84K/s
    case minimal    // 极简: 2.4M, 84K

    public var id: String { rawValue }
}

/// 实时网络吞吐速率与可读格式化纯值结构 (OB-M1-03)
public struct OmniNetworkThroughput: Sendable, Equatable, Hashable {
    public let bytesInPerSec: UInt64
    public let bytesOutPerSec: UInt64
    public let activeInterfaceCount: UInt32

    public init(bytesInPerSec: UInt64, bytesOutPerSec: UInt64, activeInterfaceCount: UInt32 = 1) {
        self.bytesInPerSec = bytesInPerSec
        self.bytesOutPerSec = bytesOutPerSec
        self.activeInterfaceCount = activeInterfaceCount
    }

    public var formattedDownSpeed: String {
        Self.formatHumanReadable(bytesInPerSec)
    }

    public var formattedUpSpeed: String {
        Self.formatHumanReadable(bytesOutPerSec)
    }

    /// 统一样式格式化速率（标准 / 紧凑 / 极简）
    public static func formatSpeed(_ bytesPerSec: UInt64, style: OmniSpeedUnitStyle) -> String {
        switch style {
        case .minimal:
            return formatHumanReadable(bytesPerSec)
        case .compact:
            return formatHumanReadable(bytesPerSec) + "/s"
        case .standard:
            if bytesPerSec == 0 {
                return "0 KB/s"
            }
            if bytesPerSec < 1024 {
                return "\(bytesPerSec) B/s"
            }
            let kb = Double(bytesPerSec) / 1024.0
            if kb < 10.0 {
                return String(format: "%.1f KB/s", kb)
            } else if kb < 1000.0 {
                return String(format: "%.0f KB/s", kb)
            }
            let mb = kb / 1024.0
            if mb < 100.0 {
                return String(format: "%.1f MB/s", mb)
            } else if mb < 1000.0 {
                return String(format: "%.0f MB/s", mb)
            }
            let gb = mb / 1024.0
            return String(format: "%.1f GB/s", gb)
        }
    }

    /// 紧凑型微件文本格式（覆盖 B / K / M / G 量级，严格控制在 4~5 字符以内适配 22x22 中心槽位）
    public static func formatHumanReadable(_ bytesPerSec: UInt64) -> String {
        if bytesPerSec == 0 {
            return "0K"
        }
        if bytesPerSec < 1024 {
            return "\(bytesPerSec)B"
        }
        let kb = Double(bytesPerSec) / 1024.0
        if kb < 10.0 {
            return String(format: "%.1fK", kb)
        } else if kb < 1000.0 {
            return String(format: "%.0fK", kb)
        }
        let mb = kb / 1024.0
        if mb < 100.0 {
            return String(format: "%.1fM", mb)
        } else if mb < 1000.0 {
            return String(format: "%.0fM", mb)
        }
        let gb = mb / 1024.0
        return String(format: "%.1fG", gb)
    }
}

/// 64 位网络吞吐差值采样器（Actor 隔离，彻底消除 @unchecked Sendable 与 32位 4GiB 回绕 Bug）
public actor OmniNetworkThroughputSampler {
    private var previousIn: UInt64?
    private var previousOut: UInt64?
    private var previousTimestamp: TimeInterval?

    public init() {}

    /// 注入单调时间戳与 64 位累计字节数计算瞬时速率（支持单元测试模拟 4GiB 边界与网卡重置）
    public func sample(
        totalIn: UInt64,
        totalOut: UInt64,
        timestamp: TimeInterval,
        activeInterfaceCount: UInt32 = 1
    ) -> OmniNetworkThroughput {
        defer {
            previousIn = totalIn
            previousOut = totalOut
            previousTimestamp = timestamp
        }

        guard let prevIn = previousIn,
              let prevOut = previousOut,
              let prevTime = previousTimestamp else {
            return OmniNetworkThroughput(
                bytesInPerSec: 0,
                bytesOutPerSec: 0,
                activeInterfaceCount: activeInterfaceCount
            )
        }

        let dt = timestamp - prevTime
        guard dt >= 0.05 else {
            return OmniNetworkThroughput(
                bytesInPerSec: 0,
                bytesOutPerSec: 0,
                activeInterfaceCount: activeInterfaceCount
            )
        }

        // 若网卡驱动热重启导致当前累计值小于上一次采样值，安全归零而不发生无符号下溢
        let deltaIn: UInt64 = totalIn >= prevIn ? (totalIn - prevIn) : 0
        let deltaOut: UInt64 = totalOut >= prevOut ? (totalOut - prevOut) : 0

        let inRate = UInt64((Double(deltaIn) / dt).rounded())
        let outRate = UInt64((Double(deltaOut) / dt).rounded())

        return OmniNetworkThroughput(
            bytesInPerSec: inRate,
            bytesOutPerSec: outRate,
            activeInterfaceCount: activeInterfaceCount
        )
    }

    public func reset() {
        previousIn = nil
        previousOut = nil
        previousTimestamp = nil
    }
}

/// 网络状态提供者 Actor (遵循 OmniStateProvider)
public actor OmniNetworkProvider: OmniStateProvider {
    public typealias StatePayload = OmniNetworkThroughput

    public nonisolated let identifier: String = "com.torus.provider.network"

    private let sampler = OmniNetworkThroughputSampler()
    private let broadcaster = OmniStreamBroadcaster<OmniNetworkThroughput>(
        initialValue: OmniNetworkThroughput(bytesInPerSec: 0, bytesOutPerSec: 0)
    )
    private var pollingTask: Task<Void, Never>?
    public private(set) var currentDemand: OmniDemandLevel = .idle

    public init() {}

    public nonisolated func stateStream() -> AsyncStream<OmniNetworkThroughput> {
        AsyncStream { continuation in
            Task {
                let innerStream = await broadcaster.makeStream()
                for await item in innerStream {
                    continuation.yield(item)
                }
                continuation.finish()
            }
        }
    }

    public func activate(demand: OmniDemandLevel) async {
        currentDemand = demand
        pollingTask?.cancel()
        pollingTask = nil

        let gen = await broadcaster.advanceGeneration()
        guard demand > .idle else {
            await sampler.reset()
            _ = await broadcaster.yield(
                OmniNetworkThroughput(bytesInPerSec: 0, bytesOutPerSec: 0, activeInterfaceCount: 0),
                generation: gen
            )
            return
        }

        // .panelActive 面板展开时先采基线并在 250ms 后出首帧真实速率，随后 500ms 高精度刷新；.backgroundSlot 1000ms 刷新
        let intervalNanoseconds: UInt64 = (demand == .panelActive) ? 500_000_000 : 1_000_000_000
        let initialDeltaDelay: UInt64 = (demand == .panelActive) ? 250_000_000 : intervalNanoseconds

        pollingTask = Task { [weak self] in
            guard let self else { return }
            await self.performSingleSample(generation: gen)
            try? await Task.sleep(nanoseconds: initialDeltaDelay)
            while !Task.isCancelled {
                await self.performSingleSample(generation: gen)
                try? await Task.sleep(nanoseconds: intervalNanoseconds)
            }
        }
    }

    public func deactivate() async {
        await activate(demand: .idle)
    }

    private func performSingleSample(generation: UInt64) async {
        let raw = omni_read_net_counters64()
        guard raw.success else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let throughput = await sampler.sample(
            totalIn: raw.total_ibytes,
            totalOut: raw.total_obytes,
            timestamp: now,
            activeInterfaceCount: raw.active_physical_if_count
        )
        _ = await broadcaster.yield(throughput, generation: generation)
    }
}
