import XCTest
import Foundation
@testable import TorusCore
import TorusHardwareBridge
#if canImport(AppKit)
import AppKit
#endif


/// Swift 6 严格并发下的线程安全结果盒：worker 的 completion 是 @Sendable 闭包，
/// 不能在闭包里直接修改局部 var，用带锁的盒子在回调与断言之间传递注入结果。
private final class LockedBox<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: Value?

    func set(_ value: Value) {
        lock.lock()
        defer { lock.unlock() }
        storage = value
    }

    func get() -> Value? {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}


final class WiFiTests: XCTestCase {

    // MARK: - OB-WIFI-01: CoreWLAN 扫描脱敏与状态判定回归测试
    // 背景：macOS 14+ 未授予定位权限时 scanForNetworks 不抛错，而是把 ssid/bssid 脱敏为 nil。
    // 旧实现用 try? 吞错 + guard let 丢弃全部条目，导致 UI 永远显示「附近网络 (0)」且无解释。

    func testWiFiScanReducerKeepsRedactedRowsWithoutFabricatingNames() {
        // 模拟未授权定位时的真机探针输出：扫描到 4 个网络，SSID 全部为 nil。
        // 诚实降级契约：无定位权限时列表不应为空，仍应展示真实的信号强度等测量值，
        // 仅将网络名称以匿名占位方式呈现（链路测量指标本身不依赖名称）。
        let scanned: [OmniWiFiScannedAccessPoint] = [
            .init(ssid: nil, rssi: -51, channel: 44, band: "5 GHz"),
            .init(ssid: nil, rssi: -72, channel: 6, band: "2.4 GHz"),
            .init(ssid: nil, rssi: -52, channel: 149, band: "5 GHz"),
            .init(ssid: nil, rssi: -85, channel: 11, band: "2.4 GHz")
        ]
        let outcome = OmniWiFiScanReducer.reduce(connected: nil, scanned: scanned)
        XCTAssertEqual(outcome.networks.count, 4, "脱敏条目必须保留为可见行，不得清空列表")
        XCTAssertTrue(outcome.networks.allSatisfy(\.isNameRedacted), "每行都必须标记为名称已隐藏")
        XCTAssertTrue(outcome.networks.allSatisfy { $0.ssid.isEmpty }, "严禁伪造任何 SSID")
        XCTAssertEqual(outcome.networks.map(\.rssi), [-51, -52, -72, -85], "必须按真实 RSSI 排序")
        XCTAssertEqual(outcome.networks[0].band, "5 GHz", "频段不受定位权限影响，必须照常展示")
        XCTAssertEqual(outcome.networks[0].channel, 44, "信道不受定位权限影响，必须照常展示")
        XCTAssertEqual(outcome.rawScanCount, 4, "必须如实记录系统返回的原始条目数")
        XCTAssertEqual(outcome.redactedCount, 4, "必须如实记录被隐藏名称的条目数")

        let status = resolveWiFiStatus(
            rawScanCount: outcome.rawScanCount,
            visibleCount: outcome.networks.count,
            authorization: .notDetermined
        )
        XCTAssertEqual(status, .locationRequired, "仍应提示需要定位权限，但不再隐含列表为空")
    }

    func testWiFiScanReducerSortsDeduplicatesAndKeepsConnectedFirst() {
        let connected = OmniWiFiNetworkItem(
            id: "connected-Office", ssid: "Office", rssi: -40, isConnected: true
        )
        let scanned: [OmniWiFiScannedAccessPoint] = [
            .init(ssid: "Weak", bssid: "aa", rssi: -85, band: "2.4G"),
            .init(ssid: "Strong", bssid: "bb", rssi: -45, band: "5G"),
            .init(ssid: "Office", bssid: "cc", rssi: -30),  // 与已连接同名，应去重
            .init(ssid: "   ", bssid: "dd", rssi: -60)       // 空白名视同脱敏
        ]
        let outcome = OmniWiFiScanReducer.reduce(connected: connected, scanned: scanned)
        XCTAssertEqual(outcome.networks.count, 4, "已连接 1 + 具名 2 + 脱敏 1")
        XCTAssertEqual(outcome.networks.map(\.ssid), ["Office", "Strong", "Weak", ""])
        XCTAssertEqual(outcome.networks[1].band, "5G")
        XCTAssertEqual(outcome.networks[1].rssi, -45, "必须使用真实 RSSI，禁止回填伪造值")
        XCTAssertTrue(outcome.networks[3].isNameRedacted, "空白名视同脱敏，应作为占位行保留")
        XCTAssertEqual(outcome.networks[3].rssi, -60, "脱敏行也必须保留真实 RSSI")
        XCTAssertEqual(outcome.rawScanCount, 4)
        XCTAssertEqual(outcome.redactedCount, 1)
    }

    func testWiFiScanReducerMixedVisibleAndRedacted() {
        let scanned: [OmniWiFiScannedAccessPoint] = [
            .init(ssid: "Home", rssi: -50),
            .init(ssid: nil, rssi: -70)
        ]
        let outcome = OmniWiFiScanReducer.reduce(connected: nil, scanned: scanned)
        XCTAssertEqual(outcome.networks.map(\.ssid), ["Home", ""], "具名网络在前，脱敏占位行在后")
        XCTAssertFalse(outcome.networks[0].isNameRedacted)
        XCTAssertTrue(outcome.networks[1].isNameRedacted)
        XCTAssertEqual(outcome.networks[1].rssi, -70, "脱敏行保留真实信号强度")
        XCTAssertEqual(outcome.redactedCount, 1)
        XCTAssertEqual(resolveWiFiStatus(visibleCount: outcome.networks.count), .success)
    }

    func testWiFiScanStateResolverPriorityOrder() {
        XCTAssertEqual(resolveWiFiStatus(hasInterface: false), .noInterface)
        XCTAssertEqual(resolveWiFiStatus(powerOn: false), .powerOff)
        XCTAssertEqual(resolveWiFiStatus(failureMessage: "CoreWLAN error"), .failed)
        XCTAssertEqual(resolveWiFiStatus(performedScan: false), .idle)
        XCTAssertEqual(resolveWiFiStatus(locationServicesEnabled: false), .locationDisabled)
        XCTAssertEqual(resolveWiFiStatus(authorization: .denied), .locationDenied)
        XCTAssertEqual(resolveWiFiStatus(authorization: .restricted), .locationDenied)
        XCTAssertEqual(resolveWiFiStatus(authorization: .notDetermined), .locationRequired)
        XCTAssertEqual(resolveWiFiStatus(authorization: .unknown), .locationRequired)
        XCTAssertEqual(resolveWiFiStatus(rawScanCount: 0, visibleCount: 0), .empty)
        XCTAssertEqual(resolveWiFiStatus(), .success)
    }

    func testWiFiLocationAuthorizationUsability() {
        XCTAssertTrue(OmniWiFiLocationAuthorization.authorizedWhenInUse.isUsableForWiFiScan)
        XCTAssertTrue(OmniWiFiLocationAuthorization.authorizedAlways.isUsableForWiFiScan)
        XCTAssertFalse(OmniWiFiLocationAuthorization.notDetermined.isUsableForWiFiScan)
        XCTAssertFalse(OmniWiFiLocationAuthorization.denied.isUsableForWiFiScan)
        XCTAssertFalse(OmniWiFiLocationAuthorization.restricted.isUsableForWiFiScan)
        XCTAssertFalse(OmniWiFiLocationAuthorization.unknown.isUsableForWiFiScan)
    }

    func testWiFiLocationRequestResolverAvoidsRepeatedPrompts() {
        // 交互边界：Core Location 不上报弹窗是否已弹出，二次点击必须兜底打开系统定位设置。
        XCTAssertEqual(
            OmniWiFiLocationRequestResolver.resolve(authorization: .notDetermined, hasRequested: false),
            .requested
        )
        XCTAssertEqual(
            OmniWiFiLocationRequestResolver.resolve(authorization: .notDetermined, hasRequested: true),
            .openSettings,
            "首次请求后仍未决定时必须改为打开系统设置，不能反复弹窗"
        )
        XCTAssertEqual(
            OmniWiFiLocationRequestResolver.resolve(authorization: .denied, hasRequested: false),
            .openSettings
        )
        XCTAssertEqual(
            OmniWiFiLocationRequestResolver.resolve(authorization: .restricted, hasRequested: false),
            .openSettings
        )
        XCTAssertEqual(
            OmniWiFiLocationRequestResolver.resolve(authorization: .unknown, hasRequested: false),
            .openSettings
        )
        XCTAssertEqual(
            OmniWiFiLocationRequestResolver.resolve(authorization: .authorizedWhenInUse, hasRequested: true),
            .notNeeded
        )
        XCTAssertEqual(
            OmniWiFiLocationRequestResolver.resolve(authorization: .authorizedAlways, hasRequested: false),
            .notNeeded
        )
    }

    func testWiFiProbeResultDefaultsDoNotClaimSuccess() {
        let probe = OmniWiFiProbeResult(performedScan: true)
        XCTAssertFalse(probe.hasInterface)
        XCTAssertFalse(probe.powerOn)
        XCTAssertTrue(probe.networks.isEmpty)
        XCTAssertEqual(probe.rawScanCount, 0)
        let status = resolveWiFiStatus(
            hasInterface: probe.hasInterface,
            powerOn: probe.powerOn,
            failureMessage: probe.failureMessage,
            rawScanCount: probe.rawScanCount,
            visibleCount: probe.networks.count
        )
        XCTAssertEqual(status, .noInterface, "缺省探针结果不得被误判为扫描成功")
    }

    private func resolveWiFiStatus(
        performedScan: Bool = true,
        hasInterface: Bool = true,
        powerOn: Bool = true,
        failureMessage: String? = nil,
        rawScanCount: Int = 4,
        visibleCount: Int = 4,
        authorization: OmniWiFiLocationAuthorization = .authorizedWhenInUse,
        locationServicesEnabled: Bool = true
    ) -> OmniWiFiScanStatus {
        OmniWiFiScanStateResolver.resolve(
            performedScan: performedScan,
            hasInterface: hasInterface,
            powerOn: powerOn,
            failureMessage: failureMessage,
            rawScanCount: rawScanCount,
            visibleCount: visibleCount,
            authorization: authorization,
            locationServicesEnabled: locationServicesEnabled
        )
    }
    // MARK: - OB-WIFI-02: 网络列表三段分区与首选网络解析

    func testWiFiNetworkPartitionerGroupsHotspotKnownAndOther() {
        // 新语义：个人热点段 = linkState == .hotspot && isConnected，与 isIBSS / isPersonalHotspot 无关。
        let connected = OmniWiFiNetworkItem(id: "c", ssid: "Office", rssi: -40, isConnected: true)
        let known = OmniWiFiNetworkItem(id: "k", ssid: "JDC-5G", rssi: -55)
        let stranger = OmniWiFiNetworkItem(id: "s", ssid: "Cafe", rssi: -70)
        let redacted = OmniWiFiNetworkItem(id: "r", ssid: "", rssi: -50, isNameRedacted: true)
        let networks = [stranger, redacted, known, connected]
        let knownSSIDs: Set<String> = ["JDC-5G", "Office"]

        // 情形一：整体状态为个人热点 —— 已连接行进入 personalHotspot。
        let hotspotSections = OmniWiFiNetworkPartitioner.partition(
            networks: networks, knownSSIDs: knownSSIDs, linkState: .hotspot
        )
        XCTAssertEqual(hotspotSections.personalHotspot.map(\.id), ["c"],
            "热点段 = linkState==.hotspot && isConnected")
        XCTAssertEqual(hotspotSections.known.map(\.id), ["k"])
        XCTAssertEqual(hotspotSections.other.map(\.id), ["r", "s"], "脱敏行留在 other，按真实 RSSI 排序")
        XCTAssertEqual(hotspotSections.totalCount, 4, "分区不得丢弃任何条目")

        // 情形二：同一批网络在 .connected 下，已连接行回到 known 而非 personalHotspot。
        let connectedSections = OmniWiFiNetworkPartitioner.partition(
            networks: networks, knownSSIDs: knownSSIDs, linkState: .connected
        )
        XCTAssertTrue(connectedSections.personalHotspot.isEmpty, "非热点状态下不应有个人热点段")
        XCTAssertEqual(connectedSections.known.map(\.id), ["c", "k"], "已连接网络恒定置顶")
        XCTAssertEqual(connectedSections.other.map(\.id), ["r", "s"], "脱敏行按真实 RSSI 排序")
        XCTAssertEqual(connectedSections.totalCount, 4, "分区不得丢弃任何条目")
    }

    func testWiFiNetworkPartitionerNeverNamesRedactedRows() {
        let redacted = (0..<4).map { index in
            OmniWiFiNetworkItem(id: "r\(index)", ssid: "", rssi: -50 - index * 10, isNameRedacted: true)
        }
        let sections = OmniWiFiNetworkPartitioner.partition(
            networks: redacted,
            knownSSIDs: ["JDC-5G", "8510-5G", "GeekFunLab"]
        )
        XCTAssertTrue(sections.personalHotspot.isEmpty)
        XCTAssertTrue(sections.known.isEmpty, "脱敏行绝不能被猜测成某个已知网络")
        XCTAssertEqual(sections.other.count, 4)
        XCTAssertTrue(sections.other.allSatisfy { $0.ssid.isEmpty && $0.isNameRedacted })
        XCTAssertEqual(sections.other.map(\.rssi), [-50, -60, -70, -80])
    }

    func testWiFiPreferredNetworkParser() {
        let output = "Preferred networks on en1:\n\tJDC-5G\r\n\t8510-5G\n\tDevFest 2025\n\t\n"
        XCTAssertEqual(
            OmniWiFiPreferredNetworkParser.parse(output),
            ["JDC-5G", "8510-5G", "DevFest 2025"],
            "首行是标题、每行以 Tab 缩进，需去掉 CR 与空行"
        )
        XCTAssertTrue(OmniWiFiPreferredNetworkParser.parse("").isEmpty)
        XCTAssertTrue(
            OmniWiFiPreferredNetworkParser.parse("Preferred networks on en1:").isEmpty,
            "只有标题行时应返回空集合"
        )
    }

    func testWiFiKnownNetworkProviderFailsClosedOnInvalidInterface() {
        // 接口不存在时 networksetup 返回非 0，必须降级为空集合而不是崩溃或返回垃圾数据。
        XCTAssertTrue(
            OmniWiFiKnownNetworkProvider.preferredSSIDs(interfaceName: "en999", timeout: 1).isEmpty
        )
    }

    // MARK: - OB-WIFI-03: Wi-Fi 状态分类器八态与优先级链穷举

    func testClassifierReachableLinkStates() {
        // classify 可产出的 7 个状态（.unavailable 是路径初始态，不由 classify 产出）。
        XCTAssertEqual(
            OmniWiFiClassifier.classify(.init(powerOn: false, serviceActive: true)),
            .off, "电源关闭优先级最高"
        )
        XCTAssertEqual(
            OmniWiFiClassifier.classify(.init(powerOn: true, serviceActive: false)),
            .notAssociated, "服务未激活即未关联"
        )
        XCTAssertEqual(
            OmniWiFiClassifier.classify(.init(powerOn: true, serviceActive: true, sharingActive: true)),
            .shared, "互联网共享"
        )
        XCTAssertEqual(
            OmniWiFiClassifier.classify(.init(powerOn: true, serviceActive: true, mode: .ibss)),
            .temporary, "IBSS 电脑到电脑临时网络"
        )
        XCTAssertEqual(
            OmniWiFiClassifier.classify(.init(
                powerOn: true, serviceActive: true,
                pathSatisfied: true, pathUsesWiFi: true, pathExpensive: true
            )),
            .hotspot, "路径三条件齐备 → 个人热点"
        )
        XCTAssertEqual(
            OmniWiFiClassifier.classify(.init(powerOn: true, serviceActive: true, pathSatisfied: false)),
            .noInternet, "路径不满足 → 无互联网"
        )
        XCTAssertEqual(
            OmniWiFiClassifier.classify(.init(powerOn: true, serviceActive: true)),
            .connected, "缺省（无路径回调）→ 已连接"
        )
        // 第 8 态 .unavailable 是 NWPathMonitor 尚未回调的路径初始态，classify 永不产出。
        XCTAssertNil(OmniWiFiPathSnapshot.unavailable.satisfied, "路径初始态不得携带 satisfied 结论")
    }

    func testClassifierPriorityChain() {
        // 1) powerOff 覆盖所有其它输入（含 ibss / sharing / 热点 path）
        XCTAssertEqual(OmniWiFiClassifier.classify(.init(
            powerOn: false, serviceActive: true, mode: .ibss,
            pathSatisfied: true, pathUsesWiFi: true, pathExpensive: true, sharingActive: true
        )), .off)
        // 2) serviceActive=false 覆盖 mode / sharing / path
        XCTAssertEqual(OmniWiFiClassifier.classify(.init(
            powerOn: true, serviceActive: false, mode: .ibss,
            pathSatisfied: true, pathUsesWiFi: true, pathExpensive: true, sharingActive: true
        )), .notAssociated)
        XCTAssertEqual(OmniWiFiClassifier.classify(.init(
            powerOn: true, serviceActive: false, pathSatisfied: false
        )), .notAssociated)
        // 3) sharing 优先于 ibss 与 path（全部置位仍为 shared）
        XCTAssertEqual(OmniWiFiClassifier.classify(.init(
            powerOn: true, serviceActive: true, mode: .ibss,
            pathSatisfied: true, pathUsesWiFi: true, pathExpensive: true, sharingActive: true
        )), .shared)
        // 4) ibss 优先于 path（即便 path 指向热点或无网）
        XCTAssertEqual(OmniWiFiClassifier.classify(.init(
            powerOn: true, serviceActive: true, mode: .ibss,
            pathSatisfied: true, pathUsesWiFi: true, pathExpensive: true
        )), .temporary)
        XCTAssertEqual(OmniWiFiClassifier.classify(.init(
            powerOn: true, serviceActive: true, mode: .ibss, pathSatisfied: false
        )), .temporary)
        // 5) path 判定优先于 connected 回退
        XCTAssertEqual(OmniWiFiClassifier.classify(.init(
            powerOn: true, serviceActive: true, pathSatisfied: false
        )), .noInternet)
    }

    func testClassifierHotspotRequiresAllThreeConditions() {
        // 热点必须 satisfied && usesWiFi && expensive 三者齐备，缺一不可（穷举 8 组合）。
        let combos: [(satisfied: Bool?, usesWiFi: Bool, expensive: Bool, expected: OmniWiFiLinkState)] = [
            (true, true, true, .hotspot),
            (true, true, false, .connected),   // 缺 expensive
            (true, false, true, .connected),   // 缺 usesWiFi
            (true, false, false, .connected),
            (false, true, true, .noInternet),  // satisfied=false 优先判无网
            (false, true, false, .noInternet),
            (false, false, true, .noInternet),
            (false, false, false, .noInternet)
        ]
        for combo in combos {
            let input = OmniWiFiClassificationInput(
                powerOn: true, serviceActive: true,
                pathSatisfied: combo.satisfied,
                pathUsesWiFi: combo.usesWiFi,
                pathExpensive: combo.expensive
            )
            XCTAssertEqual(
                OmniWiFiClassifier.classify(input), combo.expected,
                "satisfied=\(String(describing: combo.satisfied)), usesWiFi=\(combo.usesWiFi), expensive=\(combo.expensive)"
            )
        }
    }

    func testClassifierPathSatisfiedNilFallsBackToConnected() {
        // 尚未收到路径回调：不得臆测网络可达性，无论其它 path 标志如何都回退 .connected。
        for usesWiFi in [false, true] {
            for expensive in [false, true] {
                let input = OmniWiFiClassificationInput(
                    powerOn: true, serviceActive: true,
                    pathSatisfied: nil, pathUsesWiFi: usesWiFi, pathExpensive: expensive
                )
                XCTAssertEqual(OmniWiFiClassifier.classify(input), .connected)
            }
        }
        // 对照：pathSatisfied=false 是明确的「无网」事实，必须判 .noInternet。
        XCTAssertEqual(OmniWiFiClassifier.classify(.init(
            powerOn: true, serviceActive: true, pathSatisfied: false
        )), .noInternet)
    }

    func testLinkStateNetworkAssociationGrouping() {
        let associated: [OmniWiFiLinkState] = [.connected, .noInternet, .hotspot, .temporary, .shared]
        let notAssociated: [OmniWiFiLinkState] = [.notAssociated, .off, .unavailable]
        for state in associated {
            XCTAssertTrue(state.isNetworkAssociated, "\(state.rawValue) 应视为已关联")
        }
        for state in notAssociated {
            XCTAssertFalse(state.isNetworkAssociated, "\(state.rawValue) 不应视为已关联")
        }
        XCTAssertEqual(Set(associated).count, 5)
        XCTAssertEqual(Set(notAssociated).count, 3)
        XCTAssertEqual(Set(associated + notAssociated).count, 8, "8 个状态无遗漏")
    }

    // MARK: - OB-WIFI-04: 扫描节奏 cadence 穷举

    func testScanCadenceAutomaticFloor() {
        let now = Date(timeIntervalSince1970: 10_000)
        // 首次自动（last=nil）→ scanNearby
        XCTAssertEqual(OmniWiFiScanCadence.decide(
            userInitiated: false, isScanning: false, lastAutomaticScanDate: nil, now: now
        ), .scanNearby)
        // 120s 内 → 仅刷新链路
        XCTAssertEqual(OmniWiFiScanCadence.decide(
            userInitiated: false, isScanning: false,
            lastAutomaticScanDate: now.addingTimeInterval(-119), now: now
        ), .refreshLinkOnly)
        // 恰好 120s → 边界含等号，触发扫描
        XCTAssertEqual(OmniWiFiScanCadence.decide(
            userInitiated: false, isScanning: false,
            lastAutomaticScanDate: now.addingTimeInterval(-120), now: now
        ), .scanNearby)
        // 超过 120s → 扫描
        XCTAssertEqual(OmniWiFiScanCadence.decide(
            userInitiated: false, isScanning: false,
            lastAutomaticScanDate: now.addingTimeInterval(-121), now: now
        ), .scanNearby)
    }

    func testScanCadenceSkipAndUserInitiated() {
        let now = Date(timeIntervalSince1970: 10_000)
        // 单飞：已有扫描在飞 → skip（即便从未扫过）
        XCTAssertEqual(OmniWiFiScanCadence.decide(
            userInitiated: false, isScanning: true, lastAutomaticScanDate: nil, now: now
        ), .skip)
        // 用户显式刷新：绕过 120s 下限，刚扫过也 scanNearby
        XCTAssertEqual(OmniWiFiScanCadence.decide(
            userInitiated: true, isScanning: false,
            lastAutomaticScanDate: now.addingTimeInterval(-1), now: now
        ), .scanNearby)
        // isScanning 优先级最高：用户显式刷新也必须让位于单飞
        XCTAssertEqual(OmniWiFiScanCadence.decide(
            userInitiated: true, isScanning: true, lastAutomaticScanDate: nil, now: now
        ), .skip)
    }

    func testScanCadenceConstantsAndPeriodicRefresh() {
        XCTAssertEqual(OmniWiFiScanCadence.automaticFloor, 120)
        XCTAssertEqual(OmniWiFiScanCadence.periodicInterval, 60)
        let now = Date(timeIntervalSince1970: 10_000)
        // shouldRunAutomaticScan
        XCTAssertTrue(OmniWiFiScanCadence.shouldRunAutomaticScan(
            lastAutomaticScanDate: nil, now: now, isScanning: false
        ))
        XCTAssertFalse(OmniWiFiScanCadence.shouldRunAutomaticScan(
            lastAutomaticScanDate: now.addingTimeInterval(-60), now: now, isScanning: false
        ))
        XCTAssertTrue(OmniWiFiScanCadence.shouldRunAutomaticScan(
            lastAutomaticScanDate: now.addingTimeInterval(-120), now: now, isScanning: false
        ))
        XCTAssertFalse(OmniWiFiScanCadence.shouldRunAutomaticScan(
            lastAutomaticScanDate: nil, now: now, isScanning: true
        ))
        // shouldRunPeriodicRefresh：首次 true、未到 60s false、恰 60s true
        XCTAssertTrue(OmniWiFiScanCadence.shouldRunPeriodicRefresh(lastRefreshDate: nil, now: now))
        XCTAssertFalse(OmniWiFiScanCadence.shouldRunPeriodicRefresh(
            lastRefreshDate: now.addingTimeInterval(-59), now: now
        ))
        XCTAssertTrue(OmniWiFiScanCadence.shouldRunPeriodicRefresh(
            lastRefreshDate: now.addingTimeInterval(-60), now: now
        ))
    }

    func testScanCadenceDecideIgnoresAuthorizationState() {
        // 若在 isAuthorized == false 时跳过附近网络扫描会导致列表空白，因此仍执行脱敏扫描。
        // Torus 有意不跟随：decide 签名不含授权参数，未授权时仍返回 .scanNearby，
        // 以保留脱敏行的真实 RSSI / 频段 / 信道（授权只决定名称是否可见）。
        let now = Date(timeIntervalSince1970: 10_000)
        let locationAuthorized = false
        XCTAssertFalse(locationAuthorized, "本用例场景为定位未授权")
        let decision = OmniWiFiScanCadence.decide(
            userInitiated: false, isScanning: false, lastAutomaticScanDate: nil, now: now
        )
        XCTAssertEqual(decision, .scanNearby, "decide 不以授权状态为扫描开关")
        XCTAssertNotEqual(decision, .skip)
        XCTAssertNotEqual(decision, .refreshLinkOnly)
    }

    // MARK: - OB-WIFI-05: 电源策略 power policy 穷举

    func testPowerPolicyRequiresConfirmation() {
        XCTAssertTrue(OmniWiFiPowerPolicy.requiresConfirmation(networkAssociated: true),
            "已关联网络时关电需确认")
        XCTAssertFalse(OmniWiFiPowerPolicy.requiresConfirmation(networkAssociated: false),
            "未关联时直接切换不打扰")
    }

    func testPowerPolicyReconciledPowerSuccessMatrix() {
        for requested in [false, true] {
            for hardware in [false, true] {
                let result = OmniWiFiPowerPolicy.reconciledPower(
                    requested: requested, writeSucceeded: true, hardwarePowerOn: hardware
                )
                XCTAssertEqual(result.powerOn, requested,
                    "成功时以用户意图为准 requested=\(requested) hardware=\(hardware)")
                XCTAssertFalse(result.failed, "写入成功 failed 必须为 false")
            }
        }
    }

    func testPowerPolicyReconciledPowerFailureMatrix() {
        for requested in [false, true] {
            for hardware in [false, true] {
                let result = OmniWiFiPowerPolicy.reconciledPower(
                    requested: requested, writeSucceeded: false, hardwarePowerOn: hardware
                )
                XCTAssertEqual(result.powerOn, hardware,
                    "失败时回读硬件真实状态而非用户意图 requested=\(requested) hardware=\(hardware)")
                XCTAssertTrue(result.failed, "写入失败 failed 必须为 true")
            }
        }
        // 重点诚信护栏：请求开电但写入失败、硬件仍关闭 → 绝不对外报「已开启」。
        let denied = OmniWiFiPowerPolicy.reconciledPower(
            requested: true, writeSucceeded: false, hardwarePowerOn: false
        )
        XCTAssertFalse(denied.powerOn)
        XCTAssertTrue(denied.failed)
    }

    // MARK: - OB-WIFI-06: 连接标记调色板 palette 穷举

    func testMarkerPaletteLightDarkValues() {
        let light = OmniWiFiMarkerPalette.light
        XCTAssertEqual(light.red, 30.0 / 255.0, accuracy: 1e-9)
        XCTAssertEqual(light.green, 142.0 / 255.0, accuracy: 1e-9)
        XCTAssertEqual(light.blue, 62.0 / 255.0, accuracy: 1e-9)
        let dark = OmniWiFiMarkerPalette.dark
        XCTAssertEqual(dark.red, 48.0 / 255.0, accuracy: 1e-9)
        XCTAssertEqual(dark.green, 209.0 / 255.0, accuracy: 1e-9)
        XCTAssertEqual(dark.blue, 88.0 / 255.0, accuracy: 1e-9)
        XCTAssertNotEqual(light, dark, "浅/深是两套固定绿，不得退化为同一颜色")
    }

    func testMarkerPaletteResolved() {
        XCTAssertEqual(OmniWiFiMarkerPalette.resolved(dark: false), OmniWiFiMarkerPalette.light)
        XCTAssertEqual(OmniWiFiMarkerPalette.resolved(dark: true), OmniWiFiMarkerPalette.dark)
    }

    func testMarkerPaletteContrastOnBackgrounds() {
        let light = OmniWiFiMarkerPalette.light
        let dark = OmniWiFiMarkerPalette.dark
        let white = OmniWiFiMarkerPalette.Ink(red: 1, green: 1, blue: 1)
        let nearWhite = OmniWiFiMarkerPalette.Ink(red: 245.0 / 255, green: 245.0 / 255, blue: 245.0 / 255)
        let black = OmniWiFiMarkerPalette.Ink(red: 0, green: 0, blue: 0)
        let nearBlack = OmniWiFiMarkerPalette.Ink(red: 28.0 / 255, green: 28.0 / 255, blue: 28.0 / 255)
        // 验证 4 个常见系统面板底色（浅色 #F5F5F5 / 纯白，深色 纯黑 / #1C1C1E）下连接徽标可读性：
        XCTAssertGreaterThanOrEqual(
            OmniWiFiMarkerPalette.contrastRatio(light, white), 3.0,
            "浅绿在纯白底上的大图形对比度需 ≥ 3:1"
        )
        XCTAssertGreaterThanOrEqual(
            OmniWiFiMarkerPalette.contrastRatio(light, nearWhite), 3.0,
            "浅绿在 #F5F5F5 面板底色仍需 ≥ 3:1"
        )
        XCTAssertGreaterThanOrEqual(
            OmniWiFiMarkerPalette.contrastRatio(dark, black), 3.0,
            "深绿在纯黑底上的大图形对比度需 ≥ 3:1"
        )
        XCTAssertGreaterThanOrEqual(
            OmniWiFiMarkerPalette.contrastRatio(dark, nearBlack), 3.0,
            "深绿在 #1C1C1E 面板底色仍需 ≥ 3:1"
        )
        XCTAssertEqual(
            OmniWiFiMarkerPalette.contrastRatio(light, white),
            OmniWiFiMarkerPalette.contrastRatio(white, light),
            accuracy: 1e-9, "对比度应对称"
        )
        XCTAssertEqual(OmniWiFiMarkerPalette.contrastRatio(white, black), 21.0, accuracy: 1e-6)
        XCTAssertGreaterThan(
            OmniWiFiMarkerPalette.relativeLuminance(dark),
            OmniWiFiMarkerPalette.relativeLuminance(light), "深绿亮度更高，适配深色背景"
        )
    }

    // MARK: - OB-WIFI-07: 系统设置跳转路由

    func testSystemSettingsRouteCandidates() {
        let wifi = OmniSystemSettingsRoute.wifiCandidates
        XCTAssertEqual(wifi.count, 3, "Wi-Fi 共 3 条候选，按优先级排列")
        XCTAssertEqual(wifi.first, "x-apple.systempreferences:com.apple.wifi-settings-extension")
        // Wi-Fi URL → 返回整套 3 条候选（不做 macOS 版本分支）
        XCTAssertEqual(OmniSystemSettingsRoute.candidates(for: wifi[0]), wifi)
        // Sharing-Settings.extension → [原 URL, legacy 回退]
        let sharingURL = "x-apple.systempreferences:com.apple.Sharing-Settings.extension"
        let sharing = OmniSystemSettingsRoute.candidates(for: sharingURL)
        XCTAssertEqual(sharing.count, 2)
        XCTAssertEqual(sharing.first, sharingURL)
        XCTAssertEqual(sharing.last, "x-apple.systempreferences:com.apple.preference.sharing")
        // Battery-Settings.extension 同样 2 条
        let batteryURL = "x-apple.systempreferences:com.apple.Battery-Settings.extension"
        let battery = OmniSystemSettingsRoute.candidates(for: batteryURL)
        XCTAssertEqual(battery.count, 2)
        XCTAssertEqual(battery.first, batteryURL)
        XCTAssertEqual(battery.last, "x-apple.systempreferences:com.apple.preference.battery")
        // Focus 与 Keyboard 设置也各有 2 条候选路径
        let focusURL = "x-apple.systempreferences:com.apple.Focus-Settings.extension"
        let focus = OmniSystemSettingsRoute.candidates(for: focusURL)
        XCTAssertEqual(focus.count, 2)
        XCTAssertEqual(focus.first, focusURL)
        XCTAssertEqual(focus.last, "x-apple.systempreferences:com.apple.preference.notifications")
        let keyboardURL = "x-apple.systempreferences:com.apple.Keyboard-Settings.extension"
        let keyboard = OmniSystemSettingsRoute.candidates(for: keyboardURL)
        XCTAssertEqual(keyboard.count, 2)
        XCTAssertEqual(keyboard.first, keyboardURL)
        XCTAssertEqual(keyboard.last, "x-apple.systempreferences:com.apple.preference.keyboard")
        // 未知 URL → 原样单条
        let unknown = "x-apple.systempreferences:com.apple.Unknown-Settings.extension"
        XCTAssertEqual(OmniSystemSettingsRoute.candidates(for: unknown), [unknown])
    }

    // MARK: - OB-WIFI-08: 分区与行交互穷举

    func testNetworkRowActionPresentation() {
        let connected = OmniWiFiNetworkItem(id: "c", ssid: "Office", rssi: -40, isConnected: true)
        let other = OmniWiFiNetworkItem(id: "o", ssid: "Cafe", rssi: -70)
        let redacted = OmniWiFiNetworkItem(id: "r", ssid: "", rssi: -65, isNameRedacted: true)
        XCTAssertEqual(OmniWiFiNetworkRowPresentation.action(for: connected), .disconnect,
            "已连接行提供应用内快捷断开动作")
        XCTAssertEqual(OmniWiFiNetworkRowPresentation.action(for: other), .connect,
            "具备可见 SSID 的未连接行支持应用内直接点击切换")
        XCTAssertEqual(OmniWiFiNetworkRowPresentation.action(for: redacted), .openSettings,
            "隐藏或脱敏无 SSID 行保留跳转系统设置")
    }

    func testNetworkRowPersonalHotspotSymbol() {
        let connected = OmniWiFiNetworkItem(id: "c", ssid: "iPhone", rssi: -40, isConnected: true)
        let other = OmniWiFiNetworkItem(id: "o", ssid: "Cafe", rssi: -70)
        XCTAssertTrue(OmniWiFiNetworkRowPresentation.showsPersonalHotspotSymbol(
            for: connected, linkState: .hotspot
        ))
        XCTAssertFalse(OmniWiFiNetworkRowPresentation.showsPersonalHotspotSymbol(
            for: connected, linkState: .connected
        ))
        XCTAssertFalse(OmniWiFiNetworkRowPresentation.showsPersonalHotspotSymbol(
            for: other, linkState: .hotspot
        ), "未连接行即使在热点状态也不显示图标")
        XCTAssertFalse(OmniWiFiNetworkRowPresentation.showsPersonalHotspotSymbol(
            for: other, linkState: .connected
        ))
        for state in [OmniWiFiLinkState.notAssociated, .off, .noInternet, .temporary, .shared, .unavailable] {
            XCTAssertFalse(OmniWiFiNetworkRowPresentation.showsPersonalHotspotSymbol(
                for: connected, linkState: state
            ), "\(state.rawValue) 不应显示热点图标")
        }
    }

    func testWiFiNetworkPartitionerIBSSIsNotPersonalHotspot() {
        // 修正过的语义：个人热点段 = linkState == .hotspot && isConnected，与 net.isIBSS 无关。
        let ibssConnected = OmniWiFiNetworkItem(
            id: "ibss", ssid: "AdHoc", rssi: -45, isConnected: true, isIBSS: true
        )
        let ibssDisconnected = OmniWiFiNetworkItem(
            id: "ibss2", ssid: "AdHoc2", rssi: -50, isIBSS: true
        )
        let networks = [ibssDisconnected, ibssConnected]

        // .connected：IBSS 行绝不进 personalHotspot
        let connected = OmniWiFiNetworkPartitioner.partition(
            networks: networks, knownSSIDs: [], linkState: .connected
        )
        XCTAssertTrue(connected.personalHotspot.isEmpty,
            "linkState=.connected 时 IBSS 行不得进入 personalHotspot")
        XCTAssertEqual(connected.known.map(\.id), ["ibss"], "已连接行进入 known")
        XCTAssertEqual(connected.other.map(\.id), ["ibss2"])

        // .hotspot：只有已连接行进热点段，仍未连接的 IBSS 行不进
        let hotspot = OmniWiFiNetworkPartitioner.partition(
            networks: networks, knownSSIDs: [], linkState: .hotspot
        )
        XCTAssertEqual(hotspot.personalHotspot.map(\.id), ["ibss"],
            "热点段由 isConnected 决定，未连接的 IBSS 行不进入")
        XCTAssertTrue(hotspot.known.isEmpty)
        XCTAssertEqual(hotspot.other.map(\.id), ["ibss2"])
        XCTAssertEqual(hotspot.totalCount, 2, "分区不丢条目")
    }

    func testWiFiNetworkPartitionerKeepsConnectedRedactedRowInKnown() {
        // 有意设计：!isNameRedacted 仅拦截「按 SSID 猜测已知网络」，
        // 不拦「这行是当前连接」。未授权定位时当前连接 SSID 被脱敏，仍应进 known 段置顶，
        // 否则会归入 other 段。此处用断言固化未授权脱敏展示的数据纪律。
        let connectedRedacted = OmniWiFiNetworkItem(
            id: "rc", ssid: "", rssi: -40, isConnected: true, isNameRedacted: true
        )
        let otherRedacted = OmniWiFiNetworkItem(
            id: "ro", ssid: "", rssi: -70, isNameRedacted: true
        )
        let sections = OmniWiFiNetworkPartitioner.partition(
            networks: [otherRedacted, connectedRedacted],
            knownSSIDs: ["JDC-5G", "8510-5G"],
            linkState: .connected
        )
        XCTAssertEqual(sections.known.map(\.id), ["rc"], "脱敏但已连接行必须留在 known 段")
        XCTAssertFalse(sections.other.contains(where: { $0.id == "rc" }), "当前连接行不得掉进 other")
        XCTAssertEqual(sections.other.map(\.id), ["ro"])
        XCTAssertTrue(sections.personalHotspot.isEmpty)
        XCTAssertEqual(sections.totalCount, 2, "分区不丢条目")
        // 进入 known 也不得因此伪造名称
        XCTAssertTrue(sections.known.allSatisfy { $0.ssid.isEmpty && $0.isNameRedacted })
    }

    // MARK: - OB-WIFI-09: OmniWiFiScanWorker 注入确定性

    @MainActor
    func testScanWorkerReadDeliversInjectedProbeResult() async {
        let worker = OmniWiFiScanWorker(readSystem: { performScan, _ in
            OmniWiFiProbeResult(performedScan: performScan, rawScanCount: 3, redactedCount: 1)
        })
        let box = LockedBox<OmniWiFiProbeResult>()

        let first = expectation(description: "read(performScan: true) completion")
        worker.read(performScan: true) { result in
            box.set(result)
            first.fulfill()
        }
        await fulfillment(of: [first], timeout: 2)
        XCTAssertEqual(box.get()?.performedScan, true, "completion 应收到注入的 performedScan=true")
        XCTAssertEqual(box.get()?.rawScanCount, 3)
        XCTAssertEqual(box.get()?.redactedCount, 1)

        // 串行发起第二次（避免单飞闩锁作废第一次结果）：轻量刷新不应被误报为已扫描。
        let second = expectation(description: "read(performScan: false) completion")
        worker.read(performScan: false) { result in
            box.set(result)
            second.fulfill()
        }
        await fulfillment(of: [second], timeout: 2)
        XCTAssertEqual(box.get()?.performedScan, false)

        withExtendedLifetime(worker) {}
    }

    @MainActor
    func testScanWorkerWritePowerPropagatesFailure() async {
        let worker = OmniWiFiScanWorker(writePowerToSystem: { _ in false })
        let box = LockedBox<Bool>()
        let exp = expectation(description: "writePower completion")
        worker.writePower(true) { succeeded in
            box.set(succeeded)
            exp.fulfill()
        }
        await fulfillment(of: [exp], timeout: 2)
        XCTAssertEqual(box.get(), false, "硬件写入失败时 completion 必须收到 false，不得谎报成功")
        withExtendedLifetime(worker) {}
    }
    // MARK: - OB-WIFI-HIDDEN-FILTER: 已授予定位权限时过滤路由器隐藏 SSID 匿名信标

    func testAuthorizedWiFiListFilterRemovesUnconnectedHiddenSSIDBeacons() {
        let networks: [OmniWiFiNetworkItem] = [
            OmniWiFiNetworkItem(id: "named-connected", ssid: "JDC-5G", rssi: -52, isConnected: true, isNameRedacted: false),
            OmniWiFiNetworkItem(id: "named-other", ssid: "CMCC-c9gw", rssi: -63, isConnected: false, isNameRedacted: false),
            OmniWiFiNetworkItem(id: "hidden-beacon-1", ssid: "", rssi: -55, isConnected: false, isNameRedacted: true),
            OmniWiFiNetworkItem(id: "hidden-beacon-2", ssid: "", rssi: -71, isConnected: false, isNameRedacted: true)
        ]

        let visible = OmniWiFiAuthorizedListFilter.visibleNetworks(networks)
        XCTAssertEqual(visible.map(\.id), ["named-connected", "named-other"],
            "已获定位授权时应过滤掉未连接的隐藏 SSID 空名称信标帧，不在列表末尾展示『名称已被系统隐藏』")
    }

    func testAuthorizedWiFiListFilterPreservesConnectedHiddenNetwork() {
        let networks: [OmniWiFiNetworkItem] = [
            OmniWiFiNetworkItem(id: "connected-hidden", ssid: "", rssi: -48, isConnected: true, isNameRedacted: true),
            OmniWiFiNetworkItem(id: "other-hidden", ssid: "", rssi: -70, isConnected: false, isNameRedacted: true)
        ]

        let visible = OmniWiFiAuthorizedListFilter.visibleNetworks(networks)
        XCTAssertEqual(visible.map(\.id), ["connected-hidden"],
            "若本机当前恰好关联在一个隐藏 SSID 网络上，该已连接项仍应保留")
    }
}
