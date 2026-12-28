import Foundation
import XCTest
@testable import HojaConfigCore

final class AnalogDeadzoneEditTests: XCTestCase {
    private func archive(version: UInt8 = 0x13, leftCenter: UInt16 = 80,
                         leftCurve: UInt8 = 0xff, rightCurve: UInt8 = 51) throws -> Data {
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
        analog[696] = leftCurve
        analog[697] = rightCurve
        blocks[.analog] = analog
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005), blocks: blocks).encode()
    }

    func testOnlySelectedDeadzoneChangesAndRestoreUsesExistingGuard() throws {
        let current = try archive()
        let snapshot = try HojaAnalogDeadzoneSnapshot(archive: current)
        XCTAssertEqual(snapshot.tenths.leftCenter, 39)
        XCTAssertEqual(snapshot.tenths.rightCenter, 40)
        XCTAssertEqual(snapshot.tenths.leftEdge, 35)
        XCTAssertEqual(try snapshot.targetArchive(snapshot.tenths), current)

        let target = try snapshot.targetArchive(HojaDeadzoneTenths(
            leftCenter: 50, rightCenter: 40, leftEdge: 35, rightEdge: 36))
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
        XCTAssertThrowsError(try HojaDeadzoneTenths(
            leftCenter: 481, rightCenter: 40, leftEdge: 40, rightEdge: 40))
        XCTAssertThrowsError(try HojaDeadzoneTenths(
            leftCenter: -1, rightCenter: 40, leftEdge: 40, rightEdge: 40))
    }

    func testTenthPercentEditUsesManufacturerRounding() throws {
        let snapshot = try HojaAnalogDeadzoneSnapshot(archive: archive())
        let target = try snapshot.targetArchive(HojaDeadzoneTenths(
            leftCenter: 41, rightCenter: 40, leftEdge: 35, rightEdge: 36))
        let analog = try HojaBoundConfigurationBackup.decode(target).blocks[.analog]!
        XCTAssertEqual(analog[682], 84) // round(4.1% * 2048) = 84.
        XCTAssertEqual(analog[683], 0)
        XCTAssertEqual(analog[684], 81) // The untouched 3.955% raw value stays 81.
        XCTAssertEqual(analog[688], 72)
        XCTAssertEqual(analog[690], 73)
    }

    func testCurveEditPreservesUnsetAndAllOtherBytes() throws {
        let current = try archive()
        let snapshot = try HojaAnalogCurveSnapshot(archive: current)
        XCTAssertEqual(snapshot.curves, try HojaAnalogCurves(leftHundredths: 100,
                                                            rightHundredths: 100))
        XCTAssertEqual(try snapshot.targetArchive(snapshot.curves), current)
        let target = try snapshot.targetArchive(HojaAnalogCurves(leftHundredths: 150,
                                                                 rightHundredths: 100))
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        XCTAssertEqual(before.firmware, after.firmware)
        XCTAssertEqual(before.deviceMAC, after.deviceMAC)
        for block in HojaConfigBlock.allCases where block != .analog {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        var unchangedAnalog = after.blocks[.analog]!
        XCTAssertEqual(unchangedAnalog[696], 101)
        XCTAssertEqual(unchangedAnalog[697], 51)
        unchangedAnalog[696] = before.blocks[.analog]![696]
        XCTAssertEqual(unchangedAnalog, before.blocks[.analog])
        var restore = try HojaConfigurationRestore(targetArchive: target, currentArchive: current)
        XCTAssertEqual(restore.changedBlocks, [.analog])
        try restore.acceptPreflightReads(first: before.blocks, second: before.blocks)
        XCTAssertEqual(restore.nextBlock, .analog)
        try restore.acceptStagedRead(block: .analog, bytes: after.blocks[.analog]!)
        try restore.acceptSaveReply(Data([0x04, HojaConfigBlock.gamepad.rawValue, 0xff, 1]))
        try restore.acceptFinalReads(first: after.blocks, second: after.blocks)
        XCTAssertEqual(restore.phase, .complete)
    }

    func testCurveBoundaryAndUnknownValues() throws {
        let boundary = try HojaAnalogCurveSnapshot(archive: archive(leftCurve: 1,
                                                                     rightCurve: 251))
        XCTAssertEqual(boundary.curves.leftHundredths, 50)
        XCTAssertEqual(boundary.curves.rightHundredths, 300)
        XCTAssertEqual(try boundary.targetArchive(boundary.curves),
                       try archive(leftCurve: 1, rightCurve: 251))
        XCTAssertThrowsError(try HojaAnalogCurveSnapshot(archive: archive(version: 0x12)))
        XCTAssertThrowsError(try HojaAnalogCurveSnapshot(archive: archive(leftCurve: 252)))
        XCTAssertThrowsError(try HojaAnalogCurves(leftHundredths: 49, rightHundredths: 100))
        XCTAssertThrowsError(try HojaAnalogCurves(leftHundredths: 100, rightHundredths: 301))
    }
}
