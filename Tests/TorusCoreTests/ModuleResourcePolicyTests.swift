import XCTest
@testable import TorusCore

final class ModuleResourcePolicyTests: XCTestCase {
    func testFeatureSuitePresetsAndExclusiveCapsuleCleanup() {
        var scene = OmniSceneState()
        scene.setCapsuleEnabled(.cpu, true)
        scene.setCapsuleEnabled(.memory, true)
        scene.setCapsuleEnabled(.network, true)
        scene.setCapsuleEnabled(.power, true)
        scene.setCapsuleEnabled(.clipboard, true)
        scene.setCapsuleEnabled(.focusMic, true)

        OmniModuleResourcePolicy.applyFeatureSuitePreset(.essential, to: &scene)
        let expectedEssential: Set<OmniPopupSection> = [.awake, .battery, .network, .volume]
        XCTAssertEqual(Set(scene.enabledPopupSections), expectedEssential)
        XCTAssertFalse(scene.showsCPUCapsule)
        XCTAssertFalse(scene.showsMemoryCapsule)
        XCTAssertFalse(scene.showsClipboardCapsule)
        XCTAssertFalse(scene.showsFocusMicCapsule)
        XCTAssertTrue(scene.showsNetworkCapsule)
        XCTAssertTrue(scene.showsPowerCapsule)

        let services = OmniModuleResourcePolicy.requiredServices(for: scene)
        XCTAssertTrue(services.contains(OmniBackgroundServiceKind.awake))
        XCTAssertTrue(services.contains(OmniBackgroundServiceKind.battery))
        XCTAssertTrue(services.contains(OmniBackgroundServiceKind.network))
        XCTAssertTrue(services.contains(OmniBackgroundServiceKind.audio))
        XCTAssertTrue(services.contains(OmniBackgroundServiceKind.displayDDC))

        XCTAssertFalse(services.contains(OmniBackgroundServiceKind.vpn))
        XCTAssertFalse(services.contains(OmniBackgroundServiceKind.bluetooth))
        XCTAssertFalse(services.contains(OmniBackgroundServiceKind.inputSource))
        XCTAssertFalse(services.contains(OmniBackgroundServiceKind.clipboard))
        XCTAssertFalse(services.contains(OmniBackgroundServiceKind.systemVitals))
        XCTAssertFalse(services.contains(OmniBackgroundServiceKind.localPlugin))
    }

    func testSectionToggleDormantVsKeptAliveByMenuBarOrHotKey() {
        var scene = OmniSceneState()
        OmniModuleResourcePolicy.applySectionToggle(scene: &scene, section: .systemVitals, enabled: false)
        XCTAssertEqual(
            OmniModuleResourcePolicy.sectionServiceStatus(for: .systemVitals, scene: scene),
            .dormant
        )
        XCTAssertFalse(OmniModuleResourcePolicy.requiredServices(for: scene).contains(OmniBackgroundServiceKind.systemVitals))

        // 开启菜单栏 CPU 胶囊后，即使面板性能卡片关闭，后台遥测仍由菜单栏维持
        scene.setCapsuleEnabled(.cpu, true)
        XCTAssertEqual(
            OmniModuleResourcePolicy.sectionServiceStatus(for: .systemVitals, scene: scene),
            .keptAliveByMenuBar
        )
        XCTAssertTrue(OmniModuleResourcePolicy.requiredServices(for: scene).contains(OmniBackgroundServiceKind.systemVitals))

        // 关闭剪贴板卡片并配置全局热键时，由热键维持剪贴板服务；清掉热键后彻底休眠
        OmniModuleResourcePolicy.applySectionToggle(scene: &scene, section: .clipboard, enabled: false)
        let hotKeys: [OmniHotKeyAction: OmniHotKeyCombo] = [
            .toggleClipboard: OmniHotKeyCombo(keyCode: 9, modifiers: 1)
        ]
        XCTAssertEqual(
            OmniModuleResourcePolicy.sectionServiceStatus(for: .clipboard, scene: scene, hotKeys: hotKeys),
            .keptAliveByMenuBar
        )
        XCTAssertEqual(
            OmniModuleResourcePolicy.sectionServiceStatus(for: .clipboard, scene: scene, hotKeys: [:]),
            .dormant
        )
    }

    func testDisablingLastSectionIsPrevented() {
        var scene = OmniSceneState(enabledPopupSections: [.awake])
        OmniModuleResourcePolicy.applySectionToggle(scene: &scene, section: .awake, enabled: false)
        XCTAssertEqual(scene.enabledPopupSections, [.awake])
    }
}
