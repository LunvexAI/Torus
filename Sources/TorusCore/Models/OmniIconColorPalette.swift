import Foundation

/// 无 AppKit 依赖的 `#RRGGBB` 十六进制色彩解析与规范化工具
public enum OmniHexColor: Sendable {
    public static func normalize(_ raw: String?) -> String? {
        guard var trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        if trimmed.hasPrefix("#") {
            trimmed.removeFirst()
        }
        guard trimmed.count == 6,
              trimmed.allSatisfy(\.isHexDigit) else {
            return nil
        }
        return "#" + trimmed.uppercased()
    }

    public static func components(from raw: String?) -> (red: Double, green: Double, blue: Double)? {
        guard let norm = normalize(raw) else { return nil }
        let hex = String(norm.dropFirst())
        guard let value = UInt32(hex, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return (r, g, b)
    }

    public static func format(red: Double, green: Double, blue: Double) -> String {
        let r = max(0, min(255, Int((red * 255.0).rounded())))
        let g = max(0, min(255, Int((green * 255.0).rounded())))
        let b = max(0, min(255, Int((blue * 255.0).rounded())))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

/// 无 AppKit 依赖的 Dock 图标主题强调调色盘（方案 A：底座微光/细边及常规态进度弧）
public enum OmniDockAccentPalette: Sendable {
    public static func rgba(
        for theme: OmniAccentTheme,
        darkBase: Bool
    ) -> (red: Double, green: Double, blue: Double) {
        switch theme {
        case .pine:
            return darkBase ? (0.204, 0.827, 0.600) : (0.020, 0.588, 0.412)
        case .teal:
            return darkBase ? (0.176, 0.831, 0.749) : (0.051, 0.580, 0.533)
        case .mono:
            return darkBase ? (0.898, 0.906, 0.922) : (0.122, 0.161, 0.216)
        case .cobalt:
            return darkBase ? (0.357, 0.616, 0.976) : (0.145, 0.388, 0.922)
        case .amber:
            return darkBase ? (0.910, 0.545, 0.157) : (0.788, 0.427, 0.071)
        }
    }
}

/// 统一图标设计器的 11 项自定义语义色彩覆盖（nil 表示沿用系统/主题默认色）
public struct OmniIconCustomColors: Codable, Equatable, Hashable, Sendable {
    public var chargingHex: String?
    public var pluggedInHex: String?
    public var lowBatteryHex: String?
    public var lowPowerHex: String?
    public var awakeHex: String?
    public var dischargingHex: String?
    public var airPodsLeftHex: String?
    public var airPodsRightHex: String?
    public var bluetoothGlyphHex: String?
    public var bluetoothVolumeHex: String?
    public var panelSliderHex: String?

    public static let empty = OmniIconCustomColors()

    public init(
        chargingHex: String? = nil,
        pluggedInHex: String? = nil,
        lowBatteryHex: String? = nil,
        lowPowerHex: String? = nil,
        awakeHex: String? = nil,
        dischargingHex: String? = nil,
        airPodsLeftHex: String? = nil,
        airPodsRightHex: String? = nil,
        bluetoothGlyphHex: String? = nil,
        bluetoothVolumeHex: String? = nil,
        panelSliderHex: String? = nil
    ) {
        self.chargingHex = OmniHexColor.normalize(chargingHex)
        self.pluggedInHex = OmniHexColor.normalize(pluggedInHex)
        self.lowBatteryHex = OmniHexColor.normalize(lowBatteryHex)
        self.lowPowerHex = OmniHexColor.normalize(lowPowerHex)
        self.awakeHex = OmniHexColor.normalize(awakeHex)
        self.dischargingHex = OmniHexColor.normalize(dischargingHex)
        self.airPodsLeftHex = OmniHexColor.normalize(airPodsLeftHex)
        self.airPodsRightHex = OmniHexColor.normalize(airPodsRightHex)
        self.bluetoothGlyphHex = OmniHexColor.normalize(bluetoothGlyphHex)
        self.bluetoothVolumeHex = OmniHexColor.normalize(bluetoothVolumeHex)
        self.panelSliderHex = OmniHexColor.normalize(panelSliderHex)
    }

    public var isCustomized: Bool {
        chargingHex != nil
            || pluggedInHex != nil
            || lowBatteryHex != nil
            || lowPowerHex != nil
            || awakeHex != nil
            || dischargingHex != nil
            || airPodsLeftHex != nil
            || airPodsRightHex != nil
            || bluetoothGlyphHex != nil
            || bluetoothVolumeHex != nil
            || panelSliderHex != nil
    }
}

/// 图标设计器的 10 种零 I/O 状态模拟器场景
public enum OmniIconPreviewScenario: String, CaseIterable, Identifiable, Sendable {
    case live
    case normal
    case charging
    case lowBattery
    case lowPower
    case awake
    case bluetoothAudio
    case wifiDisconnected
    case airPodsSplit
    case highLoad

    public var id: String { rawValue }

    /// 基于当前用户真实外观/槽位/自定义调色板生成纯内存预览场景（绝不写磁盘或触碰硬件）
    public func simulatedScene(base: OmniSceneState) -> OmniSceneState {
        var scene = base
        switch self {
        case .live:
            return scene
        case .normal:
            scene.outerRingSource = .systemBattery
            scene.slotMapping = OmniSlotMapping()
            scene.isInternalBatteryPresent = true
            scene.batteryLevel = 0.84
            scene.isCharging = false
            scene.isPluggedIn = true
            scene.isLowPowerModeEnabled = false
            scene.isAwakeEngaged = false
            scene.activeInterfaceType = .wifi
            scene.wifiPowerOn = true
            scene.rssi = -54
            scene.isBluetoothAudioOutputActive = false
            scene.masterVolume = 0.72
            scene.isMuted = false
            scene.bytesInPerSec = 3_250_000
            scene.wattage = 11.4
        case .charging:
            scene.outerRingSource = .systemBattery
            scene.slotMapping = OmniSlotMapping()
            scene.isInternalBatteryPresent = true
            scene.batteryLevel = 0.62
            scene.isCharging = true
            scene.isPluggedIn = true
            scene.isLowPowerModeEnabled = false
            scene.isAwakeEngaged = false
            scene.activeInterfaceType = .wifi
            scene.wifiPowerOn = true
            scene.rssi = -58
            scene.isBluetoothAudioOutputActive = false
            scene.masterVolume = 0.55
            scene.isMuted = false
        case .lowBattery:
            scene.outerRingSource = .systemBattery
            scene.slotMapping = OmniSlotMapping()
            scene.isInternalBatteryPresent = true
            scene.batteryLevel = 0.14
            scene.isCharging = false
            scene.isPluggedIn = false
            scene.isLowPowerModeEnabled = false
            scene.isAwakeEngaged = false
            scene.activeInterfaceType = .wifi
            scene.wifiPowerOn = true
            scene.rssi = -58
            scene.isBluetoothAudioOutputActive = false
            scene.masterVolume = 0.35
            scene.isMuted = false
        case .lowPower:
            scene.outerRingSource = .systemBattery
            scene.slotMapping = OmniSlotMapping()
            scene.isInternalBatteryPresent = true
            scene.batteryLevel = 0.48
            scene.isCharging = false
            scene.isPluggedIn = false
            scene.isLowPowerModeEnabled = true
            scene.isAwakeEngaged = false
            scene.activeInterfaceType = .wifi
            scene.wifiPowerOn = true
            scene.rssi = -56
            scene.isBluetoothAudioOutputActive = false
            scene.masterVolume = 0.45
            scene.isMuted = false
        case .awake:
            scene.outerRingSource = .systemBattery
            scene.slotMapping = OmniSlotMapping()
            scene.isInternalBatteryPresent = true
            scene.batteryLevel = 0.78
            scene.isCharging = false
            scene.isPluggedIn = true
            scene.isLowPowerModeEnabled = false
            scene.isAwakeEngaged = true
            scene.awakeRemainingSeconds = 2700
            scene.awakeTotalSeconds = 3600
            scene.activeInterfaceType = .wifi
            scene.wifiPowerOn = true
            scene.rssi = -54
            scene.isBluetoothAudioOutputActive = false
            scene.masterVolume = 0.65
            scene.isMuted = false
        case .bluetoothAudio:
            scene.outerRingSource = .systemBattery
            scene.slotMapping = OmniSlotMapping()
            scene.isInternalBatteryPresent = true
            scene.batteryLevel = 0.82
            scene.isCharging = false
            scene.isPluggedIn = true
            scene.isLowPowerModeEnabled = false
            scene.isAwakeEngaged = false
            scene.activeInterfaceType = .wifi
            scene.wifiPowerOn = true
            scene.rssi = -54
            scene.currentOutputDeviceName = "Bluetooth Audio"
            scene.isBluetoothAudioOutputActive = true
            scene.usesBluetoothAudioIconTakeover = true
            scene.bluetoothTakeoverGlyph = .bluetooth
            scene.masterVolume = 0.78
            scene.isMuted = false
        case .wifiDisconnected:
            scene.outerRingSource = .systemBattery
            scene.slotMapping = OmniSlotMapping()
            scene.isInternalBatteryPresent = true
            scene.batteryLevel = 0.76
            scene.isCharging = false
            scene.isPluggedIn = true
            scene.isLowPowerModeEnabled = false
            scene.isAwakeEngaged = false
            scene.isBluetoothAudioOutputActive = false
            scene.activeInterfaceType = .disconnected
            scene.wifiPowerOn = false
            scene.rssi = nil
            scene.masterVolume = 0.25
            scene.isMuted = false
        case .airPodsSplit:
            scene.slotMapping = OmniSlotMapping()
            scene.outerRingSource = .airPods
            scene.airPodsOuterRingDualSplit = true
            scene.isInternalBatteryPresent = true
            scene.isPluggedIn = false
            scene.isCharging = false
            scene.isLowPowerModeEnabled = false
            scene.connectedPeripherals = [
                OmniPeripheralInfo(
                    id: "DEMO-AIRPODS",
                    name: "AirPods Pro",
                    kind: .airPods,
                    isConnected: true,
                    batteryPercent: 60,
                    leftBudPercent: 90,
                    rightBudPercent: 35,
                    casePercent: 72
                )
            ]
            scene.isAwakeEngaged = false
            scene.usesBluetoothAudioIconTakeover = true
            scene.bluetoothTakeoverGlyph = .inEar
            scene.isBluetoothAudioOutputActive = true
            scene.currentOutputDeviceName = "AirPods Pro"
            scene.masterVolume = 0.68
            scene.isMuted = false
        case .highLoad:
            scene.outerRingSource = .systemBattery
            scene.slotMapping = OmniSlotMapping(
                outerRing: .cpuLoad,
                centerFocal: .liveSystemWatts,
                baseIndicator: .thermalLoad
            )
            scene.isInternalBatteryPresent = true
            scene.isPluggedIn = true
            scene.isCharging = false
            scene.isLowPowerModeEnabled = false
            scene.isAwakeEngaged = false
            scene.isBluetoothAudioOutputActive = false
            scene.systemVitals = OmniSystemVitalsSnapshot(
                cpuUsagePercent: 86,
                memoryTotalBytes: 32_000_000_000,
                memoryUsedBytes: 26_000_000_000,
                memoryPressure: .critical,
                gpuUsagePercent: 78,
                cpuTemperatureCelsius: 84,
                isSupported: true
            )
            scene.bytesInPerSec = 42_500_000
            scene.bytesOutPerSec = 11_200_000
            scene.wattage = 38.0
        }
        return scene
    }
}

/// 槽位命中与回退诊断器（向用户如实解释当前图标每个槽位渲染了哪个数据源）
public struct OmniIconSlotResolutionDiagnosis: Sendable, Equatable {
    public let outerPrimaryMetric: OmniSlotMapping.OuterRingMetric
    public let outerResolvedMetric: OmniSlotMapping.OuterRingMetric
    public let outerUsingFallback: Bool

    public let centerPrimaryMetric: OmniSlotMapping.CenterFocalMetric
    public let centerResolvedMetric: OmniSlotMapping.CenterFocalMetric
    public let centerUsingFallback: Bool

    public let basePrimaryMetric: OmniSlotMapping.BaseIndicatorMetric
    public let baseResolvedMetric: OmniSlotMapping.BaseIndicatorMetric
    public let baseUsingFallback: Bool

    public init(scene: OmniSceneState) {
        let mapping = scene.slotMapping
        let outerResolved = OmniWidgetRenderer.resolvedOuterMetric(scene)
        let centerResolved = OmniWidgetRenderer.resolvedCenterMetric(scene)
        let baseResolved = OmniWidgetRenderer.resolvedBaseMetric(scene)

        self.outerPrimaryMetric = mapping.outerRing
        self.outerResolvedMetric = outerResolved
        self.outerUsingFallback = (mapping.fallbackOuterRing != nil && outerResolved == mapping.fallbackOuterRing && outerResolved != mapping.outerRing)

        self.centerPrimaryMetric = mapping.centerFocal
        self.centerResolvedMetric = centerResolved
        self.centerUsingFallback = (mapping.fallbackCenterFocal != nil && centerResolved == mapping.fallbackCenterFocal && centerResolved != mapping.centerFocal)

        self.basePrimaryMetric = mapping.baseIndicator
        self.baseResolvedMetric = baseResolved
        self.baseUsingFallback = (mapping.fallbackBaseIndicator != nil && baseResolved == mapping.fallbackBaseIndicator && baseResolved != mapping.baseIndicator)
    }
}
