import Foundation
import TorusPowerHelperProtocol
import TorusHardwareBridge
#if canImport(ServiceManagement)
import ServiceManagement
#endif
#if canImport(AppKit)
import AppKit
#endif

/// 特权电源守护进程注册与授权状态（严格映射 SMAppService.daemon 状态，绝不伪造）
public enum OmniPrivilegedHelperStatus: String, Sendable, Equatable, Codable {
    case notRegistered
    case requiresApproval
    case enabled
    case notFound
    case unsupported

    public var isReadyForXPC: Bool {
        self == .enabled
    }
}

/// 拔电切换电池时的合盖防休眠安全策略（防止笔记本在背包里盒盖过热或彻底耗光电量）
public enum OmniClamshellSafetyPolicy: Sendable {
    public static func shouldAutoDisableClamshell(
        wasPluggedIn: Bool,
        isPluggedIn: Bool,
        isDisableSleepActive: Bool
    ) -> Bool {
        wasPluggedIn && !isPluggedIn && isDisableSleepActive
    }
}

/// 可选特权 LaunchDaemon（`com.torus.powerhelper`）管理器
@MainActor
public final class OmniPrivilegedHelperManager: ObservableObject {
    public static let shared = OmniPrivilegedHelperManager()

    @Published public private(set) var status: OmniPrivilegedHelperStatus = .notRegistered
    @Published public private(set) var livePowerModes: OmniPowerModeStatus = OmniPowerModeStatus()
    @Published public private(set) var liveChargeLimitStatus: OmniHardwareChargeLimitStatus = OmniHardwareChargeLimitStatus()
    @Published public private(set) var lastErrorMessage: String? = nil

    private init() {
        refreshStatus()
    }

    @discardableResult
    public func refreshStatus() -> OmniPrivilegedHelperStatus {
        #if canImport(ServiceManagement) && os(macOS)
        if #available(macOS 13.0, *) {
            // 非 .app 调试可执行体下不强行触发未打包 plist 注册
            guard Bundle.main.bundleURL.pathExtension == "app" else {
                status = .unsupported
                return status
            }
            let plistURL = Bundle.main.bundleURL
                .appendingPathComponent("Contents/Library/LaunchDaemons/\(OmniPowerHelperConstants.daemonPlistName)")
            guard FileManager.default.fileExists(atPath: plistURL.path) else {
                status = .notFound
                return status
            }
            let raw = SMAppService.daemon(plistName: OmniPowerHelperConstants.daemonPlistName).status
            switch raw {
            case .notRegistered: status = .notRegistered
            case .requiresApproval: status = .requiresApproval
            case .enabled: status = .enabled
            case .notFound: status = .notFound
            @unknown default: status = .unsupported
            }
            return status
        }
        #endif
        status = .unsupported
        return status
    }

    @discardableResult
    public func registerDaemon() -> OmniPrivilegedHelperStatus {
        lastErrorMessage = nil
        #if canImport(ServiceManagement) && os(macOS)
        if #available(macOS 13.0, *) {
            guard Bundle.main.bundleURL.pathExtension == "app" else {
                status = .unsupported
                return status
            }
            let service = SMAppService.daemon(plistName: OmniPowerHelperConstants.daemonPlistName)
            do {
                try service.register()
            } catch {
                lastErrorMessage = error.localizedDescription
            }
            return refreshStatus()
        }
        #endif
        status = .unsupported
        return status
    }

    @discardableResult
    public func unregisterDaemon() async -> OmniPrivilegedHelperStatus {
        lastErrorMessage = nil
        #if canImport(ServiceManagement) && os(macOS)
        if #available(macOS 13.0, *) {
            guard Bundle.main.bundleURL.pathExtension == "app" else {
                status = .unsupported
                return status
            }
            let service = SMAppService.daemon(plistName: OmniPowerHelperConstants.daemonPlistName)
            do {
                try await service.unregister()
            } catch {
                lastErrorMessage = error.localizedDescription
            }
            return refreshStatus()
        }
        #endif
        status = .unsupported
        return status
    }

    public func openLoginItemsSettings() {
        #if canImport(ServiceManagement) && os(macOS)
        if #available(macOS 13.0, *) {
            SMAppService.openSystemSettingsLoginItems()
            return
        }
        #endif
        #if canImport(AppKit) && os(macOS)
        if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }

    public func refreshPowerModesViaXPC() async -> OmniPowerModeStatus {
        let localParsed = await Task.detached(priority: .utility) {
            Self.readLocalPMSetStatus()
        }.value
        guard refreshStatus() == .enabled else {
            let localLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            let snap = OmniPowerModeStatus(
                lowPowerMode: localParsed?.lowPowerMode ?? localLowPower,
                highPowerMode: localParsed?.highPowerMode ?? false,
                disableSleep: localParsed?.disableSleep ?? false,
                supported: false,
                highPowerModeSupported: localParsed?.highPowerModeSupported ?? false
            )
            livePowerModes = snap
            return snap
        }
        let result = await Task.detached(priority: .utility) { () -> OmniPowerModeStatus in
            await withCheckedContinuation { cont in
                let conn = Self.makeConnection()
                let gate = OnceContinuation(continuation: cont, conn: conn)
                conn.invalidationHandler = { gate.finish(OmniPowerModeStatus()) }
                conn.interruptionHandler = { gate.finish(OmniPowerModeStatus()) }
                conn.resume()
                guard let proxy = conn.remoteObjectProxyWithErrorHandler({ _ in
                    gate.finish(OmniPowerModeStatus())
                }) as? OmniPowerHelperXPCProtocol else {
                    gate.finish(OmniPowerModeStatus())
                    return
                }
                proxy.queryPowerModes { low, high, disableSleep, ok in
                    gate.finish(
                        OmniPowerModeStatus(
                            lowPowerMode: low,
                            highPowerMode: high,
                            disableSleep: disableSleep,
                            supported: ok,
                            highPowerModeSupported: localParsed?.highPowerModeSupported ?? high
                        )
                    )
                }
            }
        }.value
        livePowerModes = result
        return result
    }

    nonisolated private static func readLocalPMSetStatus() -> OmniPowerModeStatus? {
        guard let data = OmniBoundedProcessRunner.run(
            executablePath: "/usr/bin/pmset",
            arguments: ["-g"],
            timeout: OmniPowerHelperConstants.pmsetTimeoutSeconds
        ),
        let output = String(data: data, encoding: .utf8) else {
            return nil
        }
        return OmniPowerHelperPMSetParser.parse(pmsetOutput: output)
    }

    public func setLowPowerMode(_ enabled: Bool) async -> Bool {
        await performToggle { proxy, cb in
            proxy.setLowPowerMode(enabled, withReply: cb)
        }
    }

    public func setHighPowerMode(_ enabled: Bool) async -> Bool {
        await performToggle { proxy, cb in
            proxy.setHighPowerMode(enabled, withReply: cb)
        }
    }

    public func setDisableSleep(_ disabled: Bool) async -> Bool {
        await performToggle { proxy, cb in
            proxy.setDisableSleep(disabled, withReply: cb)
        }
    }

    public func refreshChargeLimitStatusViaXPC() async -> OmniHardwareChargeLimitStatus {
        guard refreshStatus() == .enabled else {
            let local = await Task.detached(priority: .utility) {
                Self.readLocalChargeLimitStatus()
            }.value
            liveChargeLimitStatus = local
            return local
        }
        let result = await Task.detached(priority: .utility) { () -> OmniHardwareChargeLimitStatus in
            await withCheckedContinuation { cont in
                let conn = Self.makeConnection()
                let gate = OnceContinuation(continuation: cont, conn: conn)
                conn.invalidationHandler = { gate.finish(Self.readLocalChargeLimitStatus()) }
                conn.interruptionHandler = { gate.finish(Self.readLocalChargeLimitStatus()) }
                conn.resume()
                guard let proxy = conn.remoteObjectProxyWithErrorHandler({ _ in
                    gate.finish(Self.readLocalChargeLimitStatus())
                }) as? OmniPowerHelperXPCProtocol else {
                    gate.finish(Self.readLocalChargeLimitStatus())
                    return
                }
                proxy.queryChargeLimitStatus { supported, inhibited, limitPct, key in
                    gate.finish(OmniHardwareChargeLimitStatus(
                        supported: supported,
                        chargingInhibited: inhibited,
                        hardwareLimitPercent: limitPct >= 0 ? limitPct : nil,
                        backendKey: key
                    ))
                }
            }
        }.value
        liveChargeLimitStatus = result
        return result
    }

    public func setChargeLimitControl(inhibitCharging: Bool, targetPercent: Int) async -> (succeeded: Bool, backendKey: String?, errorMessage: String?) {
        guard refreshStatus() == .enabled else {
            let msg = "Power helper daemon is not enabled"
            lastErrorMessage = msg
            return (false, nil, msg)
        }
        let outcome = await Task.detached(priority: .userInitiated) { () -> (Bool, String?, String?) in
            await withCheckedContinuation { cont in
                let conn = Self.makeConnection()
                let gate = OnceContinuation(continuation: cont, conn: conn)
                conn.invalidationHandler = { gate.finish((false, nil, "XPC connection invalidated")) }
                conn.interruptionHandler = { gate.finish((false, nil, "XPC connection interrupted")) }
                conn.resume()
                guard let proxy = conn.remoteObjectProxyWithErrorHandler({ err in
                    gate.finish((false, nil, err.localizedDescription))
                }) as? OmniPowerHelperXPCProtocol else {
                    gate.finish((false, nil, "Invalid XPC interface"))
                    return
                }
                proxy.setChargeLimitControl(inhibitCharging, targetPercent: targetPercent) { ok, key, errMsg in
                    gate.finish((ok, key, errMsg))
                }
            }
        }.value
        lastErrorMessage = outcome.2
        _ = await refreshChargeLimitStatusViaXPC()
        return outcome
    }

    nonisolated private static func readLocalChargeLimitStatus() -> OmniHardwareChargeLimitStatus {
        var raw = omni_smc_read_charge_limit()
        let keyStr: String? = withUnsafePointer(to: &raw.backend_key) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: 8) { cPtr in
                let s = String(cString: cPtr).trimmingCharacters(in: .whitespacesAndNewlines)
                return s.isEmpty ? nil : s
            }
        }
        return OmniHardwareChargeLimitStatus(
            supported: raw.supported,
            chargingInhibited: raw.charging_inhibited,
            hardwareLimitPercent: raw.hardware_limit_percent >= 0 ? Int(raw.hardware_limit_percent) : nil,
            backendKey: keyStr
        )
    }

    private func performToggle(
        _ invoke: @escaping @Sendable (OmniPowerHelperXPCProtocol, @escaping @Sendable (Bool, String?) -> Void) -> Void
    ) async -> Bool {
        guard refreshStatus() == .enabled else { return false }
        let outcome = await Task.detached(priority: .userInitiated) { () -> (Bool, String?) in
            await withCheckedContinuation { cont in
                let conn = Self.makeConnection()
                let gate = OnceContinuation(continuation: cont, conn: conn)
                conn.invalidationHandler = { gate.finish((false, "XPC connection invalidated")) }
                conn.interruptionHandler = { gate.finish((false, "XPC connection interrupted")) }
                conn.resume()
                guard let proxy = conn.remoteObjectProxyWithErrorHandler({ err in
                    gate.finish((false, err.localizedDescription))
                }) as? OmniPowerHelperXPCProtocol else {
                    gate.finish((false, "Invalid XPC interface"))
                    return
                }
                invoke(proxy) { succeeded, errMsg in
                    gate.finish((succeeded, errMsg))
                }
            }
        }.value
        lastErrorMessage = outcome.1
        _ = await refreshPowerModesViaXPC()
        return outcome.0
    }

    nonisolated private static func makeConnection() -> NSXPCConnection {
        let conn = NSXPCConnection(machServiceName: OmniPowerHelperConstants.machServiceName, options: .privileged)
        conn.remoteObjectInterface = NSXPCInterface(with: OmniPowerHelperXPCProtocol.self)
        return conn
    }
}

private final class OnceContinuation<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Never>?
    private let conn: NSXPCConnection

    init(continuation: CheckedContinuation<T, Never>, conn: NSXPCConnection) {
        self.continuation = continuation
        self.conn = conn
    }

    func finish(_ value: T) {
        lock.lock()
        let cont = continuation
        continuation = nil
        lock.unlock()
        guard let cont else { return }
        conn.invalidate()
        cont.resume(returning: value)
    }
}
