import Foundation
import Security
import TorusPowerHelperProtocol
import TorusHardwareBridge
#if canImport(Darwin)
import Darwin
#endif

private enum PMSetExecutor {
    static func runPMSet(arguments: [String], timeout: TimeInterval = OmniPowerHelperConstants.pmsetTimeoutSeconds) -> (exitCode: Int32, output: String)? {
        let execURL = URL(fileURLWithPath: "/usr/bin/pmset")
        guard FileManager.default.isExecutableFile(atPath: execURL.path) else { return nil }

        let process = Process()
        process.executableURL = execURL
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        let sem = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in sem.signal() }

        final class Box: @unchecked Sendable { var data = Data() }
        let box = Box()
        let group = DispatchGroup()

        do {
            try process.run()
        } catch {
            return nil
        }

        group.enter()
        let handle = pipe.fileHandleForReading
        DispatchQueue.global(qos: .utility).async {
            box.data = handle.readDataToEndOfFile()
            group.leave()
        }

        if sem.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            try? handle.close()
            _ = group.wait(timeout: .now() + 0.2)
            return nil
        }
        _ = group.wait(timeout: .now() + 0.5)
        let text = String(data: box.data, encoding: .utf8) ?? ""
        return (process.terminationStatus, text)
    }

    static func queryCurrentStatus() -> OmniPowerModeStatus {
        guard let res = runPMSet(arguments: ["-g"]), res.exitCode == 0 else {
            return OmniPowerModeStatus()
        }
        return OmniPowerHelperPMSetParser.parse(pmsetOutput: res.output)
    }
}

private final class OmniPowerHelperService: NSObject, OmniPowerHelperXPCProtocol {
    private let idleReset: () -> Void

    init(idleReset: @escaping () -> Void) {
        self.idleReset = idleReset
    }

    func ping(withReply reply: @escaping @Sendable (Int) -> Void) {
        idleReset()
        reply(OmniPowerHelperConstants.protocolVersion)
    }

    func queryPowerModes(withReply reply: @escaping @Sendable (Bool, Bool, Bool, Bool) -> Void) {
        idleReset()
        let status = PMSetExecutor.queryCurrentStatus()
        reply(status.lowPowerMode, status.highPowerMode, status.disableSleep, status.supported)
    }

    func setLowPowerMode(_ enabled: Bool, withReply reply: @escaping @Sendable (Bool, String?) -> Void) {
        idleReset()
        let val = enabled ? "1" : "0"
        guard let res = PMSetExecutor.runPMSet(arguments: ["-a", "lowpowermode", val]), res.exitCode == 0 else {
            reply(false, "PM-LPM-E1: pmset lowpowermode failed")
            return
        }
        let readback = PMSetExecutor.queryCurrentStatus()
        reply(
            readback.lowPowerMode == enabled,
            readback.lowPowerMode == enabled ? nil : "PM-LPM-R1: readback mismatch"
        )
    }

    func setHighPowerMode(_ enabled: Bool, withReply reply: @escaping @Sendable (Bool, String?) -> Void) {
        idleReset()
        let current = PMSetExecutor.queryCurrentStatus()
        let powerModeVal = enabled ? "2" : "0"
        let legacyVal = enabled ? "1" : "0"

        var lastExit: Int32 = -1
        if let primary = PMSetExecutor.runPMSet(arguments: ["-a", "powermode", powerModeVal]) {
            lastExit = primary.exitCode
            if primary.exitCode == 0 {
                let readback = PMSetExecutor.queryCurrentStatus()
                if readback.highPowerMode == enabled {
                    reply(true, nil)
                    return
                }
            }
        }
        if current.highPowerModeSupported,
           let legacy = PMSetExecutor.runPMSet(arguments: ["-a", "highpowermode", legacyVal]) {
            lastExit = legacy.exitCode
            if legacy.exitCode == 0 {
                let readback = PMSetExecutor.queryCurrentStatus()
                reply(
                    readback.highPowerMode == enabled,
                    readback.highPowerMode == enabled ? nil : "PM-HPM-R1: readback mismatch"
                )
                return
            }
        }
        reply(false, "PM-HPM-E1: pmset powermode/highpowermode failed (exit=\(lastExit))")
    }

    func setDisableSleep(_ disabled: Bool, withReply reply: @escaping @Sendable (Bool, String?) -> Void) {
        idleReset()
        let val = disabled ? "1" : "0"
        guard let res = PMSetExecutor.runPMSet(arguments: ["-a", "disablesleep", val]), res.exitCode == 0 else {
            reply(false, "PM-SLP-E1: pmset disablesleep failed")
            return
        }
        let readback = PMSetExecutor.queryCurrentStatus()
        reply(
            readback.disableSleep == disabled,
            readback.disableSleep == disabled ? nil : "PM-SLP-R1: readback mismatch"
        )
    }

    func queryChargeLimitStatus(withReply reply: @escaping @Sendable (Bool, Bool, Int, String?) -> Void) {
        idleReset()
        var status = omni_smc_read_charge_limit()
        let keyStr: String? = withUnsafePointer(to: &status.backend_key) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: 8) { cPtr in
                let s = String(cString: cPtr).trimmingCharacters(in: .whitespacesAndNewlines)
                return s.isEmpty ? nil : s
            }
        }
        reply(
            status.supported,
            status.charging_inhibited,
            Int(status.hardware_limit_percent),
            keyStr
        )
    }

    func setChargeLimitControl(
        _ inhibitCharging: Bool,
        targetPercent: Int,
        withReply reply: @escaping @Sendable (Bool, String?, String?) -> Void
    ) {
        idleReset()
        var keyBuf = [CChar](repeating: 0, count: 16)
        var errBuf = [CChar](repeating: 0, count: 256)
        let ok = omni_smc_write_charge_control(
            inhibitCharging,
            Int32(targetPercent),
            &keyBuf,
            keyBuf.count,
            &errBuf,
            errBuf.count
        )
        let backendKey = keyBuf.withUnsafeBufferPointer { buf -> String? in
            guard let base = buf.baseAddress else { return nil }
            let s = String(cString: base).trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? nil : s
        }
        let errMsg = errBuf.withUnsafeBufferPointer { buf -> String? in
            guard let base = buf.baseAddress else { return nil }
            let s = String(cString: base).trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? nil : s
        }
        reply(ok, backendKey, ok ? nil : (errMsg ?? "SMC-ERR: unknown write failure"))
    }
}

private final class XPCListenerDelegate: NSObject, NSXPCListenerDelegate {
    private let lock = NSLock()
    private var idleWorkItem: DispatchWorkItem?
    private lazy var service = OmniPowerHelperService { [weak self] in
        self?.resetIdleTimer()
    }

    func resetIdleTimer() {
        lock.lock()
        defer { lock.unlock() }
        idleWorkItem?.cancel()
        let work = DispatchWorkItem {
            exit(0)
        }
        idleWorkItem = work
        DispatchQueue.global(qos: .background).asyncAfter(
            deadline: .now() + OmniPowerHelperConstants.idleExitSeconds,
            execute: work
        )
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        guard validateClient(pid: newConnection.processIdentifier) else {
            return false
        }
        resetIdleTimer()
        let interface = NSXPCInterface(with: OmniPowerHelperXPCProtocol.self)
        newConnection.exportedInterface = interface
        newConnection.exportedObject = service
        newConnection.resume()
        return true
    }

    private func validateClient(pid: pid_t) -> Bool {
        let attrs = [kSecGuestAttributePid: NSNumber(value: pid)] as CFDictionary
        var guestCode: SecCode?
        guard SecCodeCopyGuestWithAttributes(nil, attrs, [], &guestCode) == errSecSuccess,
              let guest = guestCode else {
            return false
        }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(guest, [], &staticCode) == errSecSuccess,
              let targetStatic = staticCode else {
            return false
        }
        var infoCF: CFDictionary?
        guard SecCodeCopySigningInformation(targetStatic, SecCSFlags(rawValue: kSecCSSigningInformation), &infoCF) == errSecSuccess,
              let info = infoCF as? [String: Any] else {
            return false
        }
        let clientIdentifier = info[kSecCodeInfoIdentifier as String] as? String
        let clientTeamID = info[kSecCodeInfoTeamIdentifier as String] as? String

        var selfCode: SecCode?
        guard SecCodeCopySelf([], &selfCode) == errSecSuccess,
              let meCode = selfCode else {
            return false
        }
        var selfStatic: SecStaticCode?
        guard SecCodeCopyStaticCode(meCode, [], &selfStatic) == errSecSuccess,
              let me = selfStatic else {
            return false
        }
        var selfInfoCF: CFDictionary?
        guard SecCodeCopySigningInformation(me, SecCSFlags(rawValue: kSecCSSigningInformation), &selfInfoCF) == errSecSuccess,
              let selfInfo = selfInfoCF as? [String: Any] else {
            return false
        }
        let selfTeamID = selfInfo[kSecCodeInfoTeamIdentifier as String] as? String
        if let selfTeamID, !selfTeamID.isEmpty {
            return clientTeamID == selfTeamID && clientIdentifier == "com.torus.app"
        }
        // 本地未签名/ad-hoc 调试场景下要求精确匹配 BundleIdentifier == com.torus.app
        return clientIdentifier == "com.torus.app"
    }
}

if CommandLine.arguments.contains("--self-test") {
    let sample = """
    Active Profiles:
    Battery Power\t\t-1
    AC Power\t\t-1*
    Currently in use:
     lowpowermode         0
     SleepDisabled        0
    """
    let parsed = OmniPowerHelperPMSetParser.parse(pmsetOutput: sample)
    let highSample = """
    Currently in use:
     lowpowermode         0
     powermode            2
     SleepDisabled        0
    """
    let parsedHigh = OmniPowerHelperPMSetParser.parse(pmsetOutput: highSample)
    guard parsed.supported && !parsed.lowPowerMode && !parsed.disableSleep && !parsed.highPowerModeSupported,
          parsedHigh.supported && parsedHigh.highPowerModeSupported && parsedHigh.highPowerMode else {
        fputs("TorusPowerHelper self-test failed: parser assertion\n", stderr)
        exit(2)
    }
    guard omni_smc_clamp_charge_limit_percent(10) == 50,
          omni_smc_clamp_charge_limit_percent(80) == 80,
          omni_smc_clamp_charge_limit_percent(150) == 100,
          OmniChargeLimitPolicy.shouldInhibitCharging(currentPercent: 80, targetPercent: 80, temporaryFullCharge: false, currentlyInhibited: false),
          !OmniChargeLimitPolicy.shouldInhibitCharging(currentPercent: 80, targetPercent: 80, temporaryFullCharge: true, currentlyInhibited: true),
          OmniChargeLimitPolicy.shouldInhibitCharging(currentPercent: 79, targetPercent: 80, temporaryFullCharge: false, currentlyInhibited: true),
          !OmniChargeLimitPolicy.shouldInhibitCharging(currentPercent: 78, targetPercent: 80, temporaryFullCharge: false, currentlyInhibited: true) else {
        fputs("TorusPowerHelper self-test failed: charge limit policy assertion\n", stderr)
        exit(3)
    }
    print("TorusPowerHelper v\(OmniPowerHelperConstants.protocolVersion) self-test passed")
    exit(0)
}

private let delegate = XPCListenerDelegate()
delegate.resetIdleTimer()
private let listener = NSXPCListener(machServiceName: OmniPowerHelperConstants.machServiceName)
listener.delegate = delegate
listener.resume()
RunLoop.main.run()
