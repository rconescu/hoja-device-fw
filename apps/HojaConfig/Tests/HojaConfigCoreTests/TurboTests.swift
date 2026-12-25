import Foundation
import XCTest
@testable import HojaConfigCore

final class TurboTests: XCTestCase {
    func testStrictCodecAndSafeProfile() throws {
        XCTAssertEqual(HojaTurbo.read(), Data([0xB3, 1, 0]))
        let off = HojaTurboSetting(faceMask: 0, dutyPercent: 0, periodMs: 0)
        let enabled = HojaTurboSetting(faceMask: 2, dutyPercent: 50, periodMs: 100)
        XCTAssertEqual(try HojaTurbo.set(profile: 0, setting: off),
                       Data([0xB3, 1, 1, 0, 0, 0, 0, 0]))
        XCTAssertEqual(try HojaTurbo.set(profile: 2, setting: enabled),
                       Data([0xB3, 1, 1, 2, 2, 50, 100, 0]))
        XCTAssertThrowsError(try HojaTurbo.set(profile: 0, setting: enabled))
        XCTAssertThrowsError(try HojaTurbo.set(profile: 4, setting: off))
        XCTAssertThrowsError(try HojaTurbo.set(profile: 1,
                           setting: .init(faceMask: 0x10, dutyPercent: 50, periodMs: 100)))
        XCTAssertThrowsError(try HojaTurbo.set(profile: 1,
                           setting: .init(faceMask: 1, dutyPercent: 50, periodMs: 39)))

        let packet = Data([0xB3, 1, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 2, 50, 100, 0,
                           0, 0, 0, 0])
        let snapshot = try HojaTurboSnapshot.decode(packet)
        XCTAssertEqual(snapshot.settings[2], enabled)
        XCTAssertThrowsError(try HojaTurboSnapshot.decode(Data(packet.dropLast())))
        var corrupt = packet
        corrupt[4] = 1
        XCTAssertThrowsError(try HojaTurboSnapshot.decode(corrupt))
        corrupt = packet
        corrupt[1] = 2
        XCTAssertThrowsError(try HojaTurboSnapshot.decode(corrupt))

        XCTAssertEqual(try HojaTurboResult.decode(Data([0xB3, 1, 1, 0, 2]), profile: 2).status, 0)
        XCTAssertThrowsError(try HojaTurboResult.decode(Data([0xB3, 1, 1, 0, 1]), profile: 2))
    }
}
