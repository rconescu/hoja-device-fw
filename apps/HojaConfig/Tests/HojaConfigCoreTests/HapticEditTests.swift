import Foundation
import XCTest
@testable import HojaConfigCore

final class HapticEditTests: XCTestCase {
    func testManufacturerMotorTestReply() throws {
        XCTAssertEqual(HojaHapticTest.request, Data([4, 6, 1, 255]))
        try HojaHapticTest.accept(Data([4, 6, 1, 1]))
        XCTAssertThrowsError(try HojaHapticTest.accept(Data([4, 6, 1, 0])))
    }
    private func archive(version: UInt8 = 0x11, triggers: UInt8 = 1) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map { block in
            (block, Data(repeating: 0, count: block.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        blocks[.analog]![0] = 0x13
        blocks[.haptic] = Data([version, 180, triggers, 0xA5, 0x5A, 3, 4, 5])
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005), blocks: blocks).encode()
    }

    func testChangesOnlySelectedHapticBytesAndUsesGuardedRestore() throws {
        let current = try archive()
        let snapshot = try HojaHapticSnapshot(archive: current)
        XCTAssertEqual(snapshot.settings,
                       HojaHapticSettings(strength: 180, triggerRumble: true))
        XCTAssertEqual(try snapshot.targetArchive(snapshot.settings), current)
        let target = try snapshot.targetArchive(
            HojaHapticSettings(strength: 90, triggerRumble: false))
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        XCTAssertEqual(before.firmware, after.firmware)
        XCTAssertEqual(before.deviceMAC, after.deviceMAC)
        for block in HojaConfigBlock.allCases where block != .haptic {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        XCTAssertEqual(after.blocks[.haptic],
                       Data([0x11, 90, 0, 0xA5, 0x5A, 3, 4, 5]))
        var restore = try HojaConfigurationRestore(targetArchive: target,
                                                   currentArchive: current)
        XCTAssertEqual(restore.changedBlocks, [.haptic])
        try restore.acceptPreflightReads(first: before.blocks, second: before.blocks)
        XCTAssertEqual(restore.nextBlock, .haptic)
        try restore.acceptStagedRead(block: .haptic, bytes: after.blocks[.haptic]!)
        try restore.acceptSaveReply(Data([0x04, HojaConfigBlock.gamepad.rawValue, 0xff, 1]))
        try restore.acceptFinalReads(first: after.blocks, second: after.blocks)
        XCTAssertEqual(restore.phase, .complete)
    }

    func testRejectsUnknownVersionAndTriggerEncoding() throws {
        XCTAssertThrowsError(try HojaHapticSnapshot(archive: archive(version: 0x12)))
        XCTAssertThrowsError(try HojaHapticSnapshot(archive: archive(triggers: 2)))
        let snapshot = try HojaHapticSnapshot(archive: archive())
        let target = try snapshot.targetArchive(
            HojaHapticSettings(strength: 0, triggerRumble: true))
        let bytes = try HojaBoundConfigurationBackup.decode(target).blocks[.haptic]!
        XCTAssertEqual(bytes[1], 0)
        XCTAssertEqual(bytes[2], 1)
    }
}
