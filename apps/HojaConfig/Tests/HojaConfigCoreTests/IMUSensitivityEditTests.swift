import Foundation
import XCTest
@testable import HojaConfigCore

final class IMUSensitivityEditTests: XCTestCase {
    private func archive(version: UInt8 = 0x14, gyroX: UInt8 = 100) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map { block in
            (block, Data(repeating: 0, count: block.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        var imu = Data((0..<32).map { UInt8($0 + 1) })
        imu[0] = version
        imu.replaceSubrange(14..<20, with: Data([gyroX, 110, 120, 90, 100, 130]))
        blocks[.imu] = imu
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005), blocks: blocks).encode()
    }

    func testChangesOnlySelectedSensitivityAndUsesGuardedRestore() throws {
        let current = try archive()
        let snapshot = try HojaIMUSensitivitySnapshot(archive: current)
        XCTAssertEqual(snapshot.settings.gyro, [100, 110, 120])
        XCTAssertEqual(snapshot.settings.accelerometer, [90, 100, 130])
        XCTAssertEqual(try snapshot.targetArchive(snapshot.settings), current)
        let target = try snapshot.targetArchive(
            HojaIMUSensitivities(gyro: [100, 150, 120],
                                 accelerometer: [90, 100, 200]))
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        XCTAssertEqual(before.firmware, after.firmware)
        XCTAssertEqual(before.deviceMAC, after.deviceMAC)
        for block in HojaConfigBlock.allCases where block != .imu {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        var expected = before.blocks[.imu]!
        expected[15] = 150
        expected[19] = 200
        XCTAssertEqual(after.blocks[.imu], expected)
        var restore = try HojaConfigurationRestore(targetArchive: target,
                                                   currentArchive: current)
        XCTAssertEqual(restore.changedBlocks, [.imu])
        try restore.acceptPreflightReads(first: before.blocks, second: before.blocks)
        XCTAssertEqual(restore.nextBlock, .imu)
        try restore.acceptStagedRead(block: .imu, bytes: expected)
        try restore.acceptSaveReply(Data([0x04, HojaConfigBlock.gamepad.rawValue, 0xff, 1]))
        try restore.acceptFinalReads(first: after.blocks, second: after.blocks)
        XCTAssertEqual(restore.phase, .complete)
    }

    func testRejectsUnknownLayoutAndOutOfRangeSensitivity() throws {
        XCTAssertThrowsError(try HojaIMUSensitivitySnapshot(archive: archive(version: 0x13)))
        XCTAssertThrowsError(try HojaIMUSensitivitySnapshot(archive: archive(gyroX: 0)))
        XCTAssertThrowsError(try HojaIMUSensitivities(gyro: [100, 201, 100],
                                                      accelerometer: [100, 100, 100]))
        XCTAssertThrowsError(try HojaIMUSensitivities(gyro: [100, 100],
                                                      accelerometer: [100, 100, 100]))
    }
}
