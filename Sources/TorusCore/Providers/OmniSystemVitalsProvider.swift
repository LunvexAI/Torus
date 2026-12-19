import Foundation
import TorusHardwareBridge

/// 设备性能与健康度遥测 Actor（遵循 ADR-004 按需触发与休眠零采样契约）
///
/// 仅当以下任一条件满足时启动 2.0s 周期采集：
/// - 主控制台面板处于展开状态（`OmniDemandLevel.panelActive`）
/// - 用户启用了状态栏「性能与存储胶囊」或将主外环映射为 `.cpuLoad`
public actor OmniSystemVitalsProvider: OmniStateProvider {
    public typealias StatePayload = OmniSystemVitalsSnapshot

    public nonisolated let identifier: String = "com.torus.provider.systemVitals"

    private let broadcaster = OmniStreamBroadcaster<OmniSystemVitalsSnapshot>(
        initialValue: OmniSystemVitalsSnapshot()
    )
    private var previousCPUTicks: omni_cpu_ticks_t?
    private var previousClusterTicks: omni_cpu_cluster_ticks_t?
    private var lastPCoreUsage: Double?
    private var lastECoreUsage: Double?
    private var previousDiskSnapshot: omni_disk_snapshot_t?
    private var previousSwapCounters: omni_display_swap_counters_t?
    private var previousTimestamp: Date?
    private var previousSwapTimestamp: Date?
    private var cpuHistory: [Double] = Array(repeating: 0, count: 24)
    private var memoryHistory: [Double] = Array(repeating: 0, count: 24)
    private var gpuHistory: [Double] = Array(repeating: 0, count: 24)
    private var fpsHistory: [Double] = Array(repeating: 0, count: 24)
    private var temperatureHistory: [Double] = Array(repeating: 0, count: 24)
    private var diskReadHistory: [Double] = Array(repeating: 0, count: 24)
    private var diskWriteHistory: [Double] = Array(repeating: 0, count: 24)
    private var lastCPUUser: Double = 0
    private var lastCPUSystem: Double = 0
    private var lastSampleTimestamp: Date?
    private var lastSnapshot: OmniSystemVitalsSnapshot?
    private var currentDemand: OmniDemandLevel = .idle
    private var continuousSamplingEnabled: Bool = false
    private var isDisplayAsleep: Bool = false
    private var temperatureMonitoringEnabled: Bool = true
    private var collectorFlags: OmniVitalsCollectorFlags = .full
    private var refreshSchedule: OmniHardwareRefreshSchedule = .default
    private var samplingTask: Task<Void, Never>?
    private var lastSlowMetricsTimestamp: Date?
    private var cachedThermalSnap: omni_thermal_snapshot_t?
    private var cachedMountedVolumes: [OmniMountedVolumeInfo] = []
    private var lastProcessSampleTimestamp: Date?
    private var cachedTopCPU: [OmniTopProcessItem] = []
    private var cachedTopMemory: [OmniTopProcessItem] = []
    private var cachedTopGPU: [OmniTopProcessItem] = []
    private var cachedTopNetwork: [OmniTopProcessItem] = []
    private var cachedTopEnergyApps: [OmniHighEnergyAppItem] = []
    private var energyWindow = OmniApplicationEnergyWindow(windowSeconds: 60.0)
    private var lastValidSnapshot: OmniSystemVitalsSnapshot?
    private var lastValidSnapshotAt: Date?
    private let volumeCollector = OmniMountedVolumeCollector()
    private let extendedProcessMonitor = OmniExtendedProcessMonitor()
    private let cachedChipBrandString = OmniCPUChipFrequencyEstimator.readBrandString()
    private let cachedNominalFrequencyGHz = OmniCPUChipFrequencyEstimator.readHardwareNominalFrequencyGHz()

    public init() {}

    public nonisolated func stateStream() -> AsyncStream<OmniSystemVitalsSnapshot> {
        AsyncStream { continuation in
            Task {
                let stream = await broadcaster.makeStream()
                for await snap in stream {
                    continuation.yield(snap)
                }
                continuation.finish()
            }
        }
    }

    public func activate(demand: OmniDemandLevel) async {
        currentDemand = demand
        await reconcileSamplingLoop()
    }

    public func deactivate() async {
        currentDemand = .idle
        continuousSamplingEnabled = false
        samplingTask?.cancel()
        samplingTask = nil
    }

    public func setContinuousSamplingRequired(_ required: Bool) async {
        continuousSamplingEnabled = required
        await reconcileSamplingLoop()
    }

    public func setCollectorFlags(_ flags: OmniVitalsCollectorFlags) async {
        collectorFlags = flags
        temperatureMonitoringEnabled = flags.thermalAndFans
        if !flags.cpu {
            previousCPUTicks = nil
            previousClusterTicks = nil
            lastPCoreUsage = nil
            lastECoreUsage = nil
        }
        if !flags.thermalAndFans {
            cachedThermalSnap = nil
        }
        if !flags.diskAndVolumes {
            previousDiskSnapshot = nil
            cachedMountedVolumes = []
        }
        if !flags.fps {
            previousSwapCounters = nil
            previousSwapTimestamp = nil
        }
        if !flags.topProcesses {
            cachedTopCPU = []
            cachedTopMemory = []
            cachedTopGPU = []
            cachedTopNetwork = []
            cachedTopEnergyApps = []
            lastProcessSampleTimestamp = nil
        }
        await reconcileSamplingLoop()
    }

    public func setTemperatureMonitoringEnabled(_ enabled: Bool) async {
        collectorFlags.thermalAndFans = enabled
        temperatureMonitoringEnabled = enabled
        if !enabled {
            cachedThermalSnap = nil
            temperatureHistory = Array(repeating: 0, count: 24)
        }
    }

    /// 息屏/休眠时立即挂起所有轮询以保持零能耗，亮屏恢复后立刻按当前需求恢复采样
    public func setDisplayAsleep(_ asleep: Bool) async {
        guard isDisplayAsleep != asleep else { return }
        isDisplayAsleep = asleep
        await reconcileSamplingLoop()
    }

    /// 更新分指标刷新周期策略（高频瞬时指标与低频传感器/卷/进程分别调度）
    public func setRefreshSchedule(_ schedule: OmniHardwareRefreshSchedule) async {
        let clamped = schedule.clamped()
        guard refreshSchedule != clamped else { return }
        refreshSchedule = clamped
        if samplingTask != nil {
            samplingTask?.cancel()
            samplingTask = nil
            await reconcileSamplingLoop()
        }
    }

    /// 返回最近 maxAge 秒内（默认 5 分钟）最近一帧有效快照，消除重开详情页时首帧空白闪烁
    public func cachedRecentSnapshot(maxAge: TimeInterval = 300.0, now: Date = Date()) -> OmniSystemVitalsSnapshot? {
        guard let snap = lastValidSnapshot, let sampledAt = lastValidSnapshotAt else {
            return nil
        }
        guard now.timeIntervalSince(sampledAt) <= max(1.0, maxAge) else {
            return nil
        }
        return snap
    }

    /// 立即采集一帧完整性能快照（面板展开或手动刷新时调用；默认 0.4s 内并发重入直接复用最新帧）
    @discardableResult
    public func sampleOnce(force: Bool = false, forceProcesses: Bool = false) async -> OmniSystemVitalsSnapshot {
        let now = Date()
        if !force, !forceProcesses,
           let lastSampleTimestamp,
           let lastSnapshot,
           now.timeIntervalSince(lastSampleTimestamp) < 0.4 {
            return lastSnapshot
        }
        var cpuTicks = omni_cpu_ticks_t()
        var clusterTicks = omni_cpu_cluster_ticks_t()
        if collectorFlags.cpu {
            cpuTicks = omni_read_cpu_ticks()
            // 首次采样无前序 Mach Tick 基线时，等待 180ms 采集真实双帧差值，绝不用 loadavg 伪造首帧虚高百分比
            if previousCPUTicks == nil, cpuTicks.success {
                previousCPUTicks = cpuTicks
                previousClusterTicks = omni_read_cpu_cluster_ticks()
                try? await Task.sleep(nanoseconds: 180_000_000)
                cpuTicks = omni_read_cpu_ticks()
            }
            clusterTicks = omni_read_cpu_cluster_ticks()
        }
        let memSnap = collectorFlags.memory ? omni_read_memory_snapshot() : omni_memory_snapshot_t()
        let gpuSnap = collectorFlags.gpu ? omni_read_gpu_utilization() : omni_gpu_snapshot_t()
        let slowDue = forceProcesses
            || (lastSlowMetricsTimestamp.map { now.timeIntervalSince($0) >= Double(refreshSchedule.slowMetricsIntervalSeconds) } ?? true)
        let thermalSnap: omni_thermal_snapshot_t
        if temperatureMonitoringEnabled && collectorFlags.thermalAndFans {
            if slowDue || cachedThermalSnap == nil {
                let freshThermal = omni_read_thermal_snapshot()
                cachedThermalSnap = freshThermal
                thermalSnap = freshThermal
            } else {
                thermalSnap = cachedThermalSnap ?? omni_thermal_snapshot_t()
            }
        } else {
            thermalSnap = omni_thermal_snapshot_t()
        }
        let diskSnap = collectorFlags.diskAndVolumes ? omni_read_disk_snapshot() : omni_disk_snapshot_t()
        let swapCounters = collectorFlags.fps ? omni_read_display_swap_counters() : omni_display_swap_counters_t()

        var cpuTotal = 0.0
        var cpuUser = 0.0
        var cpuSys = 0.0
        var didComputeCPU = false
        if let prev = previousCPUTicks {
            didComputeCPU = omni_compute_cpu_usage_percent(
                prev,
                cpuTicks,
                &cpuTotal,
                &cpuUser,
                &cpuSys
            )
        }
        previousCPUTicks = cpuTicks

        if clusterTicks.supported, let prevCluster = previousClusterTicks {
            var pPct = 0.0
            var ePct = 0.0
            if omni_compute_cpu_cluster_usage_percent(prevCluster, clusterTicks, &pPct, &ePct) {
                lastPCoreUsage = pPct
                lastECoreUsage = ePct
            }
        }
        previousClusterTicks = clusterTicks

        if didComputeCPU {
            lastCPUUser = cpuUser
            lastCPUSystem = cpuSys
            cpuHistory.append(cpuTotal)
            if cpuHistory.count > 24 {
                cpuHistory.removeFirst(cpuHistory.count - 24)
            }
        } else if let last = cpuHistory.last {
            cpuTotal = last
            cpuUser = lastCPUUser
            cpuSys = lastCPUSystem
        }

        var readPerSec: UInt64 = 0
        var writePerSec: UInt64 = 0
        if let prevDisk = previousDiskSnapshot,
           let prevTime = previousTimestamp,
           prevDisk.io_supported && diskSnap.io_supported {
            let dt = max(0.25, now.timeIntervalSince(prevTime))
            if diskSnap.read_bytes_total >= prevDisk.read_bytes_total {
                readPerSec = UInt64(Double(diskSnap.read_bytes_total - prevDisk.read_bytes_total) / dt)
            }
            if diskSnap.write_bytes_total >= prevDisk.write_bytes_total {
                writePerSec = UInt64(Double(diskSnap.write_bytes_total - prevDisk.write_bytes_total) / dt)
            }
        }
        previousDiskSnapshot = diskSnap
        previousTimestamp = now

        let fans: [Double] = temperatureMonitoringEnabled ? [
            thermalSnap.fan_rpm.0,
            thermalSnap.fan_rpm.1,
            thermalSnap.fan_rpm.2,
            thermalSnap.fan_rpm.3
        ].prefix(Int(max(0, min(4, thermalSnap.fan_count)))).map { $0 } : []

        let memPercent = memSnap.total_bytes > 0
            ? min(100.0, max(0.0, Double(memSnap.used_bytes) / Double(memSnap.total_bytes) * 100.0))
            : 0.0
        Self.appendHistory(&memoryHistory, value: memPercent)

        let gpuPercent = gpuSnap.supported ? gpuSnap.utilization_percent : nil
        Self.appendHistory(&gpuHistory, value: gpuPercent ?? (gpuHistory.last ?? 0))

        var computedFPS: Double? = nil
        if let prevSwap = previousSwapCounters,
           let prevSwapTime = previousSwapTimestamp,
           swapCounters.supported {
            var fpsVal = 0.0
            let dt = now.timeIntervalSince(prevSwapTime)
            if omni_compute_display_fps(prevSwap, swapCounters, dt, &fpsVal) {
                computedFPS = fpsVal
            }
        }
        if swapCounters.supported {
            previousSwapCounters = swapCounters
            previousSwapTimestamp = now
        }
        if let computedFPS {
            Self.appendHistory(&fpsHistory, value: computedFPS)
        } else if let lastFPS = lastSnapshot?.displayFPS, swapCounters.supported {
            computedFPS = lastFPS
        }

        let cpuTemp = (temperatureMonitoringEnabled && thermalSnap.has_cpu_celsius) ? thermalSnap.cpu_celsius : nil
        let cpuMaxTemp = (temperatureMonitoringEnabled && thermalSnap.has_cpu_max_celsius) ? thermalSnap.cpu_max_celsius : nil
        let gpuTemp = (temperatureMonitoringEnabled && thermalSnap.has_gpu_celsius) ? thermalSnap.gpu_celsius : nil
        let socTemp = (temperatureMonitoringEnabled && thermalSnap.has_soc_celsius) ? thermalSnap.soc_celsius : nil
        if let primaryTemp = cpuTemp ?? socTemp ?? gpuTemp {
            Self.appendHistory(&temperatureHistory, value: primaryTemp)
        }
        Self.appendHistory(&diskReadHistory, value: Double(readPerSec) / 1024.0)
        Self.appendHistory(&diskWriteHistory, value: Double(writePerSec) / 1024.0)

        let volumes: [OmniMountedVolumeInfo]
        if collectorFlags.diskAndVolumes {
            if slowDue || cachedMountedVolumes.isEmpty {
                let freshVolumes = volumeCollector.sampleMountedVolumes(now: now)
                cachedMountedVolumes = freshVolumes
                volumes = freshVolumes
                lastSlowMetricsTimestamp = now
            } else {
                volumes = cachedMountedVolumes
            }
        } else {
            volumes = []
        }

        // 仅在面板展开期间且用户开启 Top 进程采集时，按慢速刷新周期或手动强制刷新采集四维度进程排行与能耗窗口
        if collectorFlags.topProcesses && (currentDemand == .panelActive || forceProcesses) {
            let needsProcessRefresh = lastProcessSampleTimestamp.map {
                now.timeIntervalSince($0) >= Double(refreshSchedule.slowMetricsIntervalSeconds)
            } ?? true
            if forceProcesses || needsProcessRefresh || (force && cachedTopCPU.isEmpty && cachedTopMemory.isEmpty) {
                let sampled = extendedProcessMonitor.sampleAllTopProcesses(limit: 10, now: now)
                cachedTopCPU = Array(sampled.cpu.prefix(5))
                cachedTopMemory = Array(sampled.memory.prefix(5))
                cachedTopGPU = Array(sampled.gpu.prefix(5))
                cachedTopNetwork = Array(sampled.network.prefix(5))
                energyWindow.record(cpuProcesses: sampled.cpu, gpuProcesses: sampled.gpu, at: now)
                cachedTopEnergyApps = energyWindow.rankedTopApps(limit: 10, relativeTo: now)
                lastProcessSampleTimestamp = now
            }
        }

        let rootVolume = volumes.first(where: { $0.mountPath == "/" })
        let resolvedDiskTotalBytes = rootVolume?.totalBytes ?? diskSnap.total_bytes
        let resolvedDiskAvailableBytes = rootVolume?.availableBytes ?? diskSnap.available_bytes

        let pressurePercent = memSnap.has_pressure_percent ? Int(memSnap.pressure_percent) : nil
        let completedAt = Date()

        let estimatedFreqGHz = OmniCPUChipFrequencyEstimator.estimateGHz(
            brandString: cachedChipBrandString,
            cpuUsagePercent: cpuTotal,
            nominalGHz: cachedNominalFrequencyGHz
        )

        let snapshot = OmniSystemVitalsSnapshot(
            cpuUsagePercent: cpuTotal,
            cpuUserPercent: cpuUser,
            cpuSystemPercent: cpuSys,
            cpuCoreCount: Int(cpuTicks.core_count),
            performanceCoreCount: clusterTicks.supported ? Int(clusterTicks.p_core_count) : 0,
            efficiencyCoreCount: clusterTicks.supported ? Int(clusterTicks.e_core_count) : 0,
            performanceCoreUsagePercent: clusterTicks.supported ? lastPCoreUsage : nil,
            efficiencyCoreUsagePercent: clusterTicks.supported ? lastECoreUsage : nil,
            chipModelName: cachedChipBrandString,
            estimatedCPUFrequencyGHz: estimatedFreqGHz,
            loadAverage1m: cpuTicks.load_avg_1m,
            loadAverage5m: cpuTicks.load_avg_5m,
            loadAverage15m: cpuTicks.load_avg_15m,
            cpuHistory: cpuHistory,
            memoryTotalBytes: memSnap.total_bytes,
            memoryAppBytes: memSnap.app_bytes,
            memoryWiredBytes: memSnap.wired_bytes,
            memoryCompressedBytes: memSnap.compressed_bytes,
            memoryUsedBytes: memSnap.used_bytes,
            memoryPurgeableBytes: memSnap.purgeable_bytes,
            memoryCachedBytes: memSnap.cached_bytes,
            memoryFreeBytes: memSnap.free_bytes,
            swapUsedBytes: memSnap.swap_used_bytes,
            swapTotalBytes: memSnap.swap_total_bytes,
            memoryPressure: OmniMemoryPressureLevel(rawKernelLevel: memSnap.pressure_level),
            memoryPressurePercent: pressurePercent,
            memoryHistory: memoryHistory,
            gpuUsagePercent: gpuPercent,
            gpuHistory: gpuHistory,
            displayFPS: computedFPS,
            fpsHistory: fpsHistory,
            isDisplayFPSSupported: swapCounters.supported,
            cpuTemperatureCelsius: cpuTemp,
            cpuMaxTemperatureCelsius: cpuMaxTemp,
            gpuTemperatureCelsius: gpuTemp,
            socTemperatureCelsius: socTemp,
            fanRPMs: fans,
            temperatureHistory: temperatureHistory,
            diskTotalBytes: resolvedDiskTotalBytes,
            diskAvailableBytes: resolvedDiskAvailableBytes,
            diskReadBytesPerSec: readPerSec,
            diskWriteBytesPerSec: writePerSec,
            diskReadHistory: diskReadHistory,
            diskWriteHistory: diskWriteHistory,
            mountedVolumes: volumes,
            topCPUProcesses: cachedTopCPU,
            topMemoryProcesses: cachedTopMemory,
            topGPUProcesses: cachedTopGPU,
            topNetworkProcesses: cachedTopNetwork,
            topEnergyApps: cachedTopEnergyApps,
            lastProcessSampleAt: lastProcessSampleTimestamp,
            lastSampledAt: completedAt,
            isSupported: cpuTicks.success || memSnap.success || diskSnap.space_supported
        )
        lastSampleTimestamp = completedAt
        lastSnapshot = snapshot
        if snapshot.isSupported {
            lastValidSnapshot = snapshot
            lastValidSnapshotAt = completedAt
        }
        _ = await broadcaster.yield(snapshot)
        return snapshot
    }

    private static func appendHistory(_ array: inout [Double], value: Double) {
        array.append(value)
        if array.count > 24 {
            array.removeFirst(array.count - 24)
        }
    }

    private func reconcileSamplingLoop() async {
        let shouldPoll = !isDisplayAsleep && ((currentDemand == .panelActive) || continuousSamplingEnabled)
        if shouldPoll {
            guard samplingTask == nil else { return }
            let hadBaseline = (previousCPUTicks != nil)
            _ = await sampleOnce(force: true)
            let sleepNanos = UInt64(max(1, refreshSchedule.fastMetricsIntervalSeconds)) * 1_000_000_000
            samplingTask = Task { [weak self] in
                if !hadBaseline {
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    guard !Task.isCancelled, let self else { return }
                    _ = await self.sampleOnce(force: true)
                }
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: sleepNanos)
                    guard !Task.isCancelled, let self else { return }
                    _ = await self.sampleOnce(force: true)
                }
            }
        } else {
            samplingTask?.cancel()
            samplingTask = nil
        }
    }
}
