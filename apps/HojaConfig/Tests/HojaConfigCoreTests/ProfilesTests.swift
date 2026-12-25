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

    func testSnapshotMustBeCompleteOrderedAndConsistent() throws {
        func info(_ index: UInt8, active: UInt8) -> HojaProfileInfo {
            let packet = Data([7, 0, 1, 4, active, index]) + Data(repeating: 0, count: 24)
            return try! HojaProfileInfo.decode(packet, requestedIndex: index)
        }
        let valid = (0..<4).map { info(UInt8($0), active: 2) }
        XCTAssertNoThrow(try HojaProfiles.validateSnapshot(valid))
        XCTAssertThrowsError(try HojaProfiles.validateSnapshot(Array(valid.prefix(3))))
        XCTAssertThrowsError(try HojaProfiles.validateSnapshot([valid[1], valid[0], valid[2], valid[3]]))
        var changed = valid
        changed[3] = info(3, active: 1)
        XCTAssertThrowsError(try HojaProfiles.validateSnapshot(changed))
    }

    func testSwitchRequiresAckAndTwoConsistentReadbacks() throws {
        func snapshot(active: UInt8) throws -> [HojaProfileInfo] {
            try (0..<4).map { index in
                let bytes = Data([7, 0, 1, 4, active, UInt8(index)]) + Data(repeating: 0, count: 24)
                return try HojaProfileInfo.decode(bytes, requestedIndex: UInt8(index))
            }
        }
        var transaction = try HojaProfileSwitch(target: 2, current: snapshot(active: 0))
        XCTAssertEqual(transaction.request, Data([7, 1, 2]))
        XCTAssertThrowsError(try transaction.acceptRead(snapshot(active: 2)))
        let ack = Data([7, 1, 1, 4, 2, 2]) + Data(repeating: 0, count: 24)
        try transaction.acceptAck(ack)
        try transaction.acceptRead(snapshot(active: 2))
        XCTAssertEqual(transaction.phase, .secondRead)
        try transaction.acceptRead(snapshot(active: 2))
        XCTAssertEqual(transaction.phase, .complete)
        XCTAssertThrowsError(try HojaProfileSwitch(target: 0, current: snapshot(active: 0)))
        XCTAssertThrowsError(try HojaProfiles.switchRequest(index: 4))
    }

    func testSwitchRejectsBusyOrChangedResult() throws {
        func snapshot(active: UInt8) throws -> [HojaProfileInfo] {
            try (0..<4).map { index in
                let bytes = Data([7, 0, 1, 4, active, UInt8(index)]) + Data(repeating: 0, count: 24)
                return try HojaProfileInfo.decode(bytes, requestedIndex: UInt8(index))
            }
        }
        var transaction = try HojaProfileSwitch(target: 2, current: snapshot(active: 0))
        XCTAssertThrowsError(try transaction.acceptAck(Data([7, 1, 0, 4, 0, 2]) + Data(repeating: 0, count: 24)))
        try transaction.acceptAck(Data([7, 1, 1, 4, 2, 2]) + Data(repeating: 0, count: 24))
        XCTAssertThrowsError(try transaction.acceptRead(snapshot(active: 1)))
        try transaction.acceptRead(snapshot(active: 2))
        XCTAssertThrowsError(try transaction.acceptRead(snapshot(active: 1)))
    }
}
