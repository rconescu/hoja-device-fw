import Foundation
import XCTest
@testable import HojaConfigCore

final class ConfigurationBackupTests: XCTestCase {
    func testPrivateSnapshotIntegrityAndExactLayout() throws {
        let blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map { block in
            (block, Data((0..<block.byteCount).map { UInt8(($0 + Int(block.rawValue)) & 0xff) }))
        })
        let encoded = try HojaConfigurationBackup.encode(blocks)
        XCTAssertEqual(try HojaConfigurationBackup.decode(encoded), blocks)
        XCTAssertEqual(encoded.prefix(4), Data([0x48, 0x4a, 0x42, 0x4b]))

        var damaged = encoded
        damaged[20] ^= 1
        XCTAssertThrowsError(try HojaConfigurationBackup.decode(damaged))
        XCTAssertThrowsError(try HojaConfigurationBackup.decode(Data(encoded.dropLast())))
        XCTAssertThrowsError(try HojaConfigurationBackup.decode(encoded + Data([0])))

        var short = blocks
        short[.imu] = Data(repeating: 0, count: 31)
        XCTAssertThrowsError(try HojaConfigurationBackup.encode(short))
        short.removeValue(forKey: .imu)
        XCTAssertThrowsError(try HojaConfigurationBackup.encode(short))
    }
}
