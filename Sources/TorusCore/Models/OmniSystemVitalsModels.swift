import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// 内核内存压力等级（对齐 kern.memorystatus_vm_pressure_level）
public enum OmniMemoryPressureLevel: Int32, Sendable, Equatable, Hashable, Codable {
    case unknown = 0
    case normal = 1
    case warning = 2
    case critical = 4

    public init(rawKernelLevel: Int32) {
        switch rawKernelLevel {
        case 1: self = .normal
        case 2: self = .warning
        case 4: self = .critical
        default: self = .unknown
        }
    }
}

/// 性能遥测刷新频率三档一键预设（省电 / 均衡 / 响应优先）
public enum OmniRefreshCadencePreset: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case powerSaver
    case balanced
    case responsive

    public var id: String { rawValue }

    public var schedule: OmniHardwareRefreshSchedule {
        switch self {
        case .powerSaver:
            return OmniHardwareRefreshSchedule(fastMetricsIntervalSeconds: 5, slowMetricsIntervalSeconds: 15)
        case .balanced:
            return OmniHardwareRefreshSchedule(fastMetricsIntervalSeconds: 2, slowMetricsIntervalSeconds: 6)
        case .responsive:
            return OmniHardwareRefreshSchedule(fastMetricsIntervalSeconds: 1, slowMetricsIntervalSeconds: 3)
        }
    }
}

/// Apple Silicon (M1–M6) 与 Intel 处理器的芯片识别及主频估算器（无法识别时如实返回 nil，绝不伪造）
public enum OmniCPUChipFrequencyEstimator: Sendable {
    public static func readBrandString() -> String? {
        #if canImport(Darwin)
        var size: Int = 0
        guard sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0) == 0, size > 1 else {
            return nil
        }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0) == 0 else {
            return nil
        }
        let endIdx = buffer.firstIndex(of: 0) ?? buffer.endIndex
        let bytes = buffer[..<endIdx].map { UInt8(bitPattern: $0) }
        let raw = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? nil : raw
        #else
        return nil
        #endif
    }

    public static func readHardwareNominalFrequencyGHz() -> Double? {
        #if canImport(Darwin)
        var hz: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        guard sysctlbyname("hw.cpufrequency", &hz, &size, nil, 0) == 0, hz > 100_000_000 else {
            return nil
        }
        return (Double(hz) / 1_000_000_000.0 * 100.0).rounded() / 100.0
        #else
        return nil
        #endif
    }

    public static func frequencyRangeGHz(forBrandString brand: String) -> (minGHz: Double, maxGHz: Double)? {
        let lower = brand.lowercased()
        let isHighTier = lower.contains("pro") || lower.contains("max") || lower.contains("ultra")
        if lower.contains("apple m6") {
            return (1.00, 4.75)
        }
        if lower.contains("apple m5") {
            return isHighTier ? (1.00, 4.65) : (1.00, 4.55)
        }
        if lower.contains("apple m4") {
            return (0.90, 4.41)
        }
        if lower.contains("apple m3") {
            return (0.70, 4.05)
        }
        if lower.contains("apple m2") {
            return (0.60, 3.50)
        }
        if lower.contains("apple m1") {
            return (0.60, 3.20)
        }
        return nil
    }

    public static func estimateGHz(
        brandString: String?,
        cpuUsagePercent: Double,
        nominalGHz: Double? = nil
    ) -> Double? {
        if let brandString, let range = frequencyRangeGHz(forBrandString: brandString) {
            let load = max(0.0, min(1.0, cpuUsagePercent / 100.0))
            let estimated = range.minGHz + (range.maxGHz - range.minGHz) * pow(load, 0.72)
            return max(range.minGHz, (estimated * 100.0).rounded() / 100.0)
        }
        if let nominalGHz, nominalGHz > 0.1 {
            return (nominalGHz * 100.0).rounded() / 100.0
        }
        return nil
    }
}

/// 硬件性能分指标刷新周期策略（高频瞬时指标 vs 低频传感器与磁盘/进程）
public struct OmniHardwareRefreshSchedule: Codable, Equatable, Hashable, Sendable {
    public var fastMetricsIntervalSeconds: Int   // CPU / GPU / RAM / FPS (1~10s，默认 2s)
    public var slowMetricsIntervalSeconds: Int   // 温度 / 磁盘卷 / 高占用应用 (2~30s，默认 6s)

    public static let `default` = OmniHardwareRefreshSchedule()

    public init(
        fastMetricsIntervalSeconds: Int = 2,
        slowMetricsIntervalSeconds: Int = 6
    ) {
        self.fastMetricsIntervalSeconds = max(1, min(10, fastMetricsIntervalSeconds))
        self.slowMetricsIntervalSeconds = max(2, min(30, slowMetricsIntervalSeconds))
    }

    public var matchedPreset: OmniRefreshCadencePreset? {
        OmniRefreshCadencePreset.allCases.first { $0.schedule == self }
    }

    public func clamped() -> OmniHardwareRefreshSchedule {
        OmniHardwareRefreshSchedule(
            fastMetricsIntervalSeconds: fastMetricsIntervalSeconds,
            slowMetricsIntervalSeconds: slowMetricsIntervalSeconds
        )
    }

    private enum CodingKeys: String, CodingKey {
        case fastMetricsIntervalSeconds
        case slowMetricsIntervalSeconds
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let fast = try c.decodeIfPresent(Int.self, forKey: .fastMetricsIntervalSeconds) ?? 2
        let slow = try c.decodeIfPresent(Int.self, forKey: .slowMetricsIntervalSeconds) ?? 6
        self.init(fastMetricsIntervalSeconds: fast, slowMetricsIntervalSeconds: slow)
    }
}

/// 挂载磁盘卷详情（支持根目录与外置移动硬盘/SSD）
public struct OmniMountedVolumeInfo: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let name: String
    public let mountPath: String
    public let bsdDevice: String?
    public let totalBytes: UInt64
    public let availableBytes: UInt64
    public let readBytesPerSec: UInt64
    public let writeBytesPerSec: UInt64
    public let isRemovable: Bool
    public let isInternal: Bool
    public let isRootVolume: Bool

    public init(
        id: String? = nil,
        name: String,
        mountPath: String,
        bsdDevice: String? = nil,
        totalBytes: UInt64,
        availableBytes: UInt64,
        readBytesPerSec: UInt64 = 0,
        writeBytesPerSec: UInt64 = 0,
        isRemovable: Bool = false,
        isInternal: Bool = true,
        isRootVolume: Bool = false
    ) {
        self.id = id ?? mountPath
        self.name = name
        self.mountPath = mountPath
        self.bsdDevice = bsdDevice
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
        self.readBytesPerSec = readBytesPerSec
        self.writeBytesPerSec = writeBytesPerSec
        self.isRemovable = isRemovable
        self.isInternal = isInternal
        self.isRootVolume = isRootVolume
    }

    public var usedBytes: UInt64 {
        totalBytes >= availableBytes ? (totalBytes - availableBytes) : 0
    }

    public var usedFraction: Double {
        guard totalBytes > 0 else { return 0 }
        return max(0, min(1, Double(usedBytes) / Double(totalBytes)))
    }

    public var isEjectable: Bool {
        !isRootVolume && (isRemovable || !isInternal) && mountPath.hasPrefix("/Volumes/")
    }
}

/// CPU / 内存 / GPU / 网络高占用进程条目
public struct OmniTopProcessItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let name: String
    public let cpuPercent: Double
    public let memoryBytes: UInt64
    public let pids: [Int32]
    public let gpuScore: Double
    public let networkBytesInPerSec: UInt64
    public let networkBytesOutPerSec: UInt64

    public init(
        id: String,
        name: String,
        cpuPercent: Double,
        memoryBytes: UInt64,
        pids: [Int32] = [],
        gpuScore: Double = 0,
        networkBytesInPerSec: UInt64 = 0,
        networkBytesOutPerSec: UInt64 = 0
    ) {
        self.id = id
        self.name = name
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
        self.pids = pids
        self.gpuScore = gpuScore
        self.networkBytesInPerSec = networkBytesInPerSec
        self.networkBytesOutPerSec = networkBytesOutPerSec
    }

    public var primaryPID: Int32? { pids.first }

    public var networkTotalBytesPerSec: UInt64 {
        networkBytesInPerSec &+ networkBytesOutPerSec
    }
}

/// 进程榜单与网络/父子 PID 解析器
public enum OmniProcessListParser {
    public static func parseTopProcesses(
        psOutput: String,
        limit: Int = 5
    ) -> (topCPU: [OmniTopProcessItem], topMemory: [OmniTopProcessItem]) {
        guard limit > 0 else { return ([], []) }
        let detailed = parseProcessesWithPIDs(psOutput: psOutput, limit: limit)
        if !detailed.topCPU.isEmpty || !detailed.topMemory.isEmpty || !detailed.allItemsByName.isEmpty {
            return (detailed.topCPU, detailed.topMemory)
        }
        // 兼容旧测试格式：`/bin/ps -Aceo pcpu,rss,comm`（无 PID 列）
        var aggregated: [String: (cpu: Double, mem: UInt64)] = [:]
        for line in psOutput.split(separator: "\n").dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let parts = trimmed.split(maxSplits: 2, whereSeparator: { $0.isWhitespace })
            guard parts.count == 3,
                  let cpu = Double(parts[0]),
                  let rssKiB = UInt64(parts[1]) else { continue }
            let rawCmd = String(parts[2]).trimmingCharacters(in: .whitespacesAndNewlines)
            let name = rawCmd.components(separatedBy: "/").last ?? rawCmd
            guard !name.isEmpty, name != "ps" else { continue }
            let bytes = rssKiB * 1024
            if let existing = aggregated[name] {
                aggregated[name] = (existing.cpu + cpu, existing.mem + bytes)
            } else {
                aggregated[name] = (cpu, bytes)
            }
        }

        let items = aggregated.map { name, stats in
            OmniTopProcessItem(id: name, name: name, cpuPercent: stats.cpu, memoryBytes: stats.mem)
        }
        let topCPU = items
            .filter { $0.cpuPercent >= 0.3 }
            .sorted {
                if $0.cpuPercent != $1.cpuPercent { return $0.cpuPercent > $1.cpuPercent }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            .prefix(limit)
        let topMemory = items
            .filter { $0.memoryBytes > 0 }
            .sorted {
                if $0.memoryBytes != $1.memoryBytes { return $0.memoryBytes > $1.memoryBytes }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            .prefix(limit)
        return (Array(topCPU), Array(topMemory))
    }

    /// 解析 `/bin/ps -Aceo pid,pcpu,rss,comm`（带 PID 聚合），返回 Top CPU、Top 内存及 PID 映射
    public static func parseProcessesWithPIDs(
        psOutput: String,
        limit: Int = 5
    ) -> (
        topCPU: [OmniTopProcessItem],
        topMemory: [OmniTopProcessItem],
        pidToName: [Int32: String],
        allItemsByName: [String: OmniTopProcessItem]
    ) {
        guard limit > 0 else { return ([], [], [:], [:]) }
        var aggregated: [String: (cpu: Double, mem: UInt64, pids: [Int32])] = [:]
        var pidToName: [Int32: String] = [:]

        for line in psOutput.split(separator: "\n").dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let parts = trimmed.split(maxSplits: 3, whereSeparator: { $0.isWhitespace })
            guard parts.count == 4,
                  let pid = Int32(parts[0]),
                  let cpu = Double(parts[1]),
                  let rssKiB = UInt64(parts[2]) else { continue }
            let rawCmd = String(parts[3]).trimmingCharacters(in: .whitespacesAndNewlines)
            let name = rawCmd.components(separatedBy: "/").last ?? rawCmd
            guard !name.isEmpty, name != "ps" else { continue }

            pidToName[pid] = name
            let bytes = rssKiB * 1024
            if var existing = aggregated[name] {
                existing.cpu += cpu
                existing.mem &+= bytes
                existing.pids.append(pid)
                aggregated[name] = existing
            } else {
                aggregated[name] = (cpu, bytes, [pid])
            }
        }

        var byName: [String: OmniTopProcessItem] = [:]
        for (name, stats) in aggregated {
            byName[name] = OmniTopProcessItem(
                id: name,
                name: name,
                cpuPercent: stats.cpu,
                memoryBytes: stats.mem,
                pids: stats.pids
            )
        }
        let items = Array(byName.values)
        let topCPU = items
            .filter { $0.cpuPercent >= 0.3 }
            .sorted {
                if $0.cpuPercent != $1.cpuPercent { return $0.cpuPercent > $1.cpuPercent }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            .prefix(limit)
        let topMemory = items
            .filter { $0.memoryBytes > 0 }
            .sorted {
                if $0.memoryBytes != $1.memoryBytes { return $0.memoryBytes > $1.memoryBytes }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            .prefix(limit)
        return (Array(topCPU), Array(topMemory), pidToName, byName)
    }

    /// 解析 `/bin/ps -Ao pid,ppid` 返回 pid -> ppid 映射表
    public static func parseProcessParentMap(psOutput: String) -> [Int32: Int32] {
        var map: [Int32: Int32] = [:]
        for rawLine in psOutput.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            let fields = trimmed.split(omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
            guard fields.count >= 2,
                  let pid = Int32(fields[0]),
                  let ppid = Int32(fields[1]) else {
                continue
            }
            map[pid] = ppid
        }
        return map
    }

    /// 按父子关系广度优先展开后代 PID（子进程先于父进程，便于安全终止）
    public static func collectDescendantPIDs(roots: [Int32], parentMap: [Int32: Int32]) -> [Int32] {
        var childrenByParent: [Int32: [Int32]] = [:]
        for (pid, ppid) in parentMap where pid != ppid && pid > 1 {
            childrenByParent[ppid, default: []].append(pid)
        }
        var seen: Set<Int32> = []
        var descendants: [Int32] = []
        var queue: [Int32] = roots.filter { $0 > 1 }
        for pid in queue { seen.insert(pid) }

        while !queue.isEmpty {
            let current = queue.removeFirst()
            for child in childrenByParent[current, default: []] {
                if seen.insert(child).inserted {
                    descendants.append(child)
                    queue.append(child)
                }
            }
        }
        return descendants.reversed() + roots.filter { $0 > 1 }
    }

    public struct NettopProcessCounter: Sendable, Equatable {
        public let name: String
        public let pid: Int32?
        public let bytesIn: UInt64
        public let bytesOut: UInt64

        public init(name: String, pid: Int32?, bytesIn: UInt64, bytesOut: UInt64) {
            self.name = name
            self.pid = pid
            self.bytesIn = bytesIn
            self.bytesOut = bytesOut
        }
    }

    /// 解析 `nettop -P -L 1 -n -x -J bytes_in,bytes_out` 输出
    public static func parseNettopCounters(_ output: String) -> [NettopProcessCounter] {
        var counters: [NettopProcessCounter] = []
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let cols = line.split(separator: ",", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard cols.count >= 3,
                  !cols[0].isEmpty,
                  cols[1] != "bytes_in",
                  let bytesIn = UInt64(cols[1]),
                  let bytesOut = UInt64(cols[2]) else {
                continue
            }
            let rawProc = cols[0]
            var name = rawProc
            var pid: Int32? = nil
            if let dotIndex = rawProc.lastIndex(of: ".") {
                let suffix = rawProc[rawProc.index(after: dotIndex)...]
                if let parsedPID = Int32(suffix) {
                    pid = parsedPID
                    name = String(rawProc[..<dotIndex])
                }
            }
            guard !name.isEmpty else { continue }
            counters.append(NettopProcessCounter(name: name, pid: pid, bytesIn: bytesIn, bytesOut: bytesOut))
        }
        return counters
    }
}

/// 设备性能与健康度综合快照
public struct OmniSystemVitalsSnapshot: Sendable, Equatable, Hashable {
    // CPU
    public var cpuUsagePercent: Double      // 0 ~ 100
    public var cpuUserPercent: Double       // 0 ~ 100
    public var cpuSystemPercent: Double     // 0 ~ 100
    public var cpuCoreCount: Int
    public var performanceCoreCount: Int
    public var efficiencyCoreCount: Int
    public var performanceCoreUsagePercent: Double?
    public var efficiencyCoreUsagePercent: Double?
    public var chipModelName: String?
    public var estimatedCPUFrequencyGHz: Double?
    public var loadAverage1m: Double
    public var loadAverage5m: Double
    public var loadAverage15m: Double
    public var cpuHistory: [Double]         // 最近 24 点利用率 (0 ~ 100)

    // 内存（字节）
    public var memoryTotalBytes: UInt64
    public var memoryAppBytes: UInt64
    public var memoryWiredBytes: UInt64
    public var memoryCompressedBytes: UInt64
    public var memoryUsedBytes: UInt64
    public var memoryPurgeableBytes: UInt64
    public var memoryCachedBytes: UInt64
    public var memoryFreeBytes: UInt64
    public var swapUsedBytes: UInt64
    public var swapTotalBytes: UInt64
    public var memoryPressure: OmniMemoryPressureLevel
    public var memoryPressurePercent: Int?   // 0 ~ 100 (100 - kern.memorystatus_level，缺失时为 nil)
    public var memoryHistory: [Double]      // 最近 24 点已用占比 (0 ~ 100)

    // GPU 与硬件显示帧率
    public var gpuUsagePercent: Double?
    public var gpuHistory: [Double]         // 最近 24 点 GPU 利用率 (0 ~ 100)
    public var displayFPS: Double?          // Apple Silicon DCP 硬件 swap 实时帧率 (FPS，读不到保持 nil)
    public var fpsHistory: [Double]         // 最近 24 点帧率 (0 ~ 240)
    public var isDisplayFPSSupported: Bool

    // 温度与风扇（读不到保持 nil，绝不捏造）
    public var cpuTemperatureCelsius: Double?
    public var cpuMaxTemperatureCelsius: Double?
    public var gpuTemperatureCelsius: Double?
    public var socTemperatureCelsius: Double?
    public var fanRPMs: [Double]
    public var temperatureHistory: [Double] // 最近 24 点温度 (°C)

    // 磁盘空间、全挂载卷与实时 I/O 速率
    public var diskTotalBytes: UInt64
    public var diskAvailableBytes: UInt64
    public var diskReadBytesPerSec: UInt64
    public var diskWriteBytesPerSec: UInt64
    public var diskReadHistory: [Double]    // 最近 24 点读速率 (KB/s)
    public var diskWriteHistory: [Double]   // 最近 24 点写速率 (KB/s)
    public var mountedVolumes: [OmniMountedVolumeInfo]
    public var topCPUProcesses: [OmniTopProcessItem]
    public var topMemoryProcesses: [OmniTopProcessItem]
    public var topGPUProcesses: [OmniTopProcessItem]
    public var topNetworkProcesses: [OmniTopProcessItem]
    public var topEnergyApps: [OmniHighEnergyAppItem]
    public var lastProcessSampleAt: Date?
    public var lastSampledAt: Date?

    public var isSupported: Bool

    public init(
        cpuUsagePercent: Double = 0,
        cpuUserPercent: Double = 0,
        cpuSystemPercent: Double = 0,
        cpuCoreCount: Int = 0,
        performanceCoreCount: Int = 0,
        efficiencyCoreCount: Int = 0,
        performanceCoreUsagePercent: Double? = nil,
        efficiencyCoreUsagePercent: Double? = nil,
        chipModelName: String? = nil,
        estimatedCPUFrequencyGHz: Double? = nil,
        loadAverage1m: Double = 0,
        loadAverage5m: Double = 0,
        loadAverage15m: Double = 0,
        cpuHistory: [Double] = Array(repeating: 0, count: 24),
        memoryTotalBytes: UInt64 = 0,
        memoryAppBytes: UInt64 = 0,
        memoryWiredBytes: UInt64 = 0,
        memoryCompressedBytes: UInt64 = 0,
        memoryUsedBytes: UInt64 = 0,
        memoryPurgeableBytes: UInt64 = 0,
        memoryCachedBytes: UInt64 = 0,
        memoryFreeBytes: UInt64 = 0,
        swapUsedBytes: UInt64 = 0,
        swapTotalBytes: UInt64 = 0,
        memoryPressure: OmniMemoryPressureLevel = .normal,
        memoryPressurePercent: Int? = nil,
        memoryHistory: [Double] = Array(repeating: 0, count: 24),
        gpuUsagePercent: Double? = nil,
        gpuHistory: [Double] = Array(repeating: 0, count: 24),
        displayFPS: Double? = nil,
        fpsHistory: [Double] = Array(repeating: 0, count: 24),
        isDisplayFPSSupported: Bool = false,
        cpuTemperatureCelsius: Double? = nil,
        cpuMaxTemperatureCelsius: Double? = nil,
        gpuTemperatureCelsius: Double? = nil,
        socTemperatureCelsius: Double? = nil,
        fanRPMs: [Double] = [],
        temperatureHistory: [Double] = Array(repeating: 0, count: 24),
        diskTotalBytes: UInt64 = 0,
        diskAvailableBytes: UInt64 = 0,
        diskReadBytesPerSec: UInt64 = 0,
        diskWriteBytesPerSec: UInt64 = 0,
        diskReadHistory: [Double] = Array(repeating: 0, count: 24),
        diskWriteHistory: [Double] = Array(repeating: 0, count: 24),
        mountedVolumes: [OmniMountedVolumeInfo] = [],
        topCPUProcesses: [OmniTopProcessItem] = [],
        topMemoryProcesses: [OmniTopProcessItem] = [],
        topGPUProcesses: [OmniTopProcessItem] = [],
        topNetworkProcesses: [OmniTopProcessItem] = [],
        topEnergyApps: [OmniHighEnergyAppItem] = [],
        lastProcessSampleAt: Date? = nil,
        lastSampledAt: Date? = nil,
        isSupported: Bool = false
    ) {
        self.cpuUsagePercent = max(0, min(100, cpuUsagePercent))
        self.cpuUserPercent = max(0, min(100, cpuUserPercent))
        self.cpuSystemPercent = max(0, min(100, cpuSystemPercent))
        self.cpuCoreCount = max(0, cpuCoreCount)
        self.performanceCoreCount = max(0, performanceCoreCount)
        self.efficiencyCoreCount = max(0, efficiencyCoreCount)
        self.performanceCoreUsagePercent = performanceCoreUsagePercent.map { max(0, min(100, $0)) }
        self.efficiencyCoreUsagePercent = efficiencyCoreUsagePercent.map { max(0, min(100, $0)) }
        self.chipModelName = chipModelName
        self.estimatedCPUFrequencyGHz = estimatedCPUFrequencyGHz
        self.loadAverage1m = loadAverage1m
        self.loadAverage5m = loadAverage5m
        self.loadAverage15m = loadAverage15m
        self.cpuHistory = cpuHistory
        self.memoryTotalBytes = memoryTotalBytes
        self.memoryAppBytes = memoryAppBytes
        self.memoryWiredBytes = memoryWiredBytes
        self.memoryCompressedBytes = memoryCompressedBytes
        self.memoryUsedBytes = memoryUsedBytes
        self.memoryPurgeableBytes = memoryPurgeableBytes
        self.memoryCachedBytes = memoryCachedBytes
        self.memoryFreeBytes = memoryFreeBytes
        self.swapUsedBytes = swapUsedBytes
        self.swapTotalBytes = swapTotalBytes
        self.memoryPressure = memoryPressure
        self.memoryPressurePercent = memoryPressurePercent.map { max(0, min(100, $0)) }
        self.memoryHistory = memoryHistory
        self.gpuUsagePercent = gpuUsagePercent
        self.gpuHistory = gpuHistory
        self.displayFPS = displayFPS
        self.fpsHistory = fpsHistory
        self.isDisplayFPSSupported = isDisplayFPSSupported
        self.cpuTemperatureCelsius = cpuTemperatureCelsius
        self.cpuMaxTemperatureCelsius = cpuMaxTemperatureCelsius
        self.gpuTemperatureCelsius = gpuTemperatureCelsius
        self.socTemperatureCelsius = socTemperatureCelsius
        self.fanRPMs = fanRPMs
        self.temperatureHistory = temperatureHistory
        self.diskTotalBytes = diskTotalBytes
        self.diskAvailableBytes = diskAvailableBytes
        self.diskReadBytesPerSec = diskReadBytesPerSec
        self.diskWriteBytesPerSec = diskWriteBytesPerSec
        self.diskReadHistory = diskReadHistory
        self.diskWriteHistory = diskWriteHistory
        self.mountedVolumes = mountedVolumes
        self.topCPUProcesses = topCPUProcesses
        self.topMemoryProcesses = topMemoryProcesses
        self.topGPUProcesses = topGPUProcesses
        self.topNetworkProcesses = topNetworkProcesses
        self.topEnergyApps = topEnergyApps
        self.lastProcessSampleAt = lastProcessSampleAt
        self.lastSampledAt = lastSampledAt
        self.isSupported = isSupported
    }

    /// Apple Silicon 核心组成文本（如 `4P + 6E`）
    public var coreCompositionSummary: String? {
        guard performanceCoreCount > 0, efficiencyCoreCount > 0 else { return nil }
        return "\(performanceCoreCount)P + \(efficiencyCoreCount)E"
    }

    /// 按需包含可清除内存 (Purgeable) 的已用内存字节数
    public func effectiveMemoryUsedBytes(includingPurgeable: Bool) -> UInt64 {
        guard includingPurgeable else { return memoryUsedBytes }
        let combined = memoryUsedBytes &+ memoryPurgeableBytes
        return memoryTotalBytes > 0 ? min(memoryTotalBytes, combined) : combined
    }

    /// 按需包含可清除内存 (Purgeable) 的已用内存占比（0.0 ~ 1.0）
    public func effectiveMemoryUsedFraction(includingPurgeable: Bool) -> Double {
        guard memoryTotalBytes > 0 else { return 0 }
        let used = effectiveMemoryUsedBytes(includingPurgeable: includingPurgeable)
        return max(0, min(1, Double(used) / Double(memoryTotalBytes)))
    }

    /// 已用内存比例（0.0 ~ 1.0）
    public var memoryUsedFraction: Double {
        guard memoryTotalBytes > 0 else { return 0 }
        return max(0, min(1, Double(memoryUsedBytes) / Double(memoryTotalBytes)))
    }

    /// 根卷已用容量比例（0.0 ~ 1.0）
    public var diskUsedFraction: Double {
        guard diskTotalBytes > 0 else { return 0 }
        let used = diskTotalBytes >= diskAvailableBytes ? (diskTotalBytes - diskAvailableBytes) : 0
        return max(0, min(1, Double(used) / Double(diskTotalBytes)))
    }

    /// 首选展示温度（依次 CPU -> SoC -> GPU）
    public var primaryTemperatureCelsius: Double? {
        cpuTemperatureCelsius ?? socTemperatureCelsius ?? gpuTemperatureCelsius
    }

    /// 辅助格式化字节（支持 GiB / MiB / KiB）
    public static func formatByteSize(_ bytes: UInt64) -> String {
        let gib = Double(bytes) / 1_073_741_824.0
        if gib >= 1.0 {
            return String(format: "%.1f GB", gib)
        }
        let mib = Double(bytes) / 1_048_576.0
        if mib >= 1.0 {
            return String(format: "%.0f MB", mib)
        }
        return String(format: "%.0f KB", Double(bytes) / 1024.0)
    }
}

/// 性能详情页滚动聚焦目标区块（点击对应多胶囊图标直达聚焦）
public enum OmniVitalsFocusSection: String, Sendable, Equatable, Hashable, CaseIterable {
    case cpu
    case memory
    case gpu
    case temperature
    case disk
    case processes
}
