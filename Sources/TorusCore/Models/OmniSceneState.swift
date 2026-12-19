import Foundation
import TorusPowerHelperProtocol

/// 防休眠运行模式
public enum OmniAwakeMode: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    /// 锁屏运行：阻止系统闲置休眠 (kIOPMAssertionTypePreventUserIdleSystemSleep)，允许显示器熄屏
    case lockScreenAllowed
    /// 屏幕常亮：同时阻止系统与显示器休眠 (kIOPMAssertionTypePreventUserIdleDisplaySleep)
    case displayAlwaysOn
}

/// 智能外设电量与降噪状态纯值模型
public struct OmniPeripheralInfo: Sendable, Equatable, Hashable, Identifiable, Codable {
    public enum PeripheralKind: String, Sendable, Equatable, Hashable, Codable {
        case airPods
        case headphones
        case keyboard
        case mouse
        case trackpad
        case watch
        case phone
        case generic
    }

    public enum ListeningMode: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
        case noiseCancellation
        case transparency
        case adaptive
        case off

        public var title: String {
            switch self {
            case .noiseCancellation: return "ANC"
            case .transparency: return "Transparency"
            case .adaptive: return "Adaptive"
            case .off: return "Off"
            }
        }
    }

    public var id: String                       // 归一化 MAC 地址或设备唯一标识
    public var name: String
    public var kind: PeripheralKind
    public var isConnected: Bool                // 是否已连接（支持配对但未连接的设备一键连接）
    public var batteryPercent: Int?             // 综合电量 (0~100)
    public var leftBudPercent: Int?             // AirPods 左耳电量
    public var rightBudPercent: Int?            // AirPods 右耳电量
    public var casePercent: Int?                // AirPods 充电盒电量
    public var isCharging: Bool                 // 主设备充电中
    public var leftBudCharging: Bool            // 左耳充电中
    public var rightBudCharging: Bool           // 右耳充电中
    public var caseCharging: Bool               // 充电盒充电中
    public var listeningMode: ListeningMode?
    public var supportedListeningModes: [ListeningMode]

    public init(
        id: String,
        name: String,
        kind: PeripheralKind,
        isConnected: Bool = true,
        batteryPercent: Int? = nil,
        leftBudPercent: Int? = nil,
        rightBudPercent: Int? = nil,
        casePercent: Int? = nil,
        isCharging: Bool = false,
        leftBudCharging: Bool = false,
        rightBudCharging: Bool = false,
        caseCharging: Bool = false,
        listeningMode: ListeningMode? = nil,
        supportedListeningModes: [ListeningMode] = []
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.isConnected = isConnected
        self.batteryPercent = batteryPercent
        self.leftBudPercent = leftBudPercent
        self.rightBudPercent = rightBudPercent
        self.casePercent = casePercent
        self.isCharging = isCharging
        self.leftBudCharging = leftBudCharging
        self.rightBudCharging = rightBudCharging
        self.caseCharging = caseCharging
        self.listeningMode = listeningMode
        self.supportedListeningModes = supportedListeningModes
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, kind, isConnected, batteryPercent
        case leftBudPercent, rightBudPercent, casePercent
        case isCharging, leftBudCharging, rightBudCharging, caseCharging
        case listeningMode, supportedListeningModes
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            name: try c.decode(String.self, forKey: .name),
            kind: try c.decodeIfPresent(PeripheralKind.self, forKey: .kind) ?? .generic,
            isConnected: try c.decodeIfPresent(Bool.self, forKey: .isConnected) ?? false,
            batteryPercent: try c.decodeIfPresent(Int.self, forKey: .batteryPercent),
            leftBudPercent: try c.decodeIfPresent(Int.self, forKey: .leftBudPercent),
            rightBudPercent: try c.decodeIfPresent(Int.self, forKey: .rightBudPercent),
            casePercent: try c.decodeIfPresent(Int.self, forKey: .casePercent),
            isCharging: try c.decodeIfPresent(Bool.self, forKey: .isCharging) ?? false,
            leftBudCharging: try c.decodeIfPresent(Bool.self, forKey: .leftBudCharging) ?? false,
            rightBudCharging: try c.decodeIfPresent(Bool.self, forKey: .rightBudCharging) ?? false,
            caseCharging: try c.decodeIfPresent(Bool.self, forKey: .caseCharging) ?? false,
            listeningMode: try c.decodeIfPresent(ListeningMode.self, forKey: .listeningMode),
            supportedListeningModes: try c.decodeIfPresent([ListeningMode].self, forKey: .supportedListeningModes) ?? []
        )
    }

    /// 最低单组件电量（用于 15% 低电量预警判定）
    public var lowestComponentPercent: Int? {
        let candidates = [batteryPercent, leftBudPercent, rightBudPercent].compactMap { $0 }
        return candidates.min()
    }
}

/// 外接显示器 MCCS 标准输入源 (VCP 0x60)
public enum OmniDDCInputSource: UInt16, CaseIterable, Sendable, Equatable, Hashable, Codable, Identifiable {
    case displayPort1 = 0x0F
    case displayPort2 = 0x10
    case hdmi1        = 0x11
    case hdmi2        = 0x12
    case usbC1        = 0x1B
    case usbC2        = 0x1C
    case dvi1         = 0x03
    case vga1         = 0x01

    public var id: UInt16 { rawValue }

    public var displayName: String {
        switch self {
        case .displayPort1: return "DisplayPort 1"
        case .displayPort2: return "DisplayPort 2"
        case .hdmi1:        return "HDMI 1"
        case .hdmi2:        return "HDMI 2"
        case .usbC1:        return "USB-C 1"
        case .usbC2:        return "USB-C 2"
        case .dvi1:         return "DVI"
        case .vga1:         return "VGA"
        }
    }

    public static func fromRawVCP(_ raw: UInt16) -> OmniDDCInputSource? {
        if let exact = OmniDDCInputSource(rawValue: raw) { return exact }
        return OmniDDCInputSource(rawValue: raw & 0x00FF)
    }
}

/// 外接显示器 DDC/CI 与软件调光状态模型
public struct OmniDDCDisplayInfo: Sendable, Equatable, Hashable, Identifiable, Codable {
    public var id: UInt32                       // CGDirectDisplayID
    public var name: String
    public var brightness: Double               // 0.0 ~ 1.0
    public var volume: Double?                  // 0.0 ~ 1.0
    public var isMuted: Bool
    public var isControlSupported: Bool
    public var isSoftwareDimming: Bool
    public var activeInputSourceCode: UInt16?
    public var activeModeSummary: String?
    public var rotationDegrees: Int?

    public var activeInputSource: OmniDDCInputSource? {
        activeInputSourceCode.flatMap(OmniDDCInputSource.fromRawVCP)
    }

    public var rotation: OmniDisplayRotation {
        rotationDegrees.map { OmniDisplayRotation(degrees: Double($0)) } ?? .standard
    }

    public init(
        id: UInt32,
        name: String,
        brightness: Double,
        volume: Double? = nil,
        isMuted: Bool = false,
        isControlSupported: Bool = true,
        isSoftwareDimming: Bool = false,
        activeInputSourceCode: UInt16? = nil,
        activeModeSummary: String? = nil,
        rotationDegrees: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.brightness = max(0.0, min(1.0, brightness))
        self.volume = volume.map { max(0.0, min(1.0, $0)) }
        self.isMuted = isMuted
        self.isControlSupported = isControlSupported
        self.isSoftwareDimming = isSoftwareDimming
        self.activeInputSourceCode = activeInputSourceCode
        self.activeModeSummary = activeModeSummary
        self.rotationDegrees = rotationDegrees
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, brightness, volume, isMuted, isControlSupported, isSoftwareDimming
        case activeInputSourceCode, activeModeSummary, rotationDegrees
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UInt32.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        brightness = max(0.0, min(1.0, try c.decode(Double.self, forKey: .brightness)))
        volume = try c.decodeIfPresent(Double.self, forKey: .volume).map { max(0.0, min(1.0, $0)) }
        isMuted = try c.decodeIfPresent(Bool.self, forKey: .isMuted) ?? false
        isControlSupported = try c.decodeIfPresent(Bool.self, forKey: .isControlSupported) ?? true
        isSoftwareDimming = try c.decodeIfPresent(Bool.self, forKey: .isSoftwareDimming) ?? false
        activeInputSourceCode = try c.decodeIfPresent(UInt16.self, forKey: .activeInputSourceCode)
        activeModeSummary = try c.decodeIfPresent(String.self, forKey: .activeModeSummary)
        rotationDegrees = try c.decodeIfPresent(Int.self, forKey: .rotationDegrees)
    }
}

/// 一个正在对外供电的 USB-C 端口。`name` 只来自 IORegistry 的真实产品名，读不到保持 nil。
public struct OmniUSBPortOutput: Sendable, Equatable, Hashable, Codable, Identifiable {
    public var id: Int { channel }
    public var channel: Int
    public var watts: Double
    public var name: String?

    public init(channel: Int, watts: Double, name: String? = nil) {
        self.channel = channel
        self.watts = watts
        self.name = name
    }
}

/// 电池功率流向明细（仅在面板展开 .panelActive 时通过 AppleSMC / AppleSmartBattery 采集）
public struct OmniBatteryPowerFlow: Sendable, Equatable, Hashable, Codable {
    public var adapterInputWatts: Double        // PDTR 适配器输入功率
    public var batteryChargeWatts: Double       // B0AC * B0AV 充放功率（正为充，负为放）
    public var systemLoadWatts: Double          // 系统总负载功率
    public var backlightWatts: Double?          // PDBR 内建屏背光功率
    public var usbExternalOutputWatts: Double?  // 活动 USB 端口功率合计；没有任何活动端口时为 nil
    public var usbPorts: [OmniUSBPortOutput]    // 每个活动端口的真实功率与配件名

    public init(
        adapterInputWatts: Double = 0,
        batteryChargeWatts: Double = 0,
        systemLoadWatts: Double = 0,
        backlightWatts: Double? = nil,
        usbExternalOutputWatts: Double? = nil,
        usbPorts: [OmniUSBPortOutput] = []
    ) {
        self.adapterInputWatts = adapterInputWatts
        self.batteryChargeWatts = batteryChargeWatts
        self.systemLoadWatts = systemLoadWatts
        self.backlightWatts = backlightWatts
        self.usbExternalOutputWatts = usbExternalOutputWatts
        self.usbPorts = usbPorts
    }
}

/// 动态槽位映射配置（外环、中心主槽位与底部指示器指标及回退策略）
public struct OmniSlotMapping: Sendable, Equatable, Hashable, Codable {
    public enum OuterRingMetric: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
        case batteryOrAwakeCountdown
        case batteryOnly
        case systemLoad
        case cpuLoad
        case memoryUsage
        case memoryPressure
        case gpuLoad
        case thermalLoad
    }

    public enum CenterFocalMetric: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
        case adaptiveNetworkOrAudioGlyph // 自动(Wi-Fi/以太网/蓝牙耳机图标接管)
        case inputSource                 // 当前键盘输入法 (A / 拼)
        case batteryPercentage           // 电池电量数字 (如 85)
        case liveDownloadThroughput      // 实时下行网速 (如 2.4M)
        case liveSystemWatts             // 实时整机功耗 (如 9W)
    }

    public enum BaseIndicatorMetric: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
        case masterVolume
        case externalDisplayBrightness
        case wifiSignal
        case cpuLoad
        case memoryUsage
        case memoryPressure
        case gpuLoad
        case thermalLoad
        case networkDownload
        case networkUpload
        case hidden
    }

    public var outerRing: OuterRingMetric
    public var centerFocal: CenterFocalMetric
    public var baseIndicator: BaseIndicatorMetric
    /// 主来源没有真实读数时才使用。nil 表示不启用备用，保持原有单来源行为。
    public var fallbackOuterRing: OuterRingMetric?
    public var fallbackCenterFocal: CenterFocalMetric?
    public var fallbackBaseIndicator: BaseIndicatorMetric?

    public init(
        outerRing: OuterRingMetric = .batteryOrAwakeCountdown,
        centerFocal: CenterFocalMetric = .adaptiveNetworkOrAudioGlyph,
        baseIndicator: BaseIndicatorMetric = .masterVolume,
        fallbackOuterRing: OuterRingMetric? = nil,
        fallbackCenterFocal: CenterFocalMetric? = nil,
        fallbackBaseIndicator: BaseIndicatorMetric? = nil
    ) {
        self.outerRing = outerRing
        self.centerFocal = centerFocal
        self.baseIndicator = baseIndicator
        self.fallbackOuterRing = fallbackOuterRing == outerRing ? nil : fallbackOuterRing
        self.fallbackCenterFocal = fallbackCenterFocal == centerFocal ? nil : fallbackCenterFocal
        self.fallbackBaseIndicator = fallbackBaseIndicator == baseIndicator ? nil : fallbackBaseIndicator
    }

    private enum CodingKeys: String, CodingKey {
        case outerRing
        case centerFocal
        case baseIndicator
        case fallbackOuterRing
        case fallbackCenterFocal
        case fallbackBaseIndicator
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let outer = try container.decodeIfPresent(OuterRingMetric.self, forKey: .outerRing) ?? .batteryOrAwakeCountdown
        let center = try container.decodeIfPresent(CenterFocalMetric.self, forKey: .centerFocal) ?? .adaptiveNetworkOrAudioGlyph
        let base = try container.decodeIfPresent(BaseIndicatorMetric.self, forKey: .baseIndicator) ?? .masterVolume
        self.init(
            outerRing: outer,
            centerFocal: center,
            baseIndicator: base,
            fallbackOuterRing: try container.decodeIfPresent(OuterRingMetric.self, forKey: .fallbackOuterRing),
            fallbackCenterFocal: try container.decodeIfPresent(CenterFocalMetric.self, forKey: .fallbackCenterFocal),
            fallbackBaseIndicator: try container.decodeIfPresent(BaseIndicatorMetric.self, forKey: .fallbackBaseIndicator)
        )
    }

    /// 判断当前槽位配置是否需要常驻后台 1.0s 采样（如中心槽位、底槽或其备用槽位展示实时网速）
    public var requiresBackgroundThroughputSampling: Bool {
        let centerNeeds = centerFocal == .liveDownloadThroughput || fallbackCenterFocal == .liveDownloadThroughput
        let baseNeeds = baseIndicator == .networkDownload || baseIndicator == .networkUpload
            || fallbackBaseIndicator == .networkDownload || fallbackBaseIndicator == .networkUpload
        return centerNeeds || baseNeeds
    }

    /// 判断是否需要持续开启系统性能/传感器采样（外环或底槽映射 CPU / 内存 / GPU / 温度指标）
    public var requiresContinuousVitalsSampling: Bool {
        let outerNeedsVitals = outerRing == .cpuLoad || outerRing == .memoryUsage || outerRing == .memoryPressure || outerRing == .gpuLoad || outerRing == .thermalLoad
            || fallbackOuterRing == .cpuLoad || fallbackOuterRing == .memoryUsage || fallbackOuterRing == .memoryPressure || fallbackOuterRing == .gpuLoad || fallbackOuterRing == .thermalLoad
        let baseNeedsVitals = baseIndicator == .cpuLoad || baseIndicator == .memoryUsage
            || baseIndicator == .memoryPressure || baseIndicator == .gpuLoad || baseIndicator == .thermalLoad
            || fallbackBaseIndicator == .cpuLoad || fallbackBaseIndicator == .memoryUsage
            || fallbackBaseIndicator == .memoryPressure || fallbackBaseIndicator == .gpuLoad || fallbackBaseIndicator == .thermalLoad
        return outerNeedsVitals || baseNeedsVitals
    }
}

public enum OmniOuterRingSource: String, Sendable, Equatable, Hashable, Codable, CaseIterable {
    case systemBattery
    case airPods
}

/// 全局唯一不可变场景状态模型 (Single Source of Truth)
public struct OmniSceneState: Sendable, Equatable, Hashable {
    public enum InterfaceType: String, Sendable, Equatable, Hashable, Codable {
        case wifi
        case ethernet
        case hotspot
        case disconnected
    }

    // 1. 电源与电池
    public var batteryLevel: Double             // 0.0 ~ 1.0
    public var isCharging: Bool
    public var isPluggedIn: Bool
    public var isTemporaryFullChargeActive: Bool
    public var isLowPowerModeEnabled: Bool
    public var isHighPowerModeEnabled: Bool
    public var highPowerModeSupported: Bool
    public var isClamshellSleepDisabled: Bool
    public var privilegedHelperStatus: OmniPrivilegedHelperStatus
    public var adapterRatingWatts: Int?
    public var remainingMinutesEstimate: Int?
    public var wattage: Double?
    public var batteryHealthPercent: Int?
    public var cycleCount: Int?
    /// 电池包实时电压（V）、电流（mA）与系统健康状况文本，读不到保持 nil。
    public var batteryVoltageVolts: Double?
    public var batteryAmperageMilliamps: Int?
    public var batteryCondition: String?
    /// 电池包温度（°C），来自 SMC TB0T/TB1T/TB2T 真实读数；读不到为 nil，禁止用环境温度顶替。
    public var batteryTemperatureCelsius: Double?
    /// 本机是否有内置电池。台式 Mac 为 false，外环按满环绘制。
    public var isInternalBatteryPresent: Bool
    /// 外环来源。AirPods 不可用时自动退回系统电池，不保留空环。
    public var outerRingSource: OmniOuterRingSource
    public var powerFlow: OmniBatteryPowerFlow?
    public var highEnergyApps: [OmniHighEnergyAppItem]

    // 2. 网络遥测、Wi-Fi列表、链路详情与 VPN/代理
    public var bytesInPerSec: UInt64
    public var bytesOutPerSec: UInt64
    public var peakBytesInPerSec: UInt64
    public var downloadHistory: [Double]        // 最近 24 个采样点的下行速率 (Bytes/s)
    public var uploadHistory: [Double]          // 最近 24 个采样点的上行速率 (Bytes/s)
    public var activeInterfaceType: InterfaceType
    public var activeInterfaceName: String
    public var localIPAddress: String?
    public var isVPNConnected: Bool
    public var vpnDetails: OmniVPNProxyDetails
    public var wifiPowerOn: Bool
    public var ssid: String?
    public var rssi: Int?
    public var wifiNetworks: [OmniWiFiNetworkItem]
    public var linkDetails: OmniNetworkLinkDetails
    /// 系统「首选网络」名称，用于 Wi-Fi 列表的「已知网络 / 其他网络」分区
    public var wifiKnownSSIDs: Set<String>
    /// Wi-Fi 扫描的真实状态（含定位授权、脱敏统计、失败原因），供 UI 如实呈现
    public var wifiScanState: OmniWiFiScanState
    /// 由 OmniWiFiClassifier 依 powerOn / serviceActive / mode / path 推导得到的
    /// 八态连接状态。不得用「ssid 是否为空」近似 —— 未授权定位时 ssid 恒为 nil。
    public var wifiLinkState: OmniWiFiLinkState
    /// CoreWLAN 服务是否激活（与 ssid 无关的独立硬件事实）。
    public var wifiServiceActive: Bool

    // 3. 音频输出、麦克风输入、蓝牙与输入法
    public var masterVolume: Double             // 0.0 ~ 1.0
    public var isMuted: Bool
    public var currentOutputDeviceName: String
    public var isBluetoothAudioOutputActive: Bool
    public var outputDevices: [OmniAudioOutputDevice]
    public var inputVolume: Double              // 0.0 ~ 1.0
    public var isInputMuted: Bool
    /// CoreAudio 真实输入流活动状态：有会议/录音应用正在占用麦克风时为 true。
    public var isMicrophoneInUse: Bool
    public var currentInputDeviceName: String
    public var inputDevices: [OmniAudioInputDevice]
    public var bluetoothRadioPoweredOn: Bool
    public var bluetoothAuthorization: OmniBluetoothAuthorization
    public var connectedPeripherals: [OmniPeripheralInfo]
    public var isScanningPeripherals: Bool
    public var currentInputSourceLabel: String  // 如 "A" 或 "拼"
    public var currentInputSourceName: String   // 如 "ABC" 或 "简体拼音"
    public var inputSources: [OmniInputSourceItem]

    // 4. 防休眠保活
    public var isAwakeEngaged: Bool
    public var awakeRemainingSeconds: Int?
    public var awakeTotalSeconds: Int?
    public var awakeSelectedDuration: Int?      // nil 表示无限期，否则为预设秒数 (1800/3600/7200/14400)
    public var awakeMode: OmniAwakeMode
    public var failsafeThresholdPercent: Int

    // 5. 外接显示器、内建屏、图标外观配置、硬件交互细节配置与面板排序
    public var ddcDisplays: [OmniDDCDisplayInfo]
    public var builtinDisplayID: UInt32?
    public var builtinDisplayName: String?
    public var builtinDisplayBrightness: Double?
    public var isBetterDisplayRunning: Bool
    public var hiddenDisplayIDs: [UInt32]
    public var hiddenAudioOutputUIDs: [String]
    public var audioOutputOrderUIDs: [String]
    public var hiddenAudioInputUIDs: [String]
    public var audioInputOrderUIDs: [String]
    public var hiddenBluetoothDeviceIDs: [String]
    public var bluetoothDeviceOrderIDs: [String]
    public var slotMapping: OmniSlotMapping
    public var iconPlacement: OmniIconPlacement
    public var iconSizePt: Double               // 16 ~ 36 pt, 默认 24 pt
    public var ringStrokeStyle: OmniRingStrokeStyle
    public var dockBackgroundStyle: OmniDockBackgroundStyle
    public var accentTheme: OmniAccentTheme
    public var panelSizePreset: OmniPanelSizePreset
    public var volumeIndicatorStyle: OmniVolumeIndicatorStyle
    public var showsBatteryPercentageInTopGap: Bool
    public var showsChargingBoltInTopGap: Bool
    /// 开启顶部豁口时将进度拆分到左右半环（左 0~50%、右 50~100%），防止 40%~60% 被顶部豁口吞没
    public var usesSplitArcForTopGap: Bool
    /// 控制状态栏充电脉冲动效（当 `isCharging && showsChargingAnimation && usesStatusBasedArcColor` 时由应用按 1.2s 节拍低频驱动）
    public var showsChargingAnimation: Bool
    public var chargingAnimationPhase: Double   // 0.0 ~ 1.0（仅影响主状态栏脉冲透明度，剥离出 OmniDockRenderKey）
    /// 多胶囊状态栏可选附属图标（默认全部关闭，可在新手引导或设置中按需开启；合体紧凑排版减少菜单栏占用）
    public var showsVitalsCapsule: Bool
    public var showsFocusMicCapsule: Bool
    public var showsClipboardCapsule: Bool
    public var showsCPUCapsule: Bool
    public var showsGPUCapsule: Bool
    public var showsMemoryCapsule: Bool
    public var showsNetworkCapsule: Bool
    public var showsTemperatureCapsule: Bool
    public var showsFPSCapsule: Bool
    public var showsDiskCapsule: Bool
    public var showsPowerCapsule: Bool
    public var showsPluginCapsule: Bool
    public var showsNowPlayingCapsule: Bool
    public var showsWorkBreakCapsule: Bool
    public var showsNowPlayingMediaBar: Bool
    public var readsRunningMediaTrackInfo: Bool
    public var nowPlaying: OmniNowPlayingSnapshot
    public var capsuleSpacingPreset: OmniCapsuleSpacingPreset
    public var hardwareRefreshSchedule: OmniHardwareRefreshSchedule
    public var speedUnitStyle: OmniSpeedUnitStyle
    public var expandsHighEnergyAppsList: Bool
    public var localPluginSnapshot: OmniLocalIconPluginSnapshot?
    /// 独立剪贴板全量偏好配置
    public var clipboardPreferences: OmniClipboardPreferences
    public var clipboardHistoryLimit: Int {
        get { clipboardPreferences.historyLimit }
        set { clipboardPreferences.historyLimit = max(1, min(999, newValue)) }
    }
    public var clipboardSearchMode: OmniClipboardSearchMode {
        get { clipboardPreferences.searchMode }
        set { clipboardPreferences.searchMode = newValue }
    }
    public var ignoresRemoteClipboard: Bool {
        get { clipboardPreferences.ignoresRemoteClipboard }
        set { clipboardPreferences.ignoresRemoteClipboard = newValue }
    }
    public var pastesAutomaticallyOnClipboardSelect: Bool {
        get { clipboardPreferences.pasteByDefault }
        set { clipboardPreferences.pasteByDefault = newValue }
    }
    /// 设备性能综合快照（CPU / 内存压力 / GPU / 温度风扇 / 磁盘容量与 I/O）
    public var systemVitals: OmniSystemVitalsSnapshot
    /// 菜单栏悬停滚轮方向反转（适配外接鼠标或触控板自然滚动习惯）
    public var invertsScrollWheelVolumeDirection: Bool
    public var fullRingThresholdPercent: Int    // 50 ~ 100%, 默认 100%
    public var lowBatteryRedThresholdPercent: Int // 5 ~ 40%, 默认 20%
    public var usesBluetoothAudioIconTakeover: Bool
    public var usesBluetoothVolumeBlueTint: Bool
    public var bluetoothVolumeTintMode: OmniBluetoothVolumeTintMode
    public var bluetoothTakeoverGlyph: OmniBluetoothTakeoverGlyph
    /// 重新打开主面板时记住上次查看的页签或二级页面路由
    public var remembersLastPanelRoute: Bool
    /// 控制台面板背景材质（半透明玻璃 / 高对比纯色）
    public var panelBackdropStyle: OmniPanelBackdropStyle
    /// Liquid Glass 液态玻璃通透度/强度（0.0...1.0，默认 0.65）
    public var liquidGlassIntensity: Double
    /// GitHub Releases 下载线路偏好（直连 / 镜像）
    public var preferredReleaseMirror: OmniReleaseMirror
    /// 硬件交互细节与外观扩展配置（蓝牙 / 音频 / 网络 / 电池面板细节）
    public var showsPeripheralBatteryPercentage: Bool
    public var maxVisibleBluetoothDevices: Int
    public var enablesScrollWheelVolumeControl: Bool
    public var playsScrollWheelFeedbackSound: Bool
    public var maxVisibleAudioDevices: Int
    public var showsLocalIPInNetworkCard: Bool
    public var showsPowerFlowInBatteryCard: Bool
    public var showsHighEnergyAppsInBatteryDetails: Bool
    /// AirPods 作为外环数据源时左右耳分段显示，关闭后合并为单环
    public var airPodsOuterRingDualSplit: Bool
    /// 底部指示器映射实时下行/上行网速时的满刻度上限（Mbps，10 ~ 2000）
    public var networkIndicatorCapMbps: Double
    /// 是否采集并在面板显示温度与风扇遥测
    public var showsTemperatureMonitoring: Bool
    /// 外接显示器控制后端（自动 / 仅原生 DDC / 仅 BetterDisplay）
    public var externalDisplayBackendMode: OmniExternalDisplayBackendMode
    /// 统一图标设计器自定义语义十六进制配色覆盖
    public var customIconColors: OmniIconCustomColors
    /// 扩展偏好设置字段——以下字段全部有真实消费方，禁止出现只存不读的冗余配置。
    /// 根据充电 / 低电量 / 低电量模式 / 防休眠状态改变外环颜色；关闭后恒为单色模板弧。
    public var usesStatusBasedArcColor: Bool
    /// 中心 Wi-Fi 矢量图标缩放百分比 (100 ~ 180)，由渲染计划换算成 CGContext 缩放。
    public var wifiIconScalePercent: Int
    /// 蓝牙音频 / 外设接管中心图标时的缩放百分比 (100 ~ 180)。
    public var bluetoothIconScalePercent: Int
    /// 网络异常（断连 / Wi-Fi 关闭）时优先显示网络状态，不执行蓝牙图标接管。
    public var prefersNetworkIssueOverBluetoothIcon: Bool
    /// 「始终全部展开」：音频输出设备列表不折叠；与面板内的临时展开状态取并集。
    public var alwaysExpandsAudioDeviceList: Bool
    /// 慢速硬件快照刷新间隔（秒），由 OmniAppDelegate 的周期任务每轮读取。
    public var hardwareRefreshIntervalSeconds: Int
    /// 菜单栏图标滚轮调音的每格步进，单位百分比（1~20），默认 10。
    /// 只作用于菜单栏图标上的滚轮，不作用于面板内部。
    public var scrollWheelStepPercent: Int
    /// 拼音输入法中心标签使用「中」而不是简/繁/拼。只影响标签，不改变输入法本身。
    public var usesZhongForPinyinLabel: Bool
    /// 已连接到网络时，关闭 Wi-Fi 前先确认。未连接时直接关闭。
    public var confirmsWiFiPowerOff: Bool
    /// 右键点击状态栏图标时的快捷动作（默认弹出上下文菜单）。
    public var rightClickAction: OmniRightClickAction
    /// 鼠标悬停状态栏主图标自动预览展开主面板（默认仅主图标开启，点击或面板内交互即固定）。
    public var enablesHoverToOpenPanel: Bool
    /// 支持鼠标悬停自动预览展开对应面板的菜单栏图标集合（默认全开启，可按图标独立关闭）。
    public var hoverEnabledCapsules: Set<OmniMenuBarCapsuleKind>
    /// 悬停展开面板后是否在指针移出时自动收起（默认关闭：仅在点击桌面空白处、按 Esc 或再次点击菜单栏图标时收起）
    public var hoverAutoDismissesOnMouseLeave: Bool
    /// 指针悬停触发首次展开面板的等待延时（毫秒，默认 500ms 防误触）
    public var hoverOpenDelayMs: Int
    /// 使用电池时的硬件状态刷新间隔（秒，5~60，默认 20 秒省电）。
    public var batteryRefreshIntervalSeconds: Int
    public var enabledPopupSections: [OmniPopupSection]
    /// 下拉面板模块「全序」：每个 `OmniPopupSection` 恰好出现一次，决定下拉面板的实际渲染顺序。
    /// `enabledPopupSections` 自本次改动起只作为「可见集合」使用，其数组顺序不再参与渲染；
    /// 渲染方通过 `OmniPopupSectionOrder.visible(order:hidden:)` 从本全序里过滤出可见模块。
    public var popupSectionOrder: [OmniPopupSection]
    /// 自动定时检查 GitHub 更新（每 24 小时，全屏期间自动延迟）
    public var autoCheckUpdatesEnabled: Bool
    /// 用户主动选择忽略的版本号
    public var skippedUpdateVersion: String?
    /// 外设低电量提醒开关与阈值百分比（10~35，默认 15）
    public var peripheralLowBatteryAlertEnabled: Bool
    public var peripheralLowBatteryThresholdPercent: Int
    /// 电池充电至目标百分比提醒开关与目标阈值（70~95，默认 80）
    public var chargeTargetReminderEnabled: Bool
    public var chargeTargetPercent: Int
    /// 防休眠倒计时自然结束通知提醒
    public var awakeCompletionReminderEnabled: Bool
    /// 当前激活的智能情境模式与自动切换开关
    public var activeSceneProfile: OmniSceneProfile?
    public var autoSwitchSceneProfileEnabled: Bool
    /// 全应用 8 套视觉氛围主题（同步作用于控制台、剪贴板浮窗、设置窗口、引导页与更新窗）
    public var visualTheme: OmniVisualTheme
    /// 菜单栏多胶囊自定义显示顺序（含主图标 `.primary`，支持拖拽与按钮重排）
    public var menuBarCapsuleOrder: [OmniMenuBarCapsuleKind]
    /// 刘海屏空间不足时按顺序末尾起自动收起可选胶囊（主图标永不收起）
    public var autoCollapseCapsulesForNotch: Bool
    /// AppleSMC 硬件充电上限写控（需启用 TorusPowerHelper 特权助手并拥有内置电池）
    public var hardwareChargeLimitEnabled: Bool
    public var hardwareChargeLimitPercent: Int
    public var hardwareChargeLimitStatus: OmniHardwareChargeLimitStatus
    /// 工作台插电情境模式首选音频输出设备 UID
    public var deskPreferredAudioOutputUID: String?
    /// 菜单栏与 Dock 主图标视觉原型样式（默认 `.prismCapsule` 棱镜双轨胶囊）
    public var primaryIconStyle: OmniPrimaryIconStyle
    /// 条件 → 动作自动化联动规则列表（默认模板全部关闭，由用户按需启用）
    public var automationRules: [OmniAutomationRule]
    /// 当前首选展示的本地 JSON 插件 ID（nil 时按字母序取首个有效插件）
    public var preferredLocalPluginID: String?
    /// 用户保存的多外接屏与音频工作台快照
    public var deskProfiles: [OmniDeskProfile]
    /// 最近一次手动或自动激活的工作台快照 ID
    public var activeDeskProfileID: UUID?
    /// 是否开启按前台应用自动切换系统输入法
    public var autoSwitchInputSourceEnabled: Bool
    /// 是否在状态栏顶部展示非激活 Live HUD 状态胶囊提示
    public var showsLiveHUDFeedback: Bool
    /// 当前专注计时器运行快照（瞬态运行状态，不写入磁盘偏好）
    public var focusTimer: OmniFocusTimerSnapshot
    /// 麦克风与摄像头实时隐私占用状态（瞬态硬件状态，不写入磁盘偏好）
    public var privacyState: OmniPrivacyHardwareState
    /// 是否在控制台顶部显示近期日历日程与一键入会提示（默认关闭）
    public var showsUpcomingMeetings: Bool
    /// 是否在正在播放详情页启用可选同步歌词检索（默认关闭，严格零默认联网）
    public var enablesSyncedLyrics: Bool
    /// 今日近期日程条目快照（瞬态，不写入磁盘偏好）
    public var upcomingMeetings: [OmniUpcomingMeetingItem]
    /// 状态面板打开入场动画风格
    public var panelOpenAnimation: OmniPanelOpenAnimation
    /// 已用内存统计是否计入可清除内存 (Purgeable)
    public var includesPurgeableInUsedMemory: Bool
    /// 按应用自动切换输入法规则列表
    public var appInputSourceRules: [OmniAppInputSourceRule]

    public init(
        batteryLevel: Double = 1.0,
        isCharging: Bool = false,
        isPluggedIn: Bool = true,
        isTemporaryFullChargeActive: Bool = false,
        isLowPowerModeEnabled: Bool = false,
        isHighPowerModeEnabled: Bool = false,
        highPowerModeSupported: Bool = false,
        isClamshellSleepDisabled: Bool = false,
        privilegedHelperStatus: OmniPrivilegedHelperStatus = .notRegistered,
        adapterRatingWatts: Int? = nil,
        remainingMinutesEstimate: Int? = nil,
        wattage: Double? = nil,
        batteryHealthPercent: Int? = 100,
        cycleCount: Int? = nil,
        batteryVoltageVolts: Double? = nil,
        batteryAmperageMilliamps: Int? = nil,
        batteryCondition: String? = nil,
        batteryTemperatureCelsius: Double? = nil,
        isInternalBatteryPresent: Bool = true,
        outerRingSource: OmniOuterRingSource = .systemBattery,
        powerFlow: OmniBatteryPowerFlow? = nil,
        highEnergyApps: [OmniHighEnergyAppItem] = [],
        bytesInPerSec: UInt64 = 0,
        bytesOutPerSec: UInt64 = 0,
        peakBytesInPerSec: UInt64 = 0,
        downloadHistory: [Double] = Array(repeating: 0, count: 24),
        uploadHistory: [Double] = Array(repeating: 0, count: 24),
        activeInterfaceType: InterfaceType = .wifi,
        activeInterfaceName: String = "en0",
        localIPAddress: String? = nil,
        isVPNConnected: Bool = false,
        vpnDetails: OmniVPNProxyDetails = OmniVPNProxyDetails(),
        wifiPowerOn: Bool = true,
        ssid: String? = nil,
        rssi: Int? = nil,
        wifiNetworks: [OmniWiFiNetworkItem] = [],
        linkDetails: OmniNetworkLinkDetails = OmniNetworkLinkDetails(),
        wifiKnownSSIDs: Set<String> = [],
        wifiScanState: OmniWiFiScanState = OmniWiFiScanState(),
        wifiLinkState: OmniWiFiLinkState = .unavailable,
        wifiServiceActive: Bool = false,
        masterVolume: Double = 0.5,
        isMuted: Bool = false,
        currentOutputDeviceName: String = "Built-in Output",
        isBluetoothAudioOutputActive: Bool = false,
        outputDevices: [OmniAudioOutputDevice] = [],
        inputVolume: Double = 0.75,
        isInputMuted: Bool = false,
        isMicrophoneInUse: Bool = false,
        currentInputDeviceName: String = "Built-in Microphone",
        inputDevices: [OmniAudioInputDevice] = [],
        bluetoothRadioPoweredOn: Bool = true,
        bluetoothAuthorization: OmniBluetoothAuthorization = .notDetermined,
        connectedPeripherals: [OmniPeripheralInfo] = [],
        isScanningPeripherals: Bool = false,
        currentInputSourceLabel: String = "A",
        currentInputSourceName: String = "ABC",
        inputSources: [OmniInputSourceItem] = [],
        isAwakeEngaged: Bool = false,
        awakeRemainingSeconds: Int? = nil,
        awakeTotalSeconds: Int? = nil,
        awakeSelectedDuration: Int? = 3600,
        awakeMode: OmniAwakeMode = .lockScreenAllowed,
        failsafeThresholdPercent: Int = 20,
        ddcDisplays: [OmniDDCDisplayInfo] = [],
        builtinDisplayID: UInt32? = nil,
        builtinDisplayName: String? = nil,
        builtinDisplayBrightness: Double? = nil,
        isBetterDisplayRunning: Bool = false,
        hiddenDisplayIDs: [UInt32] = [],
        hiddenAudioOutputUIDs: [String] = [],
        audioOutputOrderUIDs: [String] = [],
        hiddenAudioInputUIDs: [String] = [],
        audioInputOrderUIDs: [String] = [],
        hiddenBluetoothDeviceIDs: [String] = [],
        bluetoothDeviceOrderIDs: [String] = [],
        slotMapping: OmniSlotMapping = OmniSlotMapping(),
        iconPlacement: OmniIconPlacement = .both,
        iconSizePt: Double = 24.0,
        ringStrokeStyle: OmniRingStrokeStyle = .regular,
        dockBackgroundStyle: OmniDockBackgroundStyle = .brand,
        accentTheme: OmniAccentTheme = .cobalt,
        panelSizePreset: OmniPanelSizePreset = .panoramic,
        volumeIndicatorStyle: OmniVolumeIndicatorStyle = .dots,
        showsBatteryPercentageInTopGap: Bool = true,
        showsChargingBoltInTopGap: Bool = true,
        usesSplitArcForTopGap: Bool = false,
        showsChargingAnimation: Bool = false,
        chargingAnimationPhase: Double = 0.0,
        showsVitalsCapsule: Bool = false,
        showsFocusMicCapsule: Bool = false,
        showsClipboardCapsule: Bool = false,
        showsCPUCapsule: Bool = false,
        showsGPUCapsule: Bool = false,
        showsMemoryCapsule: Bool = false,
        showsNetworkCapsule: Bool = false,
        showsTemperatureCapsule: Bool = false,
        showsFPSCapsule: Bool = false,
        showsDiskCapsule: Bool = false,
        showsPowerCapsule: Bool = false,
        showsPluginCapsule: Bool = false,
        showsNowPlayingCapsule: Bool = false,
        showsWorkBreakCapsule: Bool = false,
        showsNowPlayingMediaBar: Bool = true,
        readsRunningMediaTrackInfo: Bool = false,
        nowPlaying: OmniNowPlayingSnapshot = .empty,
        capsuleSpacingPreset: OmniCapsuleSpacingPreset = .compact,
        hardwareRefreshSchedule: OmniHardwareRefreshSchedule = .default,
        speedUnitStyle: OmniSpeedUnitStyle = .compact,
        expandsHighEnergyAppsList: Bool = false,
        localPluginSnapshot: OmniLocalIconPluginSnapshot? = nil,
        clipboardPreferences: OmniClipboardPreferences? = nil,
        clipboardHistoryLimit: Int = 200,
        clipboardSearchMode: OmniClipboardSearchMode = .mixed,
        ignoresRemoteClipboard: Bool = false,
        pastesAutomaticallyOnClipboardSelect: Bool = false,
        systemVitals: OmniSystemVitalsSnapshot = OmniSystemVitalsSnapshot(),
        invertsScrollWheelVolumeDirection: Bool = false,
        fullRingThresholdPercent: Int = 100,
        lowBatteryRedThresholdPercent: Int = 20,
        usesBluetoothAudioIconTakeover: Bool = false,
        usesBluetoothVolumeBlueTint: Bool = true,
        bluetoothVolumeTintMode: OmniBluetoothVolumeTintMode = .systemBlue,
        bluetoothTakeoverGlyph: OmniBluetoothTakeoverGlyph = .auto,
        remembersLastPanelRoute: Bool = false,
        panelBackdropStyle: OmniPanelBackdropStyle = .glass,
        liquidGlassIntensity: Double = OmniLiquidGlassProfile.defaultGlassTransparency,
        preferredReleaseMirror: OmniReleaseMirror = .direct,
        showsPeripheralBatteryPercentage: Bool = true,
        maxVisibleBluetoothDevices: Int = 4,
        enablesScrollWheelVolumeControl: Bool = false,
        playsScrollWheelFeedbackSound: Bool = false,
        maxVisibleAudioDevices: Int = 3,
        showsLocalIPInNetworkCard: Bool = true,
        showsPowerFlowInBatteryCard: Bool = true,
        showsHighEnergyAppsInBatteryDetails: Bool = true,
        airPodsOuterRingDualSplit: Bool = true,
        networkIndicatorCapMbps: Double = 100.0,
        showsTemperatureMonitoring: Bool = true,
        externalDisplayBackendMode: OmniExternalDisplayBackendMode = .auto,
        customIconColors: OmniIconCustomColors = .empty,
        enabledPopupSections: [OmniPopupSection] = OmniPopupSection.defaultEnabledSections,
        popupSectionOrder: [OmniPopupSection] = OmniPopupSection.defaultOrder,
        usesStatusBasedArcColor: Bool = true,
        wifiIconScalePercent: Int = 100,
        bluetoothIconScalePercent: Int = 100,
        prefersNetworkIssueOverBluetoothIcon: Bool = true,
        alwaysExpandsAudioDeviceList: Bool = false,
        hardwareRefreshIntervalSeconds: Int = 10,
        scrollWheelStepPercent: Int = 10,
        usesZhongForPinyinLabel: Bool = false,
        confirmsWiFiPowerOff: Bool = true,
        rightClickAction: OmniRightClickAction = .contextMenu,
        enablesHoverToOpenPanel: Bool = true,
        hoverEnabledCapsules: Set<OmniMenuBarCapsuleKind>? = nil,
        hoverAutoDismissesOnMouseLeave: Bool = OmniHoverPreviewPolicy.defaultAutoDismissesOnMouseLeave,
        hoverOpenDelayMs: Int = OmniHoverPreviewPolicy.initialOpenDelayMilliseconds,
        batteryRefreshIntervalSeconds: Int = 20,
        autoCheckUpdatesEnabled: Bool = true,
        skippedUpdateVersion: String? = nil,
        peripheralLowBatteryAlertEnabled: Bool = true,
        peripheralLowBatteryThresholdPercent: Int = 15,
        chargeTargetReminderEnabled: Bool = false,
        chargeTargetPercent: Int = 80,
        awakeCompletionReminderEnabled: Bool = true,
        activeSceneProfile: OmniSceneProfile? = nil,
        autoSwitchSceneProfileEnabled: Bool = false,
        visualTheme: OmniVisualTheme = .classic,
        menuBarCapsuleOrder: [OmniMenuBarCapsuleKind] = OmniMenuBarCapsuleKind.defaultDisplayOrder,
        autoCollapseCapsulesForNotch: Bool = false,
        hardwareChargeLimitEnabled: Bool = false,
        hardwareChargeLimitPercent: Int = 80,
        hardwareChargeLimitStatus: OmniHardwareChargeLimitStatus = OmniHardwareChargeLimitStatus(),
        deskPreferredAudioOutputUID: String? = nil,
        primaryIconStyle: OmniPrimaryIconStyle = .prismCapsule,
        automationRules: [OmniAutomationRule] = OmniAutomationRule.defaultTemplates,
        preferredLocalPluginID: String? = nil,
        deskProfiles: [OmniDeskProfile] = [],
        activeDeskProfileID: UUID? = nil,
        autoSwitchInputSourceEnabled: Bool = false,
        appInputSourceRules: [OmniAppInputSourceRule] = [],
        showsLiveHUDFeedback: Bool = true,
        focusTimer: OmniFocusTimerSnapshot = .idle,
        privacyState: OmniPrivacyHardwareState = OmniPrivacyHardwareState(),
        showsUpcomingMeetings: Bool = false,
        enablesSyncedLyrics: Bool = false,
        upcomingMeetings: [OmniUpcomingMeetingItem] = [],
        panelOpenAnimation: OmniPanelOpenAnimation = .fade,
        includesPurgeableInUsedMemory: Bool = false
    ) {
        self.batteryLevel = max(0.0, min(1.0, batteryLevel))
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.isTemporaryFullChargeActive = isTemporaryFullChargeActive
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.isHighPowerModeEnabled = isHighPowerModeEnabled
        self.highPowerModeSupported = highPowerModeSupported
        self.isClamshellSleepDisabled = isClamshellSleepDisabled
        self.privilegedHelperStatus = privilegedHelperStatus
        self.adapterRatingWatts = adapterRatingWatts
        self.remainingMinutesEstimate = remainingMinutesEstimate
        self.wattage = wattage
        self.batteryHealthPercent = batteryHealthPercent
        self.cycleCount = cycleCount
        self.batteryVoltageVolts = batteryVoltageVolts
        self.batteryAmperageMilliamps = batteryAmperageMilliamps
        self.batteryCondition = batteryCondition
        self.batteryTemperatureCelsius = batteryTemperatureCelsius
        self.isInternalBatteryPresent = isInternalBatteryPresent
        self.outerRingSource = outerRingSource
        self.powerFlow = powerFlow
        self.highEnergyApps = highEnergyApps
        self.bytesInPerSec = bytesInPerSec
        self.bytesOutPerSec = bytesOutPerSec
        self.peakBytesInPerSec = peakBytesInPerSec
        self.downloadHistory = downloadHistory
        self.uploadHistory = uploadHistory
        self.activeInterfaceType = activeInterfaceType
        self.activeInterfaceName = activeInterfaceName
        self.localIPAddress = localIPAddress
        self.isVPNConnected = isVPNConnected
        self.vpnDetails = vpnDetails
        self.wifiPowerOn = wifiPowerOn
        self.ssid = ssid
        self.rssi = rssi
        self.wifiNetworks = wifiNetworks
        self.linkDetails = linkDetails
        self.wifiKnownSSIDs = wifiKnownSSIDs
        self.wifiScanState = wifiScanState
        self.wifiLinkState = wifiLinkState
        self.wifiServiceActive = wifiServiceActive
        self.masterVolume = max(0.0, min(1.0, masterVolume))
        self.isMuted = isMuted
        self.currentOutputDeviceName = currentOutputDeviceName
        self.isBluetoothAudioOutputActive = isBluetoothAudioOutputActive
        self.outputDevices = outputDevices
        self.inputVolume = max(0.0, min(1.0, inputVolume))
        self.isInputMuted = isInputMuted
        self.isMicrophoneInUse = isMicrophoneInUse
        self.currentInputDeviceName = currentInputDeviceName
        self.inputDevices = inputDevices
        self.bluetoothRadioPoweredOn = bluetoothRadioPoweredOn
        self.bluetoothAuthorization = bluetoothAuthorization
        self.connectedPeripherals = connectedPeripherals
        self.isScanningPeripherals = isScanningPeripherals
        self.currentInputSourceLabel = currentInputSourceLabel
        self.currentInputSourceName = currentInputSourceName
        self.inputSources = inputSources
        self.isAwakeEngaged = isAwakeEngaged
        self.awakeRemainingSeconds = awakeRemainingSeconds
        self.awakeTotalSeconds = awakeTotalSeconds
        self.awakeSelectedDuration = awakeSelectedDuration
        self.awakeMode = awakeMode
        self.failsafeThresholdPercent = max(5, min(50, failsafeThresholdPercent))
        self.ddcDisplays = ddcDisplays
        self.builtinDisplayID = builtinDisplayID
        self.builtinDisplayName = builtinDisplayName
        self.builtinDisplayBrightness = builtinDisplayBrightness.map { max(0.0, min(1.0, $0)) }
        self.isBetterDisplayRunning = isBetterDisplayRunning
        self.hiddenDisplayIDs = hiddenDisplayIDs
        self.hiddenAudioOutputUIDs = hiddenAudioOutputUIDs
        self.audioOutputOrderUIDs = audioOutputOrderUIDs
        self.hiddenAudioInputUIDs = hiddenAudioInputUIDs
        self.audioInputOrderUIDs = audioInputOrderUIDs
        self.hiddenBluetoothDeviceIDs = hiddenBluetoothDeviceIDs
        self.bluetoothDeviceOrderIDs = bluetoothDeviceOrderIDs
        self.slotMapping = slotMapping
        self.iconPlacement = iconPlacement
        self.iconSizePt = max(16.0, min(36.0, iconSizePt))
        self.ringStrokeStyle = ringStrokeStyle
        self.dockBackgroundStyle = dockBackgroundStyle
        self.accentTheme = accentTheme
        self.panelSizePreset = panelSizePreset
        self.volumeIndicatorStyle = volumeIndicatorStyle
        self.showsBatteryPercentageInTopGap = showsBatteryPercentageInTopGap
        self.showsChargingBoltInTopGap = showsChargingBoltInTopGap
        self.usesSplitArcForTopGap = usesSplitArcForTopGap
        self.showsChargingAnimation = showsChargingAnimation
        self.chargingAnimationPhase = chargingAnimationPhase
        self.showsVitalsCapsule = showsVitalsCapsule
        self.showsFocusMicCapsule = showsFocusMicCapsule
        self.showsClipboardCapsule = showsClipboardCapsule
        self.showsCPUCapsule = showsCPUCapsule
        self.showsGPUCapsule = showsGPUCapsule
        self.showsMemoryCapsule = showsMemoryCapsule
        self.showsNetworkCapsule = showsNetworkCapsule
        self.showsTemperatureCapsule = showsTemperatureCapsule
        self.showsFPSCapsule = showsFPSCapsule
        self.showsDiskCapsule = showsDiskCapsule
        self.showsPowerCapsule = showsPowerCapsule
        self.showsPluginCapsule = showsPluginCapsule
        self.showsNowPlayingCapsule = showsNowPlayingCapsule
        self.showsWorkBreakCapsule = showsWorkBreakCapsule
        self.showsNowPlayingMediaBar = showsNowPlayingMediaBar
        self.readsRunningMediaTrackInfo = readsRunningMediaTrackInfo
        self.nowPlaying = nowPlaying
        self.capsuleSpacingPreset = capsuleSpacingPreset
        self.hardwareRefreshSchedule = hardwareRefreshSchedule.clamped()
        self.speedUnitStyle = speedUnitStyle
        self.expandsHighEnergyAppsList = expandsHighEnergyAppsList
        self.localPluginSnapshot = localPluginSnapshot
        if let clipboardPreferences {
            self.clipboardPreferences = clipboardPreferences
        } else {
            self.clipboardPreferences = OmniClipboardPreferences(
                historyLimit: clipboardHistoryLimit,
                searchMode: clipboardSearchMode,
                pasteByDefault: pastesAutomaticallyOnClipboardSelect,
                ignoresRemoteClipboard: ignoresRemoteClipboard
            )
        }
        self.systemVitals = systemVitals
        self.invertsScrollWheelVolumeDirection = invertsScrollWheelVolumeDirection
        self.fullRingThresholdPercent = max(50, min(100, fullRingThresholdPercent))
        self.lowBatteryRedThresholdPercent = max(5, min(45, lowBatteryRedThresholdPercent))
        self.usesBluetoothAudioIconTakeover = usesBluetoothAudioIconTakeover
        self.usesBluetoothVolumeBlueTint = (bluetoothVolumeTintMode == .monochrome) ? false : usesBluetoothVolumeBlueTint
        self.bluetoothVolumeTintMode = (bluetoothVolumeTintMode == .systemBlue && !usesBluetoothVolumeBlueTint) ? .monochrome : bluetoothVolumeTintMode
        self.bluetoothTakeoverGlyph = bluetoothTakeoverGlyph
        self.remembersLastPanelRoute = remembersLastPanelRoute
        self.panelBackdropStyle = panelBackdropStyle
        self.liquidGlassIntensity = max(0.0, min(OmniLiquidGlassProfile.maxGlassTransparency, liquidGlassIntensity))
        self.preferredReleaseMirror = preferredReleaseMirror
        self.showsPeripheralBatteryPercentage = showsPeripheralBatteryPercentage
        self.maxVisibleBluetoothDevices = max(2, min(8, maxVisibleBluetoothDevices))
        self.enablesScrollWheelVolumeControl = enablesScrollWheelVolumeControl
        self.playsScrollWheelFeedbackSound = playsScrollWheelFeedbackSound
        self.maxVisibleAudioDevices = max(2, min(8, maxVisibleAudioDevices))
        self.showsLocalIPInNetworkCard = showsLocalIPInNetworkCard
        self.showsPowerFlowInBatteryCard = showsPowerFlowInBatteryCard
        self.showsHighEnergyAppsInBatteryDetails = showsHighEnergyAppsInBatteryDetails
        self.airPodsOuterRingDualSplit = airPodsOuterRingDualSplit
        self.networkIndicatorCapMbps = max(10.0, min(2000.0, networkIndicatorCapMbps))
        self.showsTemperatureMonitoring = showsTemperatureMonitoring
        self.externalDisplayBackendMode = externalDisplayBackendMode
        self.customIconColors = customIconColors
        self.usesStatusBasedArcColor = usesStatusBasedArcColor
        self.wifiIconScalePercent = max(100, min(180, wifiIconScalePercent))
        self.bluetoothIconScalePercent = max(100, min(180, bluetoothIconScalePercent))
        self.prefersNetworkIssueOverBluetoothIcon = prefersNetworkIssueOverBluetoothIcon
        self.alwaysExpandsAudioDeviceList = alwaysExpandsAudioDeviceList
        self.hardwareRefreshIntervalSeconds = max(5, min(60, hardwareRefreshIntervalSeconds))
        self.scrollWheelStepPercent = max(1, min(20, scrollWheelStepPercent))
        self.usesZhongForPinyinLabel = usesZhongForPinyinLabel
        self.confirmsWiFiPowerOff = confirmsWiFiPowerOff
        self.rightClickAction = rightClickAction
        let resolvedHoverCapsules = hoverEnabledCapsules
            ?? (enablesHoverToOpenPanel ? OmniMenuBarCapsuleKind.defaultHoverEnabledCapsules : [])
        self.hoverEnabledCapsules = resolvedHoverCapsules
        self.enablesHoverToOpenPanel = resolvedHoverCapsules.contains(.primary)
        self.hoverAutoDismissesOnMouseLeave = hoverAutoDismissesOnMouseLeave
        self.hoverOpenDelayMs = OmniHoverPreviewPolicy.clampedOpenDelayMilliseconds(hoverOpenDelayMs)
        self.batteryRefreshIntervalSeconds = max(5, min(60, batteryRefreshIntervalSeconds))
        self.enabledPopupSections = enabledPopupSections
        self.popupSectionOrder = popupSectionOrder
        self.autoCheckUpdatesEnabled = autoCheckUpdatesEnabled
        self.skippedUpdateVersion = skippedUpdateVersion
        self.peripheralLowBatteryAlertEnabled = peripheralLowBatteryAlertEnabled
        self.peripheralLowBatteryThresholdPercent = max(5, min(50, peripheralLowBatteryThresholdPercent))
        self.chargeTargetReminderEnabled = chargeTargetReminderEnabled
        self.chargeTargetPercent = max(60, min(95, chargeTargetPercent))
        self.awakeCompletionReminderEnabled = awakeCompletionReminderEnabled
        self.activeSceneProfile = activeSceneProfile
        self.autoSwitchSceneProfileEnabled = autoSwitchSceneProfileEnabled
        self.visualTheme = visualTheme
        self.menuBarCapsuleOrder = OmniMenuBarCapsuleOrder.normalized(menuBarCapsuleOrder)
        self.autoCollapseCapsulesForNotch = autoCollapseCapsulesForNotch
        self.hardwareChargeLimitEnabled = hardwareChargeLimitEnabled
        self.hardwareChargeLimitPercent = max(50, min(95, hardwareChargeLimitPercent))
        self.hardwareChargeLimitStatus = hardwareChargeLimitStatus
        self.deskPreferredAudioOutputUID = deskPreferredAudioOutputUID
        self.primaryIconStyle = primaryIconStyle
        self.automationRules = automationRules
        self.preferredLocalPluginID = preferredLocalPluginID
        self.deskProfiles = deskProfiles
        self.activeDeskProfileID = activeDeskProfileID
        self.autoSwitchInputSourceEnabled = autoSwitchInputSourceEnabled
        self.appInputSourceRules = appInputSourceRules
        self.showsLiveHUDFeedback = showsLiveHUDFeedback
        self.focusTimer = focusTimer
        self.privacyState = privacyState
        self.showsUpcomingMeetings = showsUpcomingMeetings
        self.enablesSyncedLyrics = enablesSyncedLyrics
        self.upcomingMeetings = upcomingMeetings
        self.panelOpenAnimation = panelOpenAnimation
        self.includesPurgeableInUsedMemory = includesPurgeableInUsedMemory
    }

    /// 当前菜单栏按用户自定义从左到右顺序激活的合体胶囊集合
    public var activeMenuBarCapsules: [OmniMenuBarCapsuleKind] {
        let ordered = OmniMenuBarCapsuleOrder.normalized(menuBarCapsuleOrder)
        let active = ordered.filter { isCapsuleEnabled($0) }
        return active.isEmpty ? [.primary] : active
    }

    /// 任一性能/温度/FPS/磁盘类多胶囊启用时，需要后台持续性能遥测采样
    public var requiresContinuousVitalsCapsules: Bool {
        showsVitalsCapsule
            || showsCPUCapsule
            || showsGPUCapsule
            || showsMemoryCapsule
            || showsTemperatureCapsule
            || showsFPSCapsule
            || showsDiskCapsule
    }

    public func isCapsuleEnabled(_ kind: OmniMenuBarCapsuleKind) -> Bool {
        switch kind {
        case .clipboard: return showsClipboardCapsule
        case .focusMic: return showsFocusMicCapsule
        case .vitals: return showsVitalsCapsule
        case .cpu: return showsCPUCapsule
        case .gpu: return showsGPUCapsule
        case .memory: return showsMemoryCapsule
        case .network: return showsNetworkCapsule
        case .temperature: return showsTemperatureCapsule
        case .fps: return showsFPSCapsule
        case .disk: return showsDiskCapsule
        case .power: return showsPowerCapsule
        case .plugin: return showsPluginCapsule
        case .nowPlaying: return showsNowPlayingCapsule
        case .workBreak: return showsWorkBreakCapsule
        case .primary: return true
        }
    }

    public mutating func setCapsuleEnabled(_ kind: OmniMenuBarCapsuleKind, _ enabled: Bool) {
        let wasEnabled = isCapsuleEnabled(kind)
        switch kind {
        case .clipboard: showsClipboardCapsule = enabled
        case .focusMic: showsFocusMicCapsule = enabled
        case .vitals: showsVitalsCapsule = enabled
        case .cpu: showsCPUCapsule = enabled
        case .gpu: showsGPUCapsule = enabled
        case .memory: showsMemoryCapsule = enabled
        case .network: showsNetworkCapsule = enabled
        case .temperature: showsTemperatureCapsule = enabled
        case .fps: showsFPSCapsule = enabled
        case .disk: showsDiskCapsule = enabled
        case .power: showsPowerCapsule = enabled
        case .plugin: showsPluginCapsule = enabled
        case .nowPlaying: showsNowPlayingCapsule = enabled
        case .workBreak: showsWorkBreakCapsule = enabled
        case .primary: break
        }
        // 开启胶囊图标时自动联动开启其悬停预览开关；用户可再单独关闭悬停开关
        if kind != .primary && enabled && !wasEnabled {
            setHoverPreviewEnabled(true, for: kind)
        }
    }

    /// 查询指定菜单栏图标/胶囊是否开启「鼠标悬停预览展开」
    public func isHoverPreviewEnabled(for kind: OmniMenuBarCapsuleKind) -> Bool {
        OmniHoverPreviewPolicy.isHoverEnabled(for: kind, enabledCapsules: hoverEnabledCapsules)
    }

    /// 设置指定菜单栏图标/胶囊的「鼠标悬停预览展开」开关，并保持主图标开关字段同步
    public mutating func setHoverPreviewEnabled(_ enabled: Bool, for kind: OmniMenuBarCapsuleKind) {
        hoverEnabledCapsules = OmniHoverPreviewPolicy.updatedCapsules(
            hoverEnabledCapsules,
            setting: kind,
            enabled: enabled
        )
        enablesHoverToOpenPanel = hoverEnabledCapsules.contains(.primary)
    }

    /// 一键应用多胶囊场景预设
    public mutating func applyCapsulePreset(_ preset: OmniCapsulePreset) {
        let targets = preset.enabledOptionalCapsules
        for kind in OmniMenuBarCapsuleKind.optionalKinds {
            setCapsuleEnabled(kind, targets.contains(kind))
        }
    }

    /// 剥离每秒跳动的高频硬件遥测字段（仅用于判断设置窗/浮窗等非主面板 UI 是否需要重绘）
    public func canonicalizedForNonTelemetryDiff() -> OmniSceneState {
        var copy = self
        copy.remainingMinutesEstimate = nil
        copy.wattage = nil
        copy.batteryVoltageVolts = nil
        copy.batteryAmperageMilliamps = nil
        copy.batteryTemperatureCelsius = nil
        copy.powerFlow = nil
        copy.highEnergyApps = []
        copy.bytesInPerSec = 0
        copy.bytesOutPerSec = 0
        copy.peakBytesInPerSec = 0
        copy.downloadHistory = []
        copy.uploadHistory = []
        copy.awakeRemainingSeconds = nil
        copy.chargingAnimationPhase = 0
        copy.nowPlaying.positionSeconds = nil
        copy.nowPlaying.durationSeconds = nil
        copy.nowPlaying.sampleDate = .distantPast
        copy.systemVitals = OmniSystemVitalsSnapshot()
        return copy
    }

    /// 判断两份状态除高频遥测数字之外是否存在设置、外观、开关、设备拓扑或媒体元信息变化
    public func differsBeyondHighFrequencyTelemetry(from other: OmniSceneState) -> Bool {
        canonicalizedForNonTelemetryDiff() != other.canonicalizedForNonTelemetryDiff()
    }
}

/// 菜单栏图标右键快捷动作配置
public enum OmniRightClickAction: String, CaseIterable, Identifiable, Codable, Sendable, Equatable, Hashable {
    case contextMenu
    case toggleMute
    case toggleMicMute
    case toggleAwake
    case toggleWiFi
    case refreshStatus
    case openSettings

    public var id: String { rawValue }
}

/// 剥离高频网速、秒级倒计时与呼吸相位的 Dock 专用渲染缓存 Key (OB-M3-03)
/// 彻底阻断高频调用 NSApp.dockTile.display() 导致的 WindowServer 跨进程重绘风暴
public struct OmniDockRenderKey: Sendable, Equatable, Hashable {
    public let batteryBucket: Int               // 按 5% 离散分桶 (0, 5, 10, ..., 100)
    public let isCharging: Bool
    public let isAwakeEngaged: Bool
    public let isMuted: Bool
    public let volumeBucket: Int                // 按 5% 离散分桶 (0, 5, ..., 100)
    public let volumeDotSteps: Int              // 四段音量圆点阶数 (0 ~ 4)，确保跨 25%/50%/75% 边界必重绘 Dock
    public let isBluetoothAudioOutputActive: Bool
    public let interfaceType: OmniSceneState.InterfaceType
    public let hasLowBatteryPeripheral: Bool
    public let dockBackgroundStyle: OmniDockBackgroundStyle
    public let iconPlacement: OmniIconPlacement
    public let volumeIndicatorStyle: OmniVolumeIndicatorStyle
    public let ringStrokeStyle: OmniRingStrokeStyle
    public let centerFocal: OmniSlotMapping.CenterFocalMetric
    public let currentInputSourceLabel: String
    public let fullRingThresholdPercent: Int
    public let lowBatteryRedThresholdPercent: Int
    public let showsChargingBoltInTopGap: Bool
    public let showsBatteryPercentageInTopGap: Bool
    public let usesBluetoothAudioIconTakeover: Bool
    public let usesBluetoothVolumeBlueTint: Bool
    public let usesStatusBasedArcColor: Bool
    public let wifiIconScalePercent: Int
    public let bluetoothIconScalePercent: Int
    public let prefersNetworkIssueOverBluetoothIcon: Bool
    public let isPluggedIn: Bool
    public let isLowPowerModeEnabled: Bool
    public let isInternalBatteryPresent: Bool
    public let outerRingSource: OmniOuterRingSource
    public let outerRingMetric: OmniSlotMapping.OuterRingMetric
    public let baseIndicatorMetric: OmniSlotMapping.BaseIndicatorMetric
    public let fallbackOuterRing: OmniSlotMapping.OuterRingMetric?
    public let fallbackCenterFocal: OmniSlotMapping.CenterFocalMetric?
    public let fallbackBaseIndicator: OmniSlotMapping.BaseIndicatorMetric?
    public let wifiPowerOn: Bool
    public let wifiSignalLevel: Int                 // 0 ~ 3 离散格数
    public let airPodsLeftBucket: Int?              // 按 5% 离散分桶，未连接或缺失时为 nil
    public let airPodsRightBucket: Int?
    public let ddcBrightnessBucket: Int?            // 首个未隐藏且支持 DDC 的外接屏亮度按 5% 分桶
    public let cpuLoadBucket: Int?                  // 仅当主外环/备用外环/底槽映射为 .cpuLoad 时按 5% 分桶
    public let memoryUsageBucket: Int?              // 仅当外环或底槽映射为 .memoryUsage 时按 5% 分桶
    public let gpuLoadBucket: Int?                  // 仅当外环映射为 .gpuLoad 时按 5% 分桶
    public let thermalLoadBucket: Int?              // 仅当外环映射为 .thermalLoad 时按 5% 分桶
    public let usesSplitArcForTopGap: Bool
    public let airPodsOuterRingDualSplit: Bool
    public let networkBaseBucket: Int?
    public let bluetoothVolumeTintMode: OmniBluetoothVolumeTintMode
    public let bluetoothTakeoverGlyph: OmniBluetoothTakeoverGlyph
    public let accentTheme: OmniAccentTheme
    public let visualTheme: OmniVisualTheme
    public let customIconColors: OmniIconCustomColors
    public let primaryIconStyle: OmniPrimaryIconStyle

    public init(from scene: OmniSceneState) {
        self.batteryBucket = Int((scene.batteryLevel * 100.0).rounded() / 5.0) * 5
        self.isCharging = scene.isCharging
        self.isAwakeEngaged = scene.isAwakeEngaged
        self.isMuted = scene.isMuted
        self.volumeBucket = Int((scene.masterVolume * 100.0).rounded() / 5.0) * 5
        self.volumeDotSteps = OmniWidgetRenderer.volumeDotCount(fraction: scene.masterVolume, isMuted: scene.isMuted)
        self.isBluetoothAudioOutputActive = scene.isBluetoothAudioOutputActive
        self.interfaceType = scene.activeInterfaceType
        self.hasLowBatteryPeripheral = scene.connectedPeripherals.contains {
            guard let lowest = $0.lowestComponentPercent else { return false }
            return lowest < 15
        }
        self.dockBackgroundStyle = scene.dockBackgroundStyle
        self.iconPlacement = scene.iconPlacement
        self.volumeIndicatorStyle = scene.volumeIndicatorStyle
        self.ringStrokeStyle = scene.ringStrokeStyle
        self.centerFocal = scene.slotMapping.centerFocal
        self.currentInputSourceLabel = scene.currentInputSourceLabel
        self.fullRingThresholdPercent = scene.fullRingThresholdPercent
        self.lowBatteryRedThresholdPercent = scene.lowBatteryRedThresholdPercent
        self.showsChargingBoltInTopGap = scene.showsChargingBoltInTopGap
        self.showsBatteryPercentageInTopGap = scene.showsBatteryPercentageInTopGap
        self.usesBluetoothAudioIconTakeover = scene.usesBluetoothAudioIconTakeover
        self.usesBluetoothVolumeBlueTint = scene.usesBluetoothVolumeBlueTint
        self.usesStatusBasedArcColor = scene.usesStatusBasedArcColor
        self.wifiIconScalePercent = scene.wifiIconScalePercent
        self.bluetoothIconScalePercent = scene.bluetoothIconScalePercent
        self.prefersNetworkIssueOverBluetoothIcon = scene.prefersNetworkIssueOverBluetoothIcon
        self.isPluggedIn = scene.isPluggedIn
        self.isLowPowerModeEnabled = scene.isLowPowerModeEnabled
        self.isInternalBatteryPresent = scene.isInternalBatteryPresent
        self.outerRingSource = scene.outerRingSource
        self.outerRingMetric = scene.slotMapping.outerRing
        self.baseIndicatorMetric = scene.slotMapping.baseIndicator
        self.fallbackOuterRing = scene.slotMapping.fallbackOuterRing
        self.fallbackCenterFocal = scene.slotMapping.fallbackCenterFocal
        self.fallbackBaseIndicator = scene.slotMapping.fallbackBaseIndicator
        self.wifiPowerOn = scene.wifiPowerOn
        if !scene.wifiPowerOn || scene.activeInterfaceType == .disconnected {
            self.wifiSignalLevel = 0
        } else if let rssi = scene.rssi {
            if rssi >= -65 {
                self.wifiSignalLevel = 3
            } else if rssi >= -78 {
                self.wifiSignalLevel = 2
            } else {
                self.wifiSignalLevel = 1
            }
        } else {
            self.wifiSignalLevel = 0
        }
        let airPods = OmniWidgetRenderer.connectedAirPods(in: scene)
        self.airPodsLeftBucket = airPods?.leftBudPercent.map { Int((Double($0) / 5.0).rounded()) * 5 }
        self.airPodsRightBucket = airPods?.rightBudPercent.map { Int((Double($0) / 5.0).rounded()) * 5 }
        let hiddenSet = Set(scene.hiddenDisplayIDs)
        let activeDisplay = scene.ddcDisplays.first(where: { $0.isControlSupported && !hiddenSet.contains($0.id) })
            ?? scene.ddcDisplays.first(where: \.isControlSupported)
        self.ddcBrightnessBucket = activeDisplay.map {
            Int(($0.brightness * 100.0).rounded() / 5.0) * 5
        }
        let mapping = scene.slotMapping
        let tracksCPU = mapping.outerRing == .cpuLoad || mapping.fallbackOuterRing == .cpuLoad
            || mapping.baseIndicator == .cpuLoad || mapping.fallbackBaseIndicator == .cpuLoad
        self.cpuLoadBucket = tracksCPU ? Int((scene.systemVitals.cpuUsagePercent / 5.0).rounded()) * 5 : nil

        let tracksMem = mapping.outerRing == .memoryUsage || mapping.fallbackOuterRing == .memoryUsage
            || mapping.outerRing == .memoryPressure || mapping.fallbackOuterRing == .memoryPressure
            || mapping.baseIndicator == .memoryUsage || mapping.fallbackBaseIndicator == .memoryUsage
            || mapping.baseIndicator == .memoryPressure || mapping.fallbackBaseIndicator == .memoryPressure
        if tracksMem {
            let memPct: Double = {
                if (mapping.outerRing == .memoryPressure || mapping.fallbackOuterRing == .memoryPressure
                    || mapping.baseIndicator == .memoryPressure || mapping.fallbackBaseIndicator == .memoryPressure),
                   let pPct = scene.systemVitals.memoryPressurePercent {
                    return Double(pPct)
                }
                return scene.systemVitals.memoryUsedFraction * 100.0
            }()
            self.memoryUsageBucket = Int((memPct / 5.0).rounded()) * 5
        } else {
            self.memoryUsageBucket = nil
        }

        let tracksGPU = mapping.outerRing == .gpuLoad || mapping.fallbackOuterRing == .gpuLoad
            || mapping.baseIndicator == .gpuLoad || mapping.fallbackBaseIndicator == .gpuLoad
        self.gpuLoadBucket = tracksGPU ? scene.systemVitals.gpuUsagePercent.map { Int(($0 / 5.0).rounded()) * 5 } : nil

        let tracksThermal = mapping.outerRing == .thermalLoad || mapping.fallbackOuterRing == .thermalLoad
            || mapping.baseIndicator == .thermalLoad || mapping.fallbackBaseIndicator == .thermalLoad
        if tracksThermal, let temp = scene.systemVitals.primaryTemperatureCelsius {
            let pct = max(0.0, min(100.0, ((temp - 35.0) / 60.0) * 100.0))
            self.thermalLoadBucket = Int((pct / 5.0).rounded()) * 5
        } else {
            self.thermalLoadBucket = nil
        }

        let netRatio: Double? = {
            if mapping.baseIndicator == .networkDownload || mapping.fallbackBaseIndicator == .networkDownload {
                let mbps = Double(scene.bytesInPerSec) * 8.0 / 1_000_000.0
                return min(1.0, mbps / max(10.0, scene.networkIndicatorCapMbps))
            }
            if mapping.baseIndicator == .networkUpload || mapping.fallbackBaseIndicator == .networkUpload {
                let mbps = Double(scene.bytesOutPerSec) * 8.0 / 1_000_000.0
                return min(1.0, mbps / max(10.0, scene.networkIndicatorCapMbps))
            }
            return nil
        }()
        self.networkBaseBucket = netRatio.map { Int(($0 * 100.0 / 5.0).rounded()) * 5 }

        self.usesSplitArcForTopGap = scene.usesSplitArcForTopGap
        self.airPodsOuterRingDualSplit = scene.airPodsOuterRingDualSplit
        self.bluetoothVolumeTintMode = scene.bluetoothVolumeTintMode
        self.bluetoothTakeoverGlyph = scene.bluetoothTakeoverGlyph
        self.accentTheme = scene.accentTheme
        self.visualTheme = scene.visualTheme
        self.customIconColors = scene.customIconColors
        self.primaryIconStyle = scene.primaryIconStyle
    }
}
