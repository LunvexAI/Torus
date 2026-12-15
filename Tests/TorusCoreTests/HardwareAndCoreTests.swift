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


/// DDC 测试替身：模拟「写入 -> 硬件回读」闭环；读不到时返回 nil，绝不返回推测值。
private final class OmniDDCMockTransport: OmniDDCTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var readings: [UInt32: [UInt8: OmniDDCVCPReading]] = [:]
    private var writes: [(UInt32, UInt8, UInt16)] = []
    private var writeSucceeds = true
    private var readbackEnabled = true
    private var hardwareClamp: UInt16?
    let ids: [UInt32]

    init(
        ids: [UInt32] = [101],
        brightness: (UInt16, UInt16)? = nil,
        volume: (UInt16, UInt16)? = nil,
        inputSource: (UInt16, UInt16)? = nil
    ) {
        self.ids = ids
        for id in ids {
            var perCode: [UInt8: OmniDDCVCPReading] = [:]
            if let b = brightness {
                perCode[UInt8(OMNI_DDC_VCP_BRIGHTNESS.rawValue)] = OmniDDCVCPReading(current: b.0, maximum: b.1)
            }
            if let v = volume {
                perCode[UInt8(OMNI_DDC_VCP_VOLUME.rawValue)] = OmniDDCVCPReading(current: v.0, maximum: v.1)
            }
            if let inp = inputSource {
                perCode[UInt8(OMNI_DDC_VCP_INPUT_SOURCE.rawValue)] = OmniDDCVCPReading(current: inp.0, maximum: inp.1)
            }
            readings[id] = perCode
        }
    }

    func setWriteSucceeds(_ value: Bool) { lock.lock(); defer { lock.unlock() }; writeSucceeds = value }
    func setReadbackEnabled(_ value: Bool) { lock.lock(); defer { lock.unlock() }; readbackEnabled = value }
    func setHardwareClamp(_ value: UInt16?) { lock.lock(); defer { lock.unlock() }; hardwareClamp = value }

    func recordedWrites() -> [(UInt32, UInt8, UInt16)] {
        lock.lock(); defer { lock.unlock() }
        return writes
    }

    func connectedExternalDisplayIDs() -> [UInt32] { ids }
    func displayName(for displayID: UInt32) -> String { "LG UltraFine #\(displayID)" }

    func writeVCP(displayID: UInt32, code: UInt8, value: UInt16) -> Bool {
        lock.lock(); defer { lock.unlock() }
        writes.append((displayID, code, value))
        guard writeSucceeds else { return false }
        let maximum = readings[displayID]?[code]?.maximum ?? 100
        let applied = min(value, hardwareClamp ?? UInt16.max)
        var perCode = readings[displayID] ?? [:]
        perCode[code] = OmniDDCVCPReading(current: applied, maximum: maximum)
        readings[displayID] = perCode
        return true
    }

    func readVCP(displayID: UInt32, code: UInt8) -> OmniDDCVCPReading? {
        lock.lock(); defer { lock.unlock() }
        guard readbackEnabled else { return nil }
        return readings[displayID]?[code]
    }
}


final class HardwareAndCoreTests: XCTestCase {

    // MARK: - OB-M1-01: C 硬件桥接层物理网卡过滤与 DDC 报文测试
    func testSysctl64BitNetworkCountersFilterRules() {
        let activeFlags: Int32 = 0x1 | 0x40 // IFF_UP | IFF_RUNNING
        let loopbackFlags: Int32 = activeFlags | 0x8 // IFF_LOOPBACK

        XCTAssertTrue(omni_is_counted_physical_interface("en0", activeFlags))
        XCTAssertTrue(omni_is_counted_physical_interface("en1", activeFlags))
        XCTAssertTrue(omni_is_counted_physical_interface("pdp_ip0", activeFlags))

        // 严禁统计回环与虚拟 VPN/AirDrop 接口，防止流量翻倍
        XCTAssertFalse(omni_is_counted_physical_interface("lo0", loopbackFlags))
        XCTAssertFalse(omni_is_counted_physical_interface("utun0", activeFlags))
        XCTAssertFalse(omni_is_counted_physical_interface("awdl0", activeFlags))
        XCTAssertFalse(omni_is_counted_physical_interface("bridge0", activeFlags))
    }

    func testDDCPacketBuilderAndChecksum() {
        var packet = [UInt8](repeating: 0, count: 7)
        omni_ddc_build_set_vcp_packet(UInt8(OMNI_DDC_VCP_BRIGHTNESS.rawValue), 75, &packet)
        XCTAssertEqual(packet[0], 0x51)
        XCTAssertEqual(packet[1], 0x84)
        XCTAssertEqual(packet[2], 0x03)
        XCTAssertEqual(packet[3], 0x10)
        XCTAssertEqual(packet[4], 0x00)
        XCTAssertEqual(packet[5], 75)
        let expectedChecksum: UInt8 = 0x6E ^ 0x51 ^ 0x84 ^ 0x03 ^ 0x10 ^ 0x00 ^ 75
        XCTAssertEqual(packet[6], expectedChecksum)
    }

    // MARK: - OB-M1-02: OmniStreamBroadcaster 世代号与流取消清理测试
    func testGenerationMismatchDiscardsStaleData() async {
        let broadcaster = OmniStreamBroadcaster<Int>(initialValue: 1)
        let gen1 = await broadcaster.currentGeneration
        let gen2 = await broadcaster.advanceGeneration()

        let acceptedStale = await broadcaster.yield(10, generation: gen1)
        XCTAssertFalse(acceptedStale)

        let acceptedFresh = await broadcaster.yield(20, generation: gen2)
        XCTAssertTrue(acceptedFresh)
        let latest = await broadcaster.latestValue
        XCTAssertEqual(latest, 20)
    }

    // MARK: - OB-M1-03: 64位网络吞吐采样与 4GiB 边界测试
    func testThroughputCalculationBeyond4GiBBoundary() async {
        let sampler = OmniNetworkThroughputSampler()
        let fourGiB: UInt64 = 4_294_967_296

        // 第 1 次基线采样
        let first = await sampler.sample(
            totalIn: fourGiB - 1024,
            totalOut: 1000,
            timestamp: 100.0
        )
        XCTAssertEqual(first.bytesInPerSec, 0)

        // 跨越 4GiB (32位溢出边界) 增加 10 MiB
        let tenMiB: UInt64 = 10 * 1024 * 1024
        let second = await sampler.sample(
            totalIn: fourGiB - 1024 + tenMiB,
            totalOut: 1000 + 512 * 1024,
            timestamp: 101.0
        )
        XCTAssertEqual(second.bytesInPerSec, tenMiB)
        XCTAssertEqual(second.formattedDownSpeed, "10.0M")
        XCTAssertEqual(second.formattedUpSpeed, "512K")
    }

    func testFormattingHumanReadable() {
        XCTAssertEqual(OmniNetworkThroughput.formatHumanReadable(0), "0K")
        XCTAssertEqual(OmniNetworkThroughput.formatHumanReadable(850 * 1024), "850K")
        XCTAssertEqual(OmniNetworkThroughput.formatHumanReadable(UInt64(2.8 * 1024 * 1024)), "2.8M")
        XCTAssertEqual(OmniNetworkThroughput.formatHumanReadable(UInt64(1.5 * 1024 * 1024 * 1024)), "1.5G")
    }

    // MARK: - OB-M1-04: IOKit 电源字典映射与 CoreAudio 滚轮增量测试
    func testIOPSNotificationStateMapping() async {
        let provider = OmniBatteryProvider()
        await provider.activate(demand: .panelActive)

        let mockDict: [String: Any] = [
            "Current Capacity": 78,
            "Max Capacity": 100,
            "Power Source State": "AC Power",
            "Is Charging": true,
            "DesignCapacity": 5000,
            "AppleRawMaxCapacity": 4600,
            "CycleCount": 142
        ]
        let flow = OmniBatteryPowerFlow(adapterInputWatts: 65.0, batteryChargeWatts: 35.0, systemLoadWatts: 30.0)
        let snapshot = await provider.ingestPowerSourceDictionary(mockDict, powerFlow: flow)

        XCTAssertEqual(snapshot.level, 0.78, accuracy: 0.001)
        XCTAssertTrue(snapshot.isCharging)
        XCTAssertTrue(snapshot.isPluggedIn)
        XCTAssertEqual(snapshot.healthPercent, 92)
        XCTAssertEqual(snapshot.cycleCount, 142)
        XCTAssertEqual(snapshot.powerFlow?.adapterInputWatts, 65.0)
    }

    func testScrollWheelVolumeThrottling() async {
        let audio = OmniAudioProvider()
        _ = await audio.updateAudioState(volume: 0.50, isMuted: false)

        // 触控板微幅滚动 (<6pt 阈值) 不应跳变
        let afterTinyScroll = await audio.applyScrollWheelDelta(
            scrollingDeltaY: 3.0,
            hasPreciseScrollingDeltas: true
        )
        XCTAssertEqual(afterTinyScroll.volume, 0.50, accuracy: 0.0001)

        // 再累积 3.5pt 越过 6.0pt 阈值。这里显式传入旧的 2% 步长，
        // 验证的是触控板节流，不是默认步长（默认已改为 1/16）。
        let afterThreshold = await audio.applyScrollWheelDelta(
            scrollingDeltaY: 3.5,
            hasPreciseScrollingDeltas: true,
            stepScalar: 0.02
        )
        XCTAssertEqual(afterThreshold.volume, 0.52, accuracy: 0.0001)
    }

    // MARK: - OB-M1-05: OmniDemandCoordinator 令牌生命周期测试
    func testTokenLifecycleTransitions() async {
        let coordinator = OmniDemandCoordinator()
        let initial = await coordinator.effectiveLevel
        XCTAssertEqual(initial, .idle)

        let slotToken = await coordinator.acquire(source: "slot", level: .backgroundSlot)
        let levelAfterSlot = await coordinator.effectiveLevel
        XCTAssertEqual(levelAfterSlot, .backgroundSlot)

        let panelToken = await coordinator.acquire(source: "panel", level: .panelActive)
        let levelAfterPanel = await coordinator.effectiveLevel
        XCTAssertEqual(levelAfterPanel, .panelActive)

        await coordinator.release(panelToken)
        let levelAfterPanelClosed = await coordinator.effectiveLevel
        XCTAssertEqual(levelAfterPanelClosed, .backgroundSlot)

        await coordinator.release(slotToken)
        let finalLevel = await coordinator.effectiveLevel
        XCTAssertEqual(finalLevel, .idle)
    }

    // MARK: - OB-M2-01: 防休眠断言与 <20% 低电量自动熔断测试
    func testBatteryFailsafeTrigger() async {
        let awake = OmniAwakeProvider()
        let engaged = await awake.engage(mode: .lockScreenAllowed, timeoutSeconds: 1800)
        XCTAssertTrue(engaged)

        // 插着电源且电量 15% 时不应触发熔断
        let trippedOnAC = await awake.evaluateBatteryFailsafe(batteryLevel: 0.15, isPluggedIn: true)
        XCTAssertFalse(trippedOnAC)
        let stillEngaged = await awake.isEngaged
        XCTAssertTrue(stillEngaged)

        // 拔掉电源且电量掉至 19% 时立即触发自动熔断
        let trippedOnBattery = await awake.evaluateBatteryFailsafe(batteryLevel: 0.19, isPluggedIn: false)
        XCTAssertTrue(trippedOnBattery)
        let afterFailsafe = await awake.isEngaged
        XCTAssertFalse(afterFailsafe)
    }

    func testSystemIOPMAssertionDriverCreatesVerifiesAndReleasesDisplayAlwaysOn() {
        let driver = OmniSystemIOPMAssertionDriver()
        guard let id = driver.createAssertion(mode: .displayAlwaysOn, reason: "Torus.UnitTest.DisplayAlwaysOn") else {
            XCTFail("Expected live IOPMAssertion creation to succeed on macOS")
            return
        }
        XCTAssertTrue(driver.verifyAssertionActive(id: id), "新建断言必须在内核 IOPMCopyAssertionsByProcess 中真实可见")
        driver.releaseAssertion(id: id)
        XCTAssertFalse(driver.verifyAssertionActive(id: id), "释放后断言必须从活跃列表注销")
    }

    // MARK: - OB-M2-03: DDC 拓扑变更清除缓存 + 数据诚实性测试
    func testTopologyChangeClearsStaleDisplayHandles() async {
        // 硬件完全不支持回读：旧实现会伪造 brightness 0.75 / volume 0.50 / isControlSupported true。
        let transport = OmniDDCMockTransport(ids: [101, 102])
        transport.setReadbackEnabled(false)
        let controller = OmniDDCController(transport: transport)
        let list = await controller.refreshTopology()
        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(list.first?.brightness ?? -1, 0, accuracy: 0.0001)
        XCTAssertNil(list.first?.volume)
        XCTAssertFalse(list.first?.isControlSupported ?? true)

        let outcome = await controller.setBrightness(displayID: 101, brightness: 0.90)
        XCTAssertEqual(outcome, .unverified)
        let cachedAfterUnverified = await controller.cachedDisplays()
        XCTAssertEqual(cachedAfterUnverified.first?.brightness ?? -1, 0, accuracy: 0.0001)

        let afterReset = await controller.handleDisplayTopologyChanged()
        XCTAssertEqual(afterReset.count, 2)
        let generation = await controller.topologyGeneration
        XCTAssertEqual(generation, 1)
        // 拓扑重建后不得出现任何演示数据。
        XCTAssertEqual(afterReset.first?.brightness ?? -1, 0, accuracy: 0.0001)
        XCTAssertFalse(afterReset.first?.isControlSupported ?? true)
    }

    func testDDCTopologyUsesRealHardwareReadback() async {
        let transport = OmniDDCMockTransport(ids: [101], brightness: (42, 100), volume: (17, 100))
        let controller = OmniDDCController(transport: transport)
        let list = await controller.refreshTopology()
        XCTAssertEqual(list.first?.brightness ?? -1, 0.42, accuracy: 0.0001)
        XCTAssertEqual(list.first?.volume ?? -1, 0.17, accuracy: 0.0001)
        XCTAssertTrue(list.first?.isControlSupported ?? false)
    }

    func testDDCWriteCommitsOnlyAfterVerifiedReadback() async {
        let transport = OmniDDCMockTransport(ids: [101], brightness: (30, 100))
        let controller = OmniDDCController(transport: transport)
        _ = await controller.refreshTopology()

        let ok = await controller.setBrightness(displayID: 101, brightness: 0.90)
        XCTAssertEqual(ok, .verified(actual: 0.90))
        let cachedAfterVerified = await controller.cachedDisplays()
        XCTAssertEqual(cachedAfterVerified.first?.brightness ?? -1, 0.90, accuracy: 0.0001)
        let writes = transport.recordedWrites()
        XCTAssertEqual(writes.count, 1)
        XCTAssertEqual(writes.first.map { $0.2 }, UInt16(90))

        // 写入失败：缓存保持不变。
        transport.setWriteSucceeds(false)
        let failed = await controller.setBrightness(displayID: 101, brightness: 0.10)
        XCTAssertEqual(failed, .failed)
        let cachedAfterFailure = await controller.cachedDisplays()
        XCTAssertEqual(cachedAfterFailure.first?.brightness ?? -1, 0.90, accuracy: 0.0001)

        // 写成功但无法回读：缓存保持不变，UI 不得显示新值。
        transport.setWriteSucceeds(true)
        transport.setReadbackEnabled(false)
        let unverified = await controller.setBrightness(displayID: 101, brightness: 0.20)
        XCTAssertEqual(unverified, .unverified)
        let cachedAfterNoReadback = await controller.cachedDisplays()
        XCTAssertEqual(cachedAfterNoReadback.first?.brightness ?? -1, 0.90, accuracy: 0.0001)
    }

    func testDDCWriteScalesToDisplayNativeVCPRange() async {
        // 显示器量程 0~200：0.5 必须写成 100，而不是固定写 50。
        let transport = OmniDDCMockTransport(ids: [101], brightness: (40, 200))
        let controller = OmniDDCController(transport: transport)
        _ = await controller.refreshTopology()
        let outcome = await controller.setBrightness(displayID: 101, brightness: 0.50)
        XCTAssertEqual(outcome, .verified(actual: 0.50))
        let writes = transport.recordedWrites()
        XCTAssertEqual(writes.first.map { $0.2 }, UInt16(100))
    }

    func testDDCDisplayClampIsReportedHonestly() async {
        // 显示器把 95 钳制到 80：必须以硬件真实值 0.80 落地，并明确标记被钳制。
        let transport = OmniDDCMockTransport(ids: [101], brightness: (30, 100))
        transport.setHardwareClamp(80)
        let controller = OmniDDCController(transport: transport)
        _ = await controller.refreshTopology()
        let outcome = await controller.setBrightness(displayID: 101, brightness: 0.95)
        XCTAssertEqual(outcome, .clampedByDisplay(actual: 0.80))
        XCTAssertEqual(outcome.verifiedActualValue ?? -1, 0.80, accuracy: 0.0001)
        let cached = await controller.cachedDisplays()
        XCTAssertEqual(cached.first?.brightness ?? -1, 0.80, accuracy: 0.0001)
    }

    func testDDCReadbackToleranceBoundary() {
        XCTAssertTrue(OmniDDCReadbackPolicy.matches(requested: 0.50, actual: 0.52))
        XCTAssertFalse(OmniDDCReadbackPolicy.matches(requested: 0.50, actual: 0.521))
        XCTAssertFalse(OmniDDCReadbackPolicy.matches(requested: 0.50, actual: 0.60, tolerance: 0.05))
        XCTAssertNil(OmniDDCWriteOutcome.unverified.verifiedActualValue)
        XCTAssertNil(OmniDDCVCPReading(current: 10, maximum: 0).fraction)
    }

    // MARK: - 硬件 I/O 闸门：串行隔离 + 超时换队列
    func testHardwareIOGateReturnsWorkResultWithoutBlockingCaller() async {
        let gate = OmniHardwareIOGate(label: "test.gate.happy", timeout: 1.0)
        let value = await gate.perform { 42 }
        XCTAssertEqual(value, 42)
        XCTAssertEqual(gate.timeoutCount, 0)
    }

    func testHardwareIOGateTimesOutAndReplacesStuckQueue() async {
        let gate = OmniHardwareIOGate(label: "test.gate.stuck", timeout: 0.05)
        let release = DispatchSemaphore(value: 0)

        let first = await gate.perform { () -> Int in
            _ = release.wait(timeout: .now() + 0.6)
            return 1
        }
        XCTAssertNil(first, "卡死的同步 I/O 必须超时返回 nil，绝不能把调用方挂住")
        XCTAssertEqual(gate.timeoutCount, 1)

        // 超时后队列已被替换：第二次 perform 不应排到那个卡死的 block 后面。
        let second = await gate.perform { 2 }
        XCTAssertEqual(second, 2)
        release.signal()
    }

    func testDDCTopologyTimeoutKeepsExistingCache() async {
        // 枚举卡死超时，绝不能被当成「没有外接显示器」而清空既有缓存。
        struct ToggleableTransport: OmniDDCTransport {
            let stuck: LockedBox<Bool>
            let brightnessCode = UInt8(OMNI_DDC_VCP_BRIGHTNESS.rawValue)

            func connectedExternalDisplayIDs() -> [UInt32] {
                if stuck.get() == true {
                    Thread.sleep(forTimeInterval: 0.5)
                    return []
                }
                return [77]
            }
            func displayName(for displayID: UInt32) -> String { "Display #\(displayID)" }
            func writeVCP(displayID: UInt32, code: UInt8, value: UInt16) -> Bool { true }
            func readVCP(displayID: UInt32, code: UInt8) -> OmniDDCVCPReading? {
                code == brightnessCode
                    ? OmniDDCVCPReading(current: 40, maximum: 100)
                    : OmniDDCVCPReading(current: 17, maximum: 100)
            }
        }

        let flag = LockedBox<Bool>()
        flag.set(false)
        let controller = OmniDDCController(transport: ToggleableTransport(stuck: flag), hardwareTimeout: 0.05)
        let seeded = await controller.refreshTopology()
        XCTAssertEqual(seeded.count, 1)
        XCTAssertEqual(seeded.first?.brightness ?? -1, 0.40, accuracy: 0.0001)

        flag.set(true)
        let afterTimeout = await controller.refreshTopology()
        XCTAssertEqual(afterTimeout.count, 1, "枚举超时必须保留既有缓存")
        XCTAssertEqual(afterTimeout.first?.id, 77)
        XCTAssertEqual(afterTimeout.first?.brightness ?? -1, 0.40, accuracy: 0.0001)
        flag.set(false)
    }

    // MARK: - OB-M2-04 & OB-M4-03: AirPods 三元组解析与 1小时低电通知防抖测试
    func testAirPodsTripletParsingAndAlertCooldown() async {
        let sampleJSON: [String: Any] = [
            "SPBluetoothDataType": [
                [
                    "device_connected": [
                        [
                            "AirPods Pro": [
                                "device_address": "AA:BB:CC:DD:EE:FF",
                                "device_minorType": "Headphones",
                                "device_batteryLevelLeft": "12%",
                                "device_batteryLevelRight": "85%",
                                "device_batteryLevelCase": "90%"
                            ]
                        ]
                    ]
                ]
            ]
        ]

        let parsed = OmniPeripheralParser.parseConnectedDevices(from: sampleJSON)
        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed.first?.kind, .airPods)
        XCTAssertEqual(parsed.first?.leftBudPercent, 12)
        XCTAssertEqual(parsed.first?.rightBudPercent, 85)
        XCTAssertEqual(parsed.first?.casePercent, 90)
        XCTAssertEqual(parsed.first?.lowestComponentPercent, 12)

        let alertCoordinator = OmniLowBatteryAlertCoordinator(thresholdPercent: 15, cooldownSeconds: 3600)
        let firstAlerts = await alertCoordinator.evaluatePeripherals(parsed, now: 1_000.0)
        XCTAssertEqual(firstAlerts.count, 1)

        // 10 分钟后再次评估，因处于 1 小时冷却期内不再重复轰炸
        let duplicateAlerts = await alertCoordinator.evaluatePeripherals(parsed, now: 1_600.0)
        XCTAssertTrue(duplicateAlerts.isEmpty)

        // 超过 3600 秒后允许再次提醒
        let afterCooldownAlerts = await alertCoordinator.evaluatePeripherals(parsed, now: 4_700.0)
        XCTAssertEqual(afterCooldownAlerts.count, 1)
    }
    func testScrollWheelStepUsesOneSixteenthByDefault() async {
        let audio = OmniAudioProvider()
        _ = await audio.updateAudioState(volume: 0.50, isMuted: false)
        let next = await audio.applyScrollWheelDelta(
            scrollingDeltaY: 1,
            hasPreciseScrollingDeltas: false,
            writeToHardware: false
        )
        XCTAssertEqual(next.volume, 0.60, accuracy: 0.0001)
        XCTAssertEqual(OmniAudioProvider.clampedStepScalar(percent: 99), 0.20, accuracy: 0.0001)
        XCTAssertFalse(OmniWiFiPowerPolicy.requiresConfirmation(
            networkAssociated: true,
            confirmationEnabled: false
        ))
    }
    func testUSBAccessoryNamesUseRealDevicesAndSkipPlumbing() {
        let ports = [
            OmniSystemHardwareBridge.USBPortNode(portDescription: "Port-USB-C@2", portNumber: 2),
            OmniSystemHardwareBridge.USBPortNode(portDescription: "Port-USB-C@1", portNumber: 1)
        ]
        let devices = [
            OmniSystemHardwareBridge.USBDeviceNode(portDescription: "Port-USB-C@1", productName: "USB Hub", deviceClass: 0x09, locationID: 1),
            OmniSystemHardwareBridge.USBDeviceNode(portDescription: "Port-USB-C@1", productName: "SSD", deviceClass: 0, locationID: 2),
            OmniSystemHardwareBridge.USBDeviceNode(portDescription: "Port-USB-C@1", productName: "Keyboard", deviceClass: 0, locationID: 3),
            OmniSystemHardwareBridge.USBDeviceNode(portDescription: "Port-USB-C@2", productName: "  ", deviceClass: 0, locationID: 4)
        ]
        XCTAssertEqual(OmniSystemHardwareBridge.usbAccessoryName(channel: 1, ports: ports, devices: devices), "SSD +1")
        XCTAssertNil(OmniSystemHardwareBridge.usbAccessoryName(channel: 2, ports: ports, devices: devices))
        XCTAssertNil(OmniSystemHardwareBridge.usbAccessoryName(channel: 3, ports: ports, devices: devices))
    }

    // MARK: - 回归新增：低电量熔断阈值钳制、电池剩余时长与防抖/DDC标识匹配

    func testAwakeSetFailsafeThresholdPercentClampsAndTrips() async {
        let awake = OmniAwakeProvider()
        await awake.setFailsafeThreshold(percent: 90) // 钳制上限为 50%
        let engagedUpper = await awake.engage(mode: .lockScreenAllowed, timeoutSeconds: nil)
        XCTAssertTrue(engagedUpper)
        let tripped52 = await awake.evaluateBatteryFailsafe(batteryLevel: 0.52, isPluggedIn: false)
        XCTAssertFalse(tripped52)
        let tripped48 = await awake.evaluateBatteryFailsafe(batteryLevel: 0.48, isPluggedIn: false)
        XCTAssertTrue(tripped48)
        let engagedAfterUpper = await awake.isEngaged
        let trippedFlagUpper = await awake.wasFailsafeTripped
        XCTAssertFalse(engagedAfterUpper)
        XCTAssertTrue(trippedFlagUpper)

        await awake.setFailsafeThreshold(percent: 2) // 钳制下限为 5%
        let engagedLower = await awake.engage(mode: .lockScreenAllowed, timeoutSeconds: nil)
        XCTAssertTrue(engagedLower)
        let tripped08 = await awake.evaluateBatteryFailsafe(batteryLevel: 0.08, isPluggedIn: false)
        XCTAssertFalse(tripped08)
        let tripped04 = await awake.evaluateBatteryFailsafe(batteryLevel: 0.04, isPluggedIn: false)
        XCTAssertTrue(tripped04)
        let engagedAfterLower = await awake.isEngaged
        XCTAssertFalse(engagedAfterLower)
        await awake.disengage()
    }

    func testBatteryProviderPreservesTimeRemainingAndBatteryPresence() async {
        let provider = OmniBatteryProvider()
        await provider.activate(demand: .panelActive)
        let flow = OmniBatteryPowerFlow(
            adapterInputWatts: 0,
            batteryChargeWatts: -12.5,
            systemLoadWatts: 12.5
        )
        let laptop = await provider.ingestParsedSnapshot(
            OmniBatterySnapshot(
                level: 0.72,
                isCharging: false,
                isPluggedIn: false,
                timeRemainingMinutes: 195,
                isBatteryPresent: true
            ),
            powerFlow: flow
        )
        XCTAssertEqual(laptop.timeRemainingMinutes, 195)
        XCTAssertTrue(laptop.isBatteryPresent)
        XCTAssertEqual(laptop.powerFlow?.systemLoadWatts, 12.5)

        let desktop = await provider.ingestParsedSnapshot(
            OmniBatterySnapshot(
                level: 1.0,
                isCharging: false,
                isPluggedIn: true,
                timeRemainingMinutes: nil,
                isBatteryPresent: false
            )
        )
        XCTAssertFalse(desktop.isBatteryPresent)
        XCTAssertNil(desktop.timeRemainingMinutes)
        await provider.deactivate()
    }

    func testCoalescerMergesBurstEventsIntoSingleEmission() async throws {
        let coalescer = OmniCoalescer<Int>(windowMilliseconds: 40)
        let box = LockedBox<[Int]>()
        box.set([])

        await coalescer.submit(1) { value in
            var current = box.get() ?? []
            current.append(value)
            box.set(current)
        }
        await coalescer.submit(2) { value in
            var current = box.get() ?? []
            current.append(value)
            box.set(current)
        }
        await coalescer.submit(3) { value in
            var current = box.get() ?? []
            current.append(value)
            box.set(current)
        }

        try await Task.sleep(nanoseconds: 120_000_000)
        XCTAssertEqual(box.get(), [3])
        let emittedFirst = await coalescer.emittedCount
        let lastFirst = await coalescer.lastEmittedValue
        XCTAssertEqual(emittedFirst, 1)
        XCTAssertEqual(lastFirst, 3)

        // 相同终值再次提交应被去重，不重复发射
        await coalescer.submit(3) { value in
            var current = box.get() ?? []
            current.append(value)
            box.set(current)
        }
        await coalescer.flushImmediately { value in
            var current = box.get() ?? []
            current.append(value)
            box.set(current)
        }
        let emittedAfterDup = await coalescer.emittedCount
        XCTAssertEqual(emittedAfterDup, 1)
    }

    func testDDCDisplayIdentityMatchingRules() {
        XCTAssertTrue(omni_ddc_display_identity_matches(0x1E6D, 0x5B79, 123456, 0x1E6D, 0x5B79, 123456))
        XCTAssertFalse(omni_ddc_display_identity_matches(0x1E6D, 0x5B79, 123456, 0x1E6D, 0x5B79, 654321))
        XCTAssertTrue(omni_ddc_display_identity_matches(0x1E6D, 0x5B79, 123456, 0x1E6D, 0x5B79, 0))
        XCTAssertTrue(omni_ddc_display_identity_matches(0x1E6D, 0x5B79, 0, 0x1E6D, 0x5B79, 654321))
        XCTAssertFalse(omni_ddc_display_identity_matches(0x1E6D, 0x5B79, 0, 0x1E6D, 0x5B7A, 0))
        XCTAssertFalse(omni_ddc_display_identity_matches(0, 0, 123, 0x1E6D, 0x5B79, 123))
    }

    func testSlotMappingRequiresBackgroundSamplingForFallbackDownload() {
        let idle = OmniSlotMapping(
            outerRing: .batteryOrAwakeCountdown,
            centerFocal: .adaptiveNetworkOrAudioGlyph,
            baseIndicator: .masterVolume,
            fallbackCenterFocal: nil
        )
        XCTAssertFalse(idle.requiresBackgroundThroughputSampling)

        let fallbackDownload = OmniSlotMapping(
            outerRing: .batteryOrAwakeCountdown,
            centerFocal: .adaptiveNetworkOrAudioGlyph,
            baseIndicator: .masterVolume,
            fallbackCenterFocal: .liveDownloadThroughput
        )
        XCTAssertTrue(fallbackDownload.requiresBackgroundThroughputSampling)

        let primaryDownload = OmniSlotMapping(
            outerRing: .batteryOrAwakeCountdown,
            centerFocal: .liveDownloadThroughput,
            baseIndicator: .masterVolume
        )
        XCTAssertTrue(primaryDownload.requiresBackgroundThroughputSampling)
    }

    // MARK: - 性能监控、模型换算与剪贴板过滤回归测试

    func testSystemVitalsProviderSamplesNonZeroSystemMetrics() async {
        let provider = OmniSystemVitalsProvider()
        let snap = await provider.sampleOnce()
        XCTAssertTrue(snap.isSupported, "macOS 宿主机下性能快照必须报告受支持")
        XCTAssertGreaterThan(snap.cpuCoreCount, 0)
        XCTAssertGreaterThan(snap.memoryTotalBytes, 0)
        XCTAssertGreaterThan(snap.diskTotalBytes, 0)
        XCTAssertTrue((0.0...100.0).contains(snap.cpuUsagePercent))
        XCTAssertEqual(snap.cpuHistory.count, 24)
    }

    func testSystemVitalsModelsRatioAndFormatting() {
        let snap = OmniSystemVitalsSnapshot(
            cpuUsagePercent: 45,
            cpuUserPercent: 30,
            cpuSystemPercent: 15,
            cpuCoreCount: 8,
            memoryTotalBytes: 16_000_000_000,
            memoryUsedBytes: 12_000_000_000,
            memoryPressure: .warning,
            cpuTemperatureCelsius: 58,
            gpuTemperatureCelsius: 52,
            socTemperatureCelsius: 61,
            diskTotalBytes: 500_000_000_000,
            diskAvailableBytes: 125_000_000_000,
            isSupported: true
        )
        XCTAssertEqual(snap.memoryUsedFraction, 0.75, accuracy: 0.001)
        XCTAssertEqual(snap.diskUsedFraction, 0.75, accuracy: 0.001)
        // primaryTemperatureCelsius 优先级：CPU -> SoC -> GPU
        XCTAssertEqual(snap.primaryTemperatureCelsius, 58)

        let socOnly = OmniSystemVitalsSnapshot(gpuTemperatureCelsius: 52, socTemperatureCelsius: 61)
        XCTAssertEqual(socOnly.primaryTemperatureCelsius, 61)
    }

    func testClipboardFilterRejectsSensitiveTypesAndPreservesPinned() {
        XCTAssertTrue(OmniClipboardFilter.isSensitivePasteboardTypes(["org.nspasteboard.ConcealedType"]))
        XCTAssertTrue(OmniClipboardFilter.isSensitivePasteboardTypes(["org.nspasteboard.TransientType"]))
        XCTAssertTrue(OmniClipboardFilter.isSensitivePasteboardTypes(["com.agilebits.onepassword"]))
        XCTAssertFalse(OmniClipboardFilter.isSensitivePasteboardTypes(["public.utf8-plain-text"]))

        let t0 = Date(timeIntervalSince1970: 1000)
        let pinned = OmniClipboardEntry(text: "KEEP_PINNED", capturedAt: t0, isPinned: true)
        var entries = [
            pinned,
            OmniClipboardEntry(text: "OLD_ITEM", capturedAt: t0.addingTimeInterval(10), isPinned: false),
            OmniClipboardEntry(text: "NEW_ITEM", capturedAt: t0.addingTimeInterval(20), isPinned: false)
        ]

        // 空白字符串不得写入历史（maxItems 仅限制未置顶条数，置顶不占配额）
        entries = OmniClipboardFilter.insertText("   \n\t ", into: entries, now: t0.addingTimeInterval(30), maxItems: 2)
        XCTAssertEqual(entries.count, 3)

        // 插入第 3 条未置顶项且未置顶上限为 2 时，应淘汰最旧未置顶项并保留全部置顶项
        entries = OmniClipboardFilter.insertText("LATEST", into: entries, now: t0.addingTimeInterval(40), maxItems: 2)
        XCTAssertEqual(entries.count, 3)
        XCTAssertTrue(entries.contains { $0.text == "KEEP_PINNED" && $0.isPinned })
        XCTAssertTrue(entries.contains { $0.text == "LATEST" })
        XCTAssertFalse(entries.contains { $0.text == "OLD_ITEM" })

        // 重复插入已置顶项应保留置顶标记且去重
        entries = OmniClipboardFilter.insertText("KEEP_PINNED", into: entries, now: t0.addingTimeInterval(50), maxItems: 2)
        XCTAssertEqual(entries.filter { $0.text == "KEEP_PINNED" }.count, 1)
        XCTAssertEqual(entries.first(where: { $0.text == "KEEP_PINNED" })?.isPinned, true)
    }

    // MARK: - 全 11 模块排查回归新增单元测试

    func testFormattingHumanReadableSupportsBytesAndDecimalKB() {
        XCTAssertEqual(OmniNetworkThroughput.formatHumanReadable(0), "0K")
        XCTAssertEqual(OmniNetworkThroughput.formatHumanReadable(512), "512B")
        XCTAssertEqual(OmniNetworkThroughput.formatHumanReadable(2560), "2.5K")
        XCTAssertEqual(OmniNetworkThroughput.formatHumanReadable(850 * 1024), "850K")
        XCTAssertEqual(OmniNetworkThroughput.formatHumanReadable(UInt64(2.8 * 1024 * 1024)), "2.8M")
        XCTAssertEqual(OmniNetworkThroughput.formatHumanReadable(UInt64(1.5 * 1024 * 1024 * 1024)), "1.5G")
    }

    func testDemandCoordinatorImmediateSyncOnLateListenerRegistration() async {
        let coordinator = OmniDemandCoordinator()
        let token = await coordinator.acquire(source: "earlyPanel", level: .panelActive)
        let box = LockedBox<[OmniDemandLevel]>()
        box.set([])

        _ = await coordinator.onDemandChanged { level in
            var levels = box.get() ?? []
            levels.append(level)
            box.set(levels)
        }
        XCTAssertEqual(box.get(), [.panelActive], "晚注册的监听器必须立即同步当前活跃等级 .panelActive")

        await coordinator.release(token)
        XCTAssertEqual(box.get(), [.panelActive, .idle], "释放令牌后监听器也应收到降级 .idle")
    }

    func testClipboardFilterTruncatesOversizedEntries() {
        let oversized = String(repeating: "A", count: OmniClipboardFilter.maxEntryCharacterCount + 500)
        let entries = OmniClipboardFilter.insertText(oversized, into: [])
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.text.count, OmniClipboardFilter.maxEntryCharacterCount)
    }

    func testSystemVitalsProviderPreservesBreakdownAcrossConsecutiveSamples() async {
        let provider = OmniSystemVitalsProvider()
        let first = await provider.sampleOnce(force: true)
        XCTAssertTrue(first.isSupported)
        XCTAssertEqual(first.cpuHistory.count, 24)

        let throttled = await provider.sampleOnce()
        XCTAssertEqual(throttled, first, "0.4s 内的非强制并发采样应直接复用最新帧")

        try? await Task.sleep(nanoseconds: 150_000_000)
        let second = await provider.sampleOnce(force: true)
        XCTAssertTrue(second.isSupported)
        XCTAssertEqual(second.cpuHistory.count, 24)
        XCTAssertGreaterThan(second.memoryTotalBytes, 0)
    }

    func testDDCRefreshTopologyReprobesUnsupportedDisplayWhenForced() async {
        let transport = OmniDDCMockTransport(ids: [101], brightness: (45, 100))
        transport.setReadbackEnabled(false)
        let controller = OmniDDCController(transport: transport)

        let initial = await controller.refreshTopology()
        XCTAssertEqual(initial.count, 1)
        XCTAssertFalse(initial.first?.isControlSupported ?? true)

        transport.setReadbackEnabled(true)
        let cached = await controller.refreshTopology(forceReprobeUnsupported: false)
        XCTAssertFalse(cached.first?.isControlSupported ?? true)

        let reprobed = await controller.refreshTopology(forceReprobeUnsupported: true)
        XCTAssertTrue(reprobed.first?.isControlSupported ?? false)
        XCTAssertEqual(reprobed.first?.brightness ?? -1, 0.45, accuracy: 0.0001)
    }

    func testMergePmsetMarksMatchedDeviceConnected() {
        let offlinePods = [
            OmniPeripheralInfo(id: "AA:BB", name: "AirPods Pro", kind: .airPods, isConnected: false)
        ]
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0">
        <dict>
            <key>Type</key><string>Accessory Source</string>
            <key>Name</key><string>AirPods Pro</string>
            <key>Part Identifier</key><string>Left</string>
            <key>Current Capacity</key><integer>72</integer>
            <key>Max Capacity</key><integer>100</integer>
        </dict>
        </plist>
        """
        let merged = OmniPeripheralParser.mergePmsetAccessoryPowerSources(into: offlinePods, xmlOutput: xml)
        XCTAssertEqual(merged.count, 1)
        XCTAssertTrue(merged[0].isConnected)
        XCTAssertEqual(merged[0].leftBudPercent, 72)
        XCTAssertEqual(merged[0].batteryPercent, 72)
    }

    func testBatteryDictionaryParserExtractsVoltageAmperageConditionAndAdapterWatts() {
        let ps: [String: Any] = [
            "Current Capacity": 78,
            "Max Capacity": 100,
            "Power Source State": "AC Power",
            "Is Charging": true,
            "Voltage": 12450,
            "Amperage": 2100,
            "CycleCount": 64,
            "DesignCapacity": 5000,
            "AppleRawMaxCapacity": 4850,
            "BatteryHealth": "Good",
            "Type": "InternalBattery"
        ]
        let adapter: [String: Any] = ["Watts": 96]
        let snap = OmniBatteryDictionaryParser.parse(psDescription: ps, adapterDetails: adapter)
        XCTAssertEqual(snap.voltageVolts ?? -1, 12.45, accuracy: 0.001)
        XCTAssertEqual(snap.amperageMilliamps, 2100)
        XCTAssertEqual(snap.adapterRatingWatts, 96)
        XCTAssertEqual(snap.batteryCondition, "Good")
        XCTAssertEqual(snap.healthPercent, 97)
        XCTAssertEqual(snap.cycleCount, 64)
    }

    func testRefreshIntervalPolicySeparatesACAndBattery() {
        XCTAssertEqual(OmniRefreshIntervalPolicy.effectiveIntervalSeconds(isPluggedIn: true, acInterval: 10, batteryInterval: 30), 10)
        XCTAssertEqual(OmniRefreshIntervalPolicy.effectiveIntervalSeconds(isPluggedIn: false, acInterval: 10, batteryInterval: 30), 30)
        XCTAssertEqual(OmniRefreshIntervalPolicy.effectiveIntervalSeconds(isPluggedIn: false, acInterval: 10, batteryInterval: 2), 5)
        XCTAssertEqual(OmniRefreshIntervalPolicy.effectiveIntervalSeconds(isPluggedIn: false, acInterval: 10, batteryInterval: 120), 60)
    }

    func testTopProcessParserSortsCPUAndMemoryTop5() {
        let sample = """
          %CPU    RSS COMM
          12.4  524288 /Applications/Xcode.app/Contents/MacOS/Xcode
           4.2  102400 /Applications/Safari.app/Contents/MacOS/Safari
           6.0  204800 /Applications/Safari.app/Contents/Frameworks/SafariHelper
           0.1 1048576 /usr/sbin/bigdaemon
           3.5   65536 /Applications/Notes.app/Contents/MacOS/Notes
           2.0   32768 /usr/bin/swiftc
           1.5   16384 /usr/bin/clang
           0.8    8192 /usr/bin/ld
        """
        let parsed = OmniProcessListParser.parseTopProcesses(psOutput: sample, limit: 5)
        XCTAssertEqual(parsed.topCPU.count, 5)
        XCTAssertEqual(parsed.topCPU.first?.name, "Xcode")
        XCTAssertEqual(parsed.topCPU.first?.cpuPercent ?? -1, 12.4, accuracy: 0.01)
        XCTAssertFalse(parsed.topCPU.contains { $0.name == "bigdaemon" }, "低于 0.3% CPU 不应进入 CPU 排行")

        XCTAssertEqual(parsed.topMemory.count, 5)
        XCTAssertEqual(parsed.topMemory.first?.name, "bigdaemon")
        XCTAssertEqual(parsed.topMemory.first?.memoryBytes, 1048576 * 1024)
    }

    func testDeviceListOrganizerOrdersHidesAndProtectsCurrentDevice() {
        let outputs = [
            OmniAudioOutputDevice(id: 1, uid: "built-in", name: "MacBook Pro Speakers", isCurrent: false),
            OmniAudioOutputDevice(id: 2, uid: "virtual-bh", name: "BlackHole 2ch", isCurrent: true),
            OmniAudioOutputDevice(id: 3, uid: "usb-dac", name: "Studio DAC", isCurrent: false)
        ]
        // 当前活跃输出即使被加入 hiddenUIDs 也必须保留，防止切不回来；新设备追加末尾
        let organizedOut = OmniDeviceListOrganizer.organizeAudioOutputs(
            outputs,
            orderUIDs: ["usb-dac", "built-in"],
            hiddenUIDs: ["built-in", "virtual-bh"]
        )
        XCTAssertEqual(organizedOut.map(\.uid), ["usb-dac", "virtual-bh"])

        let inputs = [
            OmniAudioInputDevice(id: 10, uid: "mic-mac", name: "MacBook Mic", isCurrent: true),
            OmniAudioInputDevice(id: 11, uid: "mic-cam", name: "Monitor Mic", isCurrent: false)
        ]
        let organizedIn = OmniDeviceListOrganizer.organizeAudioInputs(
            inputs,
            orderUIDs: ["mic-cam"],
            hiddenUIDs: ["mic-mac", "mic-cam"]
        )
        XCTAssertEqual(organizedIn.map(\.uid), ["mic-mac"])

        let bt = [
            OmniPeripheralInfo(id: "aa", name: "Mouse", kind: .mouse),
            OmniPeripheralInfo(id: "bb", name: "AirPods Pro", kind: .airPods),
            OmniPeripheralInfo(id: "cc", name: "Ghost", kind: .generic)
        ]
        let organizedBT = OmniDeviceListOrganizer.organizeBluetoothDevices(
            bt,
            orderIDs: ["bb", "aa"],
            hiddenIDs: ["cc"]
        )
        XCTAssertEqual(organizedBT.map(\.id), ["bb", "aa"])

        XCTAssertEqual(
            OmniDeviceListOrganizer.moved(["a", "b", "c", "b"], id: "c", delta: -1),
            ["a", "c", "b"]
        )
        XCTAssertEqual(
            OmniDeviceListOrganizer.moved(["a", "b", "c"], id: "a", delta: -1),
            ["a", "b", "c"]
        )
    }

    func testTUNClientIdentifierMatchesRunningClients() {
        XCTAssertEqual(
            OmniTUNClientIdentifier.identify(runningProcessNames: ["launchd", "Clash Verge", "Safari"]),
            "Clash Verge"
        )
        XCTAssertEqual(
            OmniTUNClientIdentifier.identify(runningProcessNames: ["Surge"]),
            "Surge"
        )
        XCTAssertEqual(
            OmniTUNClientIdentifier.identify(runningProcessNames: ["sing-box"]),
            "Sing-box"
        )
        XCTAssertEqual(
            OmniTUNClientIdentifier.identify(runningProcessNames: ["tailscaled"]),
            "Tailscale"
        )
        XCTAssertNil(OmniTUNClientIdentifier.identify(runningProcessNames: ["Finder", "WindowServer"]))
    }

    func testSemanticVersionReleaseEvaluatorAndMirrors() throws {
        let v100 = try XCTUnwrap(OmniSemanticVersion(parsing: "v1.0.0"))
        let v101 = try XCTUnwrap(OmniSemanticVersion(parsing: "1.0.1"))
        let v101Beta = try XCTUnwrap(OmniSemanticVersion(parsing: "1.0.1-beta.1"))
        XCTAssertLessThan(v100, v101Beta)
        XCTAssertLessThan(v101Beta, v101)

        XCTAssertEqual(
            OmniReleaseCheckEvaluator.evaluate(currentVersion: "1.0.0", statusCode: 404, data: nil),
            .noReleaseYet
        )

        let updateJSON = """
        {
          "tag_name": "v1.1.0",
          "html_url": "https://github.com/LunvexAI/Torus/releases/tag/v1.1.0",
          "body": "Release notes",
          "assets": [
            {
              "name": "Torus-1.1.0.dmg",
              "browser_download_url": "https://github.com/LunvexAI/Torus/releases/download/v1.1.0/Torus-1.1.0.dmg"
            }
          ]
        }
        """.data(using: .utf8)!

        let available = OmniReleaseCheckEvaluator.evaluate(currentVersion: "1.0.0", statusCode: 200, data: updateJSON)
        XCTAssertEqual(
            available,
            .updateAvailable(
                latestVersion: "1.1.0",
                releaseURL: URL(string: "https://github.com/LunvexAI/Torus/releases/tag/v1.1.0")!,
                dmgDownloadURL: URL(string: "https://github.com/LunvexAI/Torus/releases/download/v1.1.0/Torus-1.1.0.dmg")!,
                sha256URL: nil,
                releaseNotes: "Release notes"
            )
        )

        let upToDate = OmniReleaseCheckEvaluator.evaluate(currentVersion: "1.1.0", statusCode: 200, data: updateJSON)
        XCTAssertEqual(upToDate, .upToDate(currentVersion: "1.1.0"))

        XCTAssertEqual(
            OmniReleaseCheckEvaluator.evaluate(currentVersion: "1.0.0", statusCode: 200, data: Data("{bad".utf8)),
            .failed(message: "Invalid release metadata")
        )

        let rawURL = "https://github.com/LunvexAI/Torus/releases/download/v1.1.0/Torus-1.1.0.dmg"
        XCTAssertEqual(OmniReleaseMirror.direct.transformedURL(rawURL), rawURL)
        XCTAssertEqual(OmniReleaseMirror.ghProxy.transformedURL(rawURL), "https://gh-proxy.com/\(rawURL)")
        XCTAssertEqual(OmniReleaseMirror.ghFast.transformedURL(rawURL), "https://ghfast.top/\(rawURL)")
        XCTAssertEqual(OmniReleaseMirror.ghProxy.transformedURL("https://example.com/a.dmg"), "https://example.com/a.dmg")
    }

    func testBetterDisplayDetectorAndContinuousVitalsSamplingFlag() {
        XCTAssertTrue(
            OmniExternalDisplayCompanionDetector.isBetterDisplayRunning(bundleIdentifiers: ["com.apple.Finder", "pro.betterdisplay.BetterDisplay"])
        )
        XCTAssertTrue(
            OmniExternalDisplayCompanionDetector.isBetterDisplayRunning(bundleIdentifiers: ["me.waydabber.betterdisplay"])
        )
        XCTAssertFalse(
            OmniExternalDisplayCompanionDetector.isBetterDisplayRunning(bundleIdentifiers: ["com.apple.Finder"])
        )

        XCTAssertFalse(OmniSlotMapping().requiresContinuousVitalsSampling)
        XCTAssertTrue(OmniSlotMapping(outerRing: .memoryUsage).requiresContinuousVitalsSampling)
        XCTAssertTrue(OmniSlotMapping(fallbackOuterRing: .thermalLoad).requiresContinuousVitalsSampling)
        XCTAssertTrue(OmniSlotMapping(baseIndicator: .cpuLoad).requiresContinuousVitalsSampling)
        XCTAssertTrue(OmniSlotMapping(fallbackBaseIndicator: .memoryUsage).requiresContinuousVitalsSampling)
    }

    func testClipboardSearchEngineAndFilterAdvancedCapabilities() throws {
        XCTAssertEqual(OmniClipboardFilter.detectContentKind(for: "https://github.com/LunvexAI/Torus"), .link)
        XCTAssertEqual(OmniClipboardFilter.detectContentKind(for: "hello swift world"), .text)

        XCTAssertTrue(OmniClipboardFilter.isIgnoredSourceApp(bundleID: "com.agilebits.onepassword7"))
        XCTAssertTrue(OmniClipboardFilter.isIgnoredSourceApp(bundleID: "com.bitwarden.desktop"))
        XCTAssertFalse(OmniClipboardFilter.isIgnoredSourceApp(bundleID: "com.apple.Safari"))

        XCTAssertFalse(
            OmniClipboardFilter.isSensitivePasteboardTypes(
                ["public.utf8-plain-text", "com.apple.is-remote-clipboard"],
                ignoresRemoteClipboard: false
            )
        )
        XCTAssertTrue(
            OmniClipboardFilter.isSensitivePasteboardTypes(
                ["public.utf8-plain-text", "com.apple.is-remote-clipboard"],
                ignoresRemoteClipboard: true
            )
        )

        let t0 = Date(timeIntervalSince1970: 1000)
        let t1 = Date(timeIntervalSince1970: 2000)
        let first = OmniClipboardEntry(text: "TorusRelease", capturedAt: t0, isPinned: true, contentKind: .text)
        let link = OmniClipboardEntry(text: "https://github.com/LunvexAI/Torus", capturedAt: t0.addingTimeInterval(10), contentKind: .link)
        let img = OmniClipboardEntry(text: "Image 400x300", capturedAt: t0.addingTimeInterval(20), contentKind: .image, imageFilename: "img.png", imagePixelWidth: 400, imagePixelHeight: 300)
        let dup = OmniClipboardEntry(text: "TorusRelease", capturedAt: t1, isPinned: false, contentKind: .text, sourceAppName: "Xcode")

        let inserted = OmniClipboardFilter.insertEntry(dup, into: [first, link, img], maxItems: 3)
        XCTAssertEqual(inserted.evicted.count, 0)
        let merged = try XCTUnwrap(inserted.entries.first(where: { $0.text == "TorusRelease" }))
        XCTAssertTrue(merged.isPinned, "去重更新不得丢失原有置顶标记")
        XCTAssertEqual(merged.copyCount, 2)
        XCTAssertEqual(merged.firstCapturedAt, t0)
        XCTAssertEqual(merged.capturedAt, t1)
        XCTAssertEqual(merged.sourceAppName, "Xcode")

        XCTAssertEqual(
            OmniClipboardSearchEngine.filter(inserted.entries, query: "LunvexAI", mode: .exact, category: .link).map(\.id),
            [link.id]
        )
        XCTAssertEqual(
            OmniClipboardSearchEngine.filter(inserted.entries, query: "trrel", mode: .fuzzy, category: .pinned).map(\.text),
            ["TorusRelease"]
        )
        XCTAssertEqual(
            OmniClipboardSearchEngine.filter(inserted.entries, query: "400x[0-9]+", mode: .regexp, category: .image).map(\.id),
            [img.id]
        )
        XCTAssertEqual(
            OmniClipboardSearchEngine.filter(inserted.entries, query: "git lnv", mode: .mixed, category: .all).map(\.id),
            [link.id]
        )

        let eviction = OmniClipboardFilter.sortedAndCappedWithEviction(inserted.entries, maxItems: 1)
        XCTAssertEqual(eviction.entries.count, 2)
        XCTAssertEqual(eviction.evicted.count, 1)
        XCTAssertEqual(eviction.evicted.first?.id, link.id, "置顶与较新未置顶条目应保留，最旧未置顶条目先淘汰")

        // 历史精简字段 JSON 兼容
        let legacyEntryJSON = #"{"id":"11111111-1111-1111-1111-111111111111","text":"legacy","capturedAt":0,"isPinned":false}"#.data(using: .utf8)!
        let decodedLegacy = try JSONDecoder().decode(OmniClipboardEntry.self, from: legacyEntryJSON)
        XCTAssertEqual(decodedLegacy.copyCount, 1)
        XCTAssertEqual(decodedLegacy.contentKind, .text)
        XCTAssertEqual(decodedLegacy.filePaths, [])
    }

    func testDDCInputSourceParsingAndWriteOutcome() async throws {
        // 1. VCP 0x60 精确匹配与高位含厂商标志字节的兼容解析
        XCTAssertEqual(OmniDDCInputSource.fromRawVCP(0x11), .hdmi1)
        XCTAssertEqual(OmniDDCInputSource.fromRawVCP(0x010F), .displayPort1)
        XCTAssertEqual(OmniDDCInputSource.fromRawVCP(0x1B), .usbC1)
        XCTAssertNil(OmniDDCInputSource.fromRawVCP(0x00FE))

        // 2. 旧版 OmniDDCDisplayInfo JSON 缺失新字段时可平滑解码
        let legacyDisplayJSON = #"{"id":42,"name":"Dell U2723QE","brightness":0.7,"isControlSupported":true}"#.data(using: .utf8)!
        let legacyDecoded = try JSONDecoder().decode(OmniDDCDisplayInfo.self, from: legacyDisplayJSON)
        XCTAssertEqual(legacyDecoded.id, 42)
        XCTAssertNil(legacyDecoded.activeInputSourceCode)
        XCTAssertNil(legacyDecoded.activeModeSummary)
        XCTAssertNil(legacyDecoded.activeInputSource)

        // 3. 硬件 DDC 输入源读取、写成功更新缓存、以及写失败诚实返回 .failed
        let mock = OmniDDCMockTransport(
            ids: [201],
            brightness: (60, 100),
            inputSource: (0x0F, 0x1F)
        )
        let controller = OmniDDCController(transport: mock)
        let initial = await controller.refreshTopology()
        XCTAssertEqual(initial.first?.activeInputSource, .displayPort1)

        let switchOutcome = await controller.setInputSource(displayID: 201, inputSource: .hdmi1)
        XCTAssertEqual(switchOutcome, .verified(actual: Double(OmniDDCInputSource.hdmi1.rawValue)))
        let afterSuccess = await controller.cachedDisplays()
        XCTAssertEqual(afterSuccess.first?.activeInputSource, .hdmi1)

        mock.setWriteSucceeds(false)
        let failOutcome = await controller.setInputSource(displayID: 201, inputSource: .usbC1)
        XCTAssertEqual(failOutcome, .failed)
        let afterFailure = await controller.cachedDisplays()
        XCTAssertEqual(afterFailure.first?.activeInputSource, .hdmi1, "写失败时缓存输入源不得伪造变更")
    }

    func testDisplayModeCatalogDeduplicationAndSorting() {
        XCTAssertEqual(
            OmniDisplayModeCatalog.formatSummary(width: 2560, height: 1440, refreshRateHz: 120, isHiDPI: true),
            "2560×1440 HiDPI · 120Hz"
        )
        XCTAssertEqual(
            OmniDisplayModeCatalog.formatSummary(width: 1920, height: 1080, refreshRateHz: 0, isHiDPI: false),
            "1920×1080"
        )

        let raw: [OmniDisplayModeOption] = [
            OmniDisplayModeOption(width: 800, height: 600, pixelWidth: 800, pixelHeight: 600, refreshRateHz: 60, isHiDPI: false, isCurrent: false),
            OmniDisplayModeOption(width: 2560, height: 1440, pixelWidth: 2560, pixelHeight: 1440, refreshRateHz: 60, isHiDPI: false, isCurrent: false),
            OmniDisplayModeOption(width: 2560, height: 1440, pixelWidth: 5120, pixelHeight: 2880, refreshRateHz: 60, isHiDPI: true, isCurrent: false),
            OmniDisplayModeOption(width: 2560, height: 1440, pixelWidth: 5120, pixelHeight: 2880, refreshRateHz: 120, isHiDPI: true, isCurrent: false),
            OmniDisplayModeOption(width: 3840, height: 2160, pixelWidth: 3840, pixelHeight: 2160, refreshRateHz: 60, isHiDPI: false, isCurrent: false),
            OmniDisplayModeOption(width: 1920, height: 1080, pixelWidth: 3840, pixelHeight: 2160, refreshRateHz: 60, isHiDPI: true, isCurrent: true)
        ]

        let normalized = OmniDisplayModeCatalog.normalizeAndDeduplicate(raw, limit: 3)
        // 800x600 被过滤；(2560x1440@60) HiDPI 击败 LoDPI；limit=3 截断时必须保住 isCurrent
        XCTAssertEqual(normalized.count, 3)
        XCTAssertEqual(normalized[0].width, 3840)
        XCTAssertEqual(normalized[1].width, 2560)
        XCTAssertEqual(normalized[1].refreshRateHz, 120)
        XCTAssertTrue(normalized[1].isHiDPI)
        XCTAssertTrue(normalized.contains(where: { $0.isCurrent && $0.width == 1920 && $0.isHiDPI }))
    }

    func testDisplayRotationNormalizationAndQuickCommands() throws {
        // 1. 旋转角度四档与负角度/浮点误差归一化
        XCTAssertEqual(OmniDisplayRotation(degrees: 0), .standard)
        XCTAssertEqual(OmniDisplayRotation(degrees: 90), .quarter)
        XCTAssertEqual(OmniDisplayRotation(degrees: 180), .half)
        XCTAssertEqual(OmniDisplayRotation(degrees: 270), .threeQuarter)
        XCTAssertEqual(OmniDisplayRotation(degrees: -90), .threeQuarter)
        XCTAssertEqual(OmniDisplayRotation(degrees: 450), .quarter)
        XCTAssertEqual(OmniDisplayRotation(degrees: .nan), .standard)
        XCTAssertEqual(OmniDisplayRotation.quarter.shortLabel, "90°")

        // 2. OmniDDCDisplayInfo 缺省 rotationDegrees 向后兼容解码
        let legacyDisplayJSON = #"{"id":42,"name":"Dell U2723QE","brightness":0.7}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(OmniDDCDisplayInfo.self, from: legacyDisplayJSON)
        XCTAssertNil(decoded.rotationDegrees)
        XCTAssertEqual(decoded.rotation, .standard)

        // 3. 命令面板能精准检索新增「夜览」与「清洁屏幕」指令
        let items = OmniCommandPaletteEngine.buildCatalog(scene: OmniSceneState(), snippets: [])
        let nightShiftHits = OmniCommandPaletteEngine.search(query: "夜览", in: items)
        XCTAssertTrue(nightShiftHits.contains(where: { $0.action == .toggleNightShift }))
        let cleanHits = OmniCommandPaletteEngine.search(query: "clean", in: items)
        XCTAssertTrue(cleanHits.contains(where: { $0.action == .startScreenCleaning }))
    }
}
