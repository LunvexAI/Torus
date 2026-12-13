import Foundation

/// 图标指南单条示例卡片纯值模型（供 `TorusCore` 单测与界面统一复用）
public struct OmniIconGuideDemoItem: Identifiable, Sendable {
    public let id: String
    public let titleKey: String
    public let subtitleKey: String
    public let scene: OmniSceneState

    public init(id: String, titleKey: String, subtitleKey: String, scene: OmniSceneState) {
        self.id = id
        self.titleKey = titleKey
        self.subtitleKey = subtitleKey
        self.scene = scene
    }
}

/// 图标指南样式目录：为全部 3 套主图标样式提供与其真实几何及状态编码严格一致的图鉴数据集
public enum OmniIconGuideCatalog {
    /// 返回指定主图标样式的顶部解剖摘要本地化键
    public static func subtitleKey(for style: OmniPrimaryIconStyle) -> String {
        switch style {
        case .prismCapsule:
            return "iconGuide.style.prismCapsule.summary"
        case .splitTorus:
            return "iconGuide.style.splitTorus.summary"
        case .classicRing:
            return "iconGuide.style.classicRing.summary"
        }
    }

    /// 生成指定主图标样式下的状态示例清单
    public static func demos(
        for style: OmniPrimaryIconStyle,
        accentTheme: OmniAccentTheme,
        dockBackgroundStyle: OmniDockBackgroundStyle
    ) -> [OmniIconGuideDemoItem] {
        switch style {
        case .splitTorus:
            return splitTorusDemos(accentTheme: accentTheme, dockBackgroundStyle: dockBackgroundStyle)
        case .prismCapsule, .classicRing:
            return fullMatrixDemos(
                style: style,
                accentTheme: accentTheme,
                dockBackgroundStyle: dockBackgroundStyle
            )
        }
    }

    private static func fullMatrixDemos(
        style: OmniPrimaryIconStyle,
        accentTheme: OmniAccentTheme,
        dockBackgroundStyle: OmniDockBackgroundStyle
    ) -> [OmniIconGuideDemoItem] {
        [
            OmniIconGuideDemoItem(
                id: "normal",
                titleKey: "guide.demo.normal.title",
                subtitleKey: "guide.demo.normal.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.85,
                    isPluggedIn: true,
                    rssi: -55,
                    masterVolume: 0.72,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: style
                )
            ),
            OmniIconGuideDemoItem(
                id: "charging",
                titleKey: "guide.demo.charging.title",
                subtitleKey: "guide.demo.charging.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.62,
                    isCharging: true,
                    isPluggedIn: true,
                    rssi: -60,
                    masterVolume: 0.50,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: style
                )
            ),
            OmniIconGuideDemoItem(
                id: "discharging",
                titleKey: "guide.demo.discharging.title",
                subtitleKey: "guide.demo.discharging.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.68,
                    isCharging: false,
                    isPluggedIn: false,
                    rssi: -58,
                    masterVolume: 0.60,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: style
                )
            ),
            OmniIconGuideDemoItem(
                id: "lowBattery",
                titleKey: "guide.demo.lowBattery.title",
                subtitleKey: "guide.demo.lowBattery.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.14,
                    isPluggedIn: false,
                    rssi: -62,
                    masterVolume: 0.40,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: style
                )
            ),
            OmniIconGuideDemoItem(
                id: "lowPower",
                titleKey: "guide.demo.lowPower.title",
                subtitleKey: "guide.demo.lowPower.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.48,
                    isCharging: false,
                    isPluggedIn: false,
                    isLowPowerModeEnabled: true,
                    rssi: -56,
                    masterVolume: 0.45,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: style
                )
            ),
            OmniIconGuideDemoItem(
                id: "awake",
                titleKey: "guide.demo.awake.title",
                subtitleKey: "guide.demo.awake.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.78,
                    isPluggedIn: true,
                    rssi: -52,
                    masterVolume: 0.65,
                    isAwakeEngaged: true,
                    awakeRemainingSeconds: 3600,
                    awakeTotalSeconds: 7200,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: style
                )
            ),
            OmniIconGuideDemoItem(
                id: "btAudio",
                titleKey: "guide.demo.btAudio.title",
                subtitleKey: "guide.demo.btAudio.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.85,
                    isPluggedIn: true,
                    masterVolume: 0.75,
                    currentOutputDeviceName: "Bluetooth Audio",
                    isBluetoothAudioOutputActive: true,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    usesBluetoothAudioIconTakeover: true,
                    bluetoothTakeoverGlyph: .bluetooth,
                    primaryIconStyle: style
                )
            ),
            OmniIconGuideDemoItem(
                id: "airPodsSplit",
                titleKey: "guide.demo.airPodsSplit.title",
                subtitleKey: "guide.demo.airPodsSplit.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.75,
                    isPluggedIn: false,
                    outerRingSource: .airPods,
                    masterVolume: 0.68,
                    currentOutputDeviceName: "AirPods Pro",
                    isBluetoothAudioOutputActive: true,
                    connectedPeripherals: [
                        OmniPeripheralInfo(
                            id: "GUIDE-AIRPODS",
                            name: "AirPods Pro",
                            kind: .airPods,
                            isConnected: true,
                            batteryPercent: 60,
                            leftBudPercent: 90,
                            rightBudPercent: 35,
                            casePercent: 72
                        )
                    ],
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    bluetoothTakeoverGlyph: .inEar,
                    airPodsOuterRingDualSplit: true,
                    primaryIconStyle: style
                )
            ),
            OmniIconGuideDemoItem(
                id: "wifiDisconnected",
                titleKey: "guide.demo.wifiDisconnected.title",
                subtitleKey: "guide.demo.wifiDisconnected.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.76,
                    isPluggedIn: true,
                    activeInterfaceType: .disconnected,
                    wifiPowerOn: false,
                    rssi: nil,
                    masterVolume: 0.30,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: style
                )
            ),
            OmniIconGuideDemoItem(
                id: "ethernet",
                titleKey: "guide.demo.ethernet.title",
                subtitleKey: "guide.demo.ethernet.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.90,
                    isPluggedIn: true,
                    activeInterfaceType: .ethernet,
                    masterVolume: 0.70,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: style
                )
            ),
            OmniIconGuideDemoItem(
                id: "hotspot",
                titleKey: "guide.demo.hotspot.title",
                subtitleKey: "guide.demo.hotspot.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.80,
                    isPluggedIn: false,
                    activeInterfaceType: .hotspot,
                    masterVolume: 0.55,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: style
                )
            ),
            OmniIconGuideDemoItem(
                id: "muted",
                titleKey: "guide.demo.muted.title",
                subtitleKey: "guide.demo.muted.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.88,
                    isPluggedIn: true,
                    rssi: -50,
                    masterVolume: 0.50,
                    isMuted: true,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: style
                )
            ),
            OmniIconGuideDemoItem(
                id: "inputSource",
                titleKey: "guide.demo.inputSource.title",
                subtitleKey: "guide.demo.inputSource.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.88,
                    isPluggedIn: true,
                    currentInputSourceLabel: "拼",
                    slotMapping: OmniSlotMapping(centerFocal: .inputSource),
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: style
                )
            ),
            OmniIconGuideDemoItem(
                id: "throughput",
                titleKey: "guide.demo.throughput.title",
                subtitleKey: "guide.demo.throughput.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.92,
                    isPluggedIn: true,
                    bytesInPerSec: 2_936_012,
                    slotMapping: OmniSlotMapping(centerFocal: .liveDownloadThroughput),
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .arc,
                    primaryIconStyle: style
                )
            ),
            OmniIconGuideDemoItem(
                id: "highLoad",
                titleKey: "guide.demo.highLoad.title",
                subtitleKey: "guide.demo.highLoad.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.85,
                    isPluggedIn: true,
                    wattage: 38.0,
                    slotMapping: OmniSlotMapping(outerRing: .cpuLoad, centerFocal: .liveSystemWatts, baseIndicator: .thermalLoad),
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .arc,
                    systemVitals: OmniSystemVitalsSnapshot(
                        cpuUsagePercent: 86,
                        memoryTotalBytes: 32_000_000_000,
                        memoryUsedBytes: 26_000_000_000,
                        memoryPressure: .critical,
                        gpuUsagePercent: 78,
                        cpuTemperatureCelsius: 84,
                        isSupported: true
                    ),
                    primaryIconStyle: style
                )
            )
        ]
    }

    private static func splitTorusDemos(
        accentTheme: OmniAccentTheme,
        dockBackgroundStyle: OmniDockBackgroundStyle
    ) -> [OmniIconGuideDemoItem] {
        [
            OmniIconGuideDemoItem(
                id: "splitTorus.normal",
                titleKey: "guide.splitTorus.normal.title",
                subtitleKey: "guide.splitTorus.normal.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.85,
                    isPluggedIn: true,
                    rssi: -55,
                    masterVolume: 0.72,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: .splitTorus
                )
            ),
            OmniIconGuideDemoItem(
                id: "splitTorus.charging",
                titleKey: "guide.splitTorus.charging.title",
                subtitleKey: "guide.splitTorus.charging.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.62,
                    isCharging: true,
                    isPluggedIn: true,
                    rssi: -60,
                    masterVolume: 0.50,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: .splitTorus
                )
            ),
            OmniIconGuideDemoItem(
                id: "splitTorus.discharging",
                titleKey: "guide.splitTorus.discharging.title",
                subtitleKey: "guide.splitTorus.discharging.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.68,
                    isCharging: false,
                    isPluggedIn: false,
                    rssi: -58,
                    masterVolume: 0.60,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: .splitTorus
                )
            ),
            OmniIconGuideDemoItem(
                id: "splitTorus.lowBattery",
                titleKey: "guide.splitTorus.lowBattery.title",
                subtitleKey: "guide.splitTorus.lowBattery.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.14,
                    isPluggedIn: false,
                    rssi: -62,
                    masterVolume: 0.40,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: .splitTorus
                )
            ),
            OmniIconGuideDemoItem(
                id: "splitTorus.lowPower",
                titleKey: "guide.splitTorus.lowPower.title",
                subtitleKey: "guide.splitTorus.lowPower.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.48,
                    isCharging: false,
                    isPluggedIn: false,
                    isLowPowerModeEnabled: true,
                    rssi: -56,
                    masterVolume: 0.45,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: .splitTorus
                )
            ),
            OmniIconGuideDemoItem(
                id: "splitTorus.awake",
                titleKey: "guide.splitTorus.awake.title",
                subtitleKey: "guide.splitTorus.awake.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.78,
                    isPluggedIn: true,
                    rssi: -52,
                    masterVolume: 0.65,
                    isAwakeEngaged: true,
                    awakeRemainingSeconds: 3600,
                    awakeTotalSeconds: 7200,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: .splitTorus
                )
            ),
            OmniIconGuideDemoItem(
                id: "splitTorus.btAudio",
                titleKey: "guide.splitTorus.btAudio.title",
                subtitleKey: "guide.splitTorus.btAudio.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.85,
                    isPluggedIn: true,
                    masterVolume: 0.75,
                    currentOutputDeviceName: "Bluetooth Audio",
                    isBluetoothAudioOutputActive: true,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    usesBluetoothAudioIconTakeover: true,
                    bluetoothTakeoverGlyph: .bluetooth,
                    primaryIconStyle: .splitTorus
                )
            ),
            OmniIconGuideDemoItem(
                id: "splitTorus.disconnected",
                titleKey: "guide.splitTorus.disconnected.title",
                subtitleKey: "guide.splitTorus.disconnected.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.76,
                    isPluggedIn: false,
                    activeInterfaceType: .disconnected,
                    wifiPowerOn: false,
                    rssi: nil,
                    masterVolume: 0.42,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: .splitTorus
                )
            ),
            OmniIconGuideDemoItem(
                id: "splitTorus.muted",
                titleKey: "guide.splitTorus.muted.title",
                subtitleKey: "guide.splitTorus.muted.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.88,
                    isPluggedIn: true,
                    rssi: -50,
                    masterVolume: 0.50,
                    isMuted: true,
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .dots,
                    primaryIconStyle: .splitTorus
                )
            ),
            OmniIconGuideDemoItem(
                id: "splitTorus.highLoad",
                titleKey: "guide.splitTorus.highLoad.title",
                subtitleKey: "guide.splitTorus.highLoad.subtitle",
                scene: OmniSceneState(
                    batteryLevel: 0.85,
                    isPluggedIn: false,
                    wattage: 38.0,
                    slotMapping: OmniSlotMapping(outerRing: .cpuLoad, centerFocal: .liveSystemWatts, baseIndicator: .thermalLoad),
                    dockBackgroundStyle: dockBackgroundStyle,
                    accentTheme: accentTheme,
                    volumeIndicatorStyle: .arc,
                    systemVitals: OmniSystemVitalsSnapshot(
                        cpuUsagePercent: 86,
                        memoryTotalBytes: 32_000_000_000,
                        memoryUsedBytes: 26_000_000_000,
                        memoryPressure: .critical,
                        gpuUsagePercent: 78,
                        cpuTemperatureCelsius: 84,
                        isSupported: true
                    ),
                    primaryIconStyle: .splitTorus
                )
            )
        ]
    }
}
