import Foundation
import XCTest
@testable import HojaConfigCore

final class NotchSnapEditTests: XCTestCase {
    private func write(_ value: Float, to data: inout Data, at offset: Int) {
        let bits = value.bitPattern.littleEndian
        withUnsafeBytes(of: bits) { data.replaceSubrange(offset..<offset + 4, with: $0) }
    }

    private func archive(version: UInt8 = 0x13, crossed: Bool = false,
                         disabled: Bool = false, nonfinite: Bool = false) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        var analog = blocks[.analog]!
        analog[0] = version
        analog[1] = 1
        analog[8] = 0xA5 // Unrelated calibration byte.
        for base in [10, 346] {
            for slot in 0..<8 {
                let offset = base + slot * 21
                write(Float(slot * 45), to: &analog, at: offset)
                write(Float((crossed && slot == 2) ? 40 : slot * 45),
                      to: &analog, at: offset + 4)
                write((nonfinite && slot == 3) ? .nan : 2.55,
                      to: &analog, at: offset + 8)
                write(2000, to: &analog, at: offset + 12)
                write(2048.25, to: &analog, at: offset + 16)
                analog[offset + 20] = (disabled && slot == 3) ? 0 : 1
            }
        }
        blocks[.analog] = analog
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005), blocks: blocks).encode()
    }

    func testEditsOnlySelectedSnapAndUsesGuardedRestore() throws {
        let current = try archive()
        let snapshot = try HojaNotchSnapSnapshot(archive: current, rightStick: true, index: 3)
        XCTAssertEqual(snapshot.inputAngle, 135)
        XCTAssertEqual(snapshot.outputAngle, 135)
        XCTAssertEqual(snapshot.outputDistance, 2048.25)
        XCTAssertEqual(snapshot.outputAngleRangeHundredths, 9001...17999)
        XCTAssertEqual(snapshot.snapTenths, 25)
        XCTAssertEqual(try snapshot.targetArchive(snapTenths: 25), current)
        XCTAssertEqual(try snapshot.targetArchive(snapTenths: 25,
                                                  outputAngleHundredths: 13500,
                                                  outputDistance: 2048), current)
        let target = try snapshot.targetArchive(snapTenths: 75)
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        XCTAssertEqual(before.firmware, after.firmware)
        XCTAssertEqual(before.deviceMAC, after.deviceMAC)
        for block in HojaConfigBlock.allCases where block != .analog {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        let offset = 346 + 3 * 21 + 8
        var analog = after.blocks[.analog]!
        XCTAssertEqual(analog[offset..<offset + 4], Data([0, 0, 0xF0, 0x40]))
        analog.replaceSubrange(offset..<offset + 4,
                               with: before.blocks[.analog]![offset..<offset + 4])
        XCTAssertEqual(analog, before.blocks[.analog])
        var restore = try HojaConfigurationRestore(targetArchive: target, currentArchive: current)
        XCTAssertEqual(restore.changedBlocks, [.analog])
        try restore.acceptPreflightReads(first: before.blocks, second: before.blocks)
        try restore.acceptStagedRead(block: .analog, bytes: after.blocks[.analog]!)
        try restore.acceptSaveReply(Data([0x04, HojaConfigBlock.gamepad.rawValue, 0xFF, 1]))
        try restore.acceptFinalReads(first: after.blocks, second: after.blocks)
        XCTAssertEqual(restore.phase, .complete)
    }

    func testOutputAngleAndDistancePreservePhysicalCalibrationAndOtherSettings() throws {
        let current = try archive()
        let snapshot = try HojaNotchSnapSnapshot(archive: current, rightStick: false, index: 3)
        let target = try snapshot.targetArchive(snapTenths: 25,
                                                outputAngleHundredths: 13750,
                                                outputDistance: 2200)
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        XCTAssertEqual(before.firmware, after.firmware)
        for block in HojaConfigBlock.allCases where block != .analog {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        let offset = 10 + 3 * 21
        var analog = after.blocks[.analog]!
        let previous = before.blocks[.analog]!
        XCTAssertEqual(analog[offset..<offset + 4], previous[offset..<offset + 4])
        XCTAssertEqual(analog[offset + 12..<offset + 16], previous[offset + 12..<offset + 16])
        XCTAssertEqual(analog[offset + 4..<offset + 8], Data([0, 128, 9, 67])) // 137.5f
        XCTAssertEqual(analog[offset + 16..<offset + 20], Data([0, 128, 9, 69])) // 2200f
        analog.replaceSubrange(offset + 4..<offset + 8, with: previous[offset + 4..<offset + 8])
        analog.replaceSubrange(offset + 16..<offset + 20,
                               with: previous[offset + 16..<offset + 20])
        XCTAssertEqual(analog, previous)
        var restore = try HojaConfigurationRestore(targetArchive: target, currentArchive: current)
        XCTAssertEqual(restore.changedBlocks, [.analog])
        try restore.acceptPreflightReads(first: before.blocks, second: before.blocks)
        try restore.acceptStagedRead(block: .analog, bytes: after.blocks[.analog]!)
        try restore.acceptSaveReply(Data([0x04, HojaConfigBlock.gamepad.rawValue, 0xFF, 1]))
        try restore.acceptFinalReads(first: after.blocks, second: after.blocks)
        XCTAssertEqual(restore.phase, .complete)
    }

    func testRefusesUnstableMapsAndInvalidRange() throws {
        XCTAssertThrowsError(try HojaNotchSnapSnapshot(
            archive: archive(version: 0x12), rightStick: false, index: 0))
        XCTAssertThrowsError(try HojaNotchSnapSnapshot(
            archive: archive(crossed: true), rightStick: false, index: 0))
        XCTAssertThrowsError(try HojaNotchSnapSnapshot(
            archive: archive(disabled: true), rightStick: false, index: 0))
        XCTAssertThrowsError(try HojaNotchSnapSnapshot(
            archive: archive(nonfinite: true), rightStick: false, index: 0))
        XCTAssertThrowsError(try HojaNotchSnapSnapshot(
            archive: archive(), rightStick: false, index: 16))
        let snapshot = try HojaNotchSnapSnapshot(archive: archive(), rightStick: false, index: 0)
        XCTAssertThrowsError(try snapshot.targetArchive(snapTenths: -1))
        XCTAssertThrowsError(try snapshot.targetArchive(snapTenths: 451))
        XCTAssertThrowsError(try snapshot.targetArchive(snapTenths: 25,
                                                        outputAngleHundredths: 4500,
                                                        outputDistance: 2048))
        XCTAssertThrowsError(try snapshot.targetArchive(snapTenths: 25,
                                                        outputAngleHundredths: 36000,
                                                        outputDistance: 2048))
        XCTAssertThrowsError(try snapshot.targetArchive(snapTenths: 25,
                                                        outputAngleHundredths: 0,
                                                        outputDistance: 3073))
        var blocks = try HojaBoundConfigurationBackup.decode(archive()).blocks
        var analog = blocks[.analog]!
        analog[346 + 3 * 21 + 20] = 0 // The other stick would be sorted on write too.
        blocks[.analog] = analog
        let unstableOtherStick = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005), blocks: blocks).encode()
        XCTAssertThrowsError(try HojaNotchSnapSnapshot(
            archive: unstableOtherStick, rightStick: false, index: 0))
    }

    func testWholeOutputMapEditsMultiplePointsInOneGuardedArchive() throws {
        let current = try archive()
        let map = try HojaNotchOutputMap(archive: current, rightStick: false)
        XCTAssertEqual(map.points.count, 8)
        XCTAssertEqual(map.physicalAngles, [0, 45, 90, 135, 180, 225, 270, 315])
        XCTAssertEqual(try map.targetArchive(points: map.points), current)
        var edited = map.points
        edited[2].angleHundredths = 9800
        edited[2].distance = 2200
        edited[3].angleHundredths = 13300
        edited[3].snapTenths = 60
        let target = try map.targetArchive(points: edited)
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        XCTAssertEqual(after.firmware, before.firmware)
        for block in HojaConfigBlock.allCases where block != .analog {
            XCTAssertEqual(after.blocks[block], before.blocks[block])
        }
        let old = before.blocks[.analog]!
        var changed = after.blocks[.analog]!
        XCTAssertEqual(changed[346..<682], old[346..<682], "C-stick map is untouched")
        for range in [(10 + 2 * 21 + 4)..<(10 + 2 * 21 + 8),
                      (10 + 2 * 21 + 16)..<(10 + 2 * 21 + 20),
                      (10 + 3 * 21 + 4)..<(10 + 3 * 21 + 8),
                      (10 + 3 * 21 + 8)..<(10 + 3 * 21 + 12)] {
            changed.replaceSubrange(range, with: old[range])
        }
        XCTAssertEqual(changed, old, "Only selected output fields may change")
        XCTAssertNoThrow(try HojaConfigurationRestore(
            targetArchive: target, currentArchive: current))
    }

    func testWholeOutputMapRejectsCrossingAndMalformedEdits() throws {
        let map = try HojaNotchOutputMap(archive: archive(), rightStick: true)
        var edited = map.points
        edited[2].angleHundredths = 14000
        XCTAssertThrowsError(try map.targetArchive(points: edited))
        edited = map.points
        edited[2] = HojaNotchOutputPoint(index: 3,
                                         angleHundredths: edited[2].angleHundredths,
                                         distance: edited[2].distance,
                                         snapTenths: edited[2].snapTenths)
        XCTAssertThrowsError(try map.targetArchive(points: edited))
        edited = map.points
        edited[2].snapTenths = 451
        XCTAssertThrowsError(try map.targetArchive(points: edited))
        edited = map.points
        edited[2].distance = -1
        XCTAssertThrowsError(try map.targetArchive(points: edited))
        XCTAssertThrowsError(try map.targetArchive(points: Array(map.points.dropLast())))
    }
}
