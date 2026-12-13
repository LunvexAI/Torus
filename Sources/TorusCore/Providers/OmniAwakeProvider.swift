import Foundation
#if canImport(IOKit)
import IOKit.pwr_mgt
#endif

/// 防休眠状态快照 (OB-M2-01)
public struct OmniAwakeSnapshot: Sendable, Equatable, Hashable {
    public let isEngaged: Bool
    public let mode: OmniAwakeMode
    public let secondsRemaining: Int?
    public let totalDurationSeconds: Int?
    public let wasFailsafeTripped: Bool
    public let didExpireNaturally: Bool

    public init(
        isEngaged: Bool = false,
        mode: OmniAwakeMode = .lockScreenAllowed,
        secondsRemaining: Int? = nil,
        totalDurationSeconds: Int? = nil,
        wasFailsafeTripped: Bool = false,
        didExpireNaturally: Bool = false
    ) {
        self.isEngaged = isEngaged
        self.mode = mode
        self.secondsRemaining = secondsRemaining
        self.totalDurationSeconds = totalDurationSeconds
        self.wasFailsafeTripped = wasFailsafeTripped
        self.didExpireNaturally = didExpireNaturally
    }
}

/// 电源断言驱动抽象协议（默认使用 macOS IOKit IOPMAssertion，单元测试可注入 Mock 驱动）
public protocol OmniPowerAssertionDriver: Sendable {
    func createAssertion(mode: OmniAwakeMode, reason: String) -> UInt32?
    func releaseAssertion(id: UInt32)
    func verifyAssertionActive(id: UInt32) -> Bool
}

public extension OmniPowerAssertionDriver {
    func verifyAssertionActive(id: UInt32) -> Bool {
        id != 0
    }
}

public struct OmniSystemIOPMAssertionDriver: OmniPowerAssertionDriver {
    private final class ActiveHandle {
        let primaryID: UInt32
        var secondarySystemID: UInt32
        var userActivityID: UInt32
        let expectedType: String
        let reason: String
        let activityToken: NSObjectProtocol
        var renewTimer: DispatchSourceTimer?

        init(
            primaryID: UInt32,
            secondarySystemID: UInt32,
            userActivityID: UInt32,
            expectedType: String,
            reason: String,
            activityToken: NSObjectProtocol,
            renewTimer: DispatchSourceTimer?
        ) {
            self.primaryID = primaryID
            self.secondarySystemID = secondarySystemID
            self.userActivityID = userActivityID
            self.expectedType = expectedType
            self.reason = reason
            self.activityToken = activityToken
            self.renewTimer = renewTimer
        }
    }

    private final class HandleRegistry: @unchecked Sendable {
        static let shared = HandleRegistry()
        private let lock = NSLock()
        private var handles: [UInt32: ActiveHandle] = [:]

        func insert(_ handle: ActiveHandle) {
            lock.lock()
            handles[handle.primaryID] = handle
            lock.unlock()
        }

        func handle(for id: UInt32) -> ActiveHandle? {
            lock.lock()
            let item = handles[id]
            lock.unlock()
            return item
        }

        func remove(id: UInt32) -> ActiveHandle? {
            lock.lock()
            let item = handles.removeValue(forKey: id)
            lock.unlock()
            return item
        }

        func updateUserActivityID(for primaryID: UInt32, newUserActivityID: UInt32) {
            lock.lock()
            handles[primaryID]?.userActivityID = newUserActivityID
            lock.unlock()
        }
    }

    public init() {}

    public func createAssertion(mode: OmniAwakeMode, reason: String) -> UInt32? {
        #if canImport(IOKit) && os(macOS)
        let primaryType: CFString = {
            switch mode {
            case .lockScreenAllowed:
                return kIOPMAssertionTypePreventUserIdleSystemSleep as CFString
            case .displayAlwaysOn:
                return kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString
            }
        }()
        var primaryID: IOPMAssertionID = 0
        let primaryKR = IOPMAssertionCreateWithName(
            primaryType,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString,
            &primaryID
        )
        guard primaryKR == kIOReturnSuccess, primaryID != 0 else {
            return nil
        }

        var secondarySystemID: IOPMAssertionID = 0
        var userActivityID: IOPMAssertionID = 0
        var renewTimer: DispatchSourceTimer?

        if mode == .displayAlwaysOn {
            // 屏幕常亮模式下同时锁住系统空闲休眠，并声明本地用户活动以防屏保/自动锁屏抢占熄屏
            _ = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "\(reason) [system]" as CFString,
                &secondarySystemID
            )
            _ = IOPMAssertionDeclareUserActivity(
                reason as CFString,
                kIOPMUserActiveLocal,
                &userActivityID
            )
            let capturedPrimary = primaryID
            let initialActivity = userActivityID
            let queue = DispatchQueue(label: "com.torus.awake.user-activity", qos: .utility)
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + .seconds(30), repeating: .seconds(30))
            timer.setEventHandler {
                guard let current = HandleRegistry.shared.handle(for: capturedPrimary) else { return }
                var uaID = current.userActivityID != 0 ? current.userActivityID : initialActivity
                let kr = IOPMAssertionDeclareUserActivity(reason as CFString, kIOPMUserActiveLocal, &uaID)
                if kr == kIOReturnSuccess, uaID != 0 {
                    HandleRegistry.shared.updateUserActivityID(for: capturedPrimary, newUserActivityID: uaID)
                }
            }
            timer.resume()
            renewTimer = timer
        }

        // 禁用 App Nap 对菜单栏常驻进程的电源节流
        let activityOptions: ProcessInfo.ActivityOptions = (mode == .displayAlwaysOn)
            ? [.idleDisplaySleepDisabled, .idleSystemSleepDisabled, .suddenTerminationDisabled, .automaticTerminationDisabled]
            : [.idleSystemSleepDisabled, .suddenTerminationDisabled, .automaticTerminationDisabled]
        let activityToken = ProcessInfo.processInfo.beginActivity(options: activityOptions, reason: reason)

        let handle = ActiveHandle(
            primaryID: primaryID,
            secondarySystemID: secondarySystemID,
            userActivityID: userActivityID,
            expectedType: primaryType as String,
            reason: reason,
            activityToken: activityToken,
            renewTimer: renewTimer
        )
        HandleRegistry.shared.insert(handle)

        guard verifyAssertionActive(id: primaryID) else {
            releaseAssertion(id: primaryID)
            return nil
        }
        return primaryID
        #else
        return 1
        #endif
    }

    public func verifyAssertionActive(id: UInt32) -> Bool {
        #if canImport(IOKit) && os(macOS)
        guard id != 0, let handle = HandleRegistry.shared.handle(for: id) else { return false }
        var unmanagedDict: Unmanaged<CFDictionary>?
        let kr = IOPMCopyAssertionsByProcess(&unmanagedDict)
        guard kr == kIOReturnSuccess, let cfDict = unmanagedDict?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else {
            return false
        }
        let pidKey = NSNumber(value: getpid())
        guard let entries = cfDict[pidKey] else { return false }
        return entries.contains { entry in
            let type = entry[kIOPMAssertionTypeKey as String] as? String
            let name = entry[kIOPMAssertionNameKey as String] as? String
            let level = (entry[kIOPMAssertionLevelKey as String] as? NSNumber)?.intValue ?? 0
            return type == handle.expectedType && name == handle.reason && level > 0
        }
        #else
        return id != 0
        #endif
    }

    public func releaseAssertion(id: UInt32) {
        #if canImport(IOKit) && os(macOS)
        guard id != 0 else { return }
        if let handle = HandleRegistry.shared.remove(id: id) {
            handle.renewTimer?.cancel()
            handle.renewTimer = nil
            IOPMAssertionRelease(handle.primaryID)
            if handle.secondarySystemID != 0 {
                IOPMAssertionRelease(handle.secondarySystemID)
            }
            if handle.userActivityID != 0 {
                IOPMAssertionRelease(handle.userActivityID)
            }
            ProcessInfo.processInfo.endActivity(handle.activityToken)
        } else {
            IOPMAssertionRelease(id)
        }
        #endif
    }
}

/// 双模防休眠与低电量自动熔断提供者 (OB-M2-01)
public actor OmniAwakeProvider: OmniStateProvider {
    public typealias StatePayload = OmniAwakeSnapshot

    public nonisolated let identifier: String = "com.torus.provider.awake"

    private let driver: any OmniPowerAssertionDriver
    private let broadcaster = OmniStreamBroadcaster<OmniAwakeSnapshot>(
        initialValue: OmniAwakeSnapshot()
    )

    public private(set) var assertionID: UInt32 = 0
    public private(set) var isEngaged: Bool = false
    public private(set) var activeMode: OmniAwakeMode = .lockScreenAllowed
    public private(set) var secondsRemaining: Int?
    public private(set) var totalDurationSeconds: Int?
    public private(set) var wasFailsafeTripped: Bool = false
    public var failsafeThreshold: Double = 0.20

    private var countdownTask: Task<Void, Never>?
    private var deadline: ContinuousClock.Instant?

    public init(driver: any OmniPowerAssertionDriver = OmniSystemIOPMAssertionDriver()) {
        self.driver = driver
    }

    public nonisolated func stateStream() -> AsyncStream<OmniAwakeSnapshot> {
        AsyncStream { continuation in
            Task {
                let stream = await broadcaster.makeStream()
                for await item in stream {
                    continuation.yield(item)
                }
                continuation.finish()
            }
        }
    }

    public func activate(demand: OmniDemandLevel) async {}

    public func deactivate() async {}

    /// 更新低电量熔断阈值百分比（钳制至 5% ~ 50%）
    public func setFailsafeThreshold(percent: Int) {
        let clamped = max(5, min(50, percent))
        failsafeThreshold = Double(clamped) / 100.0
    }

    /// 激活锁屏保活或屏幕常亮断言
    @discardableResult
    public func engage(mode: OmniAwakeMode, timeoutSeconds: Int? = nil) async -> Bool {
        await disengage(resetFailsafeFlag: true)

        guard let allocated = driver.createAssertion(
            mode: mode,
            reason: "Torus: System persistence lock engaged (\(mode.rawValue))"
        ) else {
            return false
        }

        self.assertionID = allocated
        self.isEngaged = true
        self.activeMode = mode
        self.secondsRemaining = timeoutSeconds
        self.totalDurationSeconds = timeoutSeconds
        self.wasFailsafeTripped = false

        await publishSnapshot()

        if let timeout = timeoutSeconds, timeout > 0 {
            let clock = ContinuousClock()
            let targetDeadline = clock.now.advanced(by: .seconds(timeout))
            self.deadline = targetDeadline

            countdownTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await clock.sleep(for: .seconds(1))
                    guard !Task.isCancelled, let self else { return }
                    let remainingDuration = targetDeadline - clock.now
                    let remainingSeconds = Double(remainingDuration.components.seconds)
                        + Double(remainingDuration.components.attoseconds) / 1e18
                    let left = max(0, Int(remainingSeconds.rounded(.up)))
                    await self.tickRemaining(left)
                    if left <= 0 {
                        await self.disengage(resetFailsafeFlag: false, expiredNaturally: true)
                        break
                    }
                }
            }
        }

        return true
    }

    /// 释放当前防休眠断言并恢复系统睡眠策略
    public func disengage(resetFailsafeFlag: Bool = false, expiredNaturally: Bool = false) async {
        countdownTask?.cancel()
        countdownTask = nil
        deadline = nil

        if assertionID != 0 {
            driver.releaseAssertion(id: assertionID)
            assertionID = 0
        }

        isEngaged = false
        secondsRemaining = nil
        totalDurationSeconds = nil
        if resetFailsafeFlag {
            wasFailsafeTripped = false
        }
        await publishSnapshot(didExpireNaturally: expiredNaturally)
    }

    /// 低电量安全熔断评估：当未接电源且电量低于阈值（默认 20%）时立即注销断言并触发通知回调
    @discardableResult
    public func evaluateBatteryFailsafe(
        batteryLevel: Double,
        isPluggedIn: Bool
    ) async -> Bool {
        guard isEngaged, !isPluggedIn, batteryLevel < failsafeThreshold else {
            return false
        }
        wasFailsafeTripped = true
        await disengage(resetFailsafeFlag: false)
        return true
    }

    private func tickRemaining(_ seconds: Int) async {
        self.secondsRemaining = seconds
        await publishSnapshot()
    }

    private func publishSnapshot(didExpireNaturally: Bool = false) async {
        let snapshot = OmniAwakeSnapshot(
            isEngaged: isEngaged,
            mode: activeMode,
            secondsRemaining: secondsRemaining,
            totalDurationSeconds: totalDurationSeconds,
            wasFailsafeTripped: wasFailsafeTripped,
            didExpireNaturally: didExpireNaturally
        )
        _ = await broadcaster.yield(snapshot)
    }
}
