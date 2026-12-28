import Foundation
import XCTest
@testable import HojaConfigCore

final class SecureFaceReadTests: XCTestCase {
    func testFourOrderedAuthenticatedRepliesProduceCheckedBackup() throws {
        let disabled = HojaFaceSequenceValue(triggerMask: 0, steps: [])
        var first = HojaSecureFaceRead()
        var second = HojaSecureFaceRead()
        for profile: UInt8 in 0..<4 {
            XCTAssertEqual(first.nextProfile, profile)
            let packet = try HojaFaceSequenceReply(profile: profile, value: disabled).encode()
            try first.accept(packet)
            try second.accept(packet)
        }
        XCTAssertTrue(first.complete)
        XCTAssertEqual(first, second)
        XCTAssertNil(first.nextProfile)
        XCTAssertThrowsError(try first.accept(
            HojaFaceSequenceReply(profile: 0, value: disabled).encode()))
        let backup = try HojaFaceSequenceBackup.encode(rp2040: 1798412810,
                                                     esp32: 0xB005, replies: first.replies)
        let decoded = try HojaFaceSequenceBackup.decode(backup)
        XCTAssertEqual(decoded.rp2040, 1798412810)
        XCTAssertEqual(decoded.esp32, 0xB005)
        XCTAssertEqual(decoded.replies, first.replies)
    }

    func testWrongProfileAndMalformedPacketDoNotAdvance() throws {
        let disabled = HojaFaceSequenceValue(triggerMask: 0, steps: [])
        var reader = HojaSecureFaceRead()
        let wrong = try HojaFaceSequenceReply(profile: 1, value: disabled).encode()
        XCTAssertThrowsError(try reader.accept(wrong))
        XCTAssertEqual(reader.nextProfile, 0)
        var malformed = try HojaFaceSequenceReply(profile: 0, value: disabled).encode()
        malformed[7] = 1
        XCTAssertThrowsError(try reader.accept(malformed))
        XCTAssertEqual(reader.nextProfile, 0)
    }
}
