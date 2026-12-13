import Foundation
#if canImport(IOKit.ps)
import IOKit.ps
#endif

/// 电池状态不可变快照 (OB-M1-04)
public struct OmniBatterySnapshot: Sendable, Equatable, Hashable {
    public let level: Double                    // 0.0 ~ 1.0
    public let isCharging: Bool
    public let isPluggedIn: Bool
    public let isTemporaryFullChargeActive: Bool
    public let wattage: Double?
    public let healthPercent: Int?
    public let cycleCount: Int?
    public let voltageVolts: Double?
    public let amperageMilliamps: Int?
    public let adapterRatingWatts: Int?
    public let batteryCondition: String?
    public let timeRemainingMinutes: Int?
    public let powerFlow: OmniBatteryPowerFlow?
    /// 电源字典存在，但不是内置电池。台式 Mac 为 false。
    public let isBatteryPresent: Bool

    public init(
        level: Double,
        isCharging: Bool,
        isPluggedIn: Bool,
        isTemporaryFullChargeActive: Bool = false,
        wattage: Double? = nil,
        healthPercent: Int? = nil,
        cycleCount: Int? = nil,
        voltageVolts: Double? = nil,
        amperageMilliamps: Int? = nil,
        adapterRatingWatts: Int? = nil,
        batteryCondition: String? = nil,
        timeRemainingMinutes: Int? = nil,
        powerFlow: OmniBatteryPowerFlow? = nil,
        isBatteryPresent: Bool = true
    ) {
        self.level = max(0.0, min(1.0, level))
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.isTemporaryFullChargeActive = isTemporaryFullChargeActive
        self.wattage = wattage
        self.healthPercent = healthPercent
        self.cycleCount = cycleCount
        self.voltageVolts = voltageVolts
        self.amperageMilliamps = amperageMilliamps
        self.adapterRatingWatts = adapterRatingWatts
        self.batteryCondition = batteryCondition
        self.timeRemainingMinutes = timeRemainingMinutes
        self.powerFlow = powerFlow
        self.isBatteryPresent = isBatteryPresent
    }
}

/// IOKit 原始电源字典解析器与“临时充满至 100%”会话恢复状态机 (OB-M1-04)
public enum OmniBatteryDictionaryParser {
    /// 将 IOKit IOPSCopyPowerSourcesInfo 字典映射为纯值 OmniBatterySnapshot（支持单元测试注入任意字典）
    public static func parse(
        psDescription: [String: Any],
        adapterDetails: [String: Any]? = nil,
        isTemporaryFullChargeActive: Bool = false,
        powerFlow: OmniBatteryPowerFlow? = nil
    ) -> OmniBatterySnapshot {
        let currentCap = (psDescription["Current Capacity"] as? Int) ?? 100
        let maxCap = max(1, (psDescription["Max Capacity"] as? Int) ?? 100)
        let fraction = Double(currentCap) / Double(maxCap)

        let powerSourceState = (psDescription["Power Source State"] as? String) ?? "AC Power"
        let isPluggedIn = (powerSourceState == "AC Power")
        let isCharging = (psDescription["Is Charging"] as? Bool) ?? false

        let voltageMV = psDescription["Voltage"] as? Int
        let amperageMA = psDescription["Amperage"] as? Int
        let voltageVolts = voltageMV.map { Double($0) / 1000.0 }

        // 计算充放电功率 (Voltage mV * Amperage mA / 1_000_000)
        var computedWatts: Double?
        if let voltageMV, let amperageMA {
            computedWatts = abs(Double(voltageMV) * Double(amperageMA)) / 1_000_000.0
        }

        let cycleCount = psDescription["CycleCount"] as? Int
        let designCap = psDescription["DesignCapacity"] as? Int
        let rawMaxCap = psDescription["AppleRawMaxCapacity"] as? Int
        var healthPercent: Int?
        if let design = designCap, let rawMax = rawMaxCap, design > 0 {
            healthPercent = min(100, Int((Double(rawMax) / Double(design) * 100.0).rounded()))
        }

        let batteryCondition = (psDescription["BatteryHealthCondition"] as? String)
            ?? (psDescription["BatteryHealth"] as? String)
        let adapterRatingWatts = (adapterDetails?["Watts"] as? Int)
            ?? ((psDescription["AdapterDetails"] as? [String: Any])?["Watts"] as? Int)

        let sourceType = (psDescription["Type"] as? String) ?? "InternalBattery"
        let batteryPresent = sourceType != "UPS" && psDescription["Current Capacity"] != nil
        let rawMinutes = (psDescription["Time to Empty"] as? Int) ?? (psDescription["Time to Full Charge"] as? Int)
        let validMinutes: Int? = (rawMinutes != nil && rawMinutes! > 0 && rawMinutes! < 6000) ? rawMinutes : nil

        return OmniBatterySnapshot(
            level: fraction,
            isCharging: isCharging,
            isPluggedIn: isPluggedIn,
            isTemporaryFullChargeActive: isTemporaryFullChargeActive,
            wattage: powerFlow?.adapterInputWatts ?? computedWatts,
            healthPercent: healthPercent,
            cycleCount: cycleCount,
            voltageVolts: batteryPresent ? voltageVolts : nil,
            amperageMilliamps: batteryPresent ? amperageMA : nil,
            adapterRatingWatts: adapterRatingWatts,
            batteryCondition: batteryPresent ? batteryCondition : nil,
            timeRemainingMinutes: validMinutes,
            powerFlow: powerFlow,
            isBatteryPresent: batteryPresent
        )
    }
}

/// IOKit 电源状态提供者 Actor
public actor OmniBatteryProvider: OmniStateProvider {
    public typealias StatePayload = OmniBatterySnapshot

    public nonisolated let identifier: String = "com.torus.provider.battery"

    private let broadcaster = OmniStreamBroadcaster<OmniBatterySnapshot>(
        initialValue: OmniBatterySnapshot(level: 1.0, isCharging: false, isPluggedIn: true)
    )
    public private(set) var currentDemand: OmniDemandLevel = .idle
    public private(set) var savedChargeLimitBeforeOverride: Int = 80
    public private(set) var isTemporaryFullChargeEngaged: Bool = false

    public init() {}

    public nonisolated func stateStream() -> AsyncStream<OmniBatterySnapshot> {
        AsyncStream { continuation in
            Task {
                let stream = await broadcaster.makeStream()
                for await snapshot in stream {
                    continuation.yield(snapshot)
                }
                continuation.finish()
            }
        }
    }

    public func activate(demand: OmniDemandLevel) async {
        currentDemand = demand
        _ = await broadcaster.advanceGeneration()
    }

    public func deactivate() async {
        await activate(demand: .idle)
    }

    /// 供硬件回调或单元测试注入最新电源字典（先在调用方隔离域解析为 Sendable 纯值，再进入 Actor 广播，100% 满足 Swift 6 Strict Concurrency）
    public nonisolated func ingestPowerSourceDictionary(
        _ dictionary: [String: Any],
        powerFlow: OmniBatteryPowerFlow? = nil
    ) async -> OmniBatterySnapshot {
        let base = OmniBatteryDictionaryParser.parse(
            psDescription: dictionary,
            isTemporaryFullChargeActive: false,
            powerFlow: powerFlow
        )
        return await ingestParsedSnapshot(base, powerFlow: powerFlow)
    }

    public func ingestParsedSnapshot(
        _ base: OmniBatterySnapshot,
        powerFlow: OmniBatteryPowerFlow? = nil
    ) async -> OmniBatterySnapshot {
        let effectiveFlow = (currentDemand == .panelActive) ? (powerFlow ?? base.powerFlow) : nil
        let snapshot = OmniBatterySnapshot(
            level: base.level,
            isCharging: base.isCharging,
            isPluggedIn: base.isPluggedIn,
            isTemporaryFullChargeActive: isTemporaryFullChargeEngaged,
            wattage: effectiveFlow?.adapterInputWatts ?? base.wattage,
            healthPercent: base.healthPercent,
            cycleCount: base.cycleCount,
            voltageVolts: base.voltageVolts,
            amperageMilliamps: base.amperageMilliamps,
            adapterRatingWatts: base.adapterRatingWatts,
            batteryCondition: base.batteryCondition,
            timeRemainingMinutes: base.timeRemainingMinutes,
            powerFlow: effectiveFlow,
            isBatteryPresent: base.isBatteryPresent
        )
        _ = await broadcaster.yield(snapshot)
        return snapshot
    }

    /// 切换“临时充满至 100%”会话并记住先前的充电上限（如 80%）
    public func setTemporaryFullCharge(enabled: Bool, currentLimit: Int = 80) -> (engaged: Bool, effectiveLimit: Int) {
        if enabled {
            savedChargeLimitBeforeOverride = max(50, min(100, currentLimit))
            isTemporaryFullChargeEngaged = true
            return (true, 100)
        } else {
            isTemporaryFullChargeEngaged = false
            return (false, savedChargeLimitBeforeOverride)
        }
    }
}

/// 基于 IOKit `IOPSNotificationCreateRunLoopSource` 的电源状态被动事件监听器（零轮询）
@MainActor
public final class OmniPowerSourceRunLoopMonitor {
    public var onPowerSourceChanged: (@MainActor () -> Void)?
    #if canImport(IOKit.ps) && os(macOS)
    private final class SourceHolder: @unchecked Sendable {
        var source: CFRunLoopSource?
    }
    private let holder = SourceHolder()
    #endif

    public init() {}

    public func start() {
        #if canImport(IOKit.ps) && os(macOS)
        guard holder.source == nil else { return }
        let context = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        if let source = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let monitor = Unmanaged<OmniPowerSourceRunLoopMonitor>.fromOpaque(ctx).takeUnretainedValue()
            Task { @MainActor [weak monitor] in
                monitor?.onPowerSourceChanged?()
            }
        }, context)?.takeRetainedValue() {
            holder.source = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
        #endif
    }

    public func stop() {
        #if canImport(IOKit.ps) && os(macOS)
        if let source = holder.source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            holder.source = nil
        }
        #endif
    }

    deinit {
        #if canImport(IOKit.ps) && os(macOS)
        if let source = holder.source {
            holder.source = nil
            DispatchQueue.main.async {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            }
        }
        #endif
    }
}

/// 充电目标电量提醒协调器（每次充电周期达到阈值仅触发一次，带 5% 迟滞重置防止在阈值边界反复告警）
public actor OmniChargeTargetAlertCoordinator {
    private var hasTriggeredInCurrentCycle = false

    public init() {}

    public func evaluate(
        batteryPercent: Int,
        isCharging: Bool,
        isInternalBatteryPresent: Bool,
        enabled: Bool,
        targetPercent: Int
    ) -> Bool {
        let clampedTarget = max(60, min(95, targetPercent))
        guard enabled, isInternalBatteryPresent else {
            hasTriggeredInCurrentCycle = false
            return false
        }
        if !isCharging || batteryPercent <= (clampedTarget - 5) {
            hasTriggeredInCurrentCycle = false
            return false
        }
        guard batteryPercent >= clampedTarget, !hasTriggeredInCurrentCycle else {
            return false
        }
        hasTriggeredInCurrentCycle = true
        return true
    }

    public func reset() {
        hasTriggeredInCurrentCycle = false
    }
}
