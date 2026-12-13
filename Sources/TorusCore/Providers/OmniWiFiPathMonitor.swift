import Foundation
#if canImport(Network)
import Network
#endif

public extension Notification.Name {
    /// 网络路径事实发生变化（satisfied / usesWiFi / expensive 任一改变）。
    /// 由 OmniWiFiPathMonitor 在 main actor 上发出，供 AppDelegate 触发轻量重读。
    static let omniWiFiPathDidChange = Notification.Name("Torus.WiFiPathDidChange")
}

/// 基于系统 `NWPathMonitor` 的网络路径监听器，将最新连接形态与接口名
/// 缓存下来，供 `OmniWiFiClassifier` 在串行读取队列上**同步**取用。
///
/// 为什么不每次现开一个 monitor 读 `currentPath`：那会在 CoreWLAN 的同步 IPC
/// 额外叠加同步系统阻塞查询；采用「启动时单实例监听 + 缓存最近上报态」架构。
/// 直到首次回调前 `satisfied` 保持 nil，分类器据此不臆测可达性。
public final class OmniWiFiPathMonitor: @unchecked Sendable {
    public static let shared = OmniWiFiPathMonitor()

    private let lock = NSLock()
    private var cached = OmniWiFiPathSnapshot.unavailable
    /// 每次快照真正变化就递增，供上层判断「这次读取之后路径是否又变了」。
    private var revision: UInt64 = 0

    #if canImport(Network)
    private var monitor: NWPathMonitor?
    private let monitorQueue = DispatchQueue(label: "Torus.WiFiPathMonitor", qos: .utility)
    #endif

    private init() {}

    /// 线程安全读取：调用方在 OmniWiFiScanWorker 的串行 utility 队列上，
    /// 与 NWPathMonitor 回调队列并发，因此必须加锁。
    public var snapshot: OmniWiFiPathSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return cached
    }

    public var currentRevision: UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return revision
    }

    /// 应用启动时调用一次；重复调用是安全的 no-op。
    public func start() {
        #if canImport(Network)
        lock.lock()
        let needsStart = (monitor == nil)
        if needsStart { monitor = NWPathMonitor() }
        let instance = monitor
        lock.unlock()

        guard needsStart, let instance else { return }
        instance.pathUpdateHandler = { [weak self] path in
            let next = OmniWiFiPathSnapshot(
                satisfied: path.status == .satisfied,
                usesWiFi: path.usesInterfaceType(.wifi),
                expensive: path.isExpensive
            )
            // 只有快照真正变化才通知。回调在串行 monitorQueue 上经 NSLock 直接
            // 写入顺序由单一串行调度队列天然保证，无需额外的全局序号去重；
            // 这里的值去重另用于抑制 NWPathMonitor 对同一状态的重复上报。
            guard let self, self.store(next) else { return }
            Task { @MainActor in
                NotificationCenter.default.post(name: .omniWiFiPathDidChange, object: nil)
            }
        }
        instance.start(queue: monitorQueue)
        #endif
    }

    public func stop() {
        #if canImport(Network)
        lock.lock()
        let instance = monitor
        monitor = nil
        cached = .unavailable
        lock.unlock()
        instance?.cancel()
        #endif
    }

    /// - Returns: 快照是否发生了变化。
    @discardableResult
    private func store(_ value: OmniWiFiPathSnapshot) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard value != cached else { return false }
        cached = value
        revision &+= 1
        return true
    }
}
