import Foundation
import TorusCore
#if canImport(SwiftUI)
import SwiftUI
import Combine

/// 持久化单例 ViewModel：只挂载一次 NSHostingView，完整驱动主摘要页 + 二级钻取详情页 + 独立 4 分组 8 频道设置窗口
@MainActor
public final class OmniConsoleViewModel: ObservableObject {
    @Published public var scene: OmniSceneState = OmniSceneState()
    @Published public var route: OmniPanelRoute = .summary
    @Published public var selectedTab: OmniConsoleView.ConsoleTab = .dashboard
    @Published public var selectedSettingsTab: OmniSettingsChannel = .menuBarAndIcons
    @Published public var selectedMenuBarSegment: OmniSettingsMenuBarSegment = .primaryIcon
    @Published public var selectedThemeConsoleSegment: OmniSettingsThemeConsoleSegment = .theme
    @Published public var selectedHardwareSegment: OmniSettingsHardwareNetworkSegment = .audioBluetooth
    @Published public var selectedClipboardSegment: OmniSettingsClipboardSegment = .generalAndUI
    @Published public var selectedAutomationAISegment: OmniSettingsAutomationAISegment = .scenesAndRules
    @Published public var selectedGeneralAboutSegment: OmniSettingsGeneralAboutSegment = .preferences
    @Published public var settingsSearchQuery: String = ""
    @Published public var pendingImportPreview: OmniSettingsTransferPreview? = nil
    @Published public var canUndoLastImport: Bool = false
    @Published public var toastMessage: String? = nil
    @Published public var showsAllOutputDevices: Bool = false
    @Published public var showsAllInputDevices: Bool = false
    @Published public var showsWiFiLinkAdvanced: Bool = true
    /// 与 `OmniAnchoredPanel.syncContentSizeToDesign(screen:)` 1:1 联动的面板实际尺寸（紧凑屏幕自动钳制）
    @Published public var panelWidth: CGFloat = OmniDesign.panelWidth
    @Published public var panelHeight: CGFloat = OmniDesign.panelHeight
    @Published public var clipboardEntries: [OmniClipboardEntry] = []
    @Published public var isClipboardPaused: Bool = false
    @Published public var clipboardIgnoresOnlyNextEvent: Bool = false
    @Published public var clipboardSelectedID: UUID? = nil
    @Published public var clipboardSelectedIDs: [UUID] = []
    @Published public var clipboardPasteStack: OmniClipboardPasteStackSnapshot? = nil
    @Published public var clipboardSlideoutExpanded: Bool = false
    @Published public var clipboardSlideoutPlacement: OmniSlideoutPlacement = .right
    @Published public var clipboardMainColumnWidth: CGFloat = 420
    @Published public var clipboardPreviewWidth: CGFloat = 360
    @Published public var clipboardStorageByteSize: Int64 = 0
    @Published public var clipboardEditingEntry: OmniClipboardEntry? = nil
    @Published public var clipboardSnippets: [OmniClipboardSnippet] = []
    @Published public var clipboardEditingSnippet: OmniClipboardSnippet? = nil
    @Published public var isCreatingClipboardSnippet: Bool = false
    @Published public var isClipboardPanelVisible: Bool = false
    public let clipboardRowHoverRegistry = OmniClipboardRowHoverRegistry()
    @Published public var isAccessibilityTrusted: Bool = false
    @Published public var liveBytesInPerSec: UInt64 = 0
    @Published public var liveBytesOutPerSec: UInt64 = 0
    @Published public var hotKeys: [OmniHotKeyAction: OmniHotKeyCombo] = [:]
    @Published public var vitalsFocusSection: OmniVitalsFocusSection? = nil
    @Published public var vitalsFocusToken: UUID = UUID()
    @Published public var powerHelperLastError: String? = nil
    @Published public var localPluginDiagnostic: OmniLocalIconPluginDiagnostic? = nil
    @Published public var connectingWiFiSSID: String? = nil
    @Published public var passwordPromptWiFiSSID: String? = nil
    @Published public var isSystemDarkMode: Bool = OmniSystemHardwareBridge.isSystemDarkModeEnabled()
    @Published public var isNightShiftEnabled: Bool = OmniSystemHardwareBridge.isNightShiftEnabled()
    @Published public var isTrueToneSupported: Bool = OmniSystemHardwareBridge.isTrueToneSupported()
    @Published public var isTrueToneEnabled: Bool = OmniSystemHardwareBridge.isTrueToneEnabled()
    @Published public var ejectingVolumePaths: Set<String> = []
    @Published public var lastActiveExternalApp: (bundleID: String, name: String)? = nil
    @Published public var focusTimerNow: Date = Date()
    @Published public var activeBackgroundServices: Set<OmniBackgroundServiceKind> = Set(OmniBackgroundServiceKind.allCases)
    @Published public var networkDiagnosticResult: OmniNetworkDiagnosticResult = OmniNetworkDiagnosticResult()
    @Published public var isRunningNetworkLatencyTest: Bool = false
    @Published public var isFetchingPublicIP: Bool = false
    @Published public var isFlushingDNSCache: Bool = false
    @Published public var startupItems: [OmniStartupItem] = []
    @Published public var isLoadingStartupItems: Bool = false
    @Published public var notchCollapsedCapsuleCount: Int = 0
    @Published public var hardwareAIDiagnosisText: String? = nil
    @Published public var isRunningHardwareAIDiagnosis: Bool = false
    @Published public var appleIntelligenceStatus: OmniAppleIntelligenceStatus = OmniAppleIntelligenceService.currentAvailability()
    @Published public var isRunningAISelfTest: Bool = false
    @Published public var aiSelfTestMessage: String? = nil
    @Published public var availableLocalPlugins: [OmniLocalIconPluginSnapshot] = []
    @Published public var isKeyboardCleaningActive: Bool = false
    @Published public var recentColorSwatches: [OmniColorSwatch] = []
    @Published public var maintenanceState: OmniSystemMaintenanceState = OmniSystemMaintenanceState()
    @Published public var storageCleanupEntries: [OmniStorageCleanupEntry] = []
    @Published public var isScanningStorageCleanup: Bool = false
    @Published public var quarantinedInspection: OmniQuarantineInspection? = nil
    @Published public var fileShelfItems: [OmniFileShelfItem] = []
    @Published public var calendarAuthState: OmniCalendarAuthorizationState = .notDetermined
    @Published public var activeSyncedLyrics: OmniSyncedLyricsDocument? = nil
    @Published public var isLoadingSyncedLyrics: Bool = false
    @Published public var commandPaletteWindows: [OmniSwitchableWindowItem] = []

    // 防休眠回调
    public var onToggleAwake: @MainActor (OmniAwakeMode, Int?) -> Void = { _, _ in }
    public var onSelectAwakeMode: @MainActor (OmniAwakeMode) -> Void = { _ in }
    public var onSelectAwakeDuration: @MainActor (Int?) -> Void = { _ in }

    // 电池、电源模式与特权助手回调
    public var onRefreshBatteryDetails: @MainActor () -> Void = {}
    public var onToggleFullCharge: @MainActor (Bool) -> Void = { _ in }
    public var onToggleLowPowerMode: @MainActor (Bool) -> Void = { _ in }
    public var onToggleHighPowerMode: @MainActor (Bool) -> Void = { _ in }
    public var onToggleClamshellDisableSleep: @MainActor (Bool) -> Void = { _ in }
    public var onRegisterPrivilegedHelper: @MainActor () -> Void = {}
    public var onUnregisterPrivilegedHelper: @MainActor () -> Void = {}
    public var onRefreshPrivilegedHelperStatus: @MainActor () -> Void = {}
    public var onOpenLoginItemsSettings: @MainActor () -> Void = {}

    // 网络与 Wi-Fi 回调
    public var onToggleWiFiPower: @MainActor (Bool) -> Void = { _ in }
    public var onScanWiFiNetworks: @MainActor () -> Void = {}
    public var onConnectWiFi: @MainActor (OmniWiFiNetworkItem, String?) -> Void = { _, _ in }
    public var onDisconnectWiFi: @MainActor () -> Void = {}
    public var onRequestWiFiLocationPermission: @MainActor () -> Void = {}

    // 首次启动引导状态（承载于独立设置窗口而非下拉面板）
    @Published public var showsOnboarding: Bool = false
    public var onCompleteOnboarding: @MainActor () -> Void = {}
    public var onSkipOnboarding: @MainActor () -> Void = {}
    public var onRequestBluetoothPermission: @MainActor () -> Void = {}
    public var onOpenOnboardingSettings: @MainActor (String) -> Void = { _ in }

    // 音频输出、输入与外接显示器回调
    public var onVolumeChanged: @MainActor (Double) -> Void = { _ in }
    public var onToggleMute: @MainActor () -> Void = {}
    public var onSelectOutputDevice: @MainActor (UInt32) -> Void = { _ in }
    public var onSelectListeningMode: @MainActor (UInt32, OmniPeripheralInfo.ListeningMode) -> Void = { _, _ in }
    public var onInputVolumeChanged: @MainActor (Double) -> Void = { _ in }
    public var onToggleInputMute: @MainActor () -> Void = {}
    public var onSelectInputDevice: @MainActor (UInt32) -> Void = { _ in }
    public var onDDCBrightnessChanged: @MainActor (UInt32, Double) -> Void = { _, _ in }
    public var onDDCSoftwareBrightnessChanged: @MainActor (UInt32, Double) -> Void = { _, _ in }
    public var onDDCVolumeChanged: @MainActor (UInt32, Double) -> Void = { _, _ in }
    public var onDDCInputSourceSelected: @MainActor (UInt32, OmniDDCInputSource) -> Void = { _, _ in }
    public var onDisplayModeSelected: @MainActor (UInt32, OmniDisplayModeOption) -> Void = { _, _ in }
    public var onDisplayRotationSelected: @MainActor (UInt32, OmniDisplayRotation) -> Void = { _, _ in }
    public var onBuiltinDisplayBrightnessChanged: @MainActor (Double) -> Void = { _ in }
    public var onToggleHiddenDisplay: @MainActor (UInt32, Bool) -> Void = { _, _ in }
    public var onToggleHiddenAudioOutput: @MainActor (String, Bool) -> Void = { _, _ in }
    public var onMoveAudioOutputOrder: @MainActor (String, Int) -> Void = { _, _ in }
    public var onResetAudioOutputCustomization: @MainActor () -> Void = {}
    public var onToggleHiddenAudioInput: @MainActor (String, Bool) -> Void = { _, _ in }
    public var onMoveAudioInputOrder: @MainActor (String, Int) -> Void = { _, _ in }
    public var onResetAudioInputCustomization: @MainActor () -> Void = {}
    public var onToggleHiddenBluetoothDevice: @MainActor (String, Bool) -> Void = { _, _ in }
    public var onMoveBluetoothDeviceOrder: @MainActor (String, Int) -> Void = { _, _ in }
    public var onResetBluetoothCustomization: @MainActor () -> Void = {}
    public var onRefreshSystemVitals: @MainActor () -> Void = {}

    // 剪贴板历史操作回调
    public var onPinClipboardEntry: @MainActor (UUID) -> Void = { _ in }
    public var onRemoveClipboardEntry: @MainActor (UUID) -> Void = { _ in }
    public var onDeleteClipboardEntries: @MainActor ([UUID]) -> Void = { _ in }
    public var onClearClipboardEntries: @MainActor (Bool) -> Void = { _ in }
    public var onCopyClipboardEntry: @MainActor (OmniClipboardEntry) -> Void = { _ in }
    public var onCopyClipboardEntryPlainText: @MainActor (OmniClipboardEntry) -> Void = { _ in }
    public var onSelectClipboardEntriesWithModifiers: @MainActor ([UUID], OmniClipboardModifierMask) -> Void = { _, _ in }
    public var onCopyRawClipboardText: @MainActor (String) -> Void = { _ in }
    public var onEditClipboardEntry: @MainActor (_ id: UUID, _ customTitle: String?, _ pinKey: String?, _ updatedPlainText: String?) -> Void = { _, _, _, _ in }
    public var onReorderClipboardPins: @MainActor (IndexSet, Int) -> Void = { _, _ in }
    public var onToggleClipboardPaused: @MainActor () -> Void = {}
    public var onToggleClipboardIgnoreNextOnly: @MainActor () -> Void = {}
    public var onStopClipboardPasteStack: @MainActor () -> Void = {}
    public var onOpenClipboardPanel: @MainActor () -> Void = {}
    public var onDismissClipboardPanel: @MainActor () -> Void = {}
    public var onToggleClipboardSlideout: @MainActor () -> Void = {}
    public var onSetClipboardSlideoutExpanded: @MainActor (Bool) -> Void = { _ in }
    public var onAdjustClipboardSlideoutWidth: @MainActor (CGFloat) -> Void = { _ in }
    public var onSetClipboardPanelSuppressAutoClose: @MainActor (Bool) -> Void = { _ in }
    public var onLoadClipboardImageData: @MainActor (UUID) -> Data? = { _ in nil }
    public var onLoadClipboardFullText: @MainActor (OmniClipboardEntry) -> String = { $0.plainTextRepresentation }
    public var onRequestClipboardOCR: @MainActor (UUID) -> Void = { _ in }
    public var onForceRerunClipboardOCR: @MainActor (UUID) -> Void = { _ in }
    public var onSaveClipboardSnippet: @MainActor (_ id: UUID?, _ title: String, _ keyword: String, _ content: String) -> Void = { _, _, _, _ in }
    public var onSaveEntryAsClipboardSnippet: @MainActor (OmniClipboardEntry) -> Void = { _ in }
    public var onDeleteClipboardSnippet: @MainActor (UUID) -> Void = { _ in }
    public var onActivateClipboardSnippet: @MainActor (OmniClipboardSnippet, OmniClipboardModifierMask) -> Void = { _, _ in }
    public var onPinClipboardEntryToScreen: @MainActor (OmniClipboardEntry) -> Void = { _ in }
    public var onCaptureRegionToPin: @MainActor () -> Void = {}
    public var onCaptureRegionToOCR: @MainActor () -> Void = {}
    public var onRefreshStartupItems: @MainActor () -> Void = {}
    public var onToggleStartupItemEnabled: @MainActor (OmniStartupItem, Bool) -> Void = { _, _ in }
    public var onMoveStartupItemToTrash: @MainActor (OmniStartupItem) -> Void = { _ in }
    public var onRevealStartupItemInFinder: @MainActor (OmniStartupItem) -> Void = { _ in }
    public var onOpenStartupBackupsFolder: @MainActor () -> Void = {}
    public var onCopyStartupPlistXML: @MainActor (String) -> Void = { _ in }
    public var onSendMediaControl: @MainActor (OmniMediaControlCommand) -> Void = { _ in }
    public var onSeekMediaPosition: @MainActor (Double) -> Void = { _ in }
    public var onOpenActiveMediaPlayer: @MainActor () -> Void = {}
    public var onRefreshNowPlayingNow: @MainActor () -> Void = {}
    public var onUpdateShowsNowPlayingMediaBar: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateReadsRunningMediaTrackInfo: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateClipboardPreferences: @MainActor (OmniClipboardPreferences) -> Void = { _ in }
    public var onClipboardPointerMoved: @MainActor (_ windowPoint: NSPoint, _ screenPoint: NSPoint) -> Void = { _, _ in }

    // 蓝牙、VPN 与系统性能治理回调
    public var onToggleBluetoothPower: @MainActor (Bool) -> Void = { _ in }
    public var onToggleBluetoothDeviceConnection: @MainActor (String, Bool) -> Void = { _, _ in }
    public var onRefreshPeripherals: @MainActor () -> Void = {}
    public var onSelectInputSource: @MainActor (String) -> Void = { _ in }
    public var onToggleSystemVPN: @MainActor (String, Bool) -> Void = { _, _ in }
    public var onForceRefreshProcesses: @MainActor () -> Void = {}
    public var onTerminateProcess: @MainActor ([Int32], String, Bool) -> Void = { _, _, _ in }
    public var onOpenActivityMonitor: @MainActor () -> Void = {}

    // 外观、槽位与设置项回调
    public var onSlotMappingChanged: @MainActor (OmniSlotMapping) -> Void = { _ in }
    public var onUpdateIconPlacement: @MainActor (OmniIconPlacement) -> Void = { _ in }
    public var onResetMenuBarPositionToRightmost: @MainActor () -> Void = {}
    public var onUpdateIconSize: @MainActor (Double) -> Void = { _ in }
    public var onUpdateRingStrokeStyle: @MainActor (OmniRingStrokeStyle) -> Void = { _ in }
    public var onUpdateDockBackgroundStyle: @MainActor (OmniDockBackgroundStyle) -> Void = { _ in }
    public var onUpdateAccentTheme: @MainActor (OmniAccentTheme) -> Void = { _ in }
    public var onUpdateVisualTheme: @MainActor (OmniVisualTheme) -> Void = { _ in }
    public var onUpdatePanelSizePreset: @MainActor (OmniPanelSizePreset) -> Void = { _ in }
    public var onUpdateVolumeIndicatorStyle: @MainActor (OmniVolumeIndicatorStyle) -> Void = { _ in }
    public var onUpdateShowsChargingBolt: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateShowsChargingAnimation: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateInvertsScrollWheelDirection: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateShowsVitalsCapsule: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateShowsFocusMicCapsule: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateShowsClipboardCapsule: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateCapsuleEnabled: @MainActor (OmniMenuBarCapsuleKind, Bool) -> Void = { _, _ in }
    public var onMoveMenuBarCapsule: @MainActor (OmniMenuBarCapsuleKind, Int) -> Void = { _, _ in }
    public var onReorderMenuBarCapsule: @MainActor (OmniMenuBarCapsuleKind, OmniMenuBarCapsuleKind) -> Void = { _, _ in }
    public var onUpdateMenuBarCapsuleOrder: @MainActor ([OmniMenuBarCapsuleKind]) -> Void = { _ in }
    public var onResetMenuBarCapsuleOrder: @MainActor () -> Void = {}
    public var onUpdateAutoCollapseCapsulesForNotch: @MainActor (Bool) -> Void = { _ in }
    public var onUpdatePrimaryIconStyle: @MainActor (OmniPrimaryIconStyle) -> Void = { _ in }
    public var onUpdateCapsuleSpacingPreset: @MainActor (OmniCapsuleSpacingPreset) -> Void = { _ in }
    public var onUpdateClipboardHistoryLimit: @MainActor (Int) -> Void = { _ in }
    public var onUpdateClipboardSearchMode: @MainActor (OmniClipboardSearchMode) -> Void = { _ in }
    public var onUpdateIgnoresRemoteClipboard: @MainActor (Bool) -> Void = { _ in }
    public var onUpdatePastesAutomatically: @MainActor (Bool) -> Void = { _ in }
    public var onRequestAccessibilityPermission: @MainActor () -> Void = {}
    public var onUpdateHotKey: @MainActor (OmniHotKeyAction, OmniHotKeyCombo?) -> Void = { _, _ in }
    public var onUpdateLowBatteryThreshold: @MainActor (Int) -> Void = { _ in }
    public var onUpdateFullRingThreshold: @MainActor (Int) -> Void = { _ in }
    public var onUpdateFailsafeThreshold: @MainActor (Int) -> Void = { _ in }
    public var onUpdateShowsPowerFlow: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateShowsHighEnergyApps: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateShowsLocalIPInNetworkCard: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateBluetoothIconTakeover: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateBluetoothVolumeBlueTint: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateShowsPeripheralBattery: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateMaxVisibleBluetoothDevices: @MainActor (Int) -> Void = { _ in }
    public var onUpdateScrollWheelVolumeControl: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateScrollWheelFeedbackSound: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateMaxVisibleAudioDevices: @MainActor (Int) -> Void = { _ in }
    public var onUpdateShowsBatteryPercentage: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateUsesStatusBasedArcColor: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateWiFiIconScale: @MainActor (Int) -> Void = { _ in }
    public var onUpdateBluetoothIconScale: @MainActor (Int) -> Void = { _ in }
    public var onUpdatePrefersNetworkIssueOverBluetoothIcon: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateAlwaysExpandsAudioDeviceList: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateHardwareRefreshInterval: @MainActor (Int) -> Void = { _ in }
    public var onUpdateScrollWheelStepPercent: @MainActor (Int) -> Void = { _ in }
    public var onUpdateUsesZhongForPinyinLabel: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateConfirmsWiFiPowerOff: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateRightClickAction: @MainActor (OmniRightClickAction) -> Void = { _ in }
    public var onUpdateEnablesHoverToOpenPanel: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateCapsuleHoverEnabled: @MainActor (OmniMenuBarCapsuleKind, Bool) -> Void = { _, _ in }
    public var onResetCapsuleHoverDefaults: @MainActor () -> Void = {}
    public var onSetAllCapsulesHoverEnabled: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateHoverAutoDismissesOnMouseLeave: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateHoverOpenDelayMs: @MainActor (Int) -> Void = { _ in }
    public var onUpdateBatteryRefreshInterval: @MainActor (Int) -> Void = { _ in }
    public var onUpdateOuterRingSource: @MainActor (OmniOuterRingSource) -> Void = { _ in }
    public var onUpdateUsesSplitArcForTopGap: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateBluetoothVolumeTintMode: @MainActor (OmniBluetoothVolumeTintMode) -> Void = { _ in }
    public var onUpdateBluetoothTakeoverGlyph: @MainActor (OmniBluetoothTakeoverGlyph) -> Void = { _ in }
    public var onUpdateRemembersLastPanelRoute: @MainActor (Bool) -> Void = { _ in }
    public var onUpdatePanelBackdropStyle: @MainActor (OmniPanelBackdropStyle) -> Void = { _ in }
    public var onUpdateLiquidGlassIntensity: @MainActor (Double) -> Void = { _ in }
    public var onUpdatePanelOpenAnimation: @MainActor (OmniPanelOpenAnimation) -> Void = { _ in }
    public var onUpdateIncludesPurgeableInUsedMemory: @MainActor (Bool) -> Void = { _ in }
    public var onUpdatePreferredReleaseMirror: @MainActor (OmniReleaseMirror) -> Void = { _ in }
    public var onUpdateAirPodsOuterRingDualSplit: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateNetworkIndicatorCapMbps: @MainActor (Double) -> Void = { _ in }
    public var onUpdateShowsTemperatureMonitoring: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateExternalDisplayBackendMode: @MainActor (OmniExternalDisplayBackendMode) -> Void = { _ in }
    public var onUpdateCustomIconColors: @MainActor (OmniIconCustomColors) -> Void = { _ in }
    public var onUpdateSpeedUnitStyle: @MainActor (OmniSpeedUnitStyle) -> Void = { _ in }
    public var onApplyCapsulePreset: @MainActor (OmniCapsulePreset) -> Void = { _ in }
    public var onToggleSystemDarkMode: @MainActor () -> Void = {}
    public var onToggleNightShift: @MainActor () -> Void = {}
    public var onToggleTrueTone: @MainActor () -> Void = {}
    public var onSleepDisplayNow: @MainActor () -> Void = {}
    public var onEjectVolume: @MainActor (_ mountPath: String, _ name: String) -> Void = { _, _ in }
    public var onEjectAllExternalVolumes: @MainActor () -> Void = {}
    public var onUpdateAutoSwitchInputSourceEnabled: @MainActor (Bool) -> Void = { _ in }
    public var onUpsertAppInputSourceRule: @MainActor (OmniAppInputSourceRule) -> Void = { _ in }
    public var onToggleAppInputSourceRule: @MainActor (UUID, Bool) -> Void = { _, _ in }
    public var onRemoveAppInputSourceRule: @MainActor (UUID) -> Void = { _ in }
    public var onStartFocusTimer: @MainActor (_ minutes: Int, _ label: String?) -> Void = { _, _ in }
    public var onStartPomodoroTimer: @MainActor (_ workMinutes: Int, _ breakMinutes: Int, _ label: String?) -> Void = { _, _, _ in }
    public var onAdvancePomodoroPhase: @MainActor () -> Void = {}
    public var onToggleFocusTimerMenuBarBadge: @MainActor (Bool) -> Void = { _ in }
    public var onToggleFocusTimerPause: @MainActor () -> Void = {}
    public var onExtendFocusTimer: @MainActor (Int) -> Void = { _ in }
    public var onStopFocusTimer: @MainActor () -> Void = {}
    public var onAddFilesToShelf: @MainActor ([URL]) -> Void = { _ in }
    public var onAddTextToShelf: @MainActor (String) -> Void = { _ in }
    public var onRemoveShelfItem: @MainActor (UUID) -> Void = { _ in }
    public var onClearShelf: @MainActor () -> Void = {}
    public var onShareShelfViaAirDrop: @MainActor () -> Void = {}
    public var onZipShelfItems: @MainActor () -> Void = {}
    public var onConvertShelfImage: @MainActor (OmniFileShelfItem, OmniShelfImageConvertFormat) -> Void = { _, _ in }
    public var onUpdateShowsUpcomingMeetings: @MainActor (Bool) -> Void = { _ in }
    public var onRequestCalendarPermission: @MainActor () -> Void = {}
    public var onRefreshCalendarMeetings: @MainActor () -> Void = {}
    public var onJoinMeeting: @MainActor (OmniUpcomingMeetingItem) -> Void = { _ in }
    public var onUpdateEnablesSyncedLyrics: @MainActor (Bool) -> Void = { _ in }
    public var onRefreshSyncedLyrics: @MainActor () -> Void = {}
    public var onRunAutomationRuleNow: @MainActor (UUID) -> Void = { _ in }
    public var onUpdateShowsLiveHUDFeedback: @MainActor (Bool) -> Void = { _ in }
    public var onShareClipboardEntryViaAirDrop: @MainActor (OmniClipboardEntry) -> Void = { _ in }
    public var onStartScreenCleaning: @MainActor () -> Void = {}
    public var onToggleKeyboardCleaning: @MainActor () -> Void = {}
    public var onPickScreenColor: @MainActor () -> Void = {}
    public var onCopyColorSwatchFormat: @MainActor (OmniColorSwatch, OmniColorCopyFormat) -> Void = { _, _ in }
    public var onRefreshMaintenanceState: @MainActor () -> Void = {}
    public var onToggleStageManager: @MainActor () -> Void = {}
    public var onToggleHiddenFiles: @MainActor () -> Void = {}
    public var onToggleDockAutoHide: @MainActor () -> Void = {}
    public var onEmptyTrash: @MainActor () -> Void = {}
    public var onQuitAllApps: @MainActor () -> Void = {}
    public var onInspectQuarantineURL: @MainActor (URL) -> Void = { _ in }
    public var onBrowseQuarantineApp: @MainActor () -> Void = {}
    public var onRepairQuarantine: @MainActor (URL) -> Void = { _ in }
    public var onScanStorageCleanup: @MainActor () -> Void = {}
    public var onTrashStorageCleanupEntries: @MainActor ([OmniStorageCleanupEntry]) -> Void = { _ in }
    public var onLockScreenNow: @MainActor () -> Void = {}
    public var onStartScreenSaver: @MainActor () -> Void = {}
    public var onUpdateHardwareRefreshSchedule: @MainActor (OmniHardwareRefreshSchedule) -> Void = { _ in }
    public var onToggleHighEnergyAppsExpanded: @MainActor (Bool) -> Void = { _ in }
    public var onReloadLocalIconPlugins: @MainActor () -> Void = {}
    public var onInstallSampleIconPlugin: @MainActor () -> Void = {}
    public var onOpenLocalPluginFolder: @MainActor () -> Void = {}
    public var onOpenExternalLink: @MainActor (String) -> Void = { _ in }
    public var onCheckForUpdates: @MainActor () -> Void = {}
    public var onOpenUpdateSheet: @MainActor () -> Void = {}
    public var onStartInAppUpdateInstall: @MainActor () -> Void = {}
    public var onSkipUpdateVersion: @MainActor () -> Void = {}
    public var onUpdateAutoCheckUpdates: @MainActor (Bool) -> Void = { _ in }
    public var onUpdatePeripheralLowBatteryAlert: @MainActor (Bool, Int) -> Void = { _, _ in }
    public var onUpdateChargeTargetReminder: @MainActor (Bool, Int) -> Void = { _, _ in }
    public var onUpdateHardwareChargeLimit: @MainActor (Bool, Int) -> Void = { _, _ in }
    public var onUpdateAwakeCompletionReminder: @MainActor (Bool) -> Void = { _ in }
    public var onApplySceneProfile: @MainActor (OmniSceneProfile) -> Void = { _ in }
    public var onUpdateAutoSwitchSceneProfile: @MainActor (Bool) -> Void = { _ in }
    public var onUpdateDeskPreferredAudioOutputUID: @MainActor (String?) -> Void = { _ in }
    public var onRunNetworkLatencyDiagnostic: @MainActor () -> Void = {}
    public var onFetchPublicIPDiagnostic: @MainActor () -> Void = {}
    public var onFlushDNSCacheDiagnostic: @MainActor () -> Void = {}
    public var onExportSettings: @MainActor () -> Void = {}
    public var onImportSettings: @MainActor () -> Void = {}
    public var onConfirmPendingSettingsImport: @MainActor () -> Void = {}
    public var onCancelPendingSettingsImport: @MainActor () -> Void = {}
    public var onUndoSettingsImport: @MainActor () -> Void = {}
    public var onTogglePopupSection: @MainActor (OmniPopupSection, Bool) -> Void = { _, _ in }
    public var onApplyFeatureSuitePreset: @MainActor (OmniFeatureSuitePreset) -> Void = { _ in }
    public var onUpdatePopupSectionOrder: @MainActor ([OmniPopupSection]) -> Void = { _ in }
    public var onResetPopupSectionOrder: @MainActor () -> Void = {}
    public var onExecuteCommandAction: @MainActor (OmniCommandAction) -> Void = { _ in }
    public var onParseAICommandQuery: @MainActor (String) async -> (actions: [OmniCommandAction], summary: String?) = { _ in ([], nil) }
    public var onRunHardwareAIDiagnosis: @MainActor () -> Void = {}
    public var onRefreshAppleIntelligenceStatus: @MainActor () -> Void = {}
    public var onAppearAppleIntelligenceSection: @MainActor () -> Void = {}
    public var onRunAppleIntelligenceSelfTest: @MainActor () -> Void = {}
    public var onToggleAutomationRule: @MainActor (UUID, Bool) -> Void = { _, _ in }
    public var onAddAutomationRule: @MainActor (OmniAutomationRule) -> Void = { _ in }
    public var onDeleteAutomationRule: @MainActor (UUID) -> Void = { _ in }
    public var onTransformClipboardEntryWithAI: @MainActor (OmniClipboardEntry, OmniAIClipboardTransformMode) async -> Result<String, OmniAppleIntelligenceError> = { _, _ in .failure(.emptyInput) }
    public var onExtractClipboardTagsWithAI: @MainActor (OmniClipboardEntry) async -> Result<[String], OmniAppleIntelligenceError> = { _ in .failure(.emptyInput) }
    public var onSmartSaveEntryAsSnippetWithAI: @MainActor (OmniClipboardEntry) async -> OmniAISnippetSuggestion? = { _ in nil }
    public var onInstallPluginTemplate: @MainActor (OmniLocalIconPluginTemplate) -> Void = { _ in }
    public var onSelectPreferredLocalPlugin: @MainActor (String?) -> Void = { _ in }
    public var onCopyPluginTemplateCommand: @MainActor (OmniLocalIconPluginTemplate) -> Void = { _ in }
    public var onUpdateActivePluginValue: @MainActor (String, String) -> Void = { _, _ in }
    public var onCaptureDeskProfile: @MainActor (String, Bool) -> Void = { _, _ in }
    public var onApplyDeskProfile: @MainActor (UUID) -> Void = { _ in }
    public var onDeleteDeskProfile: @MainActor (UUID) -> Void = { _ in }

    /// 语言覆盖是全局静态量而非 @Published；切换后必须显式通知 SwiftUI 重算 body
    public func notifyLocalizationChanged() {
        objectWillChange.send()
    }

    public var onOpenSettingsWindow: @MainActor (OmniSettingsChannel?) -> Void = { _ in }
    public var onOpenIconGuideWindow: @MainActor () -> Void = {}
    public var onSelectLanguage: @MainActor (String?) -> Void = { _ in }
    public var onOpenSystemSettings: @MainActor (String) -> Void = { _ in }
    public var onQuitApp: @MainActor () -> Void = {}

    private var toastDismissTask: Task<Void, Never>?

    public init() {}

    public func navigateToSettings(channel: OmniSettingsChannel, segmentID: String? = nil) {
        settingsSearchQuery = ""
        selectedSettingsTab = channel
        guard let segmentID else { return }
        switch channel {
        case .menuBarAndIcons:
            if let seg = OmniSettingsMenuBarSegment(rawValue: segmentID) {
                selectedMenuBarSegment = seg
            }
        case .themeAndConsole:
            if let seg = OmniSettingsThemeConsoleSegment(rawValue: segmentID) {
                selectedThemeConsoleSegment = seg
            }
        case .hardwareAndNetwork:
            if let seg = OmniSettingsHardwareNetworkSegment(rawValue: segmentID) {
                selectedHardwareSegment = seg
            }
        case .clipboard:
            if let seg = OmniSettingsClipboardSegment(rawValue: segmentID) {
                selectedClipboardSegment = seg
            }
        case .automationAndAI:
            if let seg = OmniSettingsAutomationAISegment(rawValue: segmentID) {
                selectedAutomationAISegment = seg
            }
        case .generalAndAbout:
            if let seg = OmniSettingsGeneralAboutSegment(rawValue: segmentID) {
                selectedGeneralAboutSegment = seg
            }
        case .powerAndAwake, .performanceAndSensors:
            break
        }
    }

    public func showToast(_ text: String) {
        toastMessage = text
        toastDismissTask?.cancel()
        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}
#endif
