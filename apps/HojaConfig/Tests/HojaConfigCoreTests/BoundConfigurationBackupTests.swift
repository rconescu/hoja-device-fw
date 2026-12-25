import Foundation
import XCTest
@testable import HojaConfigCore

final class BoundConfigurationBackupTests: XCTestCase {
    private func blocks() -> [HojaConfigBlock: Data] {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map { block in
            (block, Data(repeating: block.rawValue, count: block.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        return blocks
    }

    func testRoundTripAndDeviceBinding() throws {
        let pair = HojaFirmwarePair(rp2040: 1798120004, esp32: 0xB005)
        let backup = try HojaBoundConfigurationBackup(firmware: pair, blocks: blocks())
        let bytes = try backup.encode()
        XCTAssertEqual(bytes.count, HojaBoundConfigurationBackup.archiveLength)
        XCTAssertEqual(try HojaBoundConfigurationBackup.capture(
            first: blocks(), second: blocks(), firmware: pair), bytes)
        XCTAssertEqual(bytes.prefix(9), Data("HJB2\u{01}GCU1".utf8))
        XCTAssertEqual(try HojaBoundConfigurationBackup.decode(bytes), backup)
        XCTAssertThrowsError(try HojaConfigurationBackup.decode(bytes))

        var changed = bytes
        changed[15] ^= 1
        XCTAssertThrowsError(try HojaBoundConfigurationBackup.decode(changed))
        XCTAssertThrowsError(try HojaBoundConfigurationBackup.decode(Data(bytes.dropLast())))
        XCTAssertThrowsError(try HojaBoundConfigurationBackup.decode(bytes + Data([0])))
        var zeroMAC = blocks()
        zeroMAC[.gamepad]!.replaceSubrange(2..<8, with: Data(repeating: 0, count: 6))
        XCTAssertThrowsError(try HojaBoundConfigurationBackup(firmware: pair, blocks: zeroMAC))
        var changedBlocks = blocks()
        changedBlocks[.imu]![0] ^= 1
        XCTAssertThrowsError(try HojaBoundConfigurationBackup.capture(
            first: blocks(), second: changedBlocks, firmware: pair))
    }

    func testLegacyArchiveRemainsReadableButIsNotBound() throws {
        let legacy = try HojaConfigurationBackup.encode(blocks())
        XCTAssertEqual(try HojaConfigurationBackup.decode(legacy), blocks())
        XCTAssertThrowsError(try HojaBoundConfigurationBackup.decode(legacy))
    }
}
