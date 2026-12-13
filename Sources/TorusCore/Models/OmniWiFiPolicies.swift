import Foundation

// MARK: - Wi-Fi 交互与合规策略纯函数集合
// 集中放置可穷举测试、不依赖系统状态的策略，避免散落在 UI/回调里无法回归。

/// 系统设置跳转（保持通用 URL 路由顺序，不做脆弱的 macOS 版本分支）：
/// 按候选顺序尝试，第一个打不开再退到下一个，比按版本号猜 pane 标识更可靠。
public enum OmniSystemSettingsRoute {
    public static let wifiCandidates: [String] = [
        "x-apple.systempreferences:com.apple.wifi-settings-extension",
        "x-apple.systempreferences:com.apple.Network-Settings.extension?Wi-Fi",
        "x-apple.systempreferences:com.apple.preference.network?Wi-Fi"
    ]

    /// 其它 pane 的二级回退：新版扩展 pane 打不开时退到旧版 preference pane。
    /// 键按 URL 中的可辨识子串匹配，避免硬编码 macOS 版本号分支。
    private static let legacyFallbacks: [(needle: String, fallback: String)] = [
        ("Sharing-Settings.extension", "x-apple.systempreferences:com.apple.preference.sharing"),
        ("Battery-Settings.extension", "x-apple.systempreferences:com.apple.preference.battery"),
        ("Bluetooth-Settings.extension", "x-apple.systempreferences:com.apple.preference.bluetooth"),
        ("Network-Settings.extension", "x-apple.systempreferences:com.apple.preference.network"),
        ("Sound-Settings.extension", "x-apple.systempreferences:com.apple.preference.sound"),
        ("Focus-Settings.extension", "x-apple.systempreferences:com.apple.preference.notifications"),
        ("Keyboard-Settings.extension", "x-apple.systempreferences:com.apple.preference.keyboard"),
        ("Privacy_Bluetooth", "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Bluetooth"),
        ("Privacy_LocationServices", "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices")
    ]

    /// 返回按优先级排列的候选 URL；调用方逐个尝试，第一个成功即停止。
    /// 统一使用通用系统设置 Deep Link 候选列表回退打开。
    public static func candidates(for urlString: String) -> [String] {
        if urlString.contains("wifi-settings-extension") { return wifiCandidates }
        if urlString.contains("Privacy_Bluetooth") {
            return [
                "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Bluetooth",
                "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth"
            ]
        }
        if urlString.contains("Privacy_LocationServices") {
            return [
                "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices",
                "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices"
            ]
        }
        for entry in legacyFallbacks where urlString.contains(entry.needle) {
            return [urlString, entry.fallback]
        }
        return [urlString]
    }
}

/// 电源关闭确认策略 —— 仅当当前「已关联网络」且用户开启确认开关时
/// 才需要确认（关掉会断网），未关联/已关闭时直接切换不打扰。
public enum OmniWiFiPowerPolicy {
    public static func requiresConfirmation(
        networkAssociated: Bool,
        confirmationEnabled: Bool = true
    ) -> Bool {
        confirmationEnabled && networkAssociated
    }

    /// 电源写失败后必须回读硬件真实状态，绝不允许把用户意图当成执行结果。
    public static func reconciledPower(
        requested: Bool,
        writeSucceeded: Bool,
        hardwarePowerOn: Bool
    ) -> (powerOn: Bool, failed: Bool) {
        writeSucceeded ? (requested, false) : (hardwarePowerOn, true)
    }
}

/// Wi-Fi 已连接语义标记色板（独立于主题色调，确保清晰辨识），
/// 因此使用**固定双绿**，不用 `Color.accentColor`（浅色 accent 在浅色面板上
/// 确保浅底面板下仍达到 ≥ 3:1 对比度要求）。此处定义纯数值以便对比度单测验证。
public enum OmniWiFiMarkerPalette {
    public struct Ink: Sendable, Equatable, Hashable {
        public var red: Double
        public var green: Double
        public var blue: Double

        public init(red: Double, green: Double, blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }
    }

    public static let light = Ink(red: 30.0 / 255.0, green: 142.0 / 255.0, blue: 62.0 / 255.0)
    public static let dark = Ink(red: 48.0 / 255.0, green: 209.0 / 255.0, blue: 88.0 / 255.0)

    public static func resolved(dark: Bool) -> Ink { dark ? self.dark : light }

    /// WCAG 相对亮度（sRGB 线性化），用于验证对浅/深背景的对比度。
    public static func relativeLuminance(_ ink: Ink) -> Double {
        func channel(_ c: Double) -> Double {
            c <= 0.039_28 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(ink.red)
            + 0.7152 * channel(ink.green)
            + 0.0722 * channel(ink.blue)
    }

    public static func contrastRatio(_ lhs: Ink, _ rhs: Ink) -> Double {
        let a = relativeLuminance(lhs)
        let b = relativeLuminance(rhs)
        let lighter = max(a, b)
        let darker = min(a, b)
        return (lighter + 0.05) / (darker + 0.05)
    }
}

/// Wi-Fi 扫描节拍策略（最小自动间隔 120s、页面活跃周期 60s、
/// 手动扫描不受限但不写 lastAutomaticScanDate）。
public enum OmniWiFiScanCadence {
    public static let automaticFloor: TimeInterval = 120
    public static let periodicInterval: TimeInterval = 60

    public static func shouldRunAutomaticScan(
        lastAutomaticScanDate: Date?,
        now: Date,
        isScanning: Bool,
        floor: TimeInterval = automaticFloor
    ) -> Bool {
        guard !isScanning else { return false }
        guard let last = lastAutomaticScanDate else { return true }
        return now.timeIntervalSince(last) >= floor
    }

    /// 页面活跃时的周期刷新：即使没到自动扫描下限，也要刷新链路状态；
    /// 但不触发附近网络的全信道扫描（由 shouldRunAutomaticScan 单独把关）。
    public static func shouldRunPeriodicRefresh(
        lastRefreshDate: Date?,
        now: Date,
        interval: TimeInterval = periodicInterval
    ) -> Bool {
        guard let last = lastRefreshDate else { return true }
        return now.timeIntervalSince(last) >= interval
    }

    /// 计算单次请求应执行的动作（遵循 120s 自动下限 / 60s 周期刷新 / 扫描中单飞节流 /
    /// 用户显式刷新绕过下限且不写 `lastAutomaticScanDate`。
    ///
    /// **权限与测量解耦策略**：当 `isAuthorized == false` 时仍允许采集基础信号测量值
    /// （`readBasicDetails`），列表因此为空。Torus 仍坚持「未授权也扫描、如实产出
    /// 脱敏行的真实 RSSI / 频段 / 信道」——名称仍受系统保护，数据层不空白即可供状态统计。
    /// 是否展示这些行属于 UI 层分工：当前版本在授权引导完成前不渲染脱敏行，
    /// 改为引导用户把权限都授权完成后再正常展示。因此本策略**不以授权状态为扫描开关**，
    /// 授权只决定名称是否可见。
    public enum Decision: String, Sendable, Equatable {
        /// 读取链路详情 + 扫描附近网络；自动触发时记为一次自动扫描。
        case scanNearby
        /// 仅读取链路详情，不扫描附近网络。
        case refreshLinkOnly
        /// 已有扫描在飞，本次请求直接忽略。
        case skip
    }

    public static func decide(
        userInitiated: Bool,
        isScanning: Bool,
        lastAutomaticScanDate: Date?,
        now: Date,
        floor: TimeInterval = automaticFloor
    ) -> Decision {
        if isScanning { return .skip }
        // 用户显式刷新：绕过下限，且调用方不应写入 lastAutomaticScanDate。
        if userInitiated { return .scanNearby }
        return shouldRunAutomaticScan(
            lastAutomaticScanDate: lastAutomaticScanDate,
            now: now,
            isScanning: isScanning,
            floor: floor
        ) ? .scanNearby : .refreshLinkOnly
    }
}
