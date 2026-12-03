import Foundation

/// 按需采样令牌（Token 存活期间保持对应 DemandLevel，释放后自动重算最高等级）
public struct OmniDemandToken: Sendable, Hashable {
    public let id: UUID
    public let source: String
    public let level: OmniDemandLevel

    public init(id: UUID = UUID(), source: String, level: OmniDemandLevel) {
        self.id = id
        self.source = source
        self.level = level
    }
}

/// 按需采样协调器 (OB-M1-05)
/// 管理 UI 表面与后台槽位持有的活跃令牌，计算全局最高 OmniDemandLevel 并通知各硬件提供者切换采样频率
public actor OmniDemandCoordinator {
    private var activeTokens: [UUID: OmniDemandToken] = [:]
    private var listeners: [UUID: @Sendable (OmniDemandLevel) async -> Void] = [:]
    private var isDisplayAsleep: Bool = false
    public private(set) var effectiveLevel: OmniDemandLevel = .idle

    public init() {}

    /// 息屏或休眠时强行将有效等级降至 `.idle` 暂停后台采集，亮屏后立即恢复原有令牌最高等级
    public func setDisplayAsleep(_ asleep: Bool) async {
        guard isDisplayAsleep != asleep else { return }
        isDisplayAsleep = asleep
        await recalculateAndBroadcastIfNeeded()
    }

    /// 申请采样令牌；若导致全局最高等级上升则立即通知所有监听器
    public func acquire(source: String, level: OmniDemandLevel) async -> OmniDemandToken {
        let token = OmniDemandToken(source: source, level: level)
        activeTokens[token.id] = token
        await recalculateAndBroadcastIfNeeded()
        return token
    }

    /// 释放采样令牌；当所有 Token 释放后全局等级自动降级回 .idle（触发零轮询休眠）
    public func release(_ token: OmniDemandToken) async {
        guard activeTokens.removeValue(forKey: token.id) != nil else { return }
        await recalculateAndBroadcastIfNeeded()
    }

    /// 根据动态槽位及菜单栏网络胶囊状态同步后台采样令牌（OB-M3-04）
    public func syncSlotMapping(
        _ mapping: OmniSlotMapping,
        requiresNetworkCapsule: Bool = false,
        existingSlotToken: OmniDemandToken?
    ) async -> OmniDemandToken? {
        if mapping.requiresBackgroundThroughputSampling || requiresNetworkCapsule {
            if let existing = existingSlotToken, activeTokens[existing.id] != nil {
                return existing
            }
            return await acquire(source: "OmniSlotMapping.centerLiveThroughput", level: .backgroundSlot)
        } else {
            if let existing = existingSlotToken {
                await release(existing)
            }
            return nil
        }
    }

    /// 注册需求等级变更回调（若当前已处于活跃等级则立即同步一次）
    @discardableResult
    public func onDemandChanged(_ handler: @escaping @Sendable (OmniDemandLevel) async -> Void) async -> UUID {
        let id = UUID()
        listeners[id] = handler
        if effectiveLevel > .idle {
            await handler(effectiveLevel)
        }
        return id
    }

    public var activeTokenCount: Int {
        activeTokens.count
    }

    private func recalculateAndBroadcastIfNeeded() async {
        let nextLevel: OmniDemandLevel = isDisplayAsleep ? .idle : (activeTokens.values.map(\.level).max() ?? .idle)
        guard nextLevel != effectiveLevel else { return }
        effectiveLevel = nextLevel
        for listener in listeners.values {
            await listener(nextLevel)
        }
    }
}

/// 150ms 事件合并防抖器 (`OmniCoalescer`)
/// 对音频输出瞬切、网络重连、显示器热插拔产生的突发连续事件执行折叠合并，仅向下游分发窗口内最新状态
public actor OmniCoalescer<Value: Sendable & Equatable> {
    private let windowNanoseconds: UInt64
    private var pendingValue: Value?
    private var debounceTask: Task<Void, Never>?
    public private(set) var emittedCount: Int = 0
    public private(set) var lastEmittedValue: Value?

    public init(windowMilliseconds: UInt64 = 150) {
        self.windowNanoseconds = windowMilliseconds * 1_000_000
    }

    public func submit(_ value: Value, onEmit: @escaping @Sendable (Value) async -> Void) {
        pendingValue = value
        debounceTask?.cancel()
        let delay = windowNanoseconds
        debounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled, let self else { return }
            await self.flushIfNeeded(onEmit: onEmit)
        }
    }

    public func flushImmediately(onEmit: @escaping @Sendable (Value) async -> Void) async {
        debounceTask?.cancel()
        debounceTask = nil
        await flushIfNeeded(onEmit: onEmit)
    }

    private func flushIfNeeded(onEmit: @escaping @Sendable (Value) async -> Void) async {
        guard let candidate = pendingValue else { return }
        pendingValue = nil
        if let last = lastEmittedValue, last == candidate {
            return
        }
        lastEmittedValue = candidate
        emittedCount += 1
        await onEmit(candidate)
    }
}
