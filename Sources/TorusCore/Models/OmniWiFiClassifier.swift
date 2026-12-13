import Foundation

// MARK: - Wi-Fi 连接状态分类（OmniWiFiClassifier 状态机）
// 分类优先级链（按系统真实硬件与网络路径信号严格判定）：
// powerOff > 服务未激活 > 互联网共享 > IBSS 临时网络 > path 判定 > connected。
//
// 纯函数契约 + 穷举单测；硬件输入已全部接入，由 OmniSystemHardwareBridge 提供：
// - powerOn / serviceActive / mode：CoreWLAN 真实字段；
// - pathSatisfied / pathUsesWiFi / pathExpensive：OmniWiFiPathMonitor 缓存的
//   NWPathMonitor 路径快照（OmniWiFiPathSnapshot）；
// - sharingActive：SCDynamicStore 的 com.apple.nat → NAT.Enabled。
// 输入缺失时一律保持 nil/false，绝不拿「ssid 是否为 nil」去近似 serviceActive
// —— 未授权定位时 ssid 恒为 nil，那样会把已连接误判为未关联。
//
// 注意 `.hotspot` 是「path satisfied + 走 Wi-Fi + path 被标记为 expensive」的
// **启发式判定**，不是设备身份分类；macOS 不使用 Apple 私有 API 时无法确知
// 当前网络是不是某台 iPhone 的个人热点，因此 UI 不应把它表述成硬能力。

public enum OmniWiFiLinkState: String, Sendable, Equatable, Hashable, Codable {
    case connected
    case notAssociated
    case off
    case noInternet
    case hotspot
    case temporary
    case shared
    case unavailable

    /// 是否已与某个网络建立关联（决定链路测量值是否有意义）。
    public var isNetworkAssociated: Bool {
        switch self {
        case .connected, .noInternet, .hotspot, .temporary, .shared: return true
        case .notAssociated, .off, .unavailable: return false
        }
    }
}

public enum OmniWiFiInterfaceMode: String, Sendable, Equatable, Hashable, Codable {
    case station
    case ibss
    case hostAP
    case unknown
}

/// 来自 NWPathMonitor 的最新网络路径快照（`OmniWiFiPathSnapshot`）。
/// `satisfied == nil` 表示「尚未收到任何路径回调」，此时分类器不得臆测网络可达性，
/// 按连接分类优先级回退到 `.connected`。
public struct OmniWiFiPathSnapshot: Sendable, Equatable, Hashable {
    public var satisfied: Bool?
    public var usesWiFi: Bool
    public var expensive: Bool

    public init(satisfied: Bool? = nil, usesWiFi: Bool = false, expensive: Bool = false) {
        self.satisfied = satisfied
        self.usesWiFi = usesWiFi
        self.expensive = expensive
    }

    public static let unavailable = OmniWiFiPathSnapshot()
}

public struct OmniWiFiClassificationInput: Sendable, Equatable, Hashable {
    public var powerOn: Bool
    public var serviceActive: Bool
    public var mode: OmniWiFiInterfaceMode
    public var pathSatisfied: Bool?
    public var pathUsesWiFi: Bool
    public var pathExpensive: Bool
    public var sharingActive: Bool

    public init(
        powerOn: Bool,
        serviceActive: Bool,
        mode: OmniWiFiInterfaceMode = .station,
        pathSatisfied: Bool? = nil,
        pathUsesWiFi: Bool = false,
        pathExpensive: Bool = false,
        sharingActive: Bool = false
    ) {
        self.powerOn = powerOn
        self.serviceActive = serviceActive
        self.mode = mode
        self.pathSatisfied = pathSatisfied
        self.pathUsesWiFi = pathUsesWiFi
        self.pathExpensive = pathExpensive
        self.sharingActive = sharingActive
    }
}

public enum OmniWiFiClassifier {
    public static func classify(_ input: OmniWiFiClassificationInput) -> OmniWiFiLinkState {
        if !input.powerOn { return .off }
        if !input.serviceActive { return .notAssociated }
        if input.sharingActive { return .shared }
        if input.mode == .ibss { return .temporary }

        if let pathSatisfied = input.pathSatisfied {
            if pathSatisfied && input.pathUsesWiFi && input.pathExpensive { return .hotspot }
            if !pathSatisfied { return .noInternet }
        }
        return .connected
    }
}
