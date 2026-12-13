import Foundation
#if canImport(CoreLocation)
import CoreLocation
#endif

/// macOS 14 (Sonoma) 起，Apple 把 CoreWLAN 的「附近网络列表」与「当前 SSID」纳入定位服务授权保护：
/// 未获授权时系统不会报错，而是把 `scanForNetworks` 返回的每个 `CWNetwork.ssid/bssid` 脱敏为 nil。
/// 该类集中处理授权状态查询与申请，避免 UI 层直接依赖 CoreLocation。
public enum OmniWiFiLocationAuthorization: String, Sendable, Equatable, Hashable, Codable {
    case notDetermined
    case restricted
    case denied
    case authorizedWhenInUse
    case authorizedAlways
    case unknown

    /// CoreWLAN 只有在 when-in-use / always 授权下才返回未脱敏的 SSID。
    public var isUsableForWiFiScan: Bool {
        self == .authorizedWhenInUse || self == .authorizedAlways
    }
}

/// 用户点击「授予定位权限」时应当执行的动作。
/// 定位权限状态管理与系统设置引导恢复策略：
/// 系统弹窗是否真的出现过，Core Location 不会告诉我们。若第一次请求后状态仍为
/// notDetermined，再次点击必须改为打开系统设置，而不是无休止重复请求。
public enum OmniWiFiLocationRequestAction: String, Sendable, Equatable {
    case requested
    case openSettings
    case notNeeded
}

public enum OmniWiFiLocationRequestResolver {
    public static func resolve(
        authorization: OmniWiFiLocationAuthorization,
        hasRequested: Bool
    ) -> OmniWiFiLocationRequestAction {
        switch authorization {
        case .authorizedWhenInUse, .authorizedAlways:
            return .notNeeded
        case .denied, .restricted, .unknown:
            return .openSettings
        case .notDetermined:
            return hasRequested ? .openSettings : .requested
        }
    }
}

@MainActor
public final class OmniWiFiLocationAuthorizer: NSObject {
    #if canImport(CoreLocation)
    private let manager = CLLocationManager()
    #endif

    /// 本进程内是否已经发起过系统授权请求。Core Location 不报告弹窗是否显示过，
    /// 因此必须自己记账，避免用户反复点击却永远等不到弹窗。
    private var hasRequestedAuthorization = false

    /// 以 Core Location delegate 最近一次上报的状态为准。
    /// 直接读取 `CLLocationManager.authorizationStatus` 以快速判定可用状态，
    /// 会同步等待 locationd，locationd 卡住时会冻结整个 main actor。
    /// 在首次 delegate 回调前如实视为 `.notDetermined`，不额外阻塞主线程。
    private var lastReportedAuthorization: OmniWiFiLocationAuthorization = .notDetermined

    /// 本进程内是否已经收到至少一次 Core Location delegate 授权状态回调。
    public private(set) var hasReceivedInitialAuthorization = false

    /// 授权状态发生变化（含用户首次在系统弹窗中作出选择）时回调，便于自动重新扫描。
    public var onAuthorizationChanged: (@MainActor (OmniWiFiLocationAuthorization) -> Void)?

    public override init() {
        super.init()
        #if canImport(CoreLocation)
        manager.delegate = self
        #endif
    }

    /// 系统级「定位服务」总开关是否打开。
    public var locationServicesEnabled: Bool {
        #if canImport(CoreLocation)
        CLLocationManager.locationServicesEnabled()
        #else
        false
        #endif
    }

    /// UI 与状态判定一律读缓存值，绝不在这里触发同步 IPC。
    public var authorization: OmniWiFiLocationAuthorization {
        lastReportedAuthorization
    }

    /// 处理用户一次显式的「授予权限」点击，返回 UI 应执行的动作。
    /// 首次请求弹系统对话框；已被拒绝/受限、或已请求过但仍未决定时，改为引导打开系统设置。
    /// 隐私克制：应用启动期绝不主动弹窗，仅在用户于引导页或设置页显式点击授权时申请。
    @discardableResult
    public func requestAccess() -> OmniWiFiLocationRequestAction {
        let action = OmniWiFiLocationRequestResolver.resolve(
            authorization: authorization,
            hasRequested: hasRequestedAuthorization
        )
        guard action == .requested else { return action }
        hasRequestedAuthorization = true
        #if canImport(CoreLocation)
        manager.requestWhenInUseAuthorization()
        #endif
        return action
    }
}

#if canImport(CoreLocation)
extension OmniWiFiLocationAuthorizer: CLLocationManagerDelegate {
    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        // 这次读取发生在 Core Location 已持有 locationd 报告的回调里，
        // 不会像在 UI 路径上直读那样同步等待；读完立刻切回 main actor 更新缓存。
        let rawStatus = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self else { return }
            let mapped = OmniWiFiLocationAuthorizer.map(rawStatus)
            self.hasReceivedInitialAuthorization = true
            self.lastReportedAuthorization = mapped
            self.onAuthorizationChanged?(mapped)
        }
    }
}

private extension OmniWiFiLocationAuthorizer {
    static func map(_ status: CLAuthorizationStatus) -> OmniWiFiLocationAuthorization {
        switch status {
        case .notDetermined: return .notDetermined
        case .restricted: return .restricted
        case .denied: return .denied
        case .authorizedWhenInUse: return .authorizedWhenInUse
        case .authorizedAlways: return .authorizedAlways
        @unknown default: return .unknown
        }
    }
}
#endif
