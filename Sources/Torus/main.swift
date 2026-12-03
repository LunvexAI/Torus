import Foundation
import TorusCore
#if canImport(AppKit)
import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = OmniAppDelegate()
    app.delegate = delegate

    let bootPrefs = OmniPreferencesStore.loadSynchronously()
    let bluetoothGranted = OmniBluetoothAuthorizer.readSystemAuthorization().isGranted
    let needsOnboardingAtBoot = OmniOnboardingGate.needsOnboardingAtBoot(
        hasCompletedOnboarding: bootPrefs.hasCompletedOnboarding,
        bluetoothGranted: bluetoothGranted
    )
    // 首次引导阶段保持常规激活策略以确保引导窗口聚焦前置；引导完成后严格按用户图标位置偏好决定是否显示 Dock
    let shouldShowDock = needsOnboardingAtBoot || (bootPrefs.appearance.iconPlacement != .menuBar)
    app.setActivationPolicy(shouldShowDock ? .regular : .accessory)

    app.run()
}
#else
print("Torus v1.0.0 Core Engine Initialized.")
#endif
