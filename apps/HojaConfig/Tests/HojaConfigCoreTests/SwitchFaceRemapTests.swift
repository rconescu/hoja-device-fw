import Foundation
import XCTest
@testable import HojaConfigCore

final class SwitchFaceRemapTests: XCTestCase {
    private func archive(version: UInt8 = 0x14, outputs: [UInt8] = [0, 2, 1, 3]) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map { block in
            (block, Data(repeating: 0xA5, count: block.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        blocks[.input]![0] = version
        for (index, offset) in [5, 10, 15, 20].enumerated() {
            blocks[.input]![offset] = outputs[index]
        }
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005), blocks: blocks).encode()
    }

    func testEditsOnlySelectedOutputCodesAndUsesGuardedRestore() throws {
        let current = try archive()
        let snapshot = try HojaSwitchFaceRemapSnapshot(archive: current)
        XCTAssertEqual(snapshot.assignments,
                       HojaSwitchFaceAssignments(physicalA: .a, physicalX: .x,
                                                 physicalB: .b, physicalY: .y))
        XCTAssertEqual(try snapshot.targetArchive(snapshot.assignments), current)

        let target = try snapshot.targetArchive(
            HojaSwitchFaceAssignments(physicalA: .b, physicalX: .x,
                                      physicalB: .a, physicalY: .y))
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        XCTAssertEqual(before.firmware, after.firmware)
        XCTAssertEqual(before.deviceMAC, after.deviceMAC)
        for block in HojaConfigBlock.allCases where block != .input {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        var expected = before.blocks[.input]!
        expected[5] = 1
        expected[15] = 0
        XCTAssertEqual(after.blocks[.input], expected)

        var restore = try HojaConfigurationRestore(targetArchive: target,
                                                   currentArchive: current)
        XCTAssertEqual(restore.changedBlocks, [.input])
        try restore.acceptPreflightReads(first: before.blocks, second: before.blocks)
        XCTAssertEqual(restore.nextBlock, .input)
        try restore.acceptStagedRead(block: .input, bytes: expected)
        try restore.acceptSaveReply(Data([0x04, HojaConfigBlock.gamepad.rawValue, 0xff, 1]))
        try restore.acceptFinalReads(first: after.blocks, second: after.blocks)
        XCTAssertEqual(restore.phase, .complete)
    }

    func testRejectsChangedLayoutOrUnsupportedMapping() throws {
        XCTAssertThrowsError(try HojaSwitchFaceRemapSnapshot(archive: archive(version: 0x13)))
        XCTAssertThrowsError(try HojaSwitchFaceRemapSnapshot(archive: archive(outputs: [255, 2, 1, 3])))
        XCTAssertThrowsError(try HojaSwitchFaceRemapSnapshot(archive: archive(outputs: [0, 4, 1, 3])))
    }
}
