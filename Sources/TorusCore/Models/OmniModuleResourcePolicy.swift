import Foundation

/// 后台硬件监听与采样服务子系统标识（按需启用，未依赖的子系统彻底休眠以实现零后台开销）
public enum OmniBackgroundServiceKind: String, CaseIterable, Sendable, Hashable {
    case awake
    case battery
    case network
    case vpn
    case audio
    case bluetooth
    case inputSource
    case displayDDC
    case clipboard
    case systemVitals
    case localPlugin
    case screenshotWatcher
    case nowPlaying
}

/// 一键功能模块按需预设（帮助用户按工作流精简功能、降低常驻 CPU/内存/电量占用）
public enum OmniFeatureSuitePreset: String, CaseIterable, Identifiable, Sendable {
    case essential
    case productivity
    case fullSuite

    public var id: String { rawValue }

    public var enabledSections: [OmniPopupSection] {
        switch self {
        case .essential:
            return [.awake, .battery, .network, .volume]
        case .productivity:
            return [.awake, .battery, .network, .bluetooth, .volume, .audioInput, .inputSource, .systemControls]
        case .fullSuite:
            return OmniPopupSection.allCases
        }
    }
}

/// 单个面板模块对应的后台服务当前状态
public enum OmniSectionServiceStatus: String, Sendable, Equatable {
    case active
    case dormant
    case keptAliveByMenuBar
}

/// 模块化按需启用与后台资源调度策略（纯值函数，单一真相源）
public enum OmniModuleResourcePolicy {
    /// 每个面板模块所对应的主要后台服务子系统
    public static func serviceKind(for section: OmniPopupSection) -> OmniBackgroundServiceKind {
        switch section {
        case .awake:
            return .awake
        case .battery:
            return .battery
        case .network:
            return .network
        case .vpn:
            return .vpn
        case .bluetooth:
            return .bluetooth
        case .volume, .audioInput:
            return .audio
        case .inputSource:
            return .inputSource
        case .systemControls:
            return .displayDDC
        case .clipboard:
            return .clipboard
        case .systemVitals:
            return .systemVitals
        }
    }

    /// 菜单栏可选扩展胶囊中，仅从属于某个面板模块的胶囊集合（关闭该模块时联动关闭对应胶囊）
    public static func capsulesExclusiveTo(section: OmniPopupSection) -> [OmniMenuBarCapsuleKind] {
        switch section {
        case .systemVitals:
            return [.cpu, .gpu, .memory, .temperature, .fps, .disk, .vitals]
        case .clipboard:
            return [.clipboard]
        case .network:
            return [.network]
        case .battery:
            return [.power]
        case .audioInput:
            return [.focusMic]
        default:
            return []
        }
    }

    /// 计算仅由「菜单栏槽位 / 扩展胶囊 / 全局快捷键」所维持的后台服务集合
    public static func menuBarAndHotKeyRequiredServices(
        for scene: OmniSceneState,
        hotKeys: [OmniHotKeyAction: OmniHotKeyCombo] = [:]
    ) -> Set<OmniBackgroundServiceKind> {
        var services = Set<OmniBackgroundServiceKind>()

        let mapping = scene.slotMapping

        // 外环与回退外环显式指标依赖（默认的 .batteryOrAwakeCountdown 仅跟随对应模块，不反向强行唤醒）
        for outer in [Optional(mapping.outerRing), mapping.fallbackOuterRing] {
            guard let outer else { continue }
            switch outer {
            case .batteryOrAwakeCountdown:
                break
            case .batteryOnly, .systemLoad:
                services.insert(.battery)
            case .cpuLoad, .memoryUsage, .memoryPressure, .gpuLoad, .thermalLoad:
                services.insert(.systemVitals)
            }
        }
        if scene.outerRingSource == .airPods {
            services.insert(.bluetooth)
        }

        // 中心主槽位显式指标依赖（默认的 .adaptiveNetworkOrAudioGlyph 为被动适配，不强行唤醒已关闭模块）
        for center in [Optional(mapping.centerFocal), mapping.fallbackCenterFocal] {
            guard let center else { continue }
            switch center {
            case .adaptiveNetworkOrAudioGlyph:
                break
            case .inputSource:
                services.insert(.inputSource)
            case .batteryPercentage, .liveSystemWatts:
                services.insert(.battery)
            case .liveDownloadThroughput:
                services.insert(.network)
            }
        }

        // 底部指示器显式指标依赖（默认的 .masterVolume 不反向阻止音频监听休眠）
        for base in [Optional(mapping.baseIndicator), mapping.fallbackBaseIndicator] {
            guard let base else { continue }
            switch base {
            case .masterVolume, .hidden:
                break
            case .externalDisplayBrightness:
                services.insert(.displayDDC)
            case .wifiSignal, .networkDownload, .networkUpload:
                services.insert(.network)
            case .cpuLoad, .memoryUsage, .memoryPressure, .gpuLoad, .thermalLoad:
                services.insert(.systemVitals)
            }
        }

        // 已启用的菜单栏独立胶囊依赖
        if scene.showsCPUCapsule || scene.showsGPUCapsule || scene.showsMemoryCapsule
            || scene.showsTemperatureCapsule || scene.showsFPSCapsule || scene.showsDiskCapsule
            || scene.showsVitalsCapsule {
            services.insert(.systemVitals)
        }
        if scene.showsNetworkCapsule {
            services.insert(.network)
        }
        if scene.showsPowerCapsule {
            services.insert(.battery)
        }
        if scene.showsClipboardCapsule {
            services.insert(.clipboard)
        }
        if scene.showsFocusMicCapsule {
            services.insert(.audio)
        }
        if scene.showsPluginCapsule {
            services.insert(.localPlugin)
        }
        if scene.showsNowPlayingCapsule {
            services.insert(.nowPlaying)
        }
        if scene.clipboardPreferences.autoCollectScreenshots {
            services.insert(.screenshotWatcher)
        }

        // 已绑定的全局快捷键依赖
        if hotKeys[.toggleAwake] != nil {
            services.insert(.awake)
        }
        if hotKeys[.toggleMicMute] != nil {
            services.insert(.audio)
        }
        if hotKeys[.toggleClipboard] != nil || hotKeys[.captureRegionToPin] != nil || hotKeys[.captureRegionToOCR] != nil {
            services.insert(.clipboard)
        }

        return services
    }

    /// 综合面板已启用模块 + 菜单栏槽位/胶囊 + 全局快捷键，计算当前必须保持运行的全部后台服务
    public static func requiredServices(
        for scene: OmniSceneState,
        hotKeys: [OmniHotKeyAction: OmniHotKeyCombo] = [:]
    ) -> Set<OmniBackgroundServiceKind> {
        var services = menuBarAndHotKeyRequiredServices(for: scene, hotKeys: hotKeys)
        for section in scene.enabledPopupSections {
            switch section {
            case .awake:
                services.insert(.awake)
            case .battery:
                services.insert(.battery)
            case .network:
                services.insert(.network)
            case .vpn:
                services.insert(.vpn)
            case .bluetooth:
                services.insert(.bluetooth)
            case .volume:
                services.insert(.audio)
                services.insert(.displayDDC)
            case .audioInput:
                services.insert(.audio)
            case .inputSource:
                services.insert(.inputSource)
            case .systemControls:
                services.insert(.displayDDC)
            case .clipboard:
                services.insert(.clipboard)
            case .systemVitals:
                services.insert(.systemVitals)
            }
        }
        return services
    }

    /// 计算某面板模块的后台服务运行状态（运行中 / 已休眠 / 由菜单栏维持）
    public static func sectionServiceStatus(
        for section: OmniPopupSection,
        scene: OmniSceneState,
        hotKeys: [OmniHotKeyAction: OmniHotKeyCombo] = [:]
    ) -> OmniSectionServiceStatus {
        if scene.enabledPopupSections.contains(section) {
            return .active
        }
        let kind = serviceKind(for: section)
        let menuBarRequired = menuBarAndHotKeyRequiredServices(for: scene, hotKeys: hotKeys)
        return menuBarRequired.contains(kind) ? .keptAliveByMenuBar : .dormant
    }

    /// 切换单个面板模块开关，并在关闭模块时联动关闭仅从属于它的菜单栏胶囊
    public static func applySectionToggle(
        scene: inout OmniSceneState,
        section: OmniPopupSection,
        enabled: Bool
    ) {
        if enabled {
            if !scene.enabledPopupSections.contains(section) {
                scene.enabledPopupSections.append(section)
            }
        } else {
            guard scene.enabledPopupSections.count > 1 else { return }
            scene.enabledPopupSections.removeAll { $0 == section }
            for capsule in capsulesExclusiveTo(section: section) {
                scene.setCapsuleEnabled(capsule, false)
            }
        }
    }

    /// 一键应用功能模块预设，并自动收起不再启用的模块专属菜单栏胶囊
    public static func applyFeatureSuitePreset(
        _ preset: OmniFeatureSuitePreset,
        to scene: inout OmniSceneState
    ) {
        let targetSections = preset.enabledSections
        let targetSet = Set(targetSections)
        scene.enabledPopupSections = targetSections
        for section in OmniPopupSection.allCases where !targetSet.contains(section) {
            for capsule in capsulesExclusiveTo(section: section) {
                scene.setCapsuleEnabled(capsule, false)
            }
        }
    }
}
