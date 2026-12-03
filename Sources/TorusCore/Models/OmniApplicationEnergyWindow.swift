import Foundation

/// 1 分钟滑动窗口应用综合能耗计算器（聚合 CPU 占用与 GPU 渲染评分）
public struct OmniApplicationEnergyWindow: Sendable {
    public struct Sample: Sendable, Equatable {
        public let timestamp: Date
        public let items: [OmniHighEnergyAppItem]
    }

    public let windowSeconds: TimeInterval
    private var samples: [Sample] = []

    public init(windowSeconds: TimeInterval = 60.0) {
        self.windowSeconds = max(10.0, windowSeconds)
    }

    /// 录入当前一次采样周期中的 CPU 与 GPU 进程快照，按规范化应用名聚合后保留最近窗口内的记录
    public mutating func record(
        cpuProcesses: [OmniTopProcessItem],
        gpuProcesses: [OmniTopProcessItem],
        at now: Date = Date()
    ) {
        var merged: [String: (name: String, cpu: Double, gpu: Double, pid: Int32?)] = [:]

        for proc in cpuProcesses {
            let trimmed = proc.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            var entry = merged[key] ?? (name: trimmed, cpu: 0, gpu: 0, pid: proc.pids.first)
            entry.cpu += max(0, proc.cpuPercent)
            if entry.pid == nil { entry.pid = proc.pids.first }
            merged[key] = entry
        }

        for proc in gpuProcesses {
            let trimmed = proc.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            var entry = merged[key] ?? (name: trimmed, cpu: 0, gpu: 0, pid: proc.pids.first)
            entry.gpu += max(0, proc.gpuScore)
            if entry.pid == nil { entry.pid = proc.pids.first }
            merged[key] = entry
        }

        let items = merged.values.compactMap { entry -> OmniHighEnergyAppItem? in
            let combined = entry.cpu + entry.gpu * 0.6
            guard combined >= 0.5 else { return nil }
            let stableID = entry.pid.map { "\(entry.name)#\($0)" } ?? entry.name
            return OmniHighEnergyAppItem(
                id: stableID,
                name: entry.name,
                cpuPercent: entry.cpu,
                gpuScore: entry.gpu,
                combinedScore: combined,
                pid: entry.pid
            )
        }

        samples.append(Sample(timestamp: now, items: items))
        pruneExpired(relativeTo: now)
    }

    /// 计算最近窗口期内的应用综合能耗均分排行（Top N，默认 10）
    public func rankedTopApps(limit: Int = 10, relativeTo now: Date = Date()) -> [OmniHighEnergyAppItem] {
        let cutoff = now.addingTimeInterval(-windowSeconds)
        let activeSamples = samples.filter { $0.timestamp >= cutoff }
        guard !activeSamples.isEmpty else { return [] }

        let divisor = Double(activeSamples.count)
        var accum: [String: (name: String, cpuSum: Double, gpuSum: Double, combinedSum: Double, pid: Int32?)] = [:]

        for sample in activeSamples {
            for item in sample.items {
                let key = item.name.lowercased()
                var cur = accum[key] ?? (name: item.name, cpuSum: 0, gpuSum: 0, combinedSum: 0, pid: item.pid)
                cur.cpuSum += item.cpuPercent
                cur.gpuSum += item.gpuScore
                cur.combinedSum += item.combinedScore
                if let pid = item.pid {
                    cur.pid = pid
                }
                accum[key] = cur
            }
        }

        return Array(
            accum.values
                .map { entry in
                    OmniHighEnergyAppItem(
                        id: entry.pid.map { "\(entry.name)#\($0)" } ?? entry.name,
                        name: entry.name,
                        cpuPercent: entry.cpuSum / divisor,
                        gpuScore: entry.gpuSum / divisor,
                        combinedScore: entry.combinedSum / divisor,
                        pid: entry.pid
                    )
                }
                .sorted {
                    if abs($0.combinedScore - $1.combinedScore) > 0.05 {
                        return $0.combinedScore > $1.combinedScore
                    }
                    return $0.name.localizedStandardCompare($1.name) == .orderedAscending
                }
                .prefix(max(1, limit))
        )
    }

    private mutating func pruneExpired(relativeTo now: Date) {
        let cutoff = now.addingTimeInterval(-windowSeconds)
        samples.removeAll { $0.timestamp < cutoff }
        if samples.count > 120 {
            samples.removeFirst(samples.count - 120)
        }
    }
}
