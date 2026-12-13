import Foundation
import Dispatch

/// CoreWLAN / networksetup 均属**同步阻塞 IPC**，为保障界面响应遵循以下并发约束：
/// 不能把它们放在 main actor，也不能放在 Swift 并发的 cooperative thread pool 上
/// （一个卡住的系统调用会占住协作线程池，进而冻结整个 App）。
///
/// 因此统一走一条串行 utility DispatchQueue，并且：
/// - 最多允许一个进行中的读；若上一次还没返回，就**弃用旧队列、换新队列**，
///   避免单次硬件驱动卡死导致后续所有扫描请求永久排队堵死；
/// - 用 generation 判定过期结果，被弃用队列的迟到回调直接丢弃，不回写 UI；
/// - `readSystem` / `writePower` 可注入，便于写「不阻塞主线程」的确定性单测。
@MainActor
public final class OmniWiFiScanWorker {
    private static let queueLabel = "Torus.WiFiScanWorker"

    private var queue = DispatchQueue(label: queueLabel, qos: .utility)
    /// 电源写使用独立队列：一次永久卡死的 CoreWLAN 读不得连带堵住用户关 Wi-Fi。
    private let powerQueue = DispatchQueue(label: "Torus.WiFiPowerWriter", qos: .userInitiated)
    private var generation: UInt64 = 0
    private var hasOutstandingRead = false

    private let readSystem: @Sendable (Bool, Bool) -> OmniWiFiProbeResult
    private let writePowerToSystem: @Sendable (Bool) -> Bool
    private let connectToSystemWiFi: @Sendable (String, String?, Bool, Bool, String?) -> OmniWiFiConnectResult
    private let disconnectFromSystemWiFi: @Sendable () -> Bool

    public init(
        readSystem: @escaping @Sendable (Bool, Bool) -> OmniWiFiProbeResult = { performScan, wifiNameAuthorized in
            OmniSystemHardwareBridge.readWiFiDetails(performScan: performScan, wifiNameAuthorized: wifiNameAuthorized)
        },
        writePowerToSystem: @escaping @Sendable (Bool) -> Bool = { enabled in
            OmniSystemHardwareBridge.setWiFiPower(enabled)
        },
        connectToSystemWiFi: @escaping @Sendable (String, String?, Bool, Bool, String?) -> OmniWiFiConnectResult = { ssid, password, isSecure, isKnown, bssid in
            OmniSystemHardwareBridge.connectToWiFi(
                ssid: ssid,
                password: password,
                isSecure: isSecure,
                isKnown: isKnown,
                bssid: bssid
            )
        },
        disconnectFromSystemWiFi: @escaping @Sendable () -> Bool = {
            OmniSystemHardwareBridge.disconnectWiFi()
        }
    ) {
        self.readSystem = readSystem
        self.writePowerToSystem = writePowerToSystem
        self.connectToSystemWiFi = connectToSystemWiFi
        self.disconnectFromSystemWiFi = disconnectFromSystemWiFi
    }

    /// 异步执行一次 Wi-Fi 读取，结果在主 actor 回调。
    /// - Parameters:
    ///   - performScan: 是否真正扫描附近网络（常规轻量刷新传 false）。
    ///   - skipIfBusy: 为 true 时，若已有读取在飞则直接跳过，不打断用户主动扫描。
    ///   - completion: 只接收当前 generation 的结果。
    public func read(
        performScan: Bool,
        skipIfBusy: Bool = false,
        wifiNameAuthorized: Bool = false,
        completion: @escaping @MainActor @Sendable (OmniWiFiProbeResult) -> Void
    ) {
        if hasOutstandingRead {
            // 常规轮询不能打断用户主动发起的扫描，否则扫描结果会被丢弃。
            if skipIfBusy { return }
            // 旧队列上的 block 会随其自身结束而释放；不要再等它。
            generation &+= 1
            queue = DispatchQueue(label: Self.queueLabel, qos: .utility)
        }
        hasOutstandingRead = true

        let currentGeneration = generation
        let currentQueue = queue
        let shouldScan = performScan
        let systemRead = readSystem

        currentQueue.async {
            let probe = systemRead(shouldScan, wifiNameAuthorized)
            Task { @MainActor [weak self] in
                guard let self else { return }
                if currentGeneration == self.generation {
                    self.hasOutstandingRead = false
                    completion(probe)
                }
                // generation 不一致：这是被弃用队列的迟到结果，直接丢弃。
            }
        }
    }

    /// 异步执行一次 Wi-Fi 电源写。**绝不允许在 main actor 上同步调用 setPower**。
    /// 回调只报告硬件写入是否成功，由调用方决定是否更新 UI 状态 —— 失败时
    /// 执行电源开关后必须回读硬件真实状态，严禁将操作意图直接伪造为执行结果。
    public func writePower(
        _ enabled: Bool,
        completion: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        let currentQueue = powerQueue
        let systemWrite = writePowerToSystem
        currentQueue.async {
            let succeeded = systemWrite(enabled)
            Task { @MainActor in
                completion(succeeded)
            }
        }
    }

    /// 异步执行应用内 Wi-Fi 连接切换，绝不阻塞主线程与 Swift 并发协作线程池。
    public func connect(
        ssid: String,
        password: String? = nil,
        isSecure: Bool,
        isKnown: Bool,
        bssid: String? = nil,
        completion: @escaping @MainActor @Sendable (OmniWiFiConnectResult) -> Void
    ) {
        let currentQueue = powerQueue
        let systemConnect = connectToSystemWiFi
        currentQueue.async {
            let result = systemConnect(ssid, password, isSecure, isKnown, bssid)
            Task { @MainActor in
                completion(result)
            }
        }
    }

    /// 异步断开当前关联的 Wi-Fi 网络。
    public func disconnect(
        completion: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        let currentQueue = powerQueue
        let systemDisconnect = disconnectFromSystemWiFi
        currentQueue.async {
            let succeeded = systemDisconnect()
            Task { @MainActor in
                completion(succeeded)
            }
        }
    }

    /// 页面失活 / 应用停用：复位单飞闩锁并作废所有在飞结果。
    /// 应用停用或休眠时同步重置 `isScanning` 与活动扫描句柄。
    public func deactivate() {
        generation &+= 1
        hasOutstandingRead = false
        queue = DispatchQueue(label: Self.queueLabel, qos: .utility)
    }
}
