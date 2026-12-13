import Foundation

// MARK: - Wi-Fi 网络列表分区
// OmniWiFiNetworkPartitioner 将可用网络分为 personalHotspotRows / knownRows / otherRows 三段，
// 而不是一个扁平列表。这里用纯函数建模，便于穷举测试，且不与 CoreWLAN / 系统状态耦合。

public struct OmniWiFiNetworkSections: Sendable, Equatable, Hashable {
    public var personalHotspot: [OmniWiFiNetworkItem]
    public var known: [OmniWiFiNetworkItem]
    public var other: [OmniWiFiNetworkItem]

    public init(
        personalHotspot: [OmniWiFiNetworkItem] = [],
        known: [OmniWiFiNetworkItem] = [],
        other: [OmniWiFiNetworkItem] = []
    ) {
        self.personalHotspot = personalHotspot
        self.known = known
        self.other = other
    }

    public var isEmpty: Bool {
        personalHotspot.isEmpty && known.isEmpty && other.isEmpty
    }

    public var totalCount: Int {
        personalHotspot.count + known.count + other.count
    }
}

/// 网络行点击行为约定：
/// - 已连接网络提供应用内快捷「断开」动作；
/// - 具备可见 SSID 的附近/已知网络支持在应用内直接点击连接切换（必要时原地弹出密码输入框）；
/// - 仅尚未授权或未广播名称的隐藏脱敏行保留跳转到系统 Wi-Fi 设置。
public enum OmniWiFiNetworkRowAction: String, Sendable, Equatable {
    case disconnect
    case connect
    case openSettings
}

public enum OmniWiFiNetworkRowPresentation {
    public static func action(for network: OmniWiFiNetworkItem) -> OmniWiFiNetworkRowAction {
        if network.isConnected {
            return .disconnect
        }
        if network.isNameRedacted || network.ssid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .openSettings
        }
        return .connect
    }

    /// 行尾图标约定：仅当「已连接且整体状态为个人热点」时才显示热点图标。
    public static func showsPersonalHotspotSymbol(
        for network: OmniWiFiNetworkItem,
        linkState: OmniWiFiLinkState
    ) -> Bool {
        linkState == .hotspot && network.isConnected
    }
}

/// 已获得定位权限时的可见网络过滤器：
/// 即使 macOS 已授予定位权限，周边关闭了 SSID 广播的隐藏路由器或 Mesh 回程节点仍会发出
/// `ssid == nil / ""` 的 802.11 信标帧，在 `OmniWiFiScanReducer` 中被标记为 `isNameRedacted = true`。
/// 在已授权列表中直接过滤这类匿名隐藏信标，避免展示无实际识别价值的空白 SSID 占位行；
/// 仅当某隐藏网络恰好是本机当前已关联网络（`isConnected == true`）时才予以保留。
public enum OmniWiFiAuthorizedListFilter {
    public static func visibleNetworks(_ networks: [OmniWiFiNetworkItem]) -> [OmniWiFiNetworkItem] {
        networks.filter { !$0.isNameRedacted || $0.isConnected }
    }
}

public enum OmniWiFiNetworkPartitioner {
    /// 将扫描结果与已知网络结合并分组为个人热点 / 已知网络 / 其他网络三段：
    /// - 个人热点段 = `linkState == .hotspot && isConnected`（**不是** `net.ibss`）；
    /// - 已知网络段 = `isKnown || isConnected`；
    /// - 其余归入其他网络段。
    ///
    /// 数据展示策略：即使尚未授予定位权限，数据层仍如实保留脱敏行及其真实
    /// RSSI / 频段 / 信道（是否在未授权时展示由 UI 层决定）。因此 `isKnown` 由系统
    /// 「首选网络」名称派生时，必须排除脱敏行 —— 绝不能按信号强度把无名称的行猜成某个已知网络。
    public static func partition(
        networks: [OmniWiFiNetworkItem],
        knownSSIDs: Set<String>,
        linkState: OmniWiFiLinkState = .connected
    ) -> OmniWiFiNetworkSections {
        let hotspot = networks.filter { linkState == .hotspot && $0.isConnected }
        let hotspotIDs = Set(hotspot.map(\.id))
        let remaining = networks.filter { !hotspotIDs.contains($0.id) }

        var known: [OmniWiFiNetworkItem] = []
        var other: [OmniWiFiNetworkItem] = []
        for net in remaining {
            let isKnown = !net.isNameRedacted
                && (net.isKnown || knownSSIDs.contains(net.ssid))
            if isKnown || net.isConnected {
                known.append(net)
            } else {
                other.append(net)
            }
        }

        return OmniWiFiNetworkSections(
            personalHotspot: ordered(hotspot),
            known: ordered(known),
            other: ordered(other)
        )
    }

    /// 已连接网络恒定置顶，其余按真实 RSSI 降序（脱敏行同样按真实信号强度排）。
    private static func ordered(_ rows: [OmniWiFiNetworkItem]) -> [OmniWiFiNetworkItem] {
        rows.sorted { lhs, rhs in
            if lhs.isConnected != rhs.isConnected { return lhs.isConnected }
            return lhs.rssi > rhs.rssi
        }
    }
}

/// 解析 `/usr/sbin/networksetup -listpreferredwirelessnetworks <iface>` 输出。
/// 首行是形如 "Preferred networks on en1:" 的标题，其后每行一个 SSID，以 Tab 缩进。
/// 该命令读取系统配置，**不受定位权限限制**，因此无权限时仍可识别已知网络。
public enum OmniWiFiPreferredNetworkParser {
    public static func parse(_ output: String) -> Set<String> {
        let lines = output.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard !lines.isEmpty else { return [] }
        return Set(lines.dropFirst().compactMap { rawLine -> String? in
            var line = String(rawLine)
            if line.hasSuffix("\r") { line.removeLast() }
            while line.first == "\t" { line.removeFirst() }
            return line.isEmpty ? nil : line
        })
    }
}
