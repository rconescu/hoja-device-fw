import Foundation
import XCTest
@testable import HojaConfigCore

final class BaseRGBEditTests: XCTestCase {
    private func archive(version: UInt8 = 0x12, mode: UInt8 = 0,
                         speed: UInt16 = 650, brightness: UInt16 = 2049,
                         idle: UInt8 = 1) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map { block in
            (block, Data(repeating: 0xA5, count: block.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        blocks[.rgb]![0] = version
        blocks[.rgb]![1] = mode
        blocks[.rgb]![2] = UInt8(truncatingIfNeeded: speed)
        blocks[.rgb]![3] = UInt8(truncatingIfNeeded: speed >> 8)
        blocks[.rgb]![132] = UInt8(truncatingIfNeeded: brightness)
        blocks[.rgb]![133] = UInt8(truncatingIfNeeded: brightness >> 8)
        blocks[.rgb]![134] = idle
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005), blocks: blocks).encode()
    }

    func testChangesOnlySelectedManufacturerRGBFields() throws {
        let current = try archive()
        let snapshot = try HojaBaseRGBSnapshot(archive: current)
        XCTAssertEqual(snapshot.settings,
                       try HojaBaseRGBSettings(mode: .authentic, speedMs: 650,
                                               brightness: 2049, idleGlow: true))
        XCTAssertEqual(try snapshot.targetArchive(snapshot.settings), current)
        let target = try snapshot.targetArchive(
            HojaBaseRGBSettings(mode: .rainbow, speedMs: 5000,
                                brightness: 4096, idleGlow: false),
            groupColors: snapshot.groupColors)
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        XCTAssertEqual(before.firmware, after.firmware)
        XCTAssertEqual(before.deviceMAC, after.deviceMAC)
        for block in HojaConfigBlock.allCases where block != .rgb {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        var expected = before.blocks[.rgb]!
        expected[1] = 2
        expected[2] = 0x88
        expected[3] = 0x13
        expected[132] = 0
        expected[133] = 16
        expected[134] = 0
        XCTAssertEqual(after.blocks[.rgb], expected)

        var restore = try HojaConfigurationRestore(targetArchive: target,
                                                   currentArchive: current)
        XCTAssertEqual(restore.changedBlocks, [.rgb])
        try restore.acceptPreflightReads(first: before.blocks, second: before.blocks)
        XCTAssertEqual(restore.nextBlock, .rgb)
        try restore.acceptStagedRead(block: .rgb, bytes: expected)
        try restore.acceptSaveReply(Data([0x04, HojaConfigBlock.gamepad.rawValue, 0xff, 1]))
        try restore.acceptFinalReads(first: after.blocks, second: after.blocks)
        XCTAssertEqual(restore.phase, .complete)
    }

    func testRejectsUnknownLayoutAndInvalidValues() throws {
        XCTAssertThrowsError(try HojaBaseRGBSnapshot(archive: archive(version: 0x13)))
        XCTAssertThrowsError(try HojaBaseRGBSnapshot(archive: archive(mode: 5)))
        XCTAssertThrowsError(try HojaBaseRGBSnapshot(archive: archive(speed: 299)))
        XCTAssertThrowsError(try HojaBaseRGBSnapshot(archive: archive(speed: 5001)))
        XCTAssertThrowsError(try HojaBaseRGBSnapshot(archive: archive(brightness: 4097)))
        XCTAssertThrowsError(try HojaBaseRGBSnapshot(archive: archive(idle: 2)))
        XCTAssertThrowsError(try HojaBaseRGBSettings(mode: .idle, speedMs: 299,
                                                     brightness: 2048, idleGlow: true))
        XCTAssertThrowsError(try HojaBaseRGBSettings(mode: .idle, speedMs: 650,
                                                     brightness: 4097, idleGlow: true))
    }

    func testChangesOnePhysicalLEDGroupWithoutTouchingOtherSettings() throws {
        var original = try archive()
        var bound = try HojaBoundConfigurationBackup.decode(original)
        var rgb = bound.blocks[.rgb]!
        for index in 0..<6 {
            let offset = 4 + index * 4
            rgb.replaceSubrange(offset..<(offset + 4), with: [UInt8(index), 0, 0, 0])
        }
        var blocks = bound.blocks
        blocks[.rgb] = rgb
        original = try HojaBoundConfigurationBackup(firmware: bound.firmware,
                                                     blocks: blocks).encode()
        let snapshot = try HojaBaseRGBSnapshot(archive: original)
        XCTAssertEqual(snapshot.groupColors, [0, 1, 2, 3, 4, 5])
        var colors = snapshot.groupColors
        colors[GCULEDGroup.a.rawValue] = 0x12ABEF
        let changed = try snapshot.targetArchive(snapshot.settings, groupColors: colors)
        bound = try HojaBoundConfigurationBackup.decode(changed)
        var expected = rgb
        expected.replaceSubrange(8..<12, with: [0xEF, 0xAB, 0x12, 0])
        XCTAssertEqual(bound.blocks[.rgb], expected)
        XCTAssertEqual(try snapshot.targetArchive(snapshot.settings,
                       groupColors: snapshot.groupColors), original)
        colors[0] = 0x1000000
        XCTAssertThrowsError(try snapshot.targetArchive(snapshot.settings, groupColors: colors))
        XCTAssertThrowsError(try snapshot.targetArchive(snapshot.settings, groupColors: [0]))
    }
}
