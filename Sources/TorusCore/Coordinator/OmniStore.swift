import Foundation
import CoreGraphics

/// Dock 瓷砖防抖重绘决策器 (OB-M3-03)
/// 仅当剥离实时网速与秒级倒计时后的 OmniDockRenderKey 发生实质改变时，才放行 Dock 重绘
public actor OmniDockTileUpdateDecider {
    private var lastRenderedKey: OmniDockRenderKey?
    public private(set) var redrawCount: Int = 0

    public init() {}

    /// 评估最新场景是否需要触发 NSApp.dockTile.display()
    @discardableResult
    public func shouldRedrawDock(for scene: OmniSceneState) -> Bool {
        let candidateKey = OmniDockRenderKey(from: scene)
        if let existing = lastRenderedKey, existing == candidateKey {
            return false
        }
        lastRenderedKey = candidateKey
        redrawCount += 1
        return true
    }

    public func reset() {
        lastRenderedKey = nil
        redrawCount = 0
    }
}

/// 无箭头锚定悬浮面板 (`OmniAnchoredPanel`) 屏幕边缘钳制几何计算器 (OB-M4-01)
public enum OmniPanelGeometryCalculator {
    /// 根据当前屏幕可见区域动态钳制下拉面板高度（`maximumPanelHeight`），
    /// 避免在 13/14 寸紧凑屏幕上面板高度超出 `visibleFrame` 导致底部工具栏落入 Dock 热区或发生坐标偏移。
    public static func effectivePanelHeight(
        screenVisibleFrame: CGRect,
        designHeight: CGFloat = 800.0,
        minHeight: CGFloat = 480.0,
        verticalMargin: CGFloat = 16.0
    ) -> CGFloat {
        guard screenVisibleFrame.height > 0 else { return designHeight }
        let available = max(minHeight, screenVisibleFrame.height - verticalMargin)
        return min(designHeight, available).rounded(.down)
    }

    /// 计算面板在屏幕坐标系下的左上/左下锚定 Origin，确保在多显示器及最右侧菜单栏按钮下绝不越出 visibleFrame
    public static func anchoredOrigin(
        buttonFrameOnScreen: CGRect,
        panelSize: CGSize,
        screenVisibleFrame: CGRect,
        edgeMargin: CGFloat = 8.0,
        topGap: CGFloat = 4.0
    ) -> CGPoint {
        let idealX = buttonFrameOnScreen.midX - (panelSize.width / 2.0)
        let minX = screenVisibleFrame.minX + edgeMargin
        let maxX = max(minX, screenVisibleFrame.maxX - panelSize.width - edgeMargin)
        let clampedX = max(minX, min(idealX, maxX))

        let idealY = buttonFrameOnScreen.minY - panelSize.height - topGap
        let minY = screenVisibleFrame.minY + edgeMargin
        let clampedY = max(minY, idealY)

        return CGPoint(x: clampedX.rounded(), y: clampedY.rounded())
    }

    public enum DockEdge: String, Sendable, Equatable, Hashable {
        case bottom
        case left
        case right
    }

    /// 识别屏幕程序坞所在边缘（底 / 左 / 右），用于「仅程序坞」模式下弹出面板精准锚定。
    public static func detectDockEdge(screenFrame: CGRect, visibleFrame: CGRect) -> DockEdge {
        let leftInset = visibleFrame.minX - screenFrame.minX
        if leftInset > 20.0 { return .left }
        let rightInset = screenFrame.maxX - visibleFrame.maxX
        if rightInset > 20.0 { return .right }
        return .bottom
    }

    /// 计算「仅程序坞」模式或点击 Dock 图标打开控制台时的面板安全锚定 Origin。
    public static func dockAnchoredOrigin(
        panelSize: CGSize,
        screenFrame: CGRect,
        screenVisibleFrame: CGRect,
        pointerLocation: CGPoint?,
        edgeMargin: CGFloat = 12.0
    ) -> CGPoint {
        let minX = screenVisibleFrame.minX + edgeMargin
        let maxX = max(minX, screenVisibleFrame.maxX - panelSize.width - edgeMargin)
        let minY = screenVisibleFrame.minY + edgeMargin
        let maxY = max(minY, screenVisibleFrame.maxY - panelSize.height - edgeMargin)

        let edge = detectDockEdge(screenFrame: screenFrame, visibleFrame: screenVisibleFrame)
        switch edge {
        case .bottom:
            let anchorX = pointerLocation?.x ?? screenVisibleFrame.midX
            let clampedX = max(minX, min(anchorX - panelSize.width / 2.0, maxX))
            return CGPoint(x: clampedX.rounded(), y: minY.rounded())
        case .left:
            let anchorY = pointerLocation?.y ?? (screenVisibleFrame.minY + panelSize.height / 2.0)
            let clampedY = max(minY, min(anchorY - panelSize.height / 2.0, maxY))
            return CGPoint(x: minX.rounded(), y: clampedY.rounded())
        case .right:
            let anchorY = pointerLocation?.y ?? (screenVisibleFrame.minY + panelSize.height / 2.0)
            let clampedY = max(minY, min(anchorY - panelSize.height / 2.0, maxY))
            return CGPoint(x: maxX.rounded(), y: clampedY.rounded())
        }
    }
}

/// 控制台滑杆滚动/触控板横滑增量计算器：
/// - 触控板双指仅响应横向滑动，垂直滑动返回 nil 交还外层 ScrollView，绝不误触调音量/亮度；
/// - 离散鼠标滚轮按步长微调并支持反向设置。
public enum OmniSliderScrollCalculator {
    public static func adjustedValue(
        current: Double,
        range: ClosedRange<Double>,
        step: Double? = nil,
        deltaX: Double,
        deltaY: Double,
        hasPreciseDeltas: Bool,
        stepPercent: Int = 5,
        inverted: Bool = false
    ) -> Double? {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return nil }
        let sign: Double = inverted ? -1.0 : 1.0

        let delta: Double
        if hasPreciseDeltas {
            guard abs(deltaX) > 0.2, abs(deltaX) > abs(deltaY) * 1.15 else {
                return nil
            }
            delta = (deltaX / 240.0) * span * sign
        } else {
            let rawWheel = abs(deltaY) > 0.01 ? deltaY : (abs(deltaX) > 0.01 ? deltaX : 0.0)
            guard abs(rawWheel) > 0.01 else { return nil }
            let unit: Double = {
                if let step, step > 0 { return step }
                return span * Double(max(1, min(20, stepPercent))) / 100.0
            }()
            delta = (rawWheel > 0 ? 1.0 : -1.0) * unit * sign
        }

        var next = max(range.lowerBound, min(range.upperBound, current + delta))
        if let step, step > 0 {
            let stepped = range.lowerBound + ((next - range.lowerBound) / step).rounded() * step
            next = max(range.lowerBound, min(range.upperBound, stepped))
        }
        return abs(next - current) > 1e-6 ? next : nil
    }
}

/// 按供电状态选择硬件快照刷新间隔（使用电池时默认更省电）
public enum OmniRefreshIntervalPolicy {
    public static func effectiveIntervalSeconds(
        isPluggedIn: Bool,
        acInterval: Int,
        batteryInterval: Int
    ) -> Int {
        let raw = isPluggedIn ? acInterval : batteryInterval
        return max(5, min(60, raw))
    }
}

/// 独立设置窗口尺寸几何计算器（按屏幕可见区域自动钳制，兼顾宽敞布局与小屏安全边界）
public enum OmniSettingsWindowGeometry {
    public static let defaultDesignSize = CGSize(width: 860.0, height: 720.0)
    public static let minimumWindowSize = CGSize(width: 720.0, height: 580.0)
    /// 设置窗、新手引导与图标指南共享的顶部标题栏安全区高度（匹配左侧红黄绿交通灯控制区与浏览器式顶部拖动条）
    public static let titlebarSafeInset: CGFloat = 44.0

    public static func resolvedWindowSize(
        screenVisibleFrame: CGRect,
        designSize: CGSize = defaultDesignSize,
        minSize: CGSize = minimumWindowSize,
        screenMargin: CGFloat = 48.0
    ) -> CGSize {
        guard screenVisibleFrame.width > 0, screenVisibleFrame.height > 0 else {
            return designSize
        }
        let maxAllowedWidth = max(minSize.width, screenVisibleFrame.width - screenMargin)
        let maxAllowedHeight = max(minSize.height, screenVisibleFrame.height - screenMargin)
        return CGSize(
            width: min(designSize.width, maxAllowedWidth).rounded(.down),
            height: min(designSize.height, maxAllowedHeight).rounded(.down)
        )
    }
}

/// 偏好设置与动态槽位持久化存储 (OB-M3-04 & OB-M4-04)
public actor OmniPreferencesStore {
    /// 外观与面板行为设置快照：把外观及面板交互字段收口于一处，
    /// 供 refreshUI() 统一写盘、启动时写回场景、以及判重共用。
    public struct AppearancePreferences: Sendable, Equatable, Codable {
        public var iconPlacement: OmniIconPlacement
        public var iconSizePt: Double
        public var ringStrokeStyle: OmniRingStrokeStyle
        public var dockBackgroundStyle: OmniDockBackgroundStyle
        public var accentTheme: OmniAccentTheme
        public var panelSizePreset: OmniPanelSizePreset
        public var volumeIndicatorStyle: OmniVolumeIndicatorStyle
        public var showsBatteryPercentageInTopGap: Bool
        public var showsChargingBoltInTopGap: Bool
        public var fullRingThresholdPercent: Int
        public var lowBatteryRedThresholdPercent: Int
        public var usesBluetoothAudioIconTakeover: Bool
        public var usesBluetoothVolumeBlueTint: Bool
        public var showsPeripheralBatteryPercentage: Bool
        public var maxVisibleBluetoothDevices: Int
        public var enablesScrollWheelVolumeControl: Bool
        public var playsScrollWheelFeedbackSound: Bool
        public var maxVisibleAudioDevices: Int
        public var showsLocalIPInNetworkCard: Bool
        public var showsPowerFlowInBatteryCard: Bool
        public var showsHighEnergyAppsInBatteryDetails: Bool
        public var usesStatusBasedArcColor: Bool
        public var wifiIconScalePercent: Int
        public var bluetoothIconScalePercent: Int
        public var prefersNetworkIssueOverBluetoothIcon: Bool
        public var alwaysExpandsAudioDeviceList: Bool
        public var hardwareRefreshIntervalSeconds: Int
        public var scrollWheelStepPercent: Int
        public var usesZhongForPinyinLabel: Bool
        public var confirmsWiFiPowerOff: Bool
        public var outerRingSource: OmniOuterRingSource
        public var showsChargingAnimation: Bool
        public var invertsScrollWheelVolumeDirection: Bool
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
        public var capsuleSpacingPreset: OmniCapsuleSpacingPreset
        public var hardwareRefreshSchedule: OmniHardwareRefreshSchedule
        public var expandsHighEnergyAppsList: Bool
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
        public var rightClickAction: OmniRightClickAction
        public var enablesHoverToOpenPanel: Bool
        public var batteryRefreshIntervalSeconds: Int
        public var hiddenDisplayIDs: [UInt32]
        public var hiddenAudioOutputUIDs: [String]
        public var audioOutputOrderUIDs: [String]
        public var hiddenAudioInputUIDs: [String]
        public var audioInputOrderUIDs: [String]
        public var hiddenBluetoothDeviceIDs: [String]
        public var bluetoothDeviceOrderIDs: [String]
        public var usesSplitArcForTopGap: Bool
        public var bluetoothVolumeTintMode: OmniBluetoothVolumeTintMode
        public var bluetoothTakeoverGlyph: OmniBluetoothTakeoverGlyph
        public var remembersLastPanelRoute: Bool
        public var panelBackdropStyle: OmniPanelBackdropStyle
        public var preferredReleaseMirror: OmniReleaseMirror
        public var airPodsOuterRingDualSplit: Bool
        public var networkIndicatorCapMbps: Double
        public var showsTemperatureMonitoring: Bool
        public var externalDisplayBackendMode: OmniExternalDisplayBackendMode
        public var customIconColors: OmniIconCustomColors

        public init(
            iconPlacement: OmniIconPlacement = .both,
            iconSizePt: Double = 24.0,
            ringStrokeStyle: OmniRingStrokeStyle = .regular,
            dockBackgroundStyle: OmniDockBackgroundStyle = .system,
            accentTheme: OmniAccentTheme = .pine,
            panelSizePreset: OmniPanelSizePreset = .panoramic,
            volumeIndicatorStyle: OmniVolumeIndicatorStyle = .dots,
            showsBatteryPercentageInTopGap: Bool = true,
            showsChargingBoltInTopGap: Bool = true,
            fullRingThresholdPercent: Int = 100,
            lowBatteryRedThresholdPercent: Int = 20,
            usesBluetoothAudioIconTakeover: Bool = false,
            usesBluetoothVolumeBlueTint: Bool = true,
            showsPeripheralBatteryPercentage: Bool = true,
            maxVisibleBluetoothDevices: Int = 4,
            enablesScrollWheelVolumeControl: Bool = true,
            playsScrollWheelFeedbackSound: Bool = true,
            maxVisibleAudioDevices: Int = 3,
            showsLocalIPInNetworkCard: Bool = true,
            showsPowerFlowInBatteryCard: Bool = true,
            showsHighEnergyAppsInBatteryDetails: Bool = true,
            usesStatusBasedArcColor: Bool = true,
            wifiIconScalePercent: Int = 100,
            bluetoothIconScalePercent: Int = 100,
            prefersNetworkIssueOverBluetoothIcon: Bool = true,
            alwaysExpandsAudioDeviceList: Bool = false,
            hardwareRefreshIntervalSeconds: Int = 10,
            scrollWheelStepPercent: Int = 10,
            usesZhongForPinyinLabel: Bool = false,
            confirmsWiFiPowerOff: Bool = true,
            outerRingSource: OmniOuterRingSource = .systemBattery,
            showsChargingAnimation: Bool = false,
            invertsScrollWheelVolumeDirection: Bool = false,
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
            capsuleSpacingPreset: OmniCapsuleSpacingPreset = .compact,
            hardwareRefreshSchedule: OmniHardwareRefreshSchedule = .default,
            expandsHighEnergyAppsList: Bool = false,
            clipboardPreferences: OmniClipboardPreferences? = nil,
            clipboardHistoryLimit: Int = 200,
            clipboardSearchMode: OmniClipboardSearchMode = .mixed,
            ignoresRemoteClipboard: Bool = false,
            pastesAutomaticallyOnClipboardSelect: Bool = false,
            rightClickAction: OmniRightClickAction = .contextMenu,
            enablesHoverToOpenPanel: Bool = false,
            batteryRefreshIntervalSeconds: Int = 20,
            hiddenDisplayIDs: [UInt32] = [],
            hiddenAudioOutputUIDs: [String] = [],
            audioOutputOrderUIDs: [String] = [],
            hiddenAudioInputUIDs: [String] = [],
            audioInputOrderUIDs: [String] = [],
            hiddenBluetoothDeviceIDs: [String] = [],
            bluetoothDeviceOrderIDs: [String] = [],
            usesSplitArcForTopGap: Bool = false,
            bluetoothVolumeTintMode: OmniBluetoothVolumeTintMode = .systemBlue,
            bluetoothTakeoverGlyph: OmniBluetoothTakeoverGlyph = .auto,
            remembersLastPanelRoute: Bool = false,
            panelBackdropStyle: OmniPanelBackdropStyle = .glass,
            preferredReleaseMirror: OmniReleaseMirror = .direct,
            airPodsOuterRingDualSplit: Bool = true,
            networkIndicatorCapMbps: Double = 100.0,
            showsTemperatureMonitoring: Bool = true,
            externalDisplayBackendMode: OmniExternalDisplayBackendMode = .auto,
            customIconColors: OmniIconCustomColors = .empty
        ) {
            self.iconPlacement = iconPlacement
            self.iconSizePt = iconSizePt
            self.ringStrokeStyle = ringStrokeStyle
            self.dockBackgroundStyle = dockBackgroundStyle
            self.accentTheme = accentTheme
            self.panelSizePreset = panelSizePreset
            self.volumeIndicatorStyle = volumeIndicatorStyle
            self.showsBatteryPercentageInTopGap = showsBatteryPercentageInTopGap
            self.showsChargingBoltInTopGap = showsChargingBoltInTopGap
            self.fullRingThresholdPercent = fullRingThresholdPercent
            self.lowBatteryRedThresholdPercent = lowBatteryRedThresholdPercent
            self.usesBluetoothAudioIconTakeover = usesBluetoothAudioIconTakeover
            let normalizedTintMode: OmniBluetoothVolumeTintMode = (bluetoothVolumeTintMode == .systemBlue && !usesBluetoothVolumeBlueTint)
                ? .monochrome
                : bluetoothVolumeTintMode
            self.bluetoothVolumeTintMode = normalizedTintMode
            self.usesBluetoothVolumeBlueTint = (normalizedTintMode != .monochrome)
            self.showsPeripheralBatteryPercentage = showsPeripheralBatteryPercentage
            self.maxVisibleBluetoothDevices = maxVisibleBluetoothDevices
            self.enablesScrollWheelVolumeControl = enablesScrollWheelVolumeControl
            self.playsScrollWheelFeedbackSound = playsScrollWheelFeedbackSound
            self.maxVisibleAudioDevices = maxVisibleAudioDevices
            self.showsLocalIPInNetworkCard = showsLocalIPInNetworkCard
            self.showsPowerFlowInBatteryCard = showsPowerFlowInBatteryCard
            self.showsHighEnergyAppsInBatteryDetails = showsHighEnergyAppsInBatteryDetails
            self.usesStatusBasedArcColor = usesStatusBasedArcColor
            self.wifiIconScalePercent = wifiIconScalePercent
            self.bluetoothIconScalePercent = bluetoothIconScalePercent
            self.prefersNetworkIssueOverBluetoothIcon = prefersNetworkIssueOverBluetoothIcon
            self.alwaysExpandsAudioDeviceList = alwaysExpandsAudioDeviceList
            self.hardwareRefreshIntervalSeconds = hardwareRefreshIntervalSeconds
            self.scrollWheelStepPercent = scrollWheelStepPercent
            self.usesZhongForPinyinLabel = usesZhongForPinyinLabel
            self.confirmsWiFiPowerOff = confirmsWiFiPowerOff
            self.outerRingSource = outerRingSource
            self.showsChargingAnimation = showsChargingAnimation
            self.invertsScrollWheelVolumeDirection = invertsScrollWheelVolumeDirection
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
            self.capsuleSpacingPreset = capsuleSpacingPreset
            self.hardwareRefreshSchedule = hardwareRefreshSchedule.clamped()
            self.expandsHighEnergyAppsList = expandsHighEnergyAppsList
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
            self.rightClickAction = rightClickAction
            self.enablesHoverToOpenPanel = enablesHoverToOpenPanel
            self.batteryRefreshIntervalSeconds = max(5, min(60, batteryRefreshIntervalSeconds))
            self.hiddenDisplayIDs = hiddenDisplayIDs
            self.hiddenAudioOutputUIDs = hiddenAudioOutputUIDs
            self.audioOutputOrderUIDs = audioOutputOrderUIDs
            self.hiddenAudioInputUIDs = hiddenAudioInputUIDs
            self.audioInputOrderUIDs = audioInputOrderUIDs
            self.hiddenBluetoothDeviceIDs = hiddenBluetoothDeviceIDs
            self.bluetoothDeviceOrderIDs = bluetoothDeviceOrderIDs
            self.usesSplitArcForTopGap = usesSplitArcForTopGap
            self.bluetoothTakeoverGlyph = bluetoothTakeoverGlyph
            self.remembersLastPanelRoute = remembersLastPanelRoute
            self.panelBackdropStyle = panelBackdropStyle
            self.preferredReleaseMirror = preferredReleaseMirror
            self.airPodsOuterRingDualSplit = airPodsOuterRingDualSplit
            self.networkIndicatorCapMbps = max(10.0, min(2000.0, networkIndicatorCapMbps))
            self.showsTemperatureMonitoring = showsTemperatureMonitoring
            self.externalDisplayBackendMode = externalDisplayBackendMode
            self.customIconColors = customIconColors
        }

        private enum CodingKeys: String, CodingKey {
            case iconPlacement
            case iconSizePt
            case ringStrokeStyle
            case dockBackgroundStyle
            case accentTheme
            case panelSizePreset
            case volumeIndicatorStyle
            case showsBatteryPercentageInTopGap
            case showsChargingBoltInTopGap
            case fullRingThresholdPercent
            case lowBatteryRedThresholdPercent
            case usesBluetoothAudioIconTakeover
            case usesBluetoothVolumeBlueTint
            case showsPeripheralBatteryPercentage
            case maxVisibleBluetoothDevices
            case enablesScrollWheelVolumeControl
            case playsScrollWheelFeedbackSound
            case maxVisibleAudioDevices
            case showsLocalIPInNetworkCard
            case showsPowerFlowInBatteryCard
            case showsHighEnergyAppsInBatteryDetails
            case usesStatusBasedArcColor
            case wifiIconScalePercent
            case bluetoothIconScalePercent
            case prefersNetworkIssueOverBluetoothIcon
            case alwaysExpandsAudioDeviceList
            case hardwareRefreshIntervalSeconds
            case scrollWheelStepPercent
            case usesZhongForPinyinLabel
            case confirmsWiFiPowerOff
            case outerRingSource
            case showsChargingAnimation
            case invertsScrollWheelVolumeDirection
            case showsVitalsCapsule
            case showsFocusMicCapsule
            case showsClipboardCapsule
            case showsCPUCapsule
            case showsGPUCapsule
            case showsMemoryCapsule
            case showsNetworkCapsule
            case showsTemperatureCapsule
            case showsFPSCapsule
            case showsDiskCapsule
            case showsPowerCapsule
            case showsPluginCapsule
            case capsuleSpacingPreset
            case hardwareRefreshSchedule
            case expandsHighEnergyAppsList
            case clipboardPreferences
            case rightClickAction
            case enablesHoverToOpenPanel
            case batteryRefreshIntervalSeconds
            case hiddenDisplayIDs
            case hiddenAudioOutputUIDs
            case audioOutputOrderUIDs
            case hiddenAudioInputUIDs
            case audioInputOrderUIDs
            case hiddenBluetoothDeviceIDs
            case bluetoothDeviceOrderIDs
            case usesSplitArcForTopGap
            case bluetoothVolumeTintMode
            case bluetoothTakeoverGlyph
            case remembersLastPanelRoute
            case panelBackdropStyle
            case preferredReleaseMirror
            case airPodsOuterRingDualSplit
            case networkIndicatorCapMbps
            case showsTemperatureMonitoring
            case externalDisplayBackendMode
            case customIconColors
        }

        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            iconPlacement = try container.decodeIfPresent(OmniIconPlacement.self, forKey: .iconPlacement) ?? .both
            iconSizePt = try container.decodeIfPresent(Double.self, forKey: .iconSizePt) ?? 24.0
            ringStrokeStyle = try container.decodeIfPresent(OmniRingStrokeStyle.self, forKey: .ringStrokeStyle) ?? .regular
            dockBackgroundStyle = try container.decodeIfPresent(OmniDockBackgroundStyle.self, forKey: .dockBackgroundStyle) ?? .system
            accentTheme = try container.decodeIfPresent(OmniAccentTheme.self, forKey: .accentTheme) ?? .pine
            panelSizePreset = try container.decodeIfPresent(OmniPanelSizePreset.self, forKey: .panelSizePreset) ?? .panoramic
            volumeIndicatorStyle = try container.decodeIfPresent(OmniVolumeIndicatorStyle.self, forKey: .volumeIndicatorStyle) ?? .dots
            showsBatteryPercentageInTopGap = try container.decodeIfPresent(Bool.self, forKey: .showsBatteryPercentageInTopGap) ?? true
            showsChargingBoltInTopGap = try container.decodeIfPresent(Bool.self, forKey: .showsChargingBoltInTopGap) ?? true
            fullRingThresholdPercent = try container.decodeIfPresent(Int.self, forKey: .fullRingThresholdPercent) ?? 100
            lowBatteryRedThresholdPercent = try container.decodeIfPresent(Int.self, forKey: .lowBatteryRedThresholdPercent) ?? 20
            usesBluetoothAudioIconTakeover = try container.decodeIfPresent(Bool.self, forKey: .usesBluetoothAudioIconTakeover) ?? false
            let decodedLegacyBlueTint = try container.decodeIfPresent(Bool.self, forKey: .usesBluetoothVolumeBlueTint) ?? true
            let decodedTintMode = try container.decodeIfPresent(OmniBluetoothVolumeTintMode.self, forKey: .bluetoothVolumeTintMode)
                ?? (decodedLegacyBlueTint ? .systemBlue : .monochrome)
            bluetoothVolumeTintMode = decodedTintMode
            usesBluetoothVolumeBlueTint = (decodedTintMode != .monochrome)
            showsPeripheralBatteryPercentage = try container.decodeIfPresent(Bool.self, forKey: .showsPeripheralBatteryPercentage) ?? true
            maxVisibleBluetoothDevices = try container.decodeIfPresent(Int.self, forKey: .maxVisibleBluetoothDevices) ?? 4
            enablesScrollWheelVolumeControl = try container.decodeIfPresent(Bool.self, forKey: .enablesScrollWheelVolumeControl) ?? true
            playsScrollWheelFeedbackSound = try container.decodeIfPresent(Bool.self, forKey: .playsScrollWheelFeedbackSound) ?? true
            maxVisibleAudioDevices = try container.decodeIfPresent(Int.self, forKey: .maxVisibleAudioDevices) ?? 3
            showsLocalIPInNetworkCard = try container.decodeIfPresent(Bool.self, forKey: .showsLocalIPInNetworkCard) ?? true
            showsPowerFlowInBatteryCard = try container.decodeIfPresent(Bool.self, forKey: .showsPowerFlowInBatteryCard) ?? true
            showsHighEnergyAppsInBatteryDetails = try container.decodeIfPresent(Bool.self, forKey: .showsHighEnergyAppsInBatteryDetails) ?? true
            // 旧版磁盘 JSON 不含以下新键：必须 decodeIfPresent + 默认值，防止历史 JSON 解码丢偏好。
            usesStatusBasedArcColor = try container.decodeIfPresent(Bool.self, forKey: .usesStatusBasedArcColor) ?? true
            wifiIconScalePercent = try container.decodeIfPresent(Int.self, forKey: .wifiIconScalePercent) ?? 100
            bluetoothIconScalePercent = try container.decodeIfPresent(Int.self, forKey: .bluetoothIconScalePercent) ?? 100
            prefersNetworkIssueOverBluetoothIcon = try container.decodeIfPresent(Bool.self, forKey: .prefersNetworkIssueOverBluetoothIcon) ?? true
            alwaysExpandsAudioDeviceList = try container.decodeIfPresent(Bool.self, forKey: .alwaysExpandsAudioDeviceList) ?? false
            hardwareRefreshIntervalSeconds = try container.decodeIfPresent(Int.self, forKey: .hardwareRefreshIntervalSeconds) ?? 10
            scrollWheelStepPercent = try container.decodeIfPresent(Int.self, forKey: .scrollWheelStepPercent) ?? 10
            usesZhongForPinyinLabel = try container.decodeIfPresent(Bool.self, forKey: .usesZhongForPinyinLabel) ?? false
            confirmsWiFiPowerOff = try container.decodeIfPresent(Bool.self, forKey: .confirmsWiFiPowerOff) ?? true
            outerRingSource = try container.decodeIfPresent(OmniOuterRingSource.self, forKey: .outerRingSource) ?? .systemBattery
            showsChargingAnimation = try container.decodeIfPresent(Bool.self, forKey: .showsChargingAnimation) ?? false
            invertsScrollWheelVolumeDirection = try container.decodeIfPresent(Bool.self, forKey: .invertsScrollWheelVolumeDirection) ?? false
            showsVitalsCapsule = try container.decodeIfPresent(Bool.self, forKey: .showsVitalsCapsule) ?? false
            showsFocusMicCapsule = try container.decodeIfPresent(Bool.self, forKey: .showsFocusMicCapsule) ?? false
            showsClipboardCapsule = try container.decodeIfPresent(Bool.self, forKey: .showsClipboardCapsule) ?? false
            showsCPUCapsule = try container.decodeIfPresent(Bool.self, forKey: .showsCPUCapsule) ?? false
            showsGPUCapsule = try container.decodeIfPresent(Bool.self, forKey: .showsGPUCapsule) ?? false
            showsMemoryCapsule = try container.decodeIfPresent(Bool.self, forKey: .showsMemoryCapsule) ?? false
            showsNetworkCapsule = try container.decodeIfPresent(Bool.self, forKey: .showsNetworkCapsule) ?? false
            showsTemperatureCapsule = try container.decodeIfPresent(Bool.self, forKey: .showsTemperatureCapsule) ?? false
            showsFPSCapsule = try container.decodeIfPresent(Bool.self, forKey: .showsFPSCapsule) ?? false
            showsDiskCapsule = try container.decodeIfPresent(Bool.self, forKey: .showsDiskCapsule) ?? false
            showsPowerCapsule = try container.decodeIfPresent(Bool.self, forKey: .showsPowerCapsule) ?? false
            showsPluginCapsule = try container.decodeIfPresent(Bool.self, forKey: .showsPluginCapsule) ?? false
            capsuleSpacingPreset = try container.decodeIfPresent(OmniCapsuleSpacingPreset.self, forKey: .capsuleSpacingPreset) ?? .compact
            hardwareRefreshSchedule = (try container.decodeIfPresent(OmniHardwareRefreshSchedule.self, forKey: .hardwareRefreshSchedule) ?? .default).clamped()
            expandsHighEnergyAppsList = try container.decodeIfPresent(Bool.self, forKey: .expandsHighEnergyAppsList) ?? false
            if let decodedClipPrefs = try container.decodeIfPresent(OmniClipboardPreferences.self, forKey: .clipboardPreferences) {
                clipboardPreferences = decodedClipPrefs
            } else {
                enum LegacyClipboardCodingKeys: String, CodingKey {
                    case clipboardHistoryLimit
                    case clipboardSearchMode
                    case ignoresRemoteClipboard
                    case pastesAutomaticallyOnClipboardSelect
                }
                let legacyContainer = try? decoder.container(keyedBy: LegacyClipboardCodingKeys.self)
                let legacyLimit = max(1, min(999, (try? legacyContainer?.decodeIfPresent(Int.self, forKey: .clipboardHistoryLimit)) ?? 200))
                let legacySearchMode = (try? legacyContainer?.decodeIfPresent(OmniClipboardSearchMode.self, forKey: .clipboardSearchMode)) ?? .mixed
                let legacyIgnoreRemote = (try? legacyContainer?.decodeIfPresent(Bool.self, forKey: .ignoresRemoteClipboard)) ?? false
                let legacyAutoPaste = (try? legacyContainer?.decodeIfPresent(Bool.self, forKey: .pastesAutomaticallyOnClipboardSelect)) ?? false
                clipboardPreferences = OmniClipboardPreferences(
                    historyLimit: legacyLimit,
                    searchMode: legacySearchMode,
                    pasteByDefault: legacyAutoPaste,
                    ignoresRemoteClipboard: legacyIgnoreRemote
                )
            }
            rightClickAction = try container.decodeIfPresent(OmniRightClickAction.self, forKey: .rightClickAction) ?? .contextMenu
            enablesHoverToOpenPanel = try container.decodeIfPresent(Bool.self, forKey: .enablesHoverToOpenPanel) ?? false
            batteryRefreshIntervalSeconds = try container.decodeIfPresent(Int.self, forKey: .batteryRefreshIntervalSeconds) ?? 20
            hiddenDisplayIDs = try container.decodeIfPresent([UInt32].self, forKey: .hiddenDisplayIDs) ?? []
            hiddenAudioOutputUIDs = try container.decodeIfPresent([String].self, forKey: .hiddenAudioOutputUIDs) ?? []
            audioOutputOrderUIDs = try container.decodeIfPresent([String].self, forKey: .audioOutputOrderUIDs) ?? []
            hiddenAudioInputUIDs = try container.decodeIfPresent([String].self, forKey: .hiddenAudioInputUIDs) ?? []
            audioInputOrderUIDs = try container.decodeIfPresent([String].self, forKey: .audioInputOrderUIDs) ?? []
            hiddenBluetoothDeviceIDs = try container.decodeIfPresent([String].self, forKey: .hiddenBluetoothDeviceIDs) ?? []
            bluetoothDeviceOrderIDs = try container.decodeIfPresent([String].self, forKey: .bluetoothDeviceOrderIDs) ?? []
            usesSplitArcForTopGap = try container.decodeIfPresent(Bool.self, forKey: .usesSplitArcForTopGap) ?? false
            bluetoothTakeoverGlyph = try container.decodeIfPresent(OmniBluetoothTakeoverGlyph.self, forKey: .bluetoothTakeoverGlyph) ?? .auto
            remembersLastPanelRoute = try container.decodeIfPresent(Bool.self, forKey: .remembersLastPanelRoute) ?? false
            panelBackdropStyle = try container.decodeIfPresent(OmniPanelBackdropStyle.self, forKey: .panelBackdropStyle) ?? .glass
            preferredReleaseMirror = try container.decodeIfPresent(OmniReleaseMirror.self, forKey: .preferredReleaseMirror) ?? .direct
            airPodsOuterRingDualSplit = try container.decodeIfPresent(Bool.self, forKey: .airPodsOuterRingDualSplit) ?? true
            networkIndicatorCapMbps = max(10.0, min(2000.0, try container.decodeIfPresent(Double.self, forKey: .networkIndicatorCapMbps) ?? 100.0))
            showsTemperatureMonitoring = try container.decodeIfPresent(Bool.self, forKey: .showsTemperatureMonitoring) ?? true
            externalDisplayBackendMode = try container.decodeIfPresent(OmniExternalDisplayBackendMode.self, forKey: .externalDisplayBackendMode) ?? .auto
            customIconColors = try container.decodeIfPresent(OmniIconCustomColors.self, forKey: .customIconColors) ?? .empty
        }

        /// 从场景抓外观快照（持久化与判重共用）
        public init(scene: OmniSceneState) {
            self.iconPlacement = scene.iconPlacement
            self.iconSizePt = scene.iconSizePt
            self.ringStrokeStyle = scene.ringStrokeStyle
            self.dockBackgroundStyle = scene.dockBackgroundStyle
            self.accentTheme = scene.accentTheme
            self.panelSizePreset = scene.panelSizePreset
            self.volumeIndicatorStyle = scene.volumeIndicatorStyle
            self.showsBatteryPercentageInTopGap = scene.showsBatteryPercentageInTopGap
            self.showsChargingBoltInTopGap = scene.showsChargingBoltInTopGap
            self.fullRingThresholdPercent = scene.fullRingThresholdPercent
            self.lowBatteryRedThresholdPercent = scene.lowBatteryRedThresholdPercent
            self.usesBluetoothAudioIconTakeover = scene.usesBluetoothAudioIconTakeover
            self.bluetoothVolumeTintMode = scene.bluetoothVolumeTintMode
            self.usesBluetoothVolumeBlueTint = (scene.bluetoothVolumeTintMode != .monochrome)
            self.showsPeripheralBatteryPercentage = scene.showsPeripheralBatteryPercentage
            self.maxVisibleBluetoothDevices = scene.maxVisibleBluetoothDevices
            self.enablesScrollWheelVolumeControl = scene.enablesScrollWheelVolumeControl
            self.playsScrollWheelFeedbackSound = scene.playsScrollWheelFeedbackSound
            self.maxVisibleAudioDevices = scene.maxVisibleAudioDevices
            self.showsLocalIPInNetworkCard = scene.showsLocalIPInNetworkCard
            self.showsPowerFlowInBatteryCard = scene.showsPowerFlowInBatteryCard
            self.showsHighEnergyAppsInBatteryDetails = scene.showsHighEnergyAppsInBatteryDetails
            self.usesStatusBasedArcColor = scene.usesStatusBasedArcColor
            self.wifiIconScalePercent = scene.wifiIconScalePercent
            self.bluetoothIconScalePercent = scene.bluetoothIconScalePercent
            self.prefersNetworkIssueOverBluetoothIcon = scene.prefersNetworkIssueOverBluetoothIcon
            self.alwaysExpandsAudioDeviceList = scene.alwaysExpandsAudioDeviceList
            self.hardwareRefreshIntervalSeconds = scene.hardwareRefreshIntervalSeconds
            self.scrollWheelStepPercent = scene.scrollWheelStepPercent
            self.usesZhongForPinyinLabel = scene.usesZhongForPinyinLabel
            self.confirmsWiFiPowerOff = scene.confirmsWiFiPowerOff
            self.outerRingSource = scene.outerRingSource
            self.showsChargingAnimation = scene.showsChargingAnimation
            self.invertsScrollWheelVolumeDirection = scene.invertsScrollWheelVolumeDirection
            self.showsVitalsCapsule = scene.showsVitalsCapsule
            self.showsFocusMicCapsule = scene.showsFocusMicCapsule
            self.showsClipboardCapsule = scene.showsClipboardCapsule
            self.showsCPUCapsule = scene.showsCPUCapsule
            self.showsGPUCapsule = scene.showsGPUCapsule
            self.showsMemoryCapsule = scene.showsMemoryCapsule
            self.showsNetworkCapsule = scene.showsNetworkCapsule
            self.showsTemperatureCapsule = scene.showsTemperatureCapsule
            self.showsFPSCapsule = scene.showsFPSCapsule
            self.showsDiskCapsule = scene.showsDiskCapsule
            self.showsPowerCapsule = scene.showsPowerCapsule
            self.showsPluginCapsule = scene.showsPluginCapsule
            self.capsuleSpacingPreset = scene.capsuleSpacingPreset
            self.hardwareRefreshSchedule = scene.hardwareRefreshSchedule
            self.expandsHighEnergyAppsList = scene.expandsHighEnergyAppsList
            self.clipboardPreferences = scene.clipboardPreferences
            self.rightClickAction = scene.rightClickAction
            self.enablesHoverToOpenPanel = scene.enablesHoverToOpenPanel
            self.batteryRefreshIntervalSeconds = scene.batteryRefreshIntervalSeconds
            self.hiddenDisplayIDs = scene.hiddenDisplayIDs
            self.hiddenAudioOutputUIDs = scene.hiddenAudioOutputUIDs
            self.audioOutputOrderUIDs = scene.audioOutputOrderUIDs
            self.hiddenAudioInputUIDs = scene.hiddenAudioInputUIDs
            self.audioInputOrderUIDs = scene.audioInputOrderUIDs
            self.hiddenBluetoothDeviceIDs = scene.hiddenBluetoothDeviceIDs
            self.bluetoothDeviceOrderIDs = scene.bluetoothDeviceOrderIDs
            self.usesSplitArcForTopGap = scene.usesSplitArcForTopGap
            self.bluetoothTakeoverGlyph = scene.bluetoothTakeoverGlyph
            self.remembersLastPanelRoute = scene.remembersLastPanelRoute
            self.panelBackdropStyle = scene.panelBackdropStyle
            self.preferredReleaseMirror = scene.preferredReleaseMirror
            self.airPodsOuterRingDualSplit = scene.airPodsOuterRingDualSplit
            self.networkIndicatorCapMbps = scene.networkIndicatorCapMbps
            self.showsTemperatureMonitoring = scene.showsTemperatureMonitoring
            self.externalDisplayBackendMode = scene.externalDisplayBackendMode
            self.customIconColors = scene.customIconColors
        }

        /// 启动时把快照写回场景；有范围约束的字段要钳制，防止损坏 JSON 写入非法值
        public func apply(to scene: inout OmniSceneState) {
            scene.iconPlacement = iconPlacement
            scene.iconSizePt = max(16.0, min(36.0, iconSizePt))
            scene.ringStrokeStyle = ringStrokeStyle
            scene.dockBackgroundStyle = dockBackgroundStyle
            scene.accentTheme = accentTheme
            scene.panelSizePreset = panelSizePreset
            scene.volumeIndicatorStyle = volumeIndicatorStyle
            scene.showsBatteryPercentageInTopGap = showsBatteryPercentageInTopGap
            scene.showsChargingBoltInTopGap = showsChargingBoltInTopGap
            scene.fullRingThresholdPercent = max(50, min(100, fullRingThresholdPercent))
            scene.lowBatteryRedThresholdPercent = max(5, min(45, lowBatteryRedThresholdPercent))
            scene.usesBluetoothAudioIconTakeover = usesBluetoothAudioIconTakeover
            scene.bluetoothVolumeTintMode = bluetoothVolumeTintMode
            scene.usesBluetoothVolumeBlueTint = (bluetoothVolumeTintMode != .monochrome)
            scene.showsPeripheralBatteryPercentage = showsPeripheralBatteryPercentage
            scene.maxVisibleBluetoothDevices = max(2, min(8, maxVisibleBluetoothDevices))
            scene.enablesScrollWheelVolumeControl = enablesScrollWheelVolumeControl
            scene.playsScrollWheelFeedbackSound = playsScrollWheelFeedbackSound
            scene.maxVisibleAudioDevices = max(2, min(8, maxVisibleAudioDevices))
            scene.showsLocalIPInNetworkCard = showsLocalIPInNetworkCard
            scene.showsPowerFlowInBatteryCard = showsPowerFlowInBatteryCard
            scene.showsHighEnergyAppsInBatteryDetails = showsHighEnergyAppsInBatteryDetails
            scene.usesStatusBasedArcColor = usesStatusBasedArcColor
            scene.wifiIconScalePercent = max(100, min(180, wifiIconScalePercent))
            scene.bluetoothIconScalePercent = max(100, min(180, bluetoothIconScalePercent))
            scene.prefersNetworkIssueOverBluetoothIcon = prefersNetworkIssueOverBluetoothIcon
            scene.alwaysExpandsAudioDeviceList = alwaysExpandsAudioDeviceList
            scene.hardwareRefreshIntervalSeconds = max(5, min(60, hardwareRefreshIntervalSeconds))
            scene.scrollWheelStepPercent = max(1, min(20, scrollWheelStepPercent))
            scene.usesZhongForPinyinLabel = usesZhongForPinyinLabel
            scene.confirmsWiFiPowerOff = confirmsWiFiPowerOff
            scene.outerRingSource = outerRingSource
            scene.showsChargingAnimation = showsChargingAnimation
            scene.invertsScrollWheelVolumeDirection = invertsScrollWheelVolumeDirection
            scene.showsVitalsCapsule = showsVitalsCapsule
            scene.showsFocusMicCapsule = showsFocusMicCapsule
            scene.showsClipboardCapsule = showsClipboardCapsule
            scene.showsCPUCapsule = showsCPUCapsule
            scene.showsGPUCapsule = showsGPUCapsule
            scene.showsMemoryCapsule = showsMemoryCapsule
            scene.showsNetworkCapsule = showsNetworkCapsule
            scene.showsTemperatureCapsule = showsTemperatureCapsule
            scene.showsFPSCapsule = showsFPSCapsule
            scene.showsDiskCapsule = showsDiskCapsule
            scene.showsPowerCapsule = showsPowerCapsule
            scene.showsPluginCapsule = showsPluginCapsule
            scene.capsuleSpacingPreset = capsuleSpacingPreset
            scene.hardwareRefreshSchedule = hardwareRefreshSchedule.clamped()
            scene.expandsHighEnergyAppsList = expandsHighEnergyAppsList
            scene.clipboardPreferences = clipboardPreferences
            scene.rightClickAction = rightClickAction
            scene.enablesHoverToOpenPanel = enablesHoverToOpenPanel
            scene.batteryRefreshIntervalSeconds = max(5, min(60, batteryRefreshIntervalSeconds))
            scene.hiddenDisplayIDs = hiddenDisplayIDs
            scene.hiddenAudioOutputUIDs = hiddenAudioOutputUIDs
            scene.audioOutputOrderUIDs = audioOutputOrderUIDs
            scene.hiddenAudioInputUIDs = hiddenAudioInputUIDs
            scene.audioInputOrderUIDs = audioInputOrderUIDs
            scene.hiddenBluetoothDeviceIDs = hiddenBluetoothDeviceIDs
            scene.bluetoothDeviceOrderIDs = bluetoothDeviceOrderIDs
            scene.usesSplitArcForTopGap = usesSplitArcForTopGap
            scene.bluetoothTakeoverGlyph = bluetoothTakeoverGlyph
            scene.remembersLastPanelRoute = remembersLastPanelRoute
            scene.panelBackdropStyle = panelBackdropStyle
            scene.preferredReleaseMirror = preferredReleaseMirror
            scene.airPodsOuterRingDualSplit = airPodsOuterRingDualSplit
            scene.networkIndicatorCapMbps = max(10.0, min(2000.0, networkIndicatorCapMbps))
            scene.showsTemperatureMonitoring = showsTemperatureMonitoring
            scene.externalDisplayBackendMode = externalDisplayBackendMode
            scene.customIconColors = customIconColors
        }
    }

    public struct Preferences: Sendable, Equatable, Codable {
        public var slotMapping: OmniSlotMapping
        public var failsafeBatteryThresholdPercent: Int
        public var lowBatteryPeripheralAlertThresholdPercent: Int
        public var showInDock: Bool
        public var globalShortcutKeyCode: UInt16?
        public var hotKeyTogglePanel: OmniHotKeyCombo?
        public var hotKeyToggleAwake: OmniHotKeyCombo?
        public var hotKeyToggleMicMute: OmniHotKeyCombo?
        public var hotKeyToggleClipboard: OmniHotKeyCombo?
        public var preferredLanguage: String?
        /// 下拉面板模块「全序」的 rawValue 列表；空数组表示用户尚未设置，加载时回落到默认全序。
        public var popupSectionOrderRawValues: [String]
        /// 可见模块的 rawValue 列表；空数组表示用户尚未设置，加载时回落到全部模块。
        public var enabledPopupSectionRawValues: [String]
        /// 外观设置快照；启动时写回场景，refreshUI() 统一写盘。
        public var appearance: AppearancePreferences
        /// 用户已走完首次权限引导并点击「完成 · 开始使用」；默认 false，保证首次启动先显示引导。
        public var hasCompletedOnboarding: Bool

        public init(
            slotMapping: OmniSlotMapping = OmniSlotMapping(),
            failsafeBatteryThresholdPercent: Int = 20,
            lowBatteryPeripheralAlertThresholdPercent: Int = 15,
            showInDock: Bool = false,
            globalShortcutKeyCode: UInt16? = nil,
            hotKeyTogglePanel: OmniHotKeyCombo? = nil,
            hotKeyToggleAwake: OmniHotKeyCombo? = nil,
            hotKeyToggleMicMute: OmniHotKeyCombo? = nil,
            hotKeyToggleClipboard: OmniHotKeyCombo? = nil,
            preferredLanguage: String? = nil,
            popupSectionOrderRawValues: [String] = [],
            enabledPopupSectionRawValues: [String] = [],
            appearance: AppearancePreferences = AppearancePreferences(),
            hasCompletedOnboarding: Bool = false
        ) {
            self.slotMapping = slotMapping
            self.failsafeBatteryThresholdPercent = max(5, min(50, failsafeBatteryThresholdPercent))
            self.lowBatteryPeripheralAlertThresholdPercent = max(5, min(50, lowBatteryPeripheralAlertThresholdPercent))
            self.showInDock = showInDock
            self.globalShortcutKeyCode = globalShortcutKeyCode
            self.hotKeyTogglePanel = hotKeyTogglePanel
            self.hotKeyToggleAwake = hotKeyToggleAwake
            self.hotKeyToggleMicMute = hotKeyToggleMicMute
            self.hotKeyToggleClipboard = hotKeyToggleClipboard
            self.preferredLanguage = preferredLanguage
            self.popupSectionOrderRawValues = popupSectionOrderRawValues
            self.enabledPopupSectionRawValues = enabledPopupSectionRawValues
            self.appearance = appearance
            self.hasCompletedOnboarding = hasCompletedOnboarding
        }

        private enum CodingKeys: String, CodingKey {
            case slotMapping
            case failsafeBatteryThresholdPercent
            case lowBatteryPeripheralAlertThresholdPercent
            case showInDock
            case globalShortcutKeyCode
            case hotKeyTogglePanel
            case hotKeyToggleAwake
            case hotKeyToggleMicMute
            case hotKeyToggleClipboard
            case preferredLanguage
            case popupSectionOrderRawValues
            case enabledPopupSectionRawValues
            case appearance
            case hasCompletedOnboarding
        }

        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            slotMapping = try container.decode(OmniSlotMapping.self, forKey: .slotMapping)
            failsafeBatteryThresholdPercent = try container.decode(Int.self, forKey: .failsafeBatteryThresholdPercent)
            lowBatteryPeripheralAlertThresholdPercent = try container.decode(Int.self, forKey: .lowBatteryPeripheralAlertThresholdPercent)
            showInDock = try container.decode(Bool.self, forKey: .showInDock)
            globalShortcutKeyCode = try container.decodeIfPresent(UInt16.self, forKey: .globalShortcutKeyCode)
            hotKeyTogglePanel = try container.decodeIfPresent(OmniHotKeyCombo.self, forKey: .hotKeyTogglePanel)
            hotKeyToggleAwake = try container.decodeIfPresent(OmniHotKeyCombo.self, forKey: .hotKeyToggleAwake)
            hotKeyToggleMicMute = try container.decodeIfPresent(OmniHotKeyCombo.self, forKey: .hotKeyToggleMicMute)
            hotKeyToggleClipboard = try container.decodeIfPresent(OmniHotKeyCombo.self, forKey: .hotKeyToggleClipboard)
            preferredLanguage = try container.decodeIfPresent(String.self, forKey: .preferredLanguage)
            popupSectionOrderRawValues = try container.decodeIfPresent([String].self, forKey: .popupSectionOrderRawValues) ?? []
            enabledPopupSectionRawValues = try container.decodeIfPresent([String].self, forKey: .enabledPopupSectionRawValues) ?? []
            appearance = try container.decodeIfPresent(AppearancePreferences.self, forKey: .appearance) ?? AppearancePreferences()
            hasCompletedOnboarding = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
        }
    }

    public static let storageKey = "com.torus.app.preferences.v2"
    private var current: Preferences

    public init(initial: Preferences = Preferences()) {
        self.current = initial
    }

    /// 供应用启动同步预检阶段读取磁盘偏好，与异步 `load()` 共享同一 `storageKey`，消除新旧键名不一致。
    public static func loadSynchronously(suiteName: String? = nil) -> Preferences {
        let defaults = suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
        if let data = defaults.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode(Preferences.self, from: data) {
            return decoded
        }
        return Preferences()
    }

    public func load(suiteName: String? = nil) -> Preferences {
        let defaults = suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
        if let data = defaults.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode(Preferences.self, from: data) {
            current = decoded
        }
        return current
    }

    public func save(_ preferences: Preferences, suiteName: String? = nil) {
        current = preferences
        let defaults = suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
        if let encoded = try? JSONEncoder().encode(preferences) {
            defaults.set(encoded, forKey: Self.storageKey)
        }
    }

    public func currentPreferences() -> Preferences {
        return current
    }
}

/// 首次新手引导启动闸门：集中裁定何时应在启动与运行时强弹新手引导，消除多处条件分叉。
public enum OmniOnboardingGate {
    /// 启动入口预判 ActivationPolicy：未完成首次引导或蓝牙权限未授时切为常规前台应用以确保引导窗聚焦前置。
    public static func needsOnboardingAtBoot(
        hasCompletedOnboarding: Bool,
        bluetoothGranted: Bool
    ) -> Bool {
        !hasCompletedOnboarding || !bluetoothGranted
    }

    /// 运行时判定是否需要弹出/保持新手引导窗口。
    public static func shouldPresentOnboarding(
        hasCompletedOnboarding: Bool,
        bluetoothGranted: Bool,
        wifiLocationGranted: Bool,
        hasReceivedLocationStatus: Bool,
        dismissedInCurrentSession: Bool = false
    ) -> Bool {
        if dismissedInCurrentSession {
            return false
        }
        if !hasCompletedOnboarding {
            return true
        }
        if !bluetoothGranted {
            return true
        }
        if hasReceivedLocationStatus && !wifiLocationGranted {
            return true
        }
        return false
    }
}

/// 设置文件只包含白名单偏好，不导出 UserDefaults 全量，也不包含硬件读数。
public struct OmniSettingsTransferDocument: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1
    public static let maximumByteCount = 2 * 1024 * 1024

    public var schemaVersion: Int
    public var exportedAt: Date
    public var appVersion: String
    public var preferences: OmniPreferencesStore.Preferences

    public init(
        preferences: OmniPreferencesStore.Preferences,
        exportedAt: Date = Date(),
        appVersion: String = "1.0.0"
    ) {
        self.schemaVersion = Self.currentSchemaVersion
        self.exportedAt = exportedAt
        self.appVersion = appVersion
        self.preferences = preferences
    }

    public enum TransferError: Error, Equatable {
        case tooLarge
        case unsupportedSchema
        case malformed
    }

    public static func encode(_ document: OmniSettingsTransferDocument) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(document)
    }

    public static func decode(_ data: Data) throws -> OmniSettingsTransferDocument {
        guard data.count <= maximumByteCount else { throw TransferError.tooLarge }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let document: OmniSettingsTransferDocument
        do {
            document = try decoder.decode(OmniSettingsTransferDocument.self, from: data)
        } catch {
            throw TransferError.malformed
        }
        guard document.schemaVersion == currentSchemaVersion else {
            throw TransferError.unsupportedSchema
        }
        return document
    }
}

/// 单项导入差异条目，用于设置导入前的确认预览与一键撤销前快照对比
public struct OmniSettingsTransferDiffItem: Identifiable, Sendable, Equatable {
    public let id: String
    public let key: String
    public let currentValue: String
    public let importedValue: String

    public init(id: String? = nil, key: String, currentValue: String, importedValue: String) {
        self.id = id ?? key
        self.key = key
        self.currentValue = currentValue
        self.importedValue = importedValue
    }
}

/// 导入设置前的变更预览模型（供 Settings 导入预览弹窗及撤销恢复使用）
public struct OmniSettingsTransferPreview: Sendable, Equatable {
    public let document: OmniSettingsTransferDocument
    public let diffItems: [OmniSettingsTransferDiffItem]

    public init(document: OmniSettingsTransferDocument, diffItems: [OmniSettingsTransferDiffItem]) {
        self.document = document
        self.diffItems = diffItems
    }

    public static func build(
        current: OmniPreferencesStore.Preferences,
        importedDocument: OmniSettingsTransferDocument
    ) -> OmniSettingsTransferPreview {
        let next = importedDocument.preferences
        var diffs: [OmniSettingsTransferDiffItem] = []
        func record(_ key: String, _ cur: String, _ imp: String) {
            if cur != imp {
                diffs.append(OmniSettingsTransferDiffItem(key: key, currentValue: cur, importedValue: imp))
            }
        }
        record("appearance.accentTheme", current.appearance.accentTheme.rawValue, next.appearance.accentTheme.rawValue)
        record("appearance.iconPlacement", current.appearance.iconPlacement.rawValue, next.appearance.iconPlacement.rawValue)
        record("appearance.iconSizePt", "\(Int(current.appearance.iconSizePt))pt", "\(Int(next.appearance.iconSizePt))pt")
        record("appearance.capsuleSpacingPreset", current.appearance.capsuleSpacingPreset.rawValue, next.appearance.capsuleSpacingPreset.rawValue)
        record("appearance.showsVitalsCapsule", "\(current.appearance.showsVitalsCapsule)", "\(next.appearance.showsVitalsCapsule)")
        record("appearance.showsClipboardCapsule", "\(current.appearance.showsClipboardCapsule)", "\(next.appearance.showsClipboardCapsule)")
        record("appearance.showsFocusMicCapsule", "\(current.appearance.showsFocusMicCapsule)", "\(next.appearance.showsFocusMicCapsule)")
        record("appearance.showsCPUCapsule", "\(current.appearance.showsCPUCapsule)", "\(next.appearance.showsCPUCapsule)")
        record("appearance.showsGPUCapsule", "\(current.appearance.showsGPUCapsule)", "\(next.appearance.showsGPUCapsule)")
        record("appearance.showsMemoryCapsule", "\(current.appearance.showsMemoryCapsule)", "\(next.appearance.showsMemoryCapsule)")
        record("appearance.showsNetworkCapsule", "\(current.appearance.showsNetworkCapsule)", "\(next.appearance.showsNetworkCapsule)")
        record("appearance.showsTemperatureCapsule", "\(current.appearance.showsTemperatureCapsule)", "\(next.appearance.showsTemperatureCapsule)")
        record("appearance.showsFPSCapsule", "\(current.appearance.showsFPSCapsule)", "\(next.appearance.showsFPSCapsule)")
        record("appearance.showsDiskCapsule", "\(current.appearance.showsDiskCapsule)", "\(next.appearance.showsDiskCapsule)")
        record("appearance.showsPowerCapsule", "\(current.appearance.showsPowerCapsule)", "\(next.appearance.showsPowerCapsule)")
        record("appearance.showsPluginCapsule", "\(current.appearance.showsPluginCapsule)", "\(next.appearance.showsPluginCapsule)")
        record("appearance.fastRefreshInterval", "\(current.appearance.hardwareRefreshSchedule.fastMetricsIntervalSeconds)s", "\(next.appearance.hardwareRefreshSchedule.fastMetricsIntervalSeconds)s")
        record("appearance.slowRefreshInterval", "\(current.appearance.hardwareRefreshSchedule.slowMetricsIntervalSeconds)s", "\(next.appearance.hardwareRefreshSchedule.slowMetricsIntervalSeconds)s")
        record("slotMapping.outerRing", current.slotMapping.outerRing.rawValue, next.slotMapping.outerRing.rawValue)
        record("slotMapping.centerFocal", current.slotMapping.centerFocal.rawValue, next.slotMapping.centerFocal.rawValue)
        record("slotMapping.baseIndicator", current.slotMapping.baseIndicator.rawValue, next.slotMapping.baseIndicator.rawValue)
        record("clipboard.historyLimit", "\(current.appearance.clipboardPreferences.historyLimit)", "\(next.appearance.clipboardPreferences.historyLimit)")
        record("preferredLanguage", current.preferredLanguage ?? "system", next.preferredLanguage ?? "system")
        record("showInDock", "\(current.showInDock)", "\(next.showInDock)")
        record("failsafeBatteryThresholdPercent", "\(current.failsafeBatteryThresholdPercent)%", "\(next.failsafeBatteryThresholdPercent)%")
        record("appearance.hardwareRefreshIntervalSeconds", "\(current.appearance.hardwareRefreshIntervalSeconds)s", "\(next.appearance.hardwareRefreshIntervalSeconds)s")
        record("appearance.batteryRefreshIntervalSeconds", "\(current.appearance.batteryRefreshIntervalSeconds)s", "\(next.appearance.batteryRefreshIntervalSeconds)s")
        record("appearance.showsTemperatureMonitoring", "\(current.appearance.showsTemperatureMonitoring)", "\(next.appearance.showsTemperatureMonitoring)")
        return OmniSettingsTransferPreview(document: importedDocument, diffItems: diffs)
    }
}
