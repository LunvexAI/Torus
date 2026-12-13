import Foundation

/// `system_profiler SPBluetoothDataType -json` + `/usr/bin/pmset -g accps -xml` 蓝牙外设电量解析器与设备分类器
public enum OmniPeripheralParser {
    /// 解析百分比字符串（如 `"85%"` 或 `"85"`）为 `0...100` 整数
    public static func parsePercentString(_ raw: Any?) -> Int? {
        if let intVal = raw as? Int {
            return max(0, min(100, intVal))
        }
        if let numVal = raw as? NSNumber {
            return max(0, min(100, numVal.intValue))
        }
        guard let str = raw as? String else { return nil }
        let cleaned = str.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = Double(cleaned), parsed.isFinite else { return nil }
        return max(0, min(100, Int(parsed.rounded())))
    }

    /// 根据设备名称与 Minor Type 自动归类外设图标类型
    public static func classifyKind(name: String, minorType: String?) -> OmniPeripheralInfo.PeripheralKind {
        let lowerName = name.lowercased()
        let lowerType = (minorType ?? "").lowercased()

        if lowerName.contains("airpods") || lowerName.contains("beats") || lowerName.contains("freebuds") {
            return .airPods
        }
        if lowerName.contains("watch") {
            return .watch
        }
        if lowerName.contains("iphone") || lowerName.contains("ipad") {
            return .phone
        }
        if lowerType.contains("headphone") || lowerType.contains("headset") || lowerType.contains("loudspeaker") || lowerType.contains("audio") || lowerName.contains("headphones") || lowerName.contains("edifier") || lowerName.contains("speaker") || lowerName.contains("bose") || lowerName.contains("sony") {
            return .headphones
        }
        if lowerType.contains("keyboard") || lowerName.contains("keyboard") || lowerName.contains("keychron") || lowerName.contains("hhkb") {
            return .keyboard
        }
        if lowerType.contains("trackpad") || lowerName.contains("trackpad") {
            return .trackpad
        }
        if lowerType.contains("mouse") || lowerName.contains("mouse") || lowerName.contains("master") {
            return .mouse
        }
        return .generic
    }

    /// 解析 `system_profiler SPBluetoothDataType -json` 的 `device_connected` 与 `device_not_connected` 数组
    public static func parseConnectedDevices(from rootJSON: [String: Any], includePairedDisconnected: Bool = false) -> [OmniPeripheralInfo] {
        guard let btArray = rootJSON["SPBluetoothDataType"] as? [[String: Any]] else {
            return []
        }

        var results: [OmniPeripheralInfo] = []
        var seenAddresses = Set<String>()
        let keys = includePairedDisconnected ? ["device_connected", "device_not_connected"] : ["device_connected"]

        for controllerEntry in btArray {
            for collectionKey in keys {
                let isConnected = (collectionKey == "device_connected")
                guard let deviceList = controllerEntry[collectionKey] as? [[String: Any]] else {
                    continue
                }
                for deviceMap in deviceList {
                    for (deviceName, rawProps) in deviceMap {
                        guard let props = rawProps as? [String: Any] else { continue }
                        let minorType = (props["device_minorType"] as? String) ?? (props["device_minorClassOfDevice_string"] as? String)
                        // 若是未连接的幽灵设备（无分类信息），过滤掉
                        if !isConnected && minorType == nil {
                            continue
                        }
                        let address = (props["device_address"] as? String) ?? deviceName
                        let normKey = address.filter(\.isHexDigit).uppercased()
                        let dedupKey = normKey.isEmpty ? deviceName : normKey
                        guard seenAddresses.insert(dedupKey).inserted else { continue }

                        let kind = classifyKind(name: deviceName, minorType: minorType)

                        let mainBattery = parsePercentString(props["device_batteryLevelMain"])
                            ?? parsePercentString(props["device_batteryLevel"])
                        let leftBud = parsePercentString(props["device_batteryLevelLeft"])
                        let rightBud = parsePercentString(props["device_batteryLevelRight"])
                        let caseLevel = parsePercentString(props["device_batteryLevelCase"])

                        let combined = mainBattery ?? [leftBud, rightBud].compactMap { $0 }.min()

                        let info = OmniPeripheralInfo(
                            id: address.uppercased(),
                            name: deviceName,
                            kind: kind,
                            isConnected: isConnected,
                            batteryPercent: combined,
                            leftBudPercent: leftBud,
                            rightBudPercent: rightBud,
                            casePercent: caseLevel
                        )
                        results.append(info)
                    }
                }
            }
        }
        return results
    }

    /// 解析 `/usr/bin/pmset -g accps -xml` 输出的配件分部件电量（Left / Right / Case）
    public static func mergePmsetAccessoryPowerSources(into devices: [OmniPeripheralInfo], xmlOutput: String) -> [OmniPeripheralInfo] {
        var updated = devices
        let chunks = xmlOutput.components(separatedBy: "<?xml")
        for chunk in chunks {
            guard chunk.contains("<plist"),
                  let data = ("<?xml" + chunk).data(using: .utf8),
                  let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                  (plist["Type"] as? String) == "Accessory Source" else {
                continue
            }
            let accName = (plist["Name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard let curr = plist["Current Capacity"] as? Int else { continue }
            let maxCap = max(1, (plist["Max Capacity"] as? Int) ?? 100)
            let pct = max(0, min(100, Int((Double(curr) / Double(maxCap) * 100.0).rounded())))
            let part = (plist["Part Identifier"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let partCharging = (plist["Is Charging"] as? Bool) ?? false

            if let idx = updated.firstIndex(where: { $0.name.localizedCaseInsensitiveContains(accName) || accName.localizedCaseInsensitiveContains($0.name) }) {
                updated[idx].isConnected = true
                switch part {
                case "left":
                    updated[idx].leftBudPercent = pct
                    updated[idx].leftBudCharging = partCharging
                case "right":
                    updated[idx].rightBudPercent = pct
                    updated[idx].rightBudCharging = partCharging
                case "case":
                    updated[idx].casePercent = pct
                    updated[idx].caseCharging = partCharging
                default:
                    if updated[idx].batteryPercent == nil {
                        updated[idx].batteryPercent = pct
                    }
                    if partCharging {
                        updated[idx].isCharging = true
                    }
                }
                if updated[idx].leftBudCharging || updated[idx].rightBudCharging {
                    updated[idx].isCharging = true
                }
                if updated[idx].batteryPercent == nil {
                    updated[idx].batteryPercent = [updated[idx].leftBudPercent, updated[idx].rightBudPercent].compactMap { $0 }.min()
                }
            } else if !accName.isEmpty {
                let kind = classifyKind(name: accName, minorType: nil)
                updated.append(
                    OmniPeripheralInfo(
                        id: "ACC-\(accName)",
                        name: accName,
                        kind: kind,
                        isConnected: true,
                        batteryPercent: pct,
                        leftBudPercent: part == "left" ? pct : nil,
                        rightBudPercent: part == "right" ? pct : nil,
                        casePercent: part == "case" ? pct : nil,
                        isCharging: partCharging,
                        leftBudCharging: part == "left" ? partCharging : false,
                        rightBudCharging: part == "right" ? partCharging : false,
                        caseCharging: part == "case" ? partCharging : false
                    )
                )
            }
        }
        return updated
    }

    /// 有界同步执行 `system_profiler SPBluetoothDataType -json` + `pmset -g accps -xml` 扫描当前已连接与已配对蓝牙外设
    public static func scanLiveBluetoothPeripherals() -> [OmniPeripheralInfo] {
        #if os(macOS)
        var devices: [OmniPeripheralInfo] = []
        if let data = OmniBoundedProcessRunner.run(
            executablePath: "/usr/sbin/system_profiler",
            arguments: ["SPBluetoothDataType", "-json"],
            timeout: 5.0
        ),
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            devices = parseConnectedDevices(from: root, includePairedDisconnected: true)
        }

        // 融合 pmset -g accps -xml 补全 AirPods 左/右/充电盒与 Magic 键鼠电量
        if let pmData = OmniBoundedProcessRunner.run(
            executablePath: "/usr/bin/pmset",
            arguments: ["-g", "accps", "-xml"],
            timeout: 3.0
        ),
           let xmlStr = String(data: pmData, encoding: .utf8),
           !xmlStr.isEmpty {
            devices = mergePmsetAccessoryPowerSources(into: devices, xmlOutput: xmlStr)
        }

        return devices
        #else
        return []
        #endif
    }

    /// 复用历史蓝牙电量缓存并在刷新前后保持设备顺序稳定（已连接在前，同名/同地址稳定排序）
    public static func stabilizePeripherals(
        incoming: [OmniPeripheralInfo],
        previous: [OmniPeripheralInfo]
    ) -> [OmniPeripheralInfo] {
        var prevByNormAddress: [String: OmniPeripheralInfo] = [:]
        var prevByLowerName: [String: OmniPeripheralInfo] = [:]
        for dev in previous {
            let norm = dev.id.filter(\.isHexDigit).uppercased()
            if !norm.isEmpty, prevByNormAddress[norm] == nil {
                prevByNormAddress[norm] = dev
            }
            let lower = dev.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !lower.isEmpty, prevByLowerName[lower] == nil {
                prevByLowerName[lower] = dev
            }
        }

        let merged = incoming.map { dev -> OmniPeripheralInfo in
            guard dev.isConnected else { return dev }
            let norm = dev.id.filter(\.isHexDigit).uppercased()
            let lower = dev.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard let cached = (!norm.isEmpty ? prevByNormAddress[norm] : nil) ?? prevByLowerName[lower] else {
                return dev
            }
            var next = dev
            if next.batteryPercent == nil { next.batteryPercent = cached.batteryPercent }
            if next.leftBudPercent == nil {
                next.leftBudPercent = cached.leftBudPercent
                next.leftBudCharging = cached.leftBudCharging
            }
            if next.rightBudPercent == nil {
                next.rightBudPercent = cached.rightBudPercent
                next.rightBudCharging = cached.rightBudCharging
            }
            if next.casePercent == nil {
                next.casePercent = cached.casePercent
                next.caseCharging = cached.caseCharging
            }
            if !next.isCharging && (next.leftBudCharging || next.rightBudCharging) {
                next.isCharging = true
            }
            if next.batteryPercent == nil {
                next.batteryPercent = [next.leftBudPercent, next.rightBudPercent].compactMap { $0 }.min()
            }
            return next
        }

        return merged.sorted { lhs, rhs in
            if lhs.isConnected != rhs.isConnected {
                return lhs.isConnected && !rhs.isConnected
            }
            let nameOrder = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            if nameOrder != .orderedSame {
                return nameOrder == .orderedAscending
            }
            return lhs.id < rhs.id
        }
    }
}

/// 外设低电量 (<15%) 主动预警与 1 小时冷却防抖管理器 (OB-M4-03)
public actor OmniLowBatteryAlertCoordinator {
    public struct AlertPayload: Sendable, Equatable {
        public let peripheralID: String
        public let peripheralName: String
        public let batteryPercent: Int
        public let timestamp: TimeInterval
    }

    public private(set) var thresholdPercent: Int
    public let cooldownSeconds: TimeInterval
    private var lastAlertTimestamps: [String: TimeInterval] = [:]

    public init(thresholdPercent: Int = 15, cooldownSeconds: TimeInterval = 3600) {
        self.thresholdPercent = thresholdPercent
        self.cooldownSeconds = cooldownSeconds
    }

    public func updateThreshold(_ newThreshold: Int) {
        thresholdPercent = max(5, min(50, newThreshold))
    }

    /// 评估连接外设列表，返回本次跨越阈值且未处于 1 小时冷却期内的告警列表
    public func evaluatePeripherals(
        _ peripherals: [OmniPeripheralInfo],
        now: TimeInterval = Date().timeIntervalSince1970
    ) -> [AlertPayload] {
        var triggered: [AlertPayload] = []
        for device in peripherals where device.isConnected {
            guard let lowest = device.lowestComponentPercent, lowest < thresholdPercent else {
                continue
            }
            if let lastTime = lastAlertTimestamps[device.id], (now - lastTime) < cooldownSeconds {
                continue
            }
            lastAlertTimestamps[device.id] = now
            triggered.append(
                AlertPayload(
                    peripheralID: device.id,
                    peripheralName: device.name,
                    batteryPercent: lowest,
                    timestamp: now
                )
            )
        }
        return triggered
    }

    public func resetCooldowns() {
        lastAlertTimestamps.removeAll()
    }
}

/// 蓝牙音频设备与 CoreAudio 输出设备的匹配器（优先 MAC 地址，其次名称模糊匹配，支持蓝牙列表一键切换默认音频输出）
public enum OmniBluetoothAudioMatcher: Sendable {
    public static func matchingOutputDevice(
        for peripheral: OmniPeripheralInfo,
        in outputs: [OmniAudioOutputDevice]
    ) -> OmniAudioOutputDevice? {
        guard peripheral.isConnected,
              peripheral.kind == .airPods || peripheral.kind == .headphones else {
            return nil
        }
        let peripheralHex = normalizeAddress(peripheral.id)
        if !peripheralHex.isEmpty,
           let byAddress = outputs.first(where: {
               guard let addr = $0.bluetoothAddress else { return false }
               return normalizeAddress(addr) == peripheralHex
           }) {
            return byAddress
        }
        let targetNorm = normalizeName(peripheral.name)
        guard !targetNorm.isEmpty else { return nil }
        if let exact = outputs.first(where: { normalizeName($0.name) == targetNorm }) {
            return exact
        }
        return outputs.first { device in
            let outNorm = normalizeName(device.name)
            return !outNorm.isEmpty && (outNorm.contains(targetNorm) || targetNorm.contains(outNorm))
        }
    }

    private static func normalizeAddress(_ raw: String) -> String {
        raw.filter(\.isHexDigit).uppercased()
    }

    private static func normalizeName(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
    }
}
