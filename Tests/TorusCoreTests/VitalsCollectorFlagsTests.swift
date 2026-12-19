import XCTest
import Foundation
@testable import TorusCore

final class VitalsCollectorFlagsTests: XCTestCase {
    func testDefaultIsBalancedAndDisablesHighCostCollectors() {
        let flags = OmniVitalsCollectorFlags.balanced
        XCTAssertTrue(flags.cpu)
        XCTAssertTrue(flags.memory)
        XCTAssertTrue(flags.gpu)
        XCTAssertTrue(flags.thermalAndFans)
        XCTAssertFalse(flags.fps)
        XCTAssertFalse(flags.diskAndVolumes)
        XCTAssertFalse(flags.topProcesses)
        XCTAssertEqual(flags.enabledCount, 4)
        XCTAssertEqual(flags.activePreset, .balanced)
    }

    func testPresetsAndCapsuleLinkage() {
        let minimal = OmniVitalsCollectorPreset.minimal.flags
        XCTAssertEqual(minimal.enabledCount, 2)
        XCTAssertTrue(minimal.disabledLinkedCapsules.contains(.gpu))
        XCTAssertTrue(minimal.disabledLinkedCapsules.contains(.temperature))
        XCTAssertTrue(minimal.disabledLinkedCapsules.contains(.fps))
        XCTAssertTrue(minimal.disabledLinkedCapsules.contains(.disk))
        XCTAssertFalse(minimal.disabledLinkedCapsules.contains(.cpu))
        XCTAssertFalse(minimal.disabledLinkedCapsules.contains(.memory))

        let full = OmniVitalsCollectorPreset.full.flags
        XCTAssertEqual(full.enabledCount, 7)
        XCTAssertTrue(full.disabledLinkedCapsules.isEmpty)
    }

    func testToggleAndStorePersistenceRoundTrip() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("torus-collector-flags-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = OmniVitalsCollectorStore(directory: tmpDir)
        XCTAssertEqual(store.load(), .balanced)

        var custom = OmniVitalsCollectorFlags.balanced
        custom.setEnabled(true, for: .topProcesses)
        custom.setEnabled(false, for: .gpu)
        XCTAssertNil(custom.activePreset)

        store.save(custom)
        XCTAssertEqual(store.load(), custom)
    }
}
