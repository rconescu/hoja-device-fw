import Foundation
import XCTest
@testable import HojaConfigCore

final class SecureBLEFrameTests: XCTestCase {
    func testServiceUUIDsAreDistinctFromManufacturerService() {
        XCTAssertNotEqual(HojaSecureBLE.service, HojaBLE.service)
        XCTAssertNotEqual(HojaSecureBLE.nonce, HojaSecureBLE.command)
        XCTAssertNotEqual(HojaSecureBLE.command, HojaSecureBLE.result)
        XCTAssertEqual(HojaSecureBLE.service.uuidString,
                       "B4C1F0A0-3E6D-4C5A-9F2E-6D1A7C8B9E20")
    }

    func testPingReplyRequiresExactNonceAndSequence() throws {
        let nonce = Data([1, 2, 3, 4, 5, 6, 7, 8])
        var codec = try HojaSecureBLEFrame(authenticatedNonce: nonce)
        let request = try codec.encode(.ping)
        XCTAssertNoThrow(try HojaSecureBLEFrame.verifyPingReply(request, matches: request))
        var wrongSequence = request
        wrongSequence[10] = 2
        XCTAssertThrowsError(try HojaSecureBLEFrame.verifyPingReply(wrongSequence, matches: request))
        XCTAssertThrowsError(try HojaSecureBLEFrame.verifyPingReply(Data(request.dropLast()),
                                                                    matches: request))
    }

    func testWireFormatAndMonotonicSequence() throws {
        let nonce = Data([0x81, 0xc3, 0x74, 0xf0, 0x1a, 0x2d, 0x65, 0x9d])
        var codec = try HojaSecureBLEFrame(authenticatedNonce: nonce)
        XCTAssertEqual(try codec.encode(.ping), Data([1, 1]) + nonce + Data([1, 0, 0, 0]))
        XCTAssertEqual(try codec.encode(.webPacket(Data([0xa5]))),
                       Data([1, 2]) + nonce + Data([2, 0, 0, 0, 0xa5]))
        XCTAssertEqual(try codec.encode(.acknowledge(1)),
                       Data([1, 3]) + nonce + Data([3, 0, 0, 0, 1, 0, 0, 0]))
    }

    func testBadValuesDoNotAdvanceSequence() throws {
        XCTAssertThrowsError(try HojaSecureBLEFrame(authenticatedNonce: Data()))
        XCTAssertThrowsError(try HojaSecureBLEFrame(authenticatedNonce: Data(repeating: 0, count: 8)))
        XCTAssertThrowsError(try HojaSecureBLEFrame(authenticatedNonce: Data(repeating: 1, count: 9)))
        let nonce = Data([1, 0, 0, 0, 0, 0, 0, 0])
        var codec = try HojaSecureBLEFrame(authenticatedNonce: nonce)
        XCTAssertThrowsError(try codec.encode(.webPacket(Data())))
        XCTAssertThrowsError(try codec.encode(.webPacket(Data(repeating: 1, count: 65))))
        XCTAssertThrowsError(try codec.encode(.acknowledge(0)))
        XCTAssertThrowsError(try codec.encode(.acknowledge(1)))
        XCTAssertEqual(try codec.encode(.webPacket(Data(repeating: 7, count: 64))).count, 78)
        XCTAssertThrowsError(try codec.encode(.acknowledge(2)))
        XCTAssertEqual(try codec.encode(.ping), Data([1, 1]) + nonce + Data([2, 0, 0, 0]))
        XCTAssertEqual(try codec.encode(.acknowledge(1)),
                       Data([1, 3]) + nonce + Data([3, 0, 0, 0, 1, 0, 0, 0]))
    }

    func testReadOnlyStatusReplyRequiresExactRequestAndValidFields() throws {
        let nonce = Data([1, 2, 3, 4, 5, 6, 7, 8])
        var codec = try HojaSecureBLEFrame(authenticatedNonce: nonce)
        let request = try codec.encode(.status)
        XCTAssertEqual(request, Data([1, 4]) + nonce + Data([1, 0, 0, 0]))
        let reply = request + Data([23, 64, 61])
        let status = try HojaSecureBLEFrame.parseStatusReply(reply, matches: request)
        XCTAssertTrue(status.batteryPresent && status.externalPower && status.charging)
        XCTAssertTrue(status.gaugePresent)
        XCTAssertEqual(status.displayPercent, 64)
        XCTAssertEqual(status.rawPercent, 61)
        let missing = try HojaSecureBLEFrame.parseStatusReply(request + Data([0, 0xff, 0xff]),
                                                               matches: request)
        XCTAssertNil(missing.displayPercent)
        XCTAssertNil(missing.rawPercent)
        var bad = reply
        bad[14] = 0x80
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseStatusReply(bad, matches: request))
        bad = reply
        bad[15] = 101
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseStatusReply(bad, matches: request))
        bad = reply
        bad[10] = 2
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseStatusReply(bad, matches: request))
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseStatusReply(reply.dropLast(), matches: request))
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseStatusReply(reply, matches: Data()))
    }
}
