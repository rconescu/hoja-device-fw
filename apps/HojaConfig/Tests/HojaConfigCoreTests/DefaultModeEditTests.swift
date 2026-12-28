import Foundation
import XCTest
@testable import HojaConfigCore

final class DefaultModeEditTests: XCTestCase {
    private func archive(version: UInt8 = 0x14, wired: UInt8 = 0xFE,
                         wireless: UInt8 = 0, split: UInt8 = 1) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map { block in
            (block, Data(repeating: 0xA5, count: block.byteCount))
        })
        blocks[.gamepad]![0] = version
        blocks[.gamepad]![1] = wired
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        blocks[.gamepad]![45] = wireless
        blocks[.gamepad]![46] = split
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005), blocks: blocks).encode()
    }

    func testChangesOnlyDefaultModeBytesAndUsesGuardedRestore() throws {
        let current = try archive()
        let snapshot = try HojaDefaultModeSnapshot(archive: current)
        XCTAssertEqual(snapshot.settings,
                       try HojaDefaultModeSettings(wired: .automatic, wireless: .switchPro))
        XCTAssertEqual(try snapshot.targetArchive(snapshot.settings), current)

        let target = try snapshot.targetArchive(
            HojaDefaultModeSettings(wired: .xinput, wireless: .wii))
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        XCTAssertEqual(before.firmware, after.firmware)
        XCTAssertEqual(before.deviceMAC, after.deviceMAC)
        for block in HojaConfigBlock.allCases where block != .gamepad {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        var expected = before.blocks[.gamepad]!
        expected[1] = HojaDefaultMode.xinput.rawValue
        expected[45] = HojaDefaultMode.wii.rawValue
        XCTAssertEqual(after.blocks[.gamepad], expected)

        var restore = try HojaConfigurationRestore(targetArchive: target,
                                                   currentArchive: current)
        XCTAssertEqual(restore.changedBlocks, [.gamepad])
        try restore.acceptPreflightReads(first: before.blocks, second: before.blocks)
        XCTAssertEqual(restore.nextBlock, .gamepad)
        try restore.acceptStagedRead(block: .gamepad, bytes: expected)
        try restore.acceptSaveReply(Data([0x04, HojaConfigBlock.gamepad.rawValue, 0xff, 1]))
        try restore.acceptFinalReads(first: after.blocks, second: after.blocks)
        XCTAssertEqual(restore.phase, .complete)
    }

    func testRejectsUnknownLayoutAndUnsupportedTransport() throws {
        XCTAssertThrowsError(try HojaDefaultModeSnapshot(archive: archive(version: 0x13)))
        XCTAssertThrowsError(try HojaDefaultModeSnapshot(archive: archive(split: 0)))
        XCTAssertThrowsError(try HojaDefaultModeSnapshot(archive: archive(wired: 0xFD)))
        XCTAssertThrowsError(try HojaDefaultModeSnapshot(archive: archive(wired: 7)))
        XCTAssertThrowsError(try HojaDefaultModeSnapshot(archive: archive(wireless: 1)))
        XCTAssertThrowsError(try HojaDefaultModeSettings(wired: .wii, wireless: .switchPro))
        XCTAssertThrowsError(try HojaDefaultModeSettings(wired: .automatic, wireless: .xinput))
    }
}
