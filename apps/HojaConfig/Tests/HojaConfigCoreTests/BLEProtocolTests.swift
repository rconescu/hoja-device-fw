import Foundation
import XCTest
@testable import HojaConfigCore

final class BLEProtocolTests: XCTestCase {
    func testAuthenticationAndPacketGate() throws {
        var session = HojaSession()
        let token = Data(repeating: 0x42, count: 16)
        XCTAssertEqual(try session.begin(savedToken: token), Data([0x01]) + token)
        XCTAssertThrowsError(try session.receive(Data([0x85, 0x07])))
        XCTAssertEqual(try session.receive(Data([0x81, 0x00])), .ready(newToken: nil))
        XCTAssertEqual(try session.receive(Data([0x85, 0x07])), .packet(Data([0x07])))
        session.disconnect()
        XCTAssertThrowsError(try session.receive(Data([0x85, 0x07])))
        XCTAssertThrowsError(try HojaWrite.authenticate(token: Data([1])))
    }

    func testPairingCodeAndNewToken() throws {
        var session = HojaSession()
        XCTAssertEqual(try session.begin(savedToken: nil), Data([0x02]))
        XCTAssertEqual(try session.receive(Data([0x82]) + Data("ABXUDR".utf8)), .code("ABXUDR"))
        XCTAssertEqual(try session.receive(Data([0x83, 3, 0])), .codeProgress(3, 0))
        let token = Data(repeating: 0x7c, count: 16)
        XCTAssertEqual(try session.receive(Data([0x84]) + token), .ready(newToken: token))
        XCTAssertThrowsError(try session.receive(Data([0x84]) + token))
        XCTAssertThrowsError(try HojaNotification.decode(Data([0x82]) + Data("******".utf8)))
    }

    func testRejectsMalformedFrames() throws {
        XCTAssertThrowsError(try HojaNotification.decode(Data()))
        XCTAssertThrowsError(try HojaNotification.decode(Data([0x81])))
        XCTAssertThrowsError(try HojaNotification.decode(Data([0x81, 2])))
        XCTAssertThrowsError(try HojaNotification.decode(Data([0x83, 7, 0])))
        XCTAssertThrowsError(try HojaNotification.decode(Data([0x85])))
        XCTAssertThrowsError(try HojaNotification.decode(Data(repeating: 0x86, count: 66)))
        XCTAssertThrowsError(try HojaNotification.decode(Data([0xff])))
        XCTAssertThrowsError(try HojaWrite.webPacket(Data()))
        XCTAssertThrowsError(try HojaWrite.webPacket(Data(repeating: 0, count: 65)))
    }

    func testLinkAndUpdateStatusByteOrder() throws {
        let link = try HojaNotification.decode(Data([0x87, 24, 0, 2, 0, 247, 0, 251, 0, 2, 1]))
        XCTAssertEqual(link, .link(HojaLinkInfo(intervalUnits: 24, latency: 2, mtu: 247,
                                               transmitOctets: 251, transmitPHY: 2, receivePHY: 1)))
        XCTAssertEqual(try HojaNotification.decode(Data([0x89, 3, 0x78, 0x56, 0x34, 0x12])),
                       .updateState(status: 3, written: 0x12345678))
        XCTAssertThrowsError(try HojaNotification.decode(Data([0x88]) + Data(repeating: 0, count: 32)))
    }

    func testReadOnlyUpdateInfoAndBatterySnapshot() throws {
        XCTAssertEqual(HojaWrite.requestUpdateInfo, Data([0x06]))
        var bytes = Data(repeating: 0, count: 32)
        bytes[0] = 1
        bytes[1] = 3
        bytes[2] = 72
        let decoded = try HojaUpdateInfo.decode(bytes)
        XCTAssertTrue(decoded.supported)
        XCTAssertTrue(decoded.batteryEligible)
        XCTAssertEqual(decoded.batteryPercent, 72)
        bytes[2] = 0xFF
        XCTAssertNil(try HojaUpdateInfo.decode(bytes).batteryPercent)
        bytes[2] = 101
        XCTAssertThrowsError(try HojaUpdateInfo.decode(bytes))
        bytes[2] = 72
        bytes[1] = 0x80
        XCTAssertThrowsError(try HojaUpdateInfo.decode(bytes))
        bytes[1] = 3
        bytes[0] = 2
        XCTAssertThrowsError(try HojaUpdateInfo.decode(bytes))
        bytes[0] = 1
        var session = HojaSession()
        _ = try session.begin(savedToken: Data(repeating: 0x42, count: 16))
        XCTAssertThrowsError(try session.receive(Data([0x88]) + bytes))
        XCTAssertEqual(try session.receive(Data([0x81, 0])), .ready(newToken: nil))
        XCTAssertEqual(try session.receive(Data([0x88]) + bytes), .updateInfo(bytes))
    }

    func testRejectedTokenDoesNotGrantAccess() throws {
        var session = HojaSession()
        _ = try session.begin(savedToken: Data(repeating: 9, count: 16))
        XCTAssertEqual(try session.receive(Data([0x81, 1])), .authenticationRejected)
        XCTAssertThrowsError(try session.receive(Data([0x85, 1])))
        XCTAssertEqual(try session.begin(savedToken: nil), HojaWrite.requestPairing)
    }

    func testStoppedPairingCannotEnterReadyState() throws {
        var session = HojaSession()
        _ = try session.begin(savedToken: nil)
        XCTAssertEqual(try session.receive(Data([0x83, 6, 2])), .pairingStopped)
        XCTAssertThrowsError(try session.receive(Data([0x84]) + Data(repeating: 1, count: 16)))
        XCTAssertThrowsError(try HojaNotification.decode(Data([0x83, 6, 4])))
    }
}
