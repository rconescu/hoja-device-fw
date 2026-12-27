import Foundation
import XCTest
@testable import HojaConfigCore

final class SecureBLEFrameTests: XCTestCase {
    func testWireFormatAndMonotonicSequence() throws {
        let nonce = Data([0x81, 0xc3, 0x74, 0xf0, 0x1a, 0x2d, 0x65, 0x9d])
        var codec = try HojaSecureBLEFrame(authenticatedNonce: nonce)
        XCTAssertEqual(try codec.encode(.ping), Data([1, 1]) + nonce + Data([1, 0, 0, 0]))
        XCTAssertEqual(try codec.encode(.webPacket(Data([0xa5]))),
                       Data([1, 2]) + nonce + Data([2, 0, 0, 0, 0xa5]))
    }

    func testBadValuesDoNotAdvanceSequence() throws {
        XCTAssertThrowsError(try HojaSecureBLEFrame(authenticatedNonce: Data()))
        XCTAssertThrowsError(try HojaSecureBLEFrame(authenticatedNonce: Data(repeating: 0, count: 8)))
        XCTAssertThrowsError(try HojaSecureBLEFrame(authenticatedNonce: Data(repeating: 1, count: 9)))
        let nonce = Data([1, 0, 0, 0, 0, 0, 0, 0])
        var codec = try HojaSecureBLEFrame(authenticatedNonce: nonce)
        XCTAssertThrowsError(try codec.encode(.webPacket(Data())))
        XCTAssertThrowsError(try codec.encode(.webPacket(Data(repeating: 1, count: 65))))
        XCTAssertEqual(try codec.encode(.webPacket(Data(repeating: 7, count: 64))).count, 78)
        XCTAssertEqual(try codec.encode(.ping), Data([1, 1]) + nonce + Data([2, 0, 0, 0]))
    }
}
