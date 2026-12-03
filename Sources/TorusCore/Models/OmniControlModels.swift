import Foundation
#if canImport(AppKit)
import AppKit
#endif

public enum OmniSystemAppearance: String, CaseIterable, Sendable, Equatable {
    case system
    case light
    case dark

    /// 应用独立外观偏好键（避免污染或误用系统级 AppleInterfaceStyle 造成状态卡死）
    public static let storageKey = "com.torus.app.appearanceMode"

    public static func current(defaults: UserDefaults = .standard) -> OmniSystemAppearance {
        if let raw = defaults.string(forKey: storageKey),
           let parsed = OmniSystemAppearance(rawValue: raw) {
            return parsed
        }
        return .system
    }

    @MainActor
    public func apply(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: "AppleInterfaceStyle")
        defaults.removeObject(forKey: "AppleInterfaceStyleSwitchesAutomatically")
        defaults.set(rawValue, forKey: Self.storageKey)
        #if canImport(AppKit)
        if let app = NSApp {
            switch self {
            case .system:
                app.appearance = nil
            case .light:
                app.appearance = NSAppearance(named: .aqua)
            case .dark:
                app.appearance = NSAppearance(named: .darkAqua)
            }
        }
        #endif
    }
}

// MARK: - 1. 状态面板模块排序与可见性 (OmniPopupSection)
public enum OmniPopupSection: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case awake          // Torus 增强：防休眠保活引擎
    case battery        // 电池摘要与详情钻取
    case network        // Wi-Fi / 以太网摘要与详情钻取 + 实时网速波形
    case vpn            // VPN / 系统代理状态
    case bluetooth      // 蓝牙无线电开关、配对设备连接/断开、L/R/Case电量、Apple设备电量
    case volume         // 音频输出音量、设备切换、AirPods降噪切换、外接显示器DDC音量
    case audioInput     // 麦克风音频输入增益、静音与输入设备切换
    case inputSource    // 键盘输入法状态与一键切换
    case systemControls // 外观、专注模式等系统菜单栏控制
    case clipboard      // 最近复制内容，替代独立剪贴板菜单栏工具
    case systemVitals   // CPU / 内存 / GPU / 温度 / 磁盘综合性能监测

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .awake: return "防休眠守护 (Awake)"
        case .battery: return "电池与功耗流向"
        case .network: return "Wi-Fi 与物理网络"
        case .vpn: return "VPN 与系统代理"
        case .bluetooth: return "蓝牙与智能外设"
        case .volume: return "声音输出与外接屏"
        case .audioInput: return "麦克风输入"
        case .inputSource: return "键盘输入法"
        case .systemControls: return "系统控制"
        case .clipboard: return "剪贴板"
        case .systemVitals: return "设备性能与健康"
        }
    }

    public var systemImage: String {
        switch self {
        case .awake: return "cup.and.saucer.fill"
        case .battery: return "battery.100percent"
        case .network: return "wifi"
        case .vpn: return "lock.shield"
        case .bluetooth: return "antenna.radiowaves.left.and.right"
        case .volume: return "speaker.wave.2"
        case .audioInput: return "mic"
        case .inputSource: return "keyboard"
        case .systemControls: return "switch.2"
        case .clipboard: return "doc.on.clipboard"
        case .systemVitals: return "gauge.with.dots.needle.33percent"
        }
    }
}

/// 状态面板二级子页面路由 (OmniPanelRoute)
public enum OmniPanelRoute: String, Sendable, Equatable, Hashable {
    case summary             // 主面板摘要页
    case batteryDetails      // 电池详情页（Ribbon功率流向图、高能耗App Top5、连接器/电池详情字典）
    case wifiDetails         // Wi-Fi详情页（Wi-Fi电源开关、个人热点、已知网络、其他网络、信道/频段/BSSID/速率/DNS展开）
    case ethernetDetails     // 以太网详情页（链路速度、接口名、IPv4/IPv6、路由器、DNS、互联网共享）
    case audioDetails        // 音频与外接显示详情页（输出设备列表、AirPods聆听模式、麦克风输入切换、DDC/Gamma显示控制）
    case inputSourceList     // 键盘输入法切换列表页
    case systemVitalsDetails // 设备性能详情页（CPU、内存压力、GPU、温度风扇、磁盘空间与I/O）
}

// MARK: - 2. 图标外观与三合一状态配置模型
public enum OmniIconPlacement: String, CaseIterable, Sendable, Codable, Hashable {
    case menuBar = "menuBar"
    case dock = "dock"
    case both = "both"

    public var title: String {
        switch self {
        case .menuBar: return "仅菜单栏"
        case .dock: return "仅程序坞 (Dock)"
        case .both: return "菜单栏与程序坞"
        }
    }
}

public enum OmniRingStrokeStyle: String, CaseIterable, Sendable, Codable, Hashable {
    case light = "light"
    case regular = "regular"
    case bold = "bold"

    public var title: String {
        switch self {
        case .light: return "细环 (Light)"
        case .regular: return "标准 (Regular)"
        case .bold: return "粗环 (Bold)"
        }
    }

    public var lineWidth: Double {
        switch self {
        case .light: return 1.15
        case .regular: return 1.5
        case .bold: return 1.95
        }
    }

    public var strokeScale: Double {
        switch self {
        case .light: return 0.78
        case .regular: return 1.0
        case .bold: return 1.28
        }
    }
}

public enum OmniDockBackgroundStyle: String, CaseIterable, Sendable, Codable, Hashable {
    case system = "system"
    case dark = "dark"
    case light = "light"
    case clear = "clear"

    public var title: String {
        switch self {
        case .system: return "跟随系统"
        case .dark: return "深色背景"
        case .light: return "浅色背景"
        case .clear: return "透明玻璃"
        }
    }

    /// 把「用户选的程序坞背景」解析成实际绘制参数。
    /// 抽成纯值语义便于穷举单测（4 case × 系统深/浅 = 8 组合），也让渲染器
    /// 不再绕过这个字段直接读系统外观 —— 这正是「切换程序坞背景没反应」的根因。
    /// - Parameter systemIsDark: 系统当前是否深色外观；`.system` 与 `.clear` 需要它。
    public func backdrop(systemIsDark: Bool) -> OmniDockBackdrop {
        switch self {
        case .system:
            return OmniDockBackdrop(usesDarkBase: systemIsDark, isTransparent: false)
        case .dark:
            return OmniDockBackdrop(usesDarkBase: true, isTransparent: false)
        case .light:
            return OmniDockBackdrop(usesDarkBase: false, isTransparent: false)
        case .clear:
            // 透明玻璃：不填实底色，但前景/描边仍需按系统外观取对比色。
            return OmniDockBackdrop(usesDarkBase: systemIsDark, isTransparent: true)
        }
    }
}

/// `renderDockIcon` 的底座绘制参数：纯值、可穷举、不依赖 AppKit。
public struct OmniDockBackdrop: Sendable, Equatable, Hashable {
    /// 底座是否用深色（同时决定前景用白还是深墨）。
    public let usesDarkBase: Bool
    /// true = 不填实底色，只画一圈细描边（透明玻璃）。
    public let isTransparent: Bool

    public init(usesDarkBase: Bool, isTransparent: Bool) {
        self.usesDarkBase = usesDarkBase
        self.isTransparent = isTransparent
    }
}

public enum OmniVolumeIndicatorStyle: String, CaseIterable, Sendable, Codable, Hashable {
    case dots = "dots"  // 经典四段圆点 (Four Dots)
    case arc = "arc"    // 连续弧/标尺 (Continuous Arc)

    public var title: String {
        switch self {
        case .dots: return "四段圆点 (4 Dots)"
        case .arc: return "连续弧线 (Continuous Arc)"
        }
    }
}

// MARK: - 3. 音频输出/输入设备、AirPods 聆听模式模型
public struct OmniAudioOutputDevice: Sendable, Equatable, Hashable, Identifiable, Codable {
    public var id: UInt32                       // AudioDeviceID
    public var uid: String
    public var name: String
    public var isCurrent: Bool
    public var volume: Double
    public var isBluetooth: Bool
    public var isDisplayOutput: Bool
    public var bluetoothAddress: String?
    public var currentListeningMode: OmniPeripheralInfo.ListeningMode?
    public var supportedListeningModes: [OmniPeripheralInfo.ListeningMode]

    public init(
        id: UInt32,
        uid: String,
        name: String,
        isCurrent: Bool,
        volume: Double = 0.5,
        isBluetooth: Bool = false,
        isDisplayOutput: Bool = false,
        bluetoothAddress: String? = nil,
        currentListeningMode: OmniPeripheralInfo.ListeningMode? = nil,
        supportedListeningModes: [OmniPeripheralInfo.ListeningMode] = []
    ) {
        self.id = id
        self.uid = uid
        self.name = name
        self.isCurrent = isCurrent
        self.volume = max(0.0, min(1.0, volume))
        self.isBluetooth = isBluetooth
        self.isDisplayOutput = isDisplayOutput
        self.bluetoothAddress = bluetoothAddress
        self.currentListeningMode = currentListeningMode
        self.supportedListeningModes = supportedListeningModes
    }
}

public struct OmniAudioInputDevice: Sendable, Equatable, Hashable, Identifiable, Codable {
    public var id: UInt32                       // AudioDeviceID
    public var uid: String
    public var name: String
    public var isCurrent: Bool

    public init(id: UInt32, uid: String, name: String, isCurrent: Bool) {
        self.id = id
        self.uid = uid
        self.name = name
        self.isCurrent = isCurrent
    }
}

// MARK: - 4. Wi-Fi 扫描网络列表与深度链路详情模型
public struct OmniWiFiNetworkItem: Sendable, Equatable, Hashable, Identifiable, Codable {
    public var id: String                       // SSID + BSSID
    public var ssid: String
    public var bssid: String?
    public var rssi: Int                        // dBm, 如 -52
    public var channel: Int?
    public var band: String?                    // 2.4 GHz / 5 GHz / 6 GHz
    public var isSecure: Bool
    public var isConnected: Bool
    public var isKnown: Bool
    /// 该扫描条目是否为 IBSS（电脑到电脑的临时网络）。
    /// 注意：IBSS ≠ 个人热点。历史或简化分组逻辑若只用
    /// `wifiState == .hotspot && isConnected` 判定个人热点，从不把 net.ibss 当热点。
    public var isIBSS: Bool
    /// macOS 14+ 未授予定位权限时系统会把 SSID/BSSID 脱敏为 nil。
    /// 该行仍然携带真实的 RSSI / 频段 / 信道，只是名称不可用；数据层绝不伪造名称
    /// （`ssid` 保持空串）。是否渲染该行、用什么占位文案由 UI 层决定，当前版本在授权
    /// 引导完成前不渲染脱敏行，改为引导用户授权。
    public var isNameRedacted: Bool

    public init(
        id: String,
        ssid: String,
        bssid: String? = nil,
        rssi: Int = -60,
        channel: Int? = nil,
        band: String? = nil,
        isSecure: Bool = true,
        isConnected: Bool = false,
        isKnown: Bool = false,
        isIBSS: Bool = false,
        isNameRedacted: Bool = false
    ) {
        self.id = id
        self.ssid = ssid
        self.bssid = bssid
        self.rssi = rssi
        self.channel = channel
        self.band = band
        self.isSecure = isSecure
        self.isConnected = isConnected
        self.isKnown = isKnown
        self.isIBSS = isIBSS
        self.isNameRedacted = isNameRedacted
    }
}

public struct OmniNetworkLinkDetails: Sendable, Equatable, Hashable, Codable {
    public var interfaceName: String
    public var ssid: String?
    public var bssid: String?
    public var band: String?                    // "5 GHz"
    public var channel: Int?                    // 149
    public var channelWidth: String?            // "80 MHz"
    public var phyMode: String?                 // "802.11ax (Wi-Fi 6)"
    public var transmitRateMbps: Double?        // 1200.0
    public var rssi: Int?                       // -48 dBm
    public var noise: Int?                      // -92 dBm
    public var security: String?                // "WPA3 Personal"
    public var countryCode: String?             // "CN" / "US"
    public var hardwareMAC: String?
    public var ipv4Addresses: [String]
    public var ipv6Addresses: [String]
    public var router: String?
    public var dnsServers: [String]

    public init(
        interfaceName: String = "en0",
        ssid: String? = nil,
        bssid: String? = nil,
        band: String? = nil,
        channel: Int? = nil,
        channelWidth: String? = nil,
        phyMode: String? = nil,
        transmitRateMbps: Double? = nil,
        rssi: Int? = nil,
        noise: Int? = nil,
        security: String? = nil,
        countryCode: String? = nil,
        hardwareMAC: String? = nil,
        ipv4Addresses: [String] = [],
        ipv6Addresses: [String] = [],
        router: String? = nil,
        dnsServers: [String] = []
    ) {
        self.interfaceName = interfaceName
        self.ssid = ssid
        self.bssid = bssid
        self.band = band
        self.channel = channel
        self.channelWidth = channelWidth
        self.phyMode = phyMode
        self.transmitRateMbps = transmitRateMbps
        self.rssi = rssi
        self.noise = noise
        self.security = security
        self.countryCode = countryCode
        self.hardwareMAC = hardwareMAC
        self.ipv4Addresses = ipv4Addresses
        self.ipv6Addresses = ipv6Addresses
        self.router = router
        self.dnsServers = dnsServers
    }
}

// MARK: - 5. VPN 与系统代理详情模型
public struct OmniVPNProxyDetails: Sendable, Equatable, Hashable, Codable {
    public var isConnected: Bool
    public var serviceName: String?             // 如 "WireGuard / Clash / Corporate VPN"
    public var tunnelInterfaces: [String]       // 如 ["utun3", "utun4"]
    public var proxyKind: String?               // "HTTP", "HTTPS", "SOCKS", "PAC"
    public var proxyHost: String?               // "127.0.0.1"
    public var proxyPort: Int?                  // 7890
    public var tunClientName: String?           // 如 "Clash Verge" / "Surge" / "Tailscale"
    public var systemVPNServiceID: String?      // 原生 macOS SCNetworkConnection ServiceID
    public var systemVPNConnected: Bool         // 原生系统 VPN 服务是否已连接

    public var canToggleSystemVPN: Bool {
        guard let systemVPNServiceID else { return false }
        return !systemVPNServiceID.isEmpty
    }

    public init(
        isConnected: Bool = false,
        serviceName: String? = nil,
        tunnelInterfaces: [String] = [],
        proxyKind: String? = nil,
        proxyHost: String? = nil,
        proxyPort: Int? = nil,
        tunClientName: String? = nil,
        systemVPNServiceID: String? = nil,
        systemVPNConnected: Bool = false
    ) {
        self.isConnected = isConnected
        self.serviceName = serviceName
        self.tunnelInterfaces = tunnelInterfaces
        self.proxyKind = proxyKind
        self.proxyHost = proxyHost
        self.proxyPort = proxyPort
        self.tunClientName = tunClientName
        self.systemVPNServiceID = systemVPNServiceID
        self.systemVPNConnected = systemVPNConnected
    }

    private enum CodingKeys: String, CodingKey {
        case isConnected, serviceName, tunnelInterfaces, proxyKind, proxyHost, proxyPort, tunClientName, systemVPNServiceID, systemVPNConnected
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isConnected = try c.decodeIfPresent(Bool.self, forKey: .isConnected) ?? false
        serviceName = try c.decodeIfPresent(String.self, forKey: .serviceName)
        tunnelInterfaces = try c.decodeIfPresent([String].self, forKey: .tunnelInterfaces) ?? []
        proxyKind = try c.decodeIfPresent(String.self, forKey: .proxyKind)
        proxyHost = try c.decodeIfPresent(String.self, forKey: .proxyHost)
        proxyPort = try c.decodeIfPresent(Int.self, forKey: .proxyPort)
        tunClientName = try c.decodeIfPresent(String.self, forKey: .tunClientName)
        systemVPNServiceID = try c.decodeIfPresent(String.self, forKey: .systemVPNServiceID)
        systemVPNConnected = try c.decodeIfPresent(Bool.self, forKey: .systemVPNConnected) ?? false
    }

    public var summaryTitle: String {
        if let serviceName, !serviceName.isEmpty {
            return serviceName
        }
        if let tunClientName, !tunClientName.isEmpty {
            return tunClientName
        }
        if !tunnelInterfaces.isEmpty {
            return "VPN Tunnel (\(tunnelInterfaces.joined(separator: ", ")))"
        }
        if let proxyKind {
            return "Proxy (\(proxyKind))"
        }
        return "VPN / Proxy Inactive"
    }

    public var summarySubtitle: String {
        var parts: [String] = []
        if !tunnelInterfaces.isEmpty {
            parts.append("Interface: \(tunnelInterfaces.joined(separator: ", "))")
        }
        if let kind = proxyKind, let host = proxyHost {
            if let port = proxyPort {
                parts.append("\(kind) \(host):\(port)")
            } else {
                parts.append("\(kind) \(host)")
            }
        }
        return parts.isEmpty ? "No active tunnel or proxy" : parts.joined(separator: " · ")
    }
}

/// 基于当前运行进程名纯识别常见 TUN / 代理客户端（无网络请求、无跨进程注入）
public enum OmniTUNClientIdentifier: Sendable {
    private static let rules: [(matchers: [String], displayName: String)] = [
        (["clash-verge", "clash verge", "verge-mihomo"], "Clash Verge"),
        (["clashx meta", "clashx.meta"], "ClashX Meta"),
        (["clashx pro", "clashx"], "ClashX"),
        (["mihomo party"], "Mihomo Party"),
        (["mihomo"], "Mihomo"),
        (["surge"], "Surge"),
        (["sing-box", "sfi", "sfm"], "Sing-box"),
        (["tailscaled", "tailscale"], "Tailscale"),
        (["wireguard-go", "wireguard"], "WireGuard"),
        (["flclash"], "FlClash"),
        (["shadowrocket"], "Shadowrocket"),
        (["v2rayu"], "V2RayU"),
        (["v2rayn"], "v2rayN"),
        (["quantumult"], "Quantumult X"),
        (["nekoray", "nekobox"], "Nekoray")
    ]

    public static func identify(runningProcessNames: [String]) -> String? {
        let lowerNames = runningProcessNames
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        guard !lowerNames.isEmpty else { return nil }

        for rule in rules {
            for processName in lowerNames {
                if rule.matchers.contains(where: { matcher in
                    processName == matcher || processName.contains(matcher)
                }) {
                    return rule.displayName
                }
            }
        }
        return nil
    }
}

// MARK: - 6. 键盘输入法模型
public struct OmniInputSourceItem: Sendable, Equatable, Hashable, Identifiable, Codable {
    public var id: String                       // 如 "com.apple.keylayout.ABC"
    public var localizedName: String            // 如 "ABC" 或 "简体拼音"
    public var shortLabel: String               // 如 "A" 或 "拼"
    public var isCurrent: Bool

    public init(id: String, localizedName: String, shortLabel: String, isCurrent: Bool) {
        self.id = id
        self.localizedName = localizedName
        self.shortLabel = shortLabel
        self.isCurrent = isCurrent
    }
}

// MARK: - 7. 高能耗应用排行模型 (1 分钟滑动窗口 CPU + GPU 综合能耗)
public struct OmniHighEnergyAppItem: Sendable, Equatable, Hashable, Identifiable, Codable {
    public var id: String                       // Bundle path / PID key
    public var name: String
    public var cpuPercent: Double               // CPU 活跃度百分比
    public var gpuScore: Double                 // GPU 活跃评分
    public var combinedScore: Double            // 综合能耗权重分 (CPU + 0.6 * GPU)
    public var pid: Int32?

    public init(
        id: String,
        name: String,
        cpuPercent: Double,
        gpuScore: Double = 0.0,
        combinedScore: Double? = nil,
        pid: Int32? = nil
    ) {
        self.id = id
        self.name = name
        self.cpuPercent = cpuPercent
        self.gpuScore = gpuScore
        self.combinedScore = combinedScore ?? (cpuPercent + gpuScore * 0.6)
        self.pid = pid
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case cpuPercent
        case gpuScore
        case combinedScore
        case pid
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decode(String.self, forKey: .id)
        let name = try c.decode(String.self, forKey: .name)
        let cpu = try c.decodeIfPresent(Double.self, forKey: .cpuPercent) ?? 0
        let gpu = try c.decodeIfPresent(Double.self, forKey: .gpuScore) ?? 0
        let combined = try c.decodeIfPresent(Double.self, forKey: .combinedScore)
        let pid = try c.decodeIfPresent(Int32.self, forKey: .pid)
        self.init(id: id, name: name, cpuPercent: cpu, gpuScore: gpu, combinedScore: combined, pid: pid)
    }
}
