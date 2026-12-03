import Foundation
import Dispatch

/// 同步硬件 I/O 的串行隔离 + 超时闸门。
///
/// CoreWLAN / IOKit / DDC-CI / system_profiler 都是**同步 IPC**。放在 main actor 会冻结 UI，
/// 放在 Swift 并发的 cooperative thread pool 会占住协作线程池（一个卡死的系统调用拖垮整个 App）。
/// 因此统一走一条专用串行 utility DispatchQueue，并遵守与 `OmniWiFiScanWorker` 相同的纪律：
/// - 所有同步调用都在串行队列上执行，绝不占用 main actor / 协作池；
/// - 每次调用带独立超时，超时返回 `nil`（调用方必须按「读数未知」处理，严禁伪造）；
/// - 超时即**弃用当前队列并换新队列**，卡死的 block 被永久遗弃，不会堵住后续所有 I/O；
/// - 队列被弃用后，旧队列上的迟到结果一律按 `nil` 丢弃，不回写状态。
///
/// 注意：被弃用的同步 block 无法被强杀（内核态 I2C 调用不可取消），它会随自身返回而释放；
/// 换新队列是为了不让「一次卡死」变成「永久卡死」，与 `OmniWiFiScanWorker` 的 generation 机制一致。
public final class OmniHardwareIOGate: @unchecked Sendable {
    private let label: String
    private let timeout: TimeInterval
    private let timerQueue: DispatchQueue
    private let lock = NSLock()

    private var queue: DispatchQueue
    private var generation: UInt64 = 0
    private var timedOutOperations: UInt64 = 0

    public init(label: String, timeout: TimeInterval = 1.5) {
        self.label = label
        self.timeout = max(0.01, timeout)
        self.queue = DispatchQueue(label: label, qos: .utility)
        self.timerQueue = DispatchQueue(label: label + ".timeout", qos: .utility)
    }

    /// 累计超时次数（单测与运行时可观测性用）。
    public var timeoutCount: UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return timedOutOperations
    }

    private struct Ticket {
        let queue: DispatchQueue
        let generation: UInt64
    }

    private func makeTicket() -> Ticket {
        lock.lock()
        defer { lock.unlock() }
        return Ticket(queue: queue, generation: generation)
    }

    private func isCurrent(_ expected: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return generation == expected
    }

    /// 仅在 `expected` 仍是当前代次时替换队列；多个并发超时只会生效一次。
    private func retireQueue(after expected: UInt64) {
        lock.lock()
        defer { lock.unlock() }
        guard generation == expected else { return }
        generation &+= 1
        queue = DispatchQueue(label: label, qos: .utility)
        timedOutOperations &+= 1
    }

    /// 在串行队列上执行一次同步硬件调用。
    /// - Returns: 硬件真实结果；超时或所在队列被弃用时返回 `nil`。
    public func perform<T: Sendable>(_ work: @Sendable @escaping () -> T) async -> T? {
        let ticket = makeTicket()
        let state = OmniHardwareIOResume<T>()

        return await withCheckedContinuation { continuation in
            state.install(continuation)

            // 先激活定时器再派发工作，保证 finish() 里 cancel() 的对象一定已 activate。
            let timer = DispatchSource.makeTimerSource(queue: timerQueue)
            state.installTimer(timer)
            timer.schedule(deadline: .now() + timeout)
            timer.setEventHandler { [weak self] in
                // beforeResume 在 continuation 恢复之前执行：保证 await 返回时队列已被替换、
                // timeoutCount 已递增，不存在「超时已返回但后续 perform 仍排到旧队列」的窗口。
                _ = state.finish(nil) {
                    self?.retireQueue(after: ticket.generation)
                }
            }
            timer.activate()

            ticket.queue.async {
                let value = work()
                let stillCurrent = self.isCurrent(ticket.generation)
                _ = state.finish(stillCurrent ? value : nil)
            }
        }
    }
}

/// 竞争安全的 continuation 持有者：工作结果、超时、队列弃用三者只会有一个胜出。
private final class OmniHardwareIOResume<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T?, Never>?
    private var timer: DispatchSourceTimer?
    private var finished = false

    func install(_ continuation: CheckedContinuation<T?, Never>) {
        lock.lock()
        defer { lock.unlock() }
        self.continuation = continuation
    }

    func installTimer(_ timer: DispatchSourceTimer) {
        lock.lock()
        defer { lock.unlock() }
        self.timer = timer
    }

    /// - Returns: 本次调用是否赢得了「唯一一次恢复」。
    @discardableResult
    func finish(_ value: T?, beforeResume: (() -> Void)? = nil) -> Bool {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return false
        }
        finished = true
        let continuation = self.continuation
        let timer = self.timer
        self.continuation = nil
        self.timer = nil
        lock.unlock()

        timer?.cancel()
        beforeResume?()
        continuation?.resume(returning: value)
        return true
    }
}
