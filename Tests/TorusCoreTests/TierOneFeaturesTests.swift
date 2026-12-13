import Foundation
import XCTest
@testable import TorusCore

final class TierOneFeaturesTests: XCTestCase {
    func testMountedVolumeCollectorDeduplicatesAndSortsRootFirst() {
        let volumes = [
            OmniMountedVolumeInfo(
                name: "Backup SSD",
                mountPath: "/Volumes/Backup SSD",
                bsdDevice: "disk5",
                totalBytes: 2_000_000_000,
                availableBytes: 500_000_000,
                isRemovable: true,
                isInternal: false,
                isRootVolume: false
            ),
            OmniMountedVolumeInfo(
                name: "Macintosh HD",
                mountPath: "/",
                bsdDevice: "disk3",
                totalBytes: 1_000_000_000,
                availableBytes: 400_000_000,
                isRemovable: false,
                isInternal: true,
                isRootVolume: true
            ),
            OmniMountedVolumeInfo(
                name: "Macintosh HD",
                mountPath: "/",
                bsdDevice: "disk3",
                totalBytes: 1_000_000_000,
                availableBytes: 420_000_000,
                isRemovable: false,
                isInternal: true,
                isRootVolume: true
            ),
            OmniMountedVolumeInfo(
                name: "Data Scratch",
                mountPath: "/Volumes/Data Scratch",
                bsdDevice: "disk4",
                totalBytes: 500_000_000,
                availableBytes: 250_000_000,
                isRemovable: false,
                isInternal: true,
                isRootVolume: false
            )
        ]

        let sorted = OmniMountedVolumeCollector.deduplicateAndSort(volumes)
        XCTAssertEqual(sorted.count, 3)
        XCTAssertEqual(sorted[0].mountPath, "/")
        XCTAssertEqual(sorted[1].name, "Data Scratch")
        XCTAssertEqual(sorted[2].name, "Backup SSD")
        XCTAssertEqual(OmniMountedVolumeCollector.physicalDiskBSDName(from: "/dev/disk3s1s1"), "disk3")
        XCTAssertEqual(OmniMountedVolumeCollector.physicalDiskBSDName(from: "disk14s2"), "disk14")
    }

    func testProcessParsersAndNettopDeltaComputation() {
        let psText = """
          PID  %CPU   RSS COMM
          101  45.2 204800 /Applications/Xcode.app/Contents/MacOS/Xcode
          102   5.0 102400 /usr/bin/swift
          103  14.8 102400 /Applications/Xcode.app/Contents/MacOS/Xcode
        """
        let parsed = OmniProcessListParser.parseProcessesWithPIDs(psOutput: psText, limit: 5)
        XCTAssertEqual(parsed.topCPU.first?.name, "Xcode")
        XCTAssertEqual(parsed.topCPU.first?.pids, [101, 103])
        XCTAssertEqual(parsed.topCPU.first?.cpuPercent ?? 0, 60.0, accuracy: 0.01)
        XCTAssertEqual(parsed.pidToName[101], "Xcode")

        let parentText = """
          PID  PPID
          101     1
          201   101
          301   201
          999     1
        """
        let parentMap = OmniProcessListParser.parseProcessParentMap(psOutput: parentText)
        let cascade = OmniProcessListParser.collectDescendantPIDs(roots: [101], parentMap: parentMap)
        XCTAssertEqual(cascade, [301, 201, 101])

        XCTAssertEqual(OmniExtendedProcessMonitor.parseIOUserClientCreator("pid 412, WindowServer")?.pid, 412)
        XCTAssertEqual(OmniExtendedProcessMonitor.parseIOUserClientCreator("pid 412, WindowServer")?.name, "WindowServer")

        let t0 = Date(timeIntervalSince1970: 1000)
        let net0 = OmniProcessListParser.parseNettopCounters("""
        ,bytes_in,bytes_out,
        Xcode.101,1000,500,
        swift.102,200,100,
        """)
        let monitor = OmniExtendedProcessMonitor()
        XCTAssertTrue(monitor.computeNetworkTopProcesses(
            counters: net0,
            pidToName: parsed.pidToName,
            allItemsByName: parsed.allItemsByName,
            now: t0
        ).isEmpty)

        let net1 = OmniProcessListParser.parseNettopCounters("""
        Xcode.101,5000,1500,
        swift.102,1200,100,
        """)
        let ranked = monitor.computeNetworkTopProcesses(
            counters: net1,
            pidToName: parsed.pidToName,
            allItemsByName: parsed.allItemsByName,
            now: t0.addingTimeInterval(2.0)
        )
        XCTAssertEqual(ranked.first?.name, "Xcode")
        XCTAssertEqual(ranked.first?.networkBytesInPerSec, 2000)
        XCTAssertEqual(ranked.first?.networkBytesOutPerSec, 500)
    }

    func testExpandedBaseIndicatorMetricsAndAirPodsSplitMode() {
        let airPods = OmniPeripheralInfo(
            id: "ap",
            name: "AirPods Pro",
            kind: .airPods,
            isConnected: true,
            batteryPercent: 75,
            leftBudPercent: 80,
            rightBudPercent: 50
        )
        let vitals = OmniSystemVitalsSnapshot(
            cpuUsagePercent: 32,
            memoryTotalBytes: 16_000_000_000,
            memoryUsedBytes: 8_000_000_000,
            memoryPressure: .warning,
            gpuUsagePercent: 60,
            cpuTemperatureCelsius: 65,
            isSupported: true
        )

        let splitScene = OmniSceneState(
            outerRingSource: .airPods,
            bytesInPerSec: 12_500_000, // 100 Mbps
            connectedPeripherals: [airPods],
            slotMapping: OmniSlotMapping(baseIndicator: .networkDownload),
            systemVitals: vitals,
            airPodsOuterRingDualSplit: true,
            networkIndicatorCapMbps: 200.0
        )
        let splitPlan = OmniWidgetRenderer.makeRenderPlan(scene: splitScene)
        XCTAssertNotNil(splitPlan.splitOuterRingProgress)
        XCTAssertEqual(splitPlan.baseIndicatorFraction, 0.5, accuracy: 0.02)

        var mergedScene = splitScene
        mergedScene.airPodsOuterRingDualSplit = false
        mergedScene.slotMapping.baseIndicator = .memoryPressure
        let mergedPlan = OmniWidgetRenderer.makeRenderPlan(scene: mergedScene)
        XCTAssertNil(mergedPlan.splitOuterRingProgress)
        XCTAssertEqual(mergedPlan.outerRingProgress, 0.65, accuracy: 0.02)
        XCTAssertEqual(mergedPlan.baseIndicatorFraction, 0.65, accuracy: 0.01)

        mergedScene.slotMapping.baseIndicator = .gpuLoad
        XCTAssertEqual(OmniWidgetRenderer.makeRenderPlan(scene: mergedScene).baseIndicatorFraction, 0.60, accuracy: 0.01)

        mergedScene.slotMapping.baseIndicator = .thermalLoad
        XCTAssertEqual(OmniWidgetRenderer.makeRenderPlan(scene: mergedScene).baseIndicatorFraction, 0.50, accuracy: 0.01)
    }

    func testSettingsTransferPreviewDetectsDiffsAndAppearanceBackCompat() throws {
        var cur = OmniPreferencesStore.Preferences()
        cur.appearance.accentTheme = .pine
        cur.appearance.showsTemperatureMonitoring = true
        cur.appearance.networkIndicatorCapMbps = 100

        var imp = cur
        imp.appearance.accentTheme = .cobalt
        imp.appearance.showsTemperatureMonitoring = false
        imp.preferredLanguage = "en"

        let preview = OmniSettingsTransferPreview.build(
            current: cur,
            importedDocument: OmniSettingsTransferDocument(preferences: imp)
        )
        XCTAssertEqual(preview.diffItems.count, 3)
        XCTAssertTrue(preview.diffItems.contains { $0.key == "appearance.accentTheme" && $0.importedValue == "cobalt" })

        let jsonData = try JSONSerialization.data(withJSONObject: [
            "iconPlacement": "menuBar"
        ])
        let decoded = try JSONDecoder().decode(OmniPreferencesStore.AppearancePreferences.self, from: jsonData)
        XCTAssertTrue(decoded.airPodsOuterRingDualSplit)
        XCTAssertEqual(decoded.networkIndicatorCapMbps, 100.0, accuracy: 0.01)
        XCTAssertTrue(decoded.showsTemperatureMonitoring)
    }
}
