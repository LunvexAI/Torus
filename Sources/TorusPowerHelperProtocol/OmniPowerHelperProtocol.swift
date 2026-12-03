import Foundation

public enum OmniPowerHelperConstants {
    public static let machServiceName = "com.torus.powerhelper"
    public static let protocolVersion: Int = 3
    public static let daemonPlistName = "com.torus.powerhelper.plist"
    public static let idleExitSeconds: TimeInterval = 120.0
    public static let pmsetTimeoutSeconds: TimeInterval = 3.0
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
}
