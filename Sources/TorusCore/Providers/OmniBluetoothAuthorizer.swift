import Foundation
#if canImport(CoreBluetooth)
import CoreBluetooth
#endif

/// macOS 蓝牙 TCC 隐私权限状态（严格对齐 CoreBluetooth `CBManager.authorization` 真实返回值）。
///
/// 关键事实：
/// 1. 静态读取 `CBManager.authorization` **不会触发系统弹窗**，可在启动或任意时刻安全查询；
/// 2. 只有实例化 `CBCentralManager` 时，若当前状态为 `.notDetermined`，macOS 才会弹出
///    「“Torus”想要使用蓝牙：不允许 / 好」系统授权弹窗；
/// 3. 若用户点击「不允许」，`CBManager.authorization` 会立即变为 `.denied`，绝不可用本地布尔变量伪造「已授权」。
public enum OmniBluetoothAuthorization: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case notDetermined
    case allowedAlways
    case denied
    case restricted

    /// 仅当系统真实授予 `.allowedAlways` 时才视为已获蓝牙权限。
    public var isGranted: Bool {
        self == .allowedAlways
    }
}

/// 用户点击「授予蓝牙权限」按钮时应执行的动作。
public enum OmniBluetoothRequestAction: String, Sendable, Equatable {
    case requested
    case openSettings
    case notNeeded
}

public enum OmniBluetoothRequestResolver {
    public static func resolve(
        authorization: OmniBluetoothAuthorization,
        hasRequested: Bool
    ) -> OmniBluetoothRequestAction {
        switch authorization {
        case .allowedAlways:
            return .notNeeded
        case .denied, .restricted:
            return .openSettings
        case .notDetermined:
            return hasRequested ? .openSettings : .requested
        }
    }
}

/// 真实蓝牙 TCC 权限协调器（封装 CBCentralManager 授权状态读取与触发）。
@MainActor
public final class OmniBluetoothAuthorizer: NSObject {
    #if canImport(CoreBluetooth)
    private var centralManager: CBCentralManager?
    #endif

    private var hasRequestedAuthorization = false
    private var lastReportedAuthorization: OmniBluetoothAuthorization

    /// 授权状态变化回调（包含用户在系统弹窗点「好」或「不允许」，以及从系统设置切回应用后的状态刷新）。
    public var onAuthorizationChanged: (@MainActor (OmniBluetoothAuthorization) -> Void)?

    public override init() {
        self.lastReportedAuthorization = Self.readSystemAuthorization()
        super.init()
    }

    /// 当前真实蓝牙 TCC 授权状态。
    public var authorization: OmniBluetoothAuthorization {
        lastReportedAuthorization
    }

    /// 静默从系统同步最新 `CBManager.authorization`（不实例化 `CBCentralManager`，绝不触发系统弹窗）。
    /// 适用于应用启动、以及用户在「系统设置 → 隐私与安全性 → 蓝牙」修改开关后切回应用时重检。
    @discardableResult
    public func refreshFromSystem() -> OmniBluetoothAuthorization {
        let latest = Self.readSystemAuthorization()
        let changed = (latest != lastReportedAuthorization)
        lastReportedAuthorization = latest
        if changed {
            onAuthorizationChanged?(latest)
        }
        return latest
    }

    /// 处理用户显式点击「前往授权」：
    /// - `.notDetermined` 且首次请求：实例化 `CBCentralManager` 触发 macOS 系统蓝牙权限弹窗；
    /// - `.denied` / `.restricted` 或已请求过仍未决定：返回 `.openSettings`，引导打开系统隐私蓝牙设置；
    /// - `.allowedAlways`：返回 `.notNeeded`。
    @discardableResult
    public func requestAccess() -> OmniBluetoothRequestAction {
        _ = refreshFromSystem()
        let action = OmniBluetoothRequestResolver.resolve(
            authorization: lastReportedAuthorization,
            hasRequested: hasRequestedAuthorization
        )
        guard action == .requested else { return action }
        hasRequestedAuthorization = true
        #if canImport(CoreBluetooth)
        if centralManager == nil {
            centralManager = CBCentralManager(
                delegate: self,
                queue: nil,
                options: [CBCentralManagerOptionShowPowerAlertKey: false]
            )
        }
        #endif
        return action
    }

    public static func readSystemAuthorization() -> OmniBluetoothAuthorization {
        #if canImport(CoreBluetooth)
        switch CBManager.authorization {
        case .notDetermined:
            return .notDetermined
        case .allowedAlways:
            return .allowedAlways
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        @unknown default:
            return .restricted
        }
        #else
        return .notDetermined
        #endif
    }
}

#if canImport(CoreBluetooth)
extension OmniBluetoothAuthorizer: CBCentralManagerDelegate {
    nonisolated public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let latest = Self.readSystemAuthorization()
            let changed = (latest != self.lastReportedAuthorization)
            self.lastReportedAuthorization = latest
            if changed {
                self.onAuthorizationChanged?(latest)
            } else {
                // 即使状态未变也通知一次，确保首次弹窗回调后 UI 与窗口层级能够同步响应
                self.onAuthorizationChanged?(latest)
            }
        }
    }
}
#endif
