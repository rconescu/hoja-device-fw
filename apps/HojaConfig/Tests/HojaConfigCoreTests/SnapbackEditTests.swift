import Foundation
import XCTest
@testable import HojaConfigCore

final class SnapbackEditTests: XCTestCase {
    private func archive(leftType: UInt8 = 3, rightType: UInt8 = 0,
                         leftCutoff: UInt16 = 600, rightCutoff: UInt16 = 750) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0xA5, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        blocks[.analog]![0] = 0x13
        blocks[.analog]![686] = leftType
        blocks[.analog]![687] = rightType
        for (offset, value) in [(692, leftCutoff), (694, rightCutoff)] {
            blocks[.analog]![offset] = UInt8(truncatingIfNeeded: value)
            blocks[.analog]![offset + 1] = UInt8(truncatingIfNeeded: value >> 8)
        }
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534803, esp32: 0xB005), blocks: blocks).encode()
    }

    func testLegacyAutoAndExactBytePreservation() throws {
        let current = try archive()
        let snapshot = try HojaSnapbackSnapshot(archive: current)
        XCTAssertEqual(snapshot.settings.left, .automatic)
        XCTAssertEqual(snapshot.settings.right, .lowPass)
        XCTAssertEqual(try snapshot.targetArchive(snapshot.settings), current)
        let desired = try HojaSnapbackSettings(left: .off, right: .lowPass,
                                                leftCutoffTenthsHz: 600,
                                                rightCutoffTenthsHz: 900)
        let target = try snapshot.targetArchive(desired)
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        for block in HojaConfigBlock.allCases where block != .analog {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        var expected = before.blocks[.analog]!
        expected[686] = 2
        expected[694] = 0x84
        expected[695] = 0x03
        XCTAssertEqual(after.blocks[.analog], expected)

        var restore = try HojaConfigurationRestore(targetArchive: target,
                                                   currentArchive: current)
        XCTAssertEqual(restore.changedBlocks, [.analog])
        try restore.acceptPreflightReads(first: before.blocks, second: before.blocks)
        try restore.acceptStagedRead(block: .analog, bytes: expected)
        try restore.acceptSaveReply(Data([4, 0, 255, 1]))
        try restore.acceptFinalReads(first: after.blocks, second: after.blocks)
        XCTAssertEqual(restore.phase, .complete)
    }

    func testRejectsUnknownAndClampsLegacyOnlyForDisplay() throws {
        XCTAssertThrowsError(try HojaSnapbackSnapshot(archive: archive(leftType: 4)))
        XCTAssertThrowsError(try HojaSnapbackSettings(left: .off, right: .off,
                                                       leftCutoffTenthsHz: 299,
                                                       rightCutoffTenthsHz: 600))
        let current = try archive(leftCutoff: 0)
        let snapshot = try HojaSnapbackSnapshot(archive: current)
        XCTAssertEqual(snapshot.settings.leftCutoffTenthsHz, 300)
        XCTAssertEqual(try snapshot.targetArchive(snapshot.settings), current)
    }
}
