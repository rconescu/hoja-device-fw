import Foundation
import XCTest
@testable import HojaConfigCore

final class SwitchDigitalRemapTests: XCTestCase {
    private func archive(version: UInt8 = 0x14,
                         output: UInt8 = 4) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map { block in
            (block, Data(repeating: 0xA5, count: block.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        blocks[.input]![0] = version
        blocks[.input]![25] = output // physical D-pad Up: 1 + 4 * 5 + 4
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005), blocks: blocks).encode()
    }

    func testSingleSlotEditPreservesEverythingElseAndUsesGuardedRestore() throws {
        let current = try archive()
        let snapshot = try HojaSwitchDigitalRemapSnapshot(archive: current, input: .up)
        XCTAssertEqual(snapshot.output, .up)
        XCTAssertEqual(try snapshot.targetArchive(.up), current)

        let target = try snapshot.targetArchive(.left)
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        XCTAssertEqual(before.firmware, after.firmware)
        XCTAssertEqual(before.deviceMAC, after.deviceMAC)
        for block in HojaConfigBlock.allCases where block != .input {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        var expected = before.blocks[.input]!
        expected[25] = HojaSwitchDigitalOutput.left.rawValue
        XCTAssertEqual(after.blocks[.input], expected)
        XCTAssertEqual(expected[105], 0xA5) // HOME input slot remains untouched.
        XCTAssertEqual(expected[55], 0xA5)  // ZL trigger input slot remains untouched.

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

    func testRejectsUnknownCurrentOutputOrVersionAndPinsNoncontiguousSlots() throws {
        XCTAssertEqual(HojaSwitchDigitalOutput.allCases.map(\.rawValue),
                       Array(UInt8(0)...UInt8(17)) + [0xff])
        XCTAssertThrowsError(try HojaSwitchDigitalRemapSnapshot(
            archive: archive(version: 0x13), input: .up))
        XCTAssertThrowsError(try HojaSwitchDigitalRemapSnapshot(
            archive: archive(output: 31), input: .up))
        let disabled = try HojaSwitchDigitalRemapSnapshot(
            archive: archive(output: 0xff), input: .up)
        XCTAssertEqual(disabled.output, .disabled)
        let current = try archive()
        let before = try HojaBoundConfigurationBackup.decode(current)
        for (input, offset) in [(HojaSwitchDigitalInput.up, 25),
                                (.down, 30), (.left, 35), (.right, 40),
                                (.leftShoulder, 45), (.rightShoulder, 50),
                                (.plus, 95), (.minus, 100)] {
            // Initialize the selected slot with a supported HHL output.
            var blocks = before.blocks
            blocks[.input]![offset] = HojaSwitchDigitalOutput.a.rawValue
            let configured = try HojaBoundConfigurationBackup(
                firmware: before.firmware, blocks: blocks).encode()
            let snapshot = try HojaSwitchDigitalRemapSnapshot(archive: configured,
                                                              input: input)
            let target = try snapshot.targetArchive(.b)
            var expected = blocks[.input]!
            expected[offset] = HojaSwitchDigitalOutput.b.rawValue
            XCTAssertEqual(try HojaBoundConfigurationBackup.decode(target).blocks[.input],
                           expected)
        }
    }
}
