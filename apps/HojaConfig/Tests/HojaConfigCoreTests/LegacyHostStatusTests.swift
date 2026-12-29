import Foundation
import XCTest
@testable import HojaConfigCore

final class LegacyHostStatusTests: XCTestCase {
    private func archive(_ addresses: [(Int, UInt8, UInt8)],
                         version: UInt8 = 0x14) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0, count: $0.byteCount))
        })
        blocks[.gamepad]![0] = version
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([1, 2, 3, 4, 5, 6]))
        for (offset, first, second) in addresses {
            blocks[.gamepad]![offset] = first
            blocks[.gamepad]![offset + 1] = second
        }
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534803, esp32: 0xB005), blocks: blocks).encode()
    }

    func testMirrorsFirmwareStoredAddressSentinelsWithoutExportingAddresses() throws {
        let status = try HojaLegacyHostStatus(archive: archive([
            (24, 1, 2), (30, 0xFF, 0xFF), (39, 0, 1)
        ]))
        XCTAssertTrue(status.switchAddressSaved)
        XCTAssertFalse(status.steamAddressSaved)
        XCTAssertTrue(status.wiiAddressSaved)
        let empty = try HojaLegacyHostStatus(archive: archive([]))
        XCTAssertFalse(empty.switchAddressSaved)
        XCTAssertFalse(empty.steamAddressSaved)
        XCTAssertFalse(empty.wiiAddressSaved)
        XCTAssertThrowsError(try HojaLegacyHostStatus(archive: archive([], version: 0)))
    }
}
