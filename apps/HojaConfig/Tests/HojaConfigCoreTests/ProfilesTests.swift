import Foundation
import XCTest
@testable import HojaConfigCore

final class ProfilesTests: XCTestCase {
    func testManufacturerProfileInfo() throws {
        XCTAssertEqual(try HojaProfiles.infoRequest(index: 2), Data([7, 0, 2]))
        var packet = Data([7, 0, 1, 4, 2, 2]) + Data(repeating: 0, count: 24)
        packet.replaceSubrange(6..<10, with: Data("Game".utf8))
        let info = try HojaProfileInfo.decode(packet, requestedIndex: 2)
        XCTAssertEqual(info.name, "Game")
        XCTAssertEqual(info.activeIndex, 2)
    }

    func testMalformedOrUnavailableProfileRejected() throws {
        XCTAssertThrowsError(try HojaProfiles.infoRequest(index: 4))
        var packet = Data([7, 0, 1, 4, 0, 0]) + Data(repeating: 0, count: 24)
        XCTAssertThrowsError(try HojaProfileInfo.decode(packet.dropLast(), requestedIndex: 0))
        XCTAssertThrowsError(try HojaProfileInfo.decode(packet, requestedIndex: 1))
        packet[2] = 0
        XCTAssertThrowsError(try HojaProfileInfo.decode(packet, requestedIndex: 0))
        packet[2] = 1
        packet[6] = 0xFF // Invalid UTF-8 name uses a safe fallback.
        XCTAssertEqual(try HojaProfileInfo.decode(packet, requestedIndex: 0).name, "Profile 1")
    }
}
