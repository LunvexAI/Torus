import Foundation
#if canImport(Darwin)
import Darwin
#endif
#if canImport(IOKit)
import IOKit
#endif

/// 全挂载磁盘卷与物理盘分卷实时 I/O 采集器（覆盖内置系统盘与外置移动硬盘/SSD）
public final class OmniMountedVolumeCollector: @unchecked Sendable {
    private var previousDiskTotals: [String: (read: UInt64, write: UInt64, at: Date)] = [:]

    public init() {}

    /// 采集当前所有本地已挂载卷及其对应物理磁盘读写速率
    public func sampleMountedVolumes(now: Date = Date()) -> [OmniMountedVolumeInfo] {
        let keys: [URLResourceKey] = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey,
            .volumeIsRemovableKey,
            .volumeIsInternalKey,
            .volumeIsLocalKey
        ]
        guard let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: keys,
            options: [.skipHiddenVolumes]
        ) else {
            return []
        }

        var rawVolumes: [OmniMountedVolumeInfo] = []
        for url in urls {
            let mountPath = url.path
            guard mountPath == "/" || mountPath.hasPrefix("/Volumes/") else { continue }
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            if values.volumeIsLocal == false { continue }

            let totalBytes = UInt64(max(0, values.volumeTotalCapacity ?? 0))
            guard totalBytes > 0 else { continue }

            let availableInt64 = values.volumeAvailableCapacityForImportantUsage
                ?? values.volumeAvailableCapacity.map { Int64($0) }
                ?? 0
            let availableBytes = UInt64(max(0, availableInt64))
            let bsdSlice = Self.resolveBSDDeviceName(forMountPath: mountPath)
            let physicalBSD = bsdSlice.map(Self.physicalDiskBSDName(from:))

            var readRate: UInt64 = 0
            var writeRate: UInt64 = 0
            if let lookupBSD = physicalBSD ?? bsdSlice,
               let totals = Self.readIOKitBlockStats(forBSDName: lookupBSD) {
                let counterKey = lookupBSD
                if let prev = previousDiskTotals[counterKey] {
                    let dt = max(0.25, now.timeIntervalSince(prev.at))
                    if totals.readBytes >= prev.read {
                        readRate = UInt64(Double(totals.readBytes - prev.read) / dt)
                    }
                    if totals.writeBytes >= prev.write {
                        writeRate = UInt64(Double(totals.writeBytes - prev.write) / dt)
                    }
                }
                previousDiskTotals[counterKey] = (totals.readBytes, totals.writeBytes, now)
            }

            let name = values.volumeName ?? (mountPath == "/" ? "Macintosh HD" : url.lastPathComponent)
            let isInternal = values.volumeIsInternal ?? (mountPath == "/")
            let isRemovable = values.volumeIsRemovable ?? !isInternal

            rawVolumes.append(
                OmniMountedVolumeInfo(
                    id: mountPath,
                    name: name,
                    mountPath: mountPath,
                    bsdDevice: physicalBSD ?? bsdSlice,
                    totalBytes: totalBytes,
                    availableBytes: availableBytes,
                    readBytesPerSec: readRate,
                    writeBytesPerSec: writeRate,
                    isRemovable: isRemovable,
                    isInternal: isInternal,
                    isRootVolume: mountPath == "/"
                )
            )
        }
        return Self.deduplicateAndSort(rawVolumes)
    }

    /// 规范去重并排序：系统根盘 "/" 置顶，其次内置数据卷，最后外置可移动盘，同名去重
    public static func deduplicateAndSort(_ volumes: [OmniMountedVolumeInfo]) -> [OmniMountedVolumeInfo] {
        var byPath: [String: OmniMountedVolumeInfo] = [:]
        for vol in volumes {
            byPath[vol.mountPath] = vol
        }
        return byPath.values.sorted { lhs, rhs in
            if lhs.isRootVolume != rhs.isRootVolume {
                return lhs.isRootVolume && !rhs.isRootVolume
            }
            if lhs.isInternal != rhs.isInternal {
                return lhs.isInternal && !rhs.isInternal
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    /// 提取基础物理磁盘名，例如 `/dev/disk3s1s1` -> `disk3`，`disk4s2` -> `disk4`
    public static func physicalDiskBSDName(from rawDevice: String) -> String {
        var name = rawDevice
        if name.hasPrefix("/dev/") {
            name = String(name.dropFirst(5))
        }
        if name.hasPrefix("disk"),
           let sRange = name.range(of: "s", range: name.index(name.startIndex, offsetBy: 4)..<name.endIndex) {
            return String(name[..<sRange.lowerBound])
        }
        return name
    }

    private static func resolveBSDDeviceName(forMountPath path: String) -> String? {
        #if canImport(Darwin)
        var fs = statfs()
        guard statfs(path, &fs) == 0 else { return nil }
        let raw = withUnsafePointer(to: &fs.f_mntfromname) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) {
                String(cString: $0)
            }
        }
        guard !raw.isEmpty else { return nil }
        return raw.hasPrefix("/dev/") ? String(raw.dropFirst(5)) : raw
        #else
        return nil
        #endif
    }

    private static func readIOKitBlockStats(forBSDName bsdName: String) -> (readBytes: UInt64, writeBytes: UInt64)? {
        #if canImport(IOKit) && os(macOS)
        guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, bsdName) else {
            return nil
        }
        let media = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard media != 0 else { return nil }
        defer { IOObjectRelease(media) }

        var current: io_registry_entry_t = media
        IOObjectRetain(current)
        for _ in 0..<8 {
            if let statsRef = IORegistryEntryCreateCFProperty(current, "Statistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any] {
                let readBytes = (statsRef["Bytes (Read)"] as? NSNumber)?.uint64Value
                let writeBytes = (statsRef["Bytes (Write)"] as? NSNumber)?.uint64Value
                if let r = readBytes, let w = writeBytes {
                    IOObjectRelease(current)
                    return (r, w)
                }
            }
            var parent: io_registry_entry_t = 0
            let kr = IORegistryEntryGetParentEntry(current, kIOServicePlane, &parent)
            IOObjectRelease(current)
            guard kr == KERN_SUCCESS, parent != 0 else { break }
            current = parent
        }
        return nil
        #else
        return nil
        #endif
    }
}

/// GPU 活跃进程（通过 IOAccelerator UserClientCreator 提取）与进程网络流量采样器
public final class OmniExtendedProcessMonitor: @unchecked Sendable {
    private var previousNetTotals: [String: (rx: UInt64, tx: UInt64)] = [:]
    private var previousNetAt: Date?

    public init() {}

    /// 解析 IOKit `IOUserClientCreator` 字符串，如 `"pid 412, WindowServer"`
    public static func parseIOUserClientCreator(_ creator: String) -> (pid: Int32, name: String)? {
        let trimmed = creator.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("pid ") else { return nil }
        let afterPrefix = trimmed.dropFirst(4)
        guard let commaIndex = afterPrefix.firstIndex(of: ",") else { return nil }
        let pidStr = afterPrefix[..<commaIndex].trimmingCharacters(in: .whitespaces)
        let nameStr = afterPrefix[afterPrefix.index(after: commaIndex)...].trimmingCharacters(in: .whitespaces)
        guard let pid = Int32(pidStr), !nameStr.isEmpty else { return nil }
        return (pid, nameStr)
    }

    /// 根据 `nettop` 字节增量汇总每个进程的下行/上行速率
    public func computeNetworkTopProcesses(
        counters: [OmniProcessListParser.NettopProcessCounter],
        pidToName: [Int32: String],
        allItemsByName: [String: OmniTopProcessItem],
        now: Date = Date(),
        limit: Int = 5
    ) -> [OmniTopProcessItem] {
        var currentByName: [String: (rx: UInt64, tx: UInt64, pids: [Int32])] = [:]
        for entry in counters {
            let resolvedName = entry.pid.flatMap { pidToName[$0] } ?? entry.name
            var bucket = currentByName[resolvedName, default: (0, 0, [])]
            bucket.rx &+= entry.bytesIn
            bucket.tx &+= entry.bytesOut
            if let pid = entry.pid, !bucket.pids.contains(pid) {
                bucket.pids.append(pid)
            }
            currentByName[resolvedName] = bucket
        }

        defer {
            var nextTotals: [String: (rx: UInt64, tx: UInt64)] = [:]
            for (name, bucket) in currentByName {
                nextTotals[name] = (bucket.rx, bucket.tx)
            }
            previousNetTotals = nextTotals
            previousNetAt = now
        }

        guard let prevAt = previousNetAt, !previousNetTotals.isEmpty else {
            // 首帧记录基线，暂无速率差值
            return []
        }
        let dt = max(0.5, now.timeIntervalSince(prevAt))
        var ranked: [OmniTopProcessItem] = []

        for (name, bucket) in currentByName {
            guard let prev = previousNetTotals[name] else { continue }
            let dRx = bucket.rx >= prev.rx ? (bucket.rx - prev.rx) : 0
            let dTx = bucket.tx >= prev.tx ? (bucket.tx - prev.tx) : 0
            let rxRate = UInt64(Double(dRx) / dt)
            let txRate = UInt64(Double(dTx) / dt)
            guard rxRate + txRate > 0 else { continue }

            let base = allItemsByName[name]
            ranked.append(
                OmniTopProcessItem(
                    id: name,
                    name: name,
                    cpuPercent: base?.cpuPercent ?? 0,
                    memoryBytes: base?.memoryBytes ?? 0,
                    pids: bucket.pids.isEmpty ? (base?.pids ?? []) : bucket.pids,
                    gpuScore: base?.gpuScore ?? 0,
                    networkBytesInPerSec: rxRate,
                    networkBytesOutPerSec: txRate
                )
            )
        }

        return Array(
            ranked
                .sorted {
                    if $0.networkTotalBytesPerSec != $1.networkTotalBytesPerSec {
                        return $0.networkTotalBytesPerSec > $1.networkTotalBytesPerSec
                    }
                    return $0.name.localizedStandardCompare($1.name) == .orderedAscending
                }
                .prefix(max(1, limit))
        )
    }

    /// 采集四维度进程榜（CPU / 内存 / GPU 活跃客户端 / 实时网络速率）
    public func sampleAllTopProcesses(limit: Int = 5, now: Date = Date()) -> (
        cpu: [OmniTopProcessItem],
        memory: [OmniTopProcessItem],
        gpu: [OmniTopProcessItem],
        network: [OmniTopProcessItem]
    ) {
        let psData = OmniBoundedProcessRunner.run(
            executablePath: "/bin/ps",
            arguments: ["-Aceo", "pid,pcpu,rss,comm"],
            timeout: 1.5
        )
        let psOutput = psData.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        let parsed = OmniProcessListParser.parseProcessesWithPIDs(psOutput: psOutput, limit: limit)

        let topGPU = sampleTopGPUProcesses(
            pidToName: parsed.pidToName,
            allItemsByName: parsed.allItemsByName,
            limit: limit
        )

        var topNet: [OmniTopProcessItem] = []
        if let netData = OmniBoundedProcessRunner.run(
            executablePath: "/usr/bin/nettop",
            arguments: ["-P", "-L", "1", "-n", "-x", "-J", "bytes_in,bytes_out"],
            timeout: 2.0
        ), let netOutput = String(data: netData, encoding: .utf8) {
            let counters = OmniProcessListParser.parseNettopCounters(netOutput)
            topNet = computeNetworkTopProcesses(
                counters: counters,
                pidToName: parsed.pidToName,
                allItemsByName: parsed.allItemsByName,
                now: now,
                limit: limit
            )
        }

        return (parsed.topCPU, parsed.topMemory, topGPU, topNet)
    }

    private func sampleTopGPUProcesses(
        pidToName: [Int32: String],
        allItemsByName: [String: OmniTopProcessItem],
        limit: Int
    ) -> [OmniTopProcessItem] {
        #if canImport(IOKit) && os(macOS)
        guard let matching = IOServiceMatching("IOAccelerator") else { return [] }
        var accelIter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &accelIter) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(accelIter) }

        var countsByName: [String: (clients: Int, pids: [Int32])] = [:]
        var accel = IOIteratorNext(accelIter)
        while accel != 0 {
            defer {
                IOObjectRelease(accel)
                accel = IOIteratorNext(accelIter)
            }
            var childIter: io_iterator_t = 0
            guard IORegistryEntryGetChildIterator(accel, kIOServicePlane, &childIter) == KERN_SUCCESS else {
                continue
            }
            defer { IOObjectRelease(childIter) }

            var child = IOIteratorNext(childIter)
            while child != 0 {
                defer {
                    IOObjectRelease(child)
                    child = IOIteratorNext(childIter)
                }
                if let creator = IORegistryEntryCreateCFProperty(
                    child,
                    "IOUserClientCreator" as CFString,
                    kCFAllocatorDefault,
                    0
                )?.takeRetainedValue() as? String,
                   let parsedCreator = Self.parseIOUserClientCreator(creator) {
                    let resolvedName = pidToName[parsedCreator.pid] ?? parsedCreator.name
                    var entry = countsByName[resolvedName, default: (0, [])]
                    entry.clients += 1
                    if !entry.pids.contains(parsedCreator.pid) {
                        entry.pids.append(parsedCreator.pid)
                    }
                    countsByName[resolvedName] = entry
                }
            }
        }

        let items = countsByName.map { name, info in
            let base = allItemsByName[name]
            let cpuFactor = (base?.cpuPercent ?? 0) * 0.25
            let score = Double(info.clients) * 10.0 + cpuFactor
            return OmniTopProcessItem(
                id: name,
                name: name,
                cpuPercent: base?.cpuPercent ?? 0,
                memoryBytes: base?.memoryBytes ?? 0,
                pids: base?.pids.isEmpty == false ? (base?.pids ?? info.pids) : info.pids,
                gpuScore: score
            )
        }
        return Array(
            items
                .sorted {
                    if $0.gpuScore != $1.gpuScore { return $0.gpuScore > $1.gpuScore }
                    if $0.cpuPercent != $1.cpuPercent { return $0.cpuPercent > $1.cpuPercent }
                    return $0.name.localizedStandardCompare($1.name) == .orderedAscending
                }
                .prefix(max(1, limit))
        )
        #else
        return []
        #endif
    }
}

/// 进程受控终止工具（强制排除当前自身与 PID 1，支持递归收集后代子进程）
public enum OmniProcessGovernance: Sendable {
    public struct TerminationResult: Sendable, Equatable {
        public let attemptedPIDs: [Int32]
        public let succeeded: Bool

        public init(attemptedPIDs: [Int32], succeeded: Bool) {
            self.attemptedPIDs = attemptedPIDs
            self.succeeded = succeeded
        }
    }

    @discardableResult
    public static func terminate(
        pids: [Int32],
        includeDescendants: Bool = true,
        force: Bool = false
    ) -> TerminationResult {
        #if canImport(Darwin)
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let safeRoots = pids.filter { $0 > 1 && $0 != selfPID }
        guard !safeRoots.isEmpty else {
            return TerminationResult(attemptedPIDs: [], succeeded: false)
        }

        var targets = safeRoots
        if includeDescendants,
           let psData = OmniBoundedProcessRunner.run(
               executablePath: "/bin/ps",
               arguments: ["-Ao", "pid,ppid"],
               timeout: 1.0
           ),
           let psText = String(data: psData, encoding: .utf8) {
            let parentMap = OmniProcessListParser.parseProcessParentMap(psOutput: psText)
            targets = OmniProcessListParser.collectDescendantPIDs(roots: safeRoots, parentMap: parentMap)
                .filter { $0 > 1 && $0 != selfPID }
        }

        let sig = force ? SIGKILL : SIGTERM
        var anyOK = false
        for pid in targets {
            if Darwin.kill(pid, sig) == 0 || errno == ESRCH {
                anyOK = true
            }
        }
        return TerminationResult(attemptedPIDs: targets, succeeded: anyOK)
        #else
        return TerminationResult(attemptedPIDs: [], succeeded: false)
        #endif
    }
}
