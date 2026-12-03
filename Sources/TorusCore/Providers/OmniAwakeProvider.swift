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

    public init(
        isEngaged: Bool = false,
        mode: OmniAwakeMode = .lockScreenAllowed,
        secondsRemaining: Int? = nil,
        totalDurationSeconds: Int? = nil,
        wasFailsafeTripped: Bool = false
    ) {
        self.isEngaged = isEngaged
        self.mode = mode
        self.secondsRemaining = secondsRemaining
        self.totalDurationSeconds = totalDurationSeconds
        self.wasFailsafeTripped = wasFailsafeTripped
    }
}

/// 电源断言驱动抽象协议（默认使用 macOS IOKit IOPMAssertion，单元测试可注入 Mock 驱动）
public protocol OmniPowerAssertionDriver: Sendable {
    func createAssertion(mode: OmniAwakeMode, reason: String) -> UInt32?
    func releaseAssertion(id: UInt32)
}

public struct OmniSystemIOPMAssertionDriver: OmniPowerAssertionDriver {
    public init() {}

    public func createAssertion(mode: OmniAwakeMode, reason: String) -> UInt32? {
        #if canImport(IOKit) && os(macOS)
        let assertionType: CFString = {
            switch mode {
            case .lockScreenAllowed:
                return kIOPMAssertionTypePreventUserIdleSystemSleep as CFString
            case .displayAlwaysOn:
                return kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString
            }
        }()
        var assertionID: IOPMAssertionID = 0
        let kr = IOPMAssertionCreateWithName(
            assertionType,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString,
            &assertionID
        )
        return kr == kIOReturnSuccess ? (assertionID == 0 ? 1 : assertionID) : nil
        #else
        return 1
        #endif
    }

    public func releaseAssertion(id: UInt32) {
        #if canImport(IOKit) && os(macOS)
        if id != 0 {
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
                        await self.disengage(resetFailsafeFlag: false)
                        break
                    }
                }
            }
        }

        return true
    }

    /// 释放当前防休眠断言并恢复系统睡眠策略
    public func disengage(resetFailsafeFlag: Bool = false) async {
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
        await publishSnapshot()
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

    private func publishSnapshot() async {
        let snapshot = OmniAwakeSnapshot(
            isEngaged: isEngaged,
            mode: activeMode,
            secondsRemaining: secondsRemaining,
            totalDurationSeconds: totalDurationSeconds,
            wasFailsafeTripped: wasFailsafeTripped
        )
        _ = await broadcaster.yield(snapshot)
    }
}
