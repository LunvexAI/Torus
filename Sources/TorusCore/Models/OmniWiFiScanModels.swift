import Foundation

// MARK: - Wi-Fi 扫描状态模型
// 设计动机：macOS 14+ 未授予定位权限时，CoreWLAN 扫描不会报错，而是把 SSID/BSSID 全部脱敏为 nil。
// 旧实现用 `try?` 吞掉错误 + `guard let ssid` 丢弃所有脱敏条目，导致 UI 永远显示「附近网络 (0)」，
// 且用户完全不知道原因。这里把「扫描事实」与「状态判定」都显式建模，并做到可单元测试。

public enum OmniWiFiScanStatus: String, Sendable, Equatable, Codable {
    case idle                 // 尚未执行扫描
    case scanning             // 扫描进行中
    case success              // 扫描成功且有可展示的网络名称
    case empty                // 已授权且扫描完成，但附近确实没有网络
    case locationRequired     // 未授权：macOS 隐藏了网络名称
    case locationDenied       // 用户明确拒绝了定位权限
    case locationDisabled     // 系统「定位服务」总开关关闭
    case powerOff             // Wi-Fi 电源关闭
    case noInterface          // 找不到 Wi-Fi 接口
    case failed               // CoreWLAN 抛出真实错误
}

public struct OmniWiFiScanState: Sendable, Equatable, Hashable, Codable {
    public var status: OmniWiFiScanStatus
    public var isScanning: Bool
    /// 系统实际返回的扫描条目数（包含名称被脱敏的条目）
    public var rawScanCount: Int
    /// 因 SSID 被系统脱敏而无法展示名称的条目数
    public var redactedCount: Int
    public var locationAuthorization: OmniWiFiLocationAuthorization
    public var locationServicesEnabled: Bool
    public var failureMessage: String?

    public init(
        status: OmniWiFiScanStatus = .idle,
        isScanning: Bool = false,
        rawScanCount: Int = 0,
        redactedCount: Int = 0,
        locationAuthorization: OmniWiFiLocationAuthorization = .unknown,
        locationServicesEnabled: Bool = true,
        failureMessage: String? = nil
    ) {
        self.status = status
        self.isScanning = isScanning
        self.rawScanCount = rawScanCount
        self.redactedCount = redactedCount
        self.locationAuthorization = locationAuthorization
        self.locationServicesEnabled = locationServicesEnabled
        self.failureMessage = failureMessage
    }
}

/// CoreWLAN 单条原始扫描结果。`ssid == nil` 表示被系统脱敏，绝不是「没有网络」。
public struct OmniWiFiScannedAccessPoint: Sendable, Equatable, Hashable {
    public var ssid: String?
    public var bssid: String?
    public var rssi: Int
    public var channel: Int?
    public var band: String?
    public var isSecure: Bool
    /// CoreWLAN `CWNetwork.ibss`：仅代表这是电脑到电脑的临时网络，**不是个人热点**。
    public var isIBSS: Bool

    public init(
        ssid: String?,
        bssid: String? = nil,
        rssi: Int,
        channel: Int? = nil,
        band: String? = nil,
        isSecure: Bool = true,
        isIBSS: Bool = false
    ) {
        self.ssid = ssid
        self.bssid = bssid
        self.rssi = rssi
        self.channel = channel
        self.band = band
        self.isSecure = isSecure
        self.isIBSS = isIBSS
    }
}

public struct OmniWiFiScanOutcome: Sendable, Equatable {
    public var networks: [OmniWiFiNetworkItem]
    public var rawScanCount: Int
    public var redactedCount: Int
}

/// 纯函数归约器：把原始扫描结果如实转成列表数据（不改任何测量值、绝不伪造 SSID）。
///
/// 数据不变量（核心设计契约：
/// "Link measurements do not require a network name."）：macOS 只把 SSID/BSSID
/// 纳入定位权限保护，RSSI / 频段 / 信道 / 加密方式仍然真实可用；因此归约器照旧
/// 产出这些脱敏条目，保留真实测量值，绝不整条丢弃、也绝不伪造名称。
///
/// 展示分工：是否在未授权时渲染这些脱敏行由 UI 层决定；当前版本在授权引导完成前
/// 不渲染脱敏行，改为引导用户把权限都授权完成后再正常展示完整网络列表。
/// 归约器与既有穷举单测均不依赖 UI 如何呈现，照旧产出同一份数据。
///
/// 工程护栏：脱敏行的 `ssid` 保持空串，`isNameRedacted = true`；所有数值字段
/// 原样透传，不做任何回填。占位文案与是否展示均由 UI 层决定。
public enum OmniWiFiScanReducer {
    public static func reduce(
        connected: OmniWiFiNetworkItem?,
        scanned: [OmniWiFiScannedAccessPoint]
    ) -> OmniWiFiScanOutcome {
        var items: [OmniWiFiNetworkItem] = []
        var seenSSIDs = Set<String>()

        if let connected {
            items.append(connected)
            seenSSIDs.insert(connected.ssid)
        }

        var redacted = 0
        var named: [OmniWiFiNetworkItem] = []
        var unnamed: [OmniWiFiNetworkItem] = []
        for (index, ap) in scanned.enumerated() {
            let name = ap.ssid?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else {
                redacted += 1
                unnamed.append(
                    OmniWiFiNetworkItem(
                        id: "redacted-\(index)-\(ap.rssi)-\(ap.channel ?? 0)",
                        ssid: "",
                        bssid: ap.bssid,
                        rssi: ap.rssi,
                        channel: ap.channel,
                        band: ap.band,
                        isSecure: ap.isSecure,
                        isConnected: false,
                        isKnown: false,
                        isIBSS: ap.isIBSS,
                        isNameRedacted: true
                    )
                )
                continue
            }
            guard !seenSSIDs.contains(name) else { continue }
            seenSSIDs.insert(name)
            named.append(
                OmniWiFiNetworkItem(
                    id: "\(name)-\(ap.bssid ?? "unknown")",
                    ssid: name,
                    bssid: ap.bssid,
                    rssi: ap.rssi,
                    channel: ap.channel,
                    band: ap.band,
                    isSecure: ap.isSecure,
                    isConnected: false,
                    isKnown: false,
                    isIBSS: ap.isIBSS
                )
            )
        }
        named.sort { $0.rssi > $1.rssi }
        unnamed.sort { $0.rssi > $1.rssi }
        // 有名称的网络排在前面，名称被隐藏的行跟在后面，避免占位行淹没正常结果。
        items.append(contentsOf: named)
        items.append(contentsOf: unnamed)
        return OmniWiFiScanOutcome(
            networks: items,
            rawScanCount: scanned.count,
            redactedCount: redacted
        )
    }
}

/// 纯函数状态判定器：把「扫描事实 + 授权事实」映射为唯一 UI 状态，便于穷举测试。
public enum OmniWiFiScanStateResolver {
    public static func resolve(
        performedScan: Bool,
        hasInterface: Bool,
        powerOn: Bool,
        failureMessage: String?,
        rawScanCount: Int,
        visibleCount: Int,
        authorization: OmniWiFiLocationAuthorization,
        locationServicesEnabled: Bool
    ) -> OmniWiFiScanStatus {
        if !hasInterface { return .noInterface }
        if !powerOn { return .powerOff }
        if let failureMessage, !failureMessage.isEmpty { return .failed }
        if !performedScan { return .idle }
        if !locationServicesEnabled { return .locationDisabled }
        if authorization == .denied || authorization == .restricted { return .locationDenied }
        // 未授权时即使扫描返回 0 条，也不能对外宣称「附近没有网络」——
        // 因为系统本就隐藏了名称，必须如实提示需要定位权限。
        if !authorization.isUsableForWiFiScan { return .locationRequired }
        return visibleCount == 0 ? .empty : .success
    }
}

/// 硬件探针返回的结构化结果（替代原先无法承载错误与脱敏统计的 tuple）。
public struct OmniWiFiProbeResult: Sendable, Equatable {
    public var hasInterface: Bool
    public var powerOn: Bool
    /// CoreWLAN 服务是否激活。**不能用 ssid != nil 代替**：未授权定位时 ssid 恒为 nil，
    /// 但服务仍可能已激活（本机实测 serviceActive=true / ssid=nil）。
    public var serviceActive: Bool
    public var linkState: OmniWiFiLinkState
    public var ssid: String?
    public var rssi: Int?
    public var networks: [OmniWiFiNetworkItem]
    public var link: OmniNetworkLinkDetails
    public var performedScan: Bool
    public var rawScanCount: Int
    public var redactedCount: Int
    /// 系统「首选网络」名称集合，用于把列表分为「已知网络 / 其他网络」。
    /// 来自 networksetup，不受定位权限限制；超时或失败为空集合。
    public var knownSSIDs: Set<String>
    public var failureMessage: String?

    public init(
        hasInterface: Bool = false,
        powerOn: Bool = false,
        serviceActive: Bool = false,
        linkState: OmniWiFiLinkState = .unavailable,
        ssid: String? = nil,
        rssi: Int? = nil,
        networks: [OmniWiFiNetworkItem] = [],
        link: OmniNetworkLinkDetails = OmniNetworkLinkDetails(),
        performedScan: Bool = false,
        rawScanCount: Int = 0,
        redactedCount: Int = 0,
        knownSSIDs: Set<String> = [],
        failureMessage: String? = nil
    ) {
        self.hasInterface = hasInterface
        self.powerOn = powerOn
        self.serviceActive = serviceActive
        self.linkState = linkState
        self.ssid = ssid
        self.rssi = rssi
        self.networks = networks
        self.link = link
        self.performedScan = performedScan
        self.rawScanCount = rawScanCount
        self.redactedCount = redactedCount
        self.knownSSIDs = knownSSIDs
        self.failureMessage = failureMessage
    }
}
