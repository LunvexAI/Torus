import Foundation

public enum OmniPowerHelperConstants {
    public static let machServiceName = "com.torus.powerhelper"
    public static let protocolVersion: Int = 4
    public static let daemonPlistName = "com.torus.powerhelper.plist"
    public static let idleExitSeconds: TimeInterval = 120.0
    public static let pmsetTimeoutSeconds: TimeInterval = 3.0
}

/// AppleSMC 硬件充电上限/停充状态只读快照
public struct OmniHardwareChargeLimitStatus: Sendable, Equatable, Hashable {
    public let supported: Bool
    public let chargingInhibited: Bool
    public let hardwareLimitPercent: Int?
    public let backendKey: String?

    public init(
        supported: Bool = false,
        chargingInhibited: Bool = false,
        hardwareLimitPercent: Int? = nil,
        backendKey: String? = nil
    ) {
        self.supported = supported
        self.chargingInhibited = chargingInhibited
        self.hardwareLimitPercent = hardwareLimitPercent
        self.backendKey = backendKey
    }
}

/// 电池硬件充电上限迟滞控制决策器（纯函数，支持离线单测）：
/// - 处于「临时充至 100%」模式时恒返回 false（允许继续充电）；
/// - 电量 >= 目标上限时返回 true（暂停继续充电）；
/// - 电量 <= 目标上限 - 迟滞带宽 时返回 false（恢复充电），避免阈值附近频繁吸合。
public enum OmniChargeLimitPolicy: Sendable {
    public static let defaultHysteresisPercent: Int = 2

    public static func shouldInhibitCharging(
        currentPercent: Int,
        targetPercent: Int,
        hysteresisPercent: Int = defaultHysteresisPercent,
        temporaryFullCharge: Bool,
        currentlyInhibited: Bool
    ) -> Bool {
        if temporaryFullCharge {
            return false
        }
        let clampedTarget = max(50, min(95, targetPercent))
        let band = max(1, min(10, hysteresisPercent))
        if currentPercent >= clampedTarget {
            return true
        }
        if currentPercent <= clampedTarget - band {
            return false
        }
        return currentlyInhibited
    }
}

public struct OmniPowerModeStatus: Sendable, Equatable, Hashable {
    public let lowPowerMode: Bool
    public let highPowerMode: Bool
    public let disableSleep: Bool
    public let supported: Bool
    public let highPowerModeSupported: Bool

    public init(
        lowPowerMode: Bool = false,
        highPowerMode: Bool = false,
        disableSleep: Bool = false,
        supported: Bool = false,
        highPowerModeSupported: Bool = false
    ) {
        self.lowPowerMode = lowPowerMode
        self.highPowerMode = highPowerMode
        self.disableSleep = disableSleep
        self.supported = supported
        self.highPowerModeSupported = highPowerModeSupported
    }
}

/// 纯 `pmset -g` 输出解析器（缺失 `SleepDisabled` 等键值时诚实返回 `false`，绝不伪造）
public enum OmniPowerHelperPMSetParser: Sendable {
    public static func parse(pmsetOutput: String) -> OmniPowerModeStatus {
        var lowPower = false
        var highPower = false
        var highPowerSupported = false
        var sleepDisabled = false
        var parsedAnyLine = false

        for rawLine in pmsetOutput.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let fields = trimmed.split(omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
            guard fields.count >= 2 else { continue }
            let key = fields[0].lowercased()
            let val = fields[1].lowercased()
            let flag = (val == "1" || val == "true" || val == "yes")

            if key == "lowpowermode" {
                lowPower = flag
                parsedAnyLine = true
            } else if key == "highpowermode" || key == "powermode" {
                highPower = (fields[1] == "2" || (key == "highpowermode" && flag))
                highPowerSupported = true
                parsedAnyLine = true
            } else if key == "sleepdisabled" {
                sleepDisabled = flag
                parsedAnyLine = true
            }
        }

        return OmniPowerModeStatus(
            lowPowerMode: lowPower,
            highPowerMode: highPower,
            disableSleep: sleepDisabled,
            supported: parsedAnyLine,
            highPowerModeSupported: highPowerSupported
        )
    }
}

@objc(OmniPowerHelperXPCProtocol)
public protocol OmniPowerHelperXPCProtocol {
    func ping(withReply reply: @escaping @Sendable (Int) -> Void)
    func queryPowerModes(withReply reply: @escaping @Sendable (Bool, Bool, Bool, Bool) -> Void)
    func setLowPowerMode(_ enabled: Bool, withReply reply: @escaping @Sendable (Bool, String?) -> Void)
    func setHighPowerMode(_ enabled: Bool, withReply reply: @escaping @Sendable (Bool, String?) -> Void)
    func setDisableSleep(_ disabled: Bool, withReply reply: @escaping @Sendable (Bool, String?) -> Void)
    func queryChargeLimitStatus(withReply reply: @escaping @Sendable (Bool, Bool, Int, String?) -> Void)
    func setChargeLimitControl(_ inhibitCharging: Bool, targetPercent: Int, withReply reply: @escaping @Sendable (Bool, String?, String?) -> Void)
}
