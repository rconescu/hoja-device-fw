import Foundation
import XCTest
@testable import HojaConfigCore

final class SwitchAppearanceEditTests: XCTestCase {
    private func archive(version: UInt8 = 0x14) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0xA5, count: $0.byteCount))
        })
        blocks[.gamepad]![0] = version
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([1, 2, 3, 4, 5, 6]))
        for (offset, color) in zip([8, 12, 16, 20],
                                   [0x112233, 0x445566, 0x778899, 0xAABBCC] as [UInt32]) {
            for byte in 0..<4 {
                blocks[.gamepad]![offset + byte] =
                    UInt8(truncatingIfNeeded: color >> (8 * byte))
            }
        }
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534803, esp32: 0xB005), blocks: blocks).encode()
    }

    func testSwitchDisplayColorEditPreservesPrivateAndOtherSettings() throws {
        let source = try archive()
        let snapshot = try HojaSwitchAppearanceSnapshot(archive: source)
        XCTAssertEqual(snapshot.colors, [0x112233, 0x445566, 0x778899, 0xAABBCC])
        let target = try snapshot.targetArchive(colors: [0x112233, 0x010203,
                                                          0x778899, 0xAABBCC])
        let before = try HojaBoundConfigurationBackup.decode(source)
        let after = try HojaBoundConfigurationBackup.decode(target)
        for block in HojaConfigBlock.allCases where block != .gamepad {
            XCTAssertEqual(after.blocks[block], before.blocks[block])
        }
        for offset in 0..<64 where !(12..<16).contains(offset) {
            XCTAssertEqual(after.blocks[.gamepad]![offset], before.blocks[.gamepad]![offset])
        }
        XCTAssertEqual(after.deviceMAC, before.deviceMAC)
        XCTAssertEqual(try HojaSwitchAppearanceSnapshot(archive: target).colors[1], 0x010203)
    }

    func testRejectsUnsupportedFirmwareColorsAndLength() throws {
        XCTAssertThrowsError(try HojaSwitchAppearanceSnapshot(archive: archive(version: 0)))
        let snapshot = try HojaSwitchAppearanceSnapshot(archive: archive())
        XCTAssertThrowsError(try snapshot.targetArchive(colors: [0x123456]))
        XCTAssertThrowsError(try snapshot.targetArchive(colors: [0, 0, 0, 0x1000000]))
    }
}
