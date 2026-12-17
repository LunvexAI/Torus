import Foundation
#if canImport(AppKit)
import AppKit
#endif
#if canImport(IOBluetooth)
import IOBluetooth
#endif
#if canImport(IOKit)
import IOKit
#endif

#if os(macOS)
/// 单次懒加载缓存 IOBluetoothPreference* 函数指针（Swift static let 天然线程安全）
private enum OmniIOBluetoothPreferenceLoader {
    typealias ReadFn = @convention(c) () -> Int32
    typealias SetFn = @convention(c) (Int32) -> Void

    private struct ResolvedSymbols: @unchecked Sendable {
        let readPower: ReadFn?
        let setPower: SetFn?

        init() {
            guard let handle = dlopen(
                "/System/Library/Frameworks/IOBluetooth.framework/Versions/A/IOBluetooth",
                RTLD_LAZY
            ) else {
                self.readPower = nil
                self.setPower = nil
                return
            }
            if let readSym = dlsym(handle, "IOBluetoothPreferenceGetControllerPowerState") {
                self.readPower = unsafeBitCast(readSym, to: ReadFn.self)
            } else {
                self.readPower = nil
            }
            if let setSym = dlsym(handle, "IOBluetoothPreferenceSetControllerPowerState") {
                self.setPower = unsafeBitCast(setSym, to: SetFn.self)
            } else {
                self.setPower = nil
            }
        }
    }

    private static let cached = ResolvedSymbols()
    static var readPower: ReadFn? { cached.readPower }
    static var setPower: SetFn? { cached.setPower }
}
#endif

// MARK: - 蓝牙控制器开关、高能耗应用排行、USB-C 拓扑与音效反馈
extension OmniSystemHardwareBridge {
    public static func setBluetoothDeviceConnected(address: String, connect: Bool) -> Bool {
        #if canImport(IOBluetooth) && os(macOS)
        let normTarget = address.filter(\.isHexDigit).uppercased()
        guard !normTarget.isEmpty,
              let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else {
            return false
        }
        guard let dev = paired.first(where: {
            ($0.addressString ?? "").filter(\.isHexDigit).uppercased() == normTarget
        }) else {
            return false
        }
        let kr = connect ? dev.openConnection() : dev.closeConnection()
        return kr == kIOReturnSuccess
        #else
        return false
        #endif
    }

    public static func readBluetoothRadioPower() -> Bool {
        #if os(macOS)
        guard let fn = OmniIOBluetoothPreferenceLoader.readPower else {
            return true
        }
        return fn() != 0
        #else
        return true
        #endif
    }

    public static func setBluetoothRadioPower(_ enabled: Bool) -> Bool {
        #if os(macOS)
        guard let fn = OmniIOBluetoothPreferenceLoader.setPower else {
            return false
        }
        fn(enabled ? 1 : 0)
        return true
        #else
        return false
        #endif
    }

    public static func sampleTopHighEnergyApps() -> [OmniHighEnergyAppItem] {
        #if os(macOS)
        guard let data = OmniBoundedProcessRunner.run(
            executablePath: "/bin/ps",
            arguments: ["-Aceo", "pcpu,comm", "-r"],
            timeout: 2.0
        ),
              let text = String(data: data, encoding: .utf8) else {
            return []
        }
        var results: [OmniHighEnergyAppItem] = []
        for line in text.split(separator: "\n").dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let parts = trimmed.split(maxSplits: 1, whereSeparator: { $0.isWhitespace })
            guard parts.count == 2,
                  let cpu = Double(parts[0]),
                  cpu >= 0.5 else { continue }
            let name = String(parts[1]).components(separatedBy: "/").last ?? String(parts[1])
            if name == "ps" || name == "kernel_task" || name == "WindowServer" { continue }
            results.append(OmniHighEnergyAppItem(id: "\(name)-\(results.count)", name: name, cpuPercent: cpu))
            if results.count >= 5 { break }
        }
        return results
        #else
        return []
        #endif
    }

    /// 单次采集系统所有进程的 CPU 与常驻内存排行（`/bin/ps -Aceo pcpu,rss,comm`）
    public static func sampleTopProcesses(limit: Int = 5) -> (topCPU: [OmniTopProcessItem], topMemory: [OmniTopProcessItem]) {
        #if os(macOS)
        guard let data = OmniBoundedProcessRunner.run(
            executablePath: "/bin/ps",
            arguments: ["-Aceo", "pcpu,rss,comm"],
            timeout: 2.0
        ),
              let text = String(data: data, encoding: .utf8) else {
            return ([], [])
        }
        return OmniProcessListParser.parseTopProcesses(psOutput: text, limit: limit)
        #else
        return ([], [])
        #endif
    }

    /// USB-C 端口与挂在其上的设备。名称只来自 IORegistry 的 `USB Product Name`。
    public struct USBPortNode: Sendable, Equatable {
        public let portDescription: String
        public let portNumber: Int

        public init(portDescription: String, portNumber: Int) {
            self.portDescription = portDescription
            self.portNumber = portNumber
        }
    }

    public struct USBDeviceNode: Sendable, Equatable {
        public let portDescription: String
        public let productName: String
        public let deviceClass: Int?
        public let locationID: Int

        public init(portDescription: String, productName: String, deviceClass: Int?, locationID: Int) {
            self.portDescription = portDescription
            self.productName = productName
            self.deviceClass = deviceClass
            self.locationID = locationID
        }
    }

    /// 通道号按 USB-C 端口号排序后从 1 开始，与 SMC `D1...D4` 的顺序对齐。
    /// Hub(0x09) 与 Billboard(0x11) 不是配件名。多个真实设备显示「首个名称 +N」。
    public static func usbAccessoryName(
        channel: Int,
        ports: [USBPortNode],
        devices: [USBDeviceNode]
    ) -> String? {
        let ordered = ports.sorted { $0.portNumber < $1.portNumber }
        guard channel >= 1, channel <= ordered.count else { return nil }
        let port = ordered[channel - 1]
        let names = devices
            .filter { $0.portDescription == port.portDescription }
            .sorted { $0.locationID < $1.locationID }
            .compactMap { device -> String? in
                if device.deviceClass == 0x09 || device.deviceClass == 0x11 { return nil }
                let name = device.productName.trimmingCharacters(in: .whitespacesAndNewlines)
                return name.isEmpty ? nil : name
            }
            .reduce(into: [String]()) { result, name in
                if !result.contains(name) { result.append(name) }
            }
        guard let first = names.first else { return nil }
        return names.count > 1 ? "\(first) +\(names.count - 1)" : first
    }

    /// 读取当前 USB-C 端口与设备名。只使用 IORegistry 公开属性；读不到返回空数组。
    public static func readUSBPortTopology() -> (ports: [USBPortNode], devices: [USBDeviceNode]) {
        #if canImport(IOKit) && os(macOS)
        let ports: [USBPortNode] = ioRegistryNodes(matching: IOServiceNameMatching("Port-USB-C")) { entry in
            guard let description = ioProperty(entry, "PortDescription") as? String,
                  let number = (ioProperty(entry, "PortNumber") as? NSNumber)?.intValue else { return nil }
            return USBPortNode(portDescription: description, portNumber: number)
        }
        let devices: [USBDeviceNode] = ioRegistryNodes(matching: IOServiceMatching("IOUSBHostDevice")) { entry in
            guard let name = ioProperty(entry, "USB Product Name") as? String,
                  let path = ioAncestor(of: entry, maxDepth: 8, where: { ioProperty($0, "UsbIOPort") as? String }),
                  let portDescription = path.split(separator: "/").last.map(String.init) else { return nil }
            return USBDeviceNode(
                portDescription: portDescription,
                productName: name,
                deviceClass: (ioProperty(entry, "bDeviceClass") as? NSNumber)?.intValue,
                locationID: (ioProperty(entry, "locationID") as? NSNumber)?.intValue ?? 0
            )
        }
        return (ports, devices)
        #else
        return ([], [])
        #endif
    }

    #if canImport(IOKit) && os(macOS)
    private static func ioRegistryNodes<T>(
        matching: CFMutableDictionary?,
        transform: (io_registry_entry_t) -> T?
    ) -> [T] {
        guard let matching else { return [] }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var results: [T] = []
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            if let value = transform(entry) { results.append(value) }
            IOObjectRelease(entry)
        }
        return results
    }

    private static func ioProperty(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    private static func ioAncestor<T>(
        of entry: io_registry_entry_t,
        maxDepth: Int,
        where match: (io_registry_entry_t) -> T?
    ) -> T? {
        IOObjectRetain(entry)
        var current = entry
        defer { IOObjectRelease(current) }
        for _ in 0...maxDepth {
            if let found = match(current) { return found }
            var parent: io_registry_entry_t = 0
            guard IORegistryEntryGetParentEntry(current, kIOServicePlane, &parent) == KERN_SUCCESS else { return nil }
            IOObjectRelease(current)
            current = parent
        }
        return nil
    }
    #endif

    public static func playVolumeFeedbackTick() {
        #if canImport(AppKit) && os(macOS)
        NSSound(named: NSSound.Name("Tink"))?.play()
        #endif
    }

    public static func isSystemDarkModeEnabled() -> Bool {
        #if os(macOS)
        let style = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleInterfaceStyle"] as? String
        return style?.caseInsensitiveCompare("Dark") == .orderedSame
        #else
        return false
        #endif
    }

    public static func toggleSystemDarkMode() -> Bool {
        #if os(macOS)
        let ok = OmniBoundedProcessRunner.run(
            executablePath: "/usr/bin/osascript",
            arguments: [
                "-e",
                "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode"
            ],
            timeout: 3.0
        ) != nil
        if ok {
            DistributedNotificationCenter.default().postNotificationName(
                Notification.Name("AppleInterfaceThemeChangedNotification"),
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
        }
        return ok
        #else
        return false
        #endif
    }

#if os(macOS)
/// 单次懒加载缓存 SACLockScreenImmediate 函数指针
private enum OmniLoginFrameworkLoader {
    typealias LockFn = @convention(c) () -> Void

    private struct ResolvedSymbols: @unchecked Sendable {
        let lockScreenImmediate: LockFn?

        init() {
            let path = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"
            guard let handle = dlopen(path, RTLD_LAZY),
                  let sym = dlsym(handle, "SACLockScreenImmediate") else {
                self.lockScreenImmediate = nil
                return
            }
            self.lockScreenImmediate = unsafeBitCast(sym, to: LockFn.self)
        }
    }

    private static let cached = ResolvedSymbols()
    static var lockScreenImmediate: LockFn? { cached.lockScreenImmediate }
}
#endif

    public static func lockScreenNow() -> Bool {
        #if os(macOS)
        guard let lock = OmniLoginFrameworkLoader.lockScreenImmediate else {
            return false
        }
        lock()
        return true
        #else
        return false
        #endif
    }

    public static func sleepDisplaysNow() -> Bool {
        #if os(macOS)
        let res = OmniBoundedProcessRunner.runWithStatus(
            executablePath: "/usr/bin/pmset",
            arguments: ["displaysleepnow"],
            timeout: 2.5
        )
        return !res.timedOut && res.exitCode == 0
        #else
        return false
        #endif
    }

    public static func startScreenSaverNow() -> Bool {
        #if os(macOS)
        let appPath = "/System/Library/CoreServices/ScreenSaverEngine.app"
        guard FileManager.default.fileExists(atPath: appPath) else {
            return false
        }
        return OmniBoundedProcessRunner.run(
            executablePath: "/usr/bin/open",
            arguments: [appPath],
            timeout: 2.0
        ) != nil
        #else
        return false
        #endif
    }

    // MARK: - 夜览 Night Shift 与原彩显示 True Tone 动态桥接 (运行时 dlopen CoreBrightness，不静态链接私有库)

    private static let coreBrightnessLoaded: Bool = {
        #if os(macOS)
        let path = "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
        return dlopen(path, RTLD_LAZY) != nil
        #else
        return false
        #endif
    }()

    private static let blueLightClientClass: NSObject.Type? = {
        #if os(macOS)
        guard coreBrightnessLoaded else { return nil }
        return NSClassFromString("CBBlueLightClient") as? NSObject.Type
        #else
        return nil
        #endif
    }()

    private static let trueToneClientClass: NSObject.Type? = {
        #if os(macOS)
        guard coreBrightnessLoaded else { return nil }
        return NSClassFromString("CBTrueToneClient") as? NSObject.Type
        #else
        return nil
        #endif
    }()

    public static func isTrueToneSupported() -> Bool {
        #if os(macOS)
        guard let cls = trueToneClientClass else { return false }
        let client = cls.init()
        let supportedSel = NSSelectorFromString("supported")
        let enabledSel = NSSelectorFromString("enabled")
        let setEnabledSel = NSSelectorFromString("setEnabled:")
        guard client.responds(to: supportedSel),
              client.responds(to: enabledSel),
              client.responds(to: setEnabledSel) else {
            return false
        }
        typealias BoolFn = @convention(c) (NSObject, Selector) -> Bool
        return unsafeBitCast(client.method(for: supportedSel), to: BoolFn.self)(client, supportedSel)
        #else
        return false
        #endif
    }

    public static func isTrueToneEnabled() -> Bool {
        #if os(macOS)
        guard isTrueToneSupported(), let cls = trueToneClientClass else { return false }
        let client = cls.init()
        let enabledSel = NSSelectorFromString("enabled")
        guard client.responds(to: enabledSel) else { return false }
        typealias BoolFn = @convention(c) (NSObject, Selector) -> Bool
        return unsafeBitCast(client.method(for: enabledSel), to: BoolFn.self)(client, enabledSel)
        #else
        return false
        #endif
    }

    public static func toggleTrueTone() -> (ok: Bool, enabled: Bool) {
        #if os(macOS)
        guard isTrueToneSupported(), let cls = trueToneClientClass else {
            return (false, false)
        }
        let client = cls.init()
        let enabledSel = NSSelectorFromString("enabled")
        let setEnabledSel = NSSelectorFromString("setEnabled:")
        guard client.responds(to: enabledSel), client.responds(to: setEnabledSel) else {
            return (false, false)
        }
        typealias GetFn = @convention(c) (NSObject, Selector) -> Bool
        typealias SetFn = @convention(c) (NSObject, Selector, Bool) -> Bool

        let before = unsafeBitCast(client.method(for: enabledSel), to: GetFn.self)(client, enabledSel)
        let target = !before
        _ = unsafeBitCast(client.method(for: setEnabledSel), to: SetFn.self)(client, setEnabledSel, target)
        let after = unsafeBitCast(client.method(for: enabledSel), to: GetFn.self)(client, enabledSel)
        return (after == target, after)
        #else
        return (false, false)
        #endif
    }

    public static func isNightShiftSupported() -> Bool {
        #if os(macOS)
        guard let cls = blueLightClientClass else { return false }
        let client = cls.init()
        return client.responds(to: NSSelectorFromString("getBlueLightStatus:"))
            && client.responds(to: NSSelectorFromString("setEnabled:"))
        #else
        return false
        #endif
    }

    public static func isNightShiftEnabled() -> Bool {
        #if os(macOS)
        guard let cls = blueLightClientClass else { return false }
        let client = cls.init()
        let sel = NSSelectorFromString("getBlueLightStatus:")
        guard client.responds(to: sel) else { return false }
        var buf = [UInt8](repeating: 0, count: 64)
        typealias Fn = @convention(c) (NSObject, Selector, UnsafeMutableRawPointer) -> Bool
        let ok = buf.withUnsafeMutableBytes { raw -> Bool in
            guard let ptr = raw.baseAddress else { return false }
            return unsafeBitCast(client.method(for: sel), to: Fn.self)(client, sel, ptr)
        }
        return ok && (buf[1] != 0)
        #else
        return false
        #endif
    }

    public static func toggleNightShift() -> (ok: Bool, enabled: Bool) {
        #if os(macOS)
        guard let cls = blueLightClientClass else { return (false, false) }
        let client = cls.init()
        let getSel = NSSelectorFromString("getBlueLightStatus:")
        let setSel = NSSelectorFromString("setEnabled:")
        guard client.responds(to: getSel), client.responds(to: setSel) else {
            return (false, false)
        }

        func readCurrent() -> Bool? {
            var buf = [UInt8](repeating: 0, count: 64)
            typealias GetFn = @convention(c) (NSObject, Selector, UnsafeMutableRawPointer) -> Bool
            let ok = buf.withUnsafeMutableBytes { raw -> Bool in
                guard let ptr = raw.baseAddress else { return false }
                return unsafeBitCast(client.method(for: getSel), to: GetFn.self)(client, getSel, ptr)
            }
            return ok ? (buf[1] != 0) : nil
        }

        guard let before = readCurrent() else {
            return (false, false)
        }
        let target = !before
        typealias SetFn = @convention(c) (NSObject, Selector, Bool) -> Bool
        _ = unsafeBitCast(client.method(for: setSel), to: SetFn.self)(client, setSel, target)
        let after = readCurrent() ?? target
        return (after == target, after)
        #else
        return (false, false)
        #endif
    }
}
