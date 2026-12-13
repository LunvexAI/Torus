import Foundation

/// 按需采样等级 (OB-M1-05)
public enum OmniDemandLevel: Int, Sendable, Comparable, Equatable, Hashable {
    /// 完全静默：零主动轮询定时器，仅响应内核硬件被动中断
    case idle = 0
    /// 后台微件槽位激活：如菜单栏中心槽位开启实时网速时以 1.0s 间隔采样
    case backgroundSlot = 1
    /// 控制面板展开态：全通道高精度遥测（SMC 功率流向、蓝牙三元组、DDC 拓扑）
    case panelActive = 2

    public static func < (lhs: OmniDemandLevel, rhs: OmniDemandLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// 所有硬件状态提供者统一遵循的深模块协议 (OB-M1-02)
public protocol OmniStateProvider: AnyObject, Sendable {
    associatedtype StatePayload: Sendable, Equatable

    var identifier: String { get }

    func stateStream() -> AsyncStream<StatePayload>
    func activate(demand: OmniDemandLevel) async
    func deactivate() async
}

/// 带世代号（Generation Counter）的异步流广播器 (OB-M1-02)
/// 保证过期采样任务产生的数据被立即丢弃，并在流取消时自动回收订阅者
public actor OmniStreamBroadcaster<Payload: Sendable & Equatable> {
    private var continuations: [UUID: AsyncStream<Payload>.Continuation] = [:]
    public private(set) var currentGeneration: UInt64 = 0
    public private(set) var latestValue: Payload?

    public init(initialValue: Payload? = nil) {
        self.latestValue = initialValue
    }

    /// 推进世代号并返回新世代标识（当采样等级变更或停止时调用，使在途旧异步结果失效）
    @discardableResult
    public func advanceGeneration() -> UInt64 {
        currentGeneration &+= 1
        return currentGeneration
    }

    /// 校验世代号并向所有活跃订阅者广播新状态（若与最新值完全相等则去重跳过）
    @discardableResult
    public func yield(_ value: Payload, generation: UInt64? = nil) -> Bool {
        if let expectedGen = generation, expectedGen != currentGeneration {
            return false
        }
        if let current = latestValue, current == value {
            return false
        }
        latestValue = value
        for continuation in continuations.values {
            continuation.yield(value)
        }
        return true
    }

    /// 创建新的订阅流，当消费端 Task 取消时自动触发 onTermination 清理
    public func makeStream(onLastSubscriberTerminated: (@Sendable () async -> Void)? = nil) -> AsyncStream<Payload> {
        let id = UUID()
        let initial = latestValue
        return AsyncStream { continuation in
            if let initial {
                continuation.yield(initial)
            }
            continuations[id] = continuation
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                Task {
                    await self.removeSubscriber(id: id, onEmpty: onLastSubscriberTerminated)
                }
            }
        }
    }

    public var subscriberCount: Int {
        continuations.count
    }

    private func removeSubscriber(id: UUID, onEmpty: (@Sendable () async -> Void)?) async {
        continuations.removeValue(forKey: id)
        if continuations.isEmpty, let onEmpty {
            await onEmpty()
        }
    }
}
