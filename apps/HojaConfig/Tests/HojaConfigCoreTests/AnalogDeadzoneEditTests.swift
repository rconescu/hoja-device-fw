import Foundation
import XCTest
@testable import HojaConfigCore

final class AnalogDeadzoneEditTests: XCTestCase {
    private func archive(version: UInt8 = 0x13, leftCenter: UInt16 = 80) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map { block in
            (block, Data(repeating: 0, count: block.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        var analog = blocks[.analog]!
        analog[0] = version
        for (offset, value) in zip([682, 684, 688, 690],
                                   [leftCenter, 81, 72, 73] as [UInt16]) {
            analog[offset] = UInt8(truncatingIfNeeded: value)
            analog[offset + 1] = UInt8(truncatingIfNeeded: value >> 8)
        }
        analog[10] = 0xA5 // Calibration data must remain byte-for-byte intact.
        analog[686] = 7  // Snapback and all other analog fields must survive.
        blocks[.analog] = analog
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005), blocks: blocks).encode()
    }

    func testOnlySelectedDeadzoneChangesAndRestoreUsesExistingGuard() throws {
        let current = try archive()
        let snapshot = try HojaAnalogDeadzoneSnapshot(archive: current)
        XCTAssertEqual(snapshot.percentages.leftCenter, 4)
        XCTAssertEqual(snapshot.percentages.rightCenter, 4)
        XCTAssertEqual(snapshot.percentages.leftEdge, 4)
        XCTAssertEqual(try snapshot.targetArchive(snapshot.percentages), current)

        let target = try snapshot.targetArchive(HojaDeadzonePercentages(
            leftCenter: 5, rightCenter: 4, leftEdge: 4, rightEdge: 4))
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        XCTAssertEqual(before.firmware, after.firmware)
        XCTAssertEqual(before.deviceMAC, after.deviceMAC)
        for block in HojaConfigBlock.allCases where block != .analog {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        var unchangedAnalog = after.blocks[.analog]!
        unchangedAnalog.replaceSubrange(682..<684, with: before.blocks[.analog]![682..<684])
        XCTAssertEqual(unchangedAnalog, before.blocks[.analog])
        XCTAssertEqual(after.blocks[.analog]![682], 102)
        XCTAssertEqual(after.blocks[.analog]![683], 0)
        var restore = try HojaConfigurationRestore(targetArchive: target, currentArchive: current)
        XCTAssertEqual(restore.changedBlocks, [.analog])
        try restore.acceptPreflightReads(first: before.blocks, second: before.blocks)
        XCTAssertEqual(restore.nextBlock, .analog)
        XCTAssertEqual(try restore.writePacketsForNextBlock().last,
                       Data([0x02, HojaConfigBlock.analog.rawValue, 0, 0xFF]))
        try restore.acceptStagedRead(block: .analog, bytes: after.blocks[.analog]!)
        XCTAssertNotNil(restore.saveCommand)
        try restore.acceptSaveReply(Data([0x04, HojaConfigBlock.gamepad.rawValue, 0xFF, 1]))
        try restore.acceptFinalReads(first: after.blocks, second: after.blocks)
        XCTAssertEqual(restore.phase, .complete)
    }

    func testRejectsUnsupportedLayoutAndOutOfRangeValues() throws {
        XCTAssertThrowsError(try HojaAnalogDeadzoneSnapshot(archive: archive(version: 0x12)))
        XCTAssertThrowsError(try HojaAnalogDeadzoneSnapshot(archive: archive(leftCenter: 984)))
        XCTAssertThrowsError(try HojaDeadzonePercentages(
            leftCenter: 49, rightCenter: 4, leftEdge: 4, rightEdge: 4))
        XCTAssertThrowsError(try HojaDeadzonePercentages(
            leftCenter: -1, rightCenter: 4, leftEdge: 4, rightEdge: 4))
    }
}
