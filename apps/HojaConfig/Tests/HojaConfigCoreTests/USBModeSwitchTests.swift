import Foundation
import XCTest
@testable import HojaConfigCore

private final class ModeTransport: HojaUSBModeSwitchTransport {
    var requests: [Data] = []
    var mode: UInt8 = 6
    var ack = true
    var ackSuccess = true
    var sent: Data?

    func sendReadRequest(_ request: Data) throws { requests.append(request) }
    func sendModeSwitchRequest(_ request: Data) throws { sent = request }
    func receivePacket(timeoutMs: Int) throws -> Data? {
        if !requests.isEmpty {
            requests.removeFirst()
            return Data([4, 0, 8, 1, 3, mode, 0, 0, 0, 0] + [UInt8](repeating: 0, count: 54))
        }
        if sent != nil && ack {
            ack = false
            return Data([4, 0, 5, ackSuccess ? 1 : 0] + [UInt8](repeating: 0, count: 60))
        }
        return nil
    }
}

final class USBModeSwitchTests: XCTestCase {
    func testManufacturerCommandAndAck() throws {
        let transport = ModeTransport()
        let expected = try HojaGamepadRuntimeStatus(Data(
            [4, 0, 8, 1, 3, 6, 0, 0, 0, 0]))
        try HojaUSBModeSwitchWorkflow.perform(on: transport, expected: expected,
                                              target: .switchPro)
        XCTAssertEqual(transport.sent, Data([4, 0, 5, 0]))
    }

    func testStaleModeOrNonUSBNeverSends() throws {
        let transport = ModeTransport()
        let expected = try HojaGamepadRuntimeStatus(Data(
            [4, 0, 8, 1, 3, 0, 0, 0, 0, 0]))
        XCTAssertThrowsError(try HojaUSBModeSwitchWorkflow.perform(
            on: transport, expected: expected, target: .steam))
        XCTAssertNil(transport.sent)
        let bluetooth = try HojaGamepadRuntimeStatus(Data(
            [4, 0, 8, 1, 4, 6, 0, 0, 0, 0]))
        XCTAssertThrowsError(try HojaUSBModeSwitchWorkflow.perform(
            on: transport, expected: bluetooth, target: .switchPro))
        XCTAssertNil(transport.sent)
    }

    func testRejectedAckIsUncertainAndNeverRetried() throws {
        let transport = ModeTransport()
        transport.ackSuccess = false
        let expected = try HojaGamepadRuntimeStatus(Data(
            [4, 0, 8, 1, 3, 6, 0, 0, 0, 0]))
        XCTAssertThrowsError(try HojaUSBModeSwitchWorkflow.perform(
            on: transport, expected: expected, target: .switchPro)) { error in
            XCTAssertEqual(error as? HojaUSBModeSwitchError, .uncertain)
        }
        XCTAssertEqual(transport.sent, Data([4, 0, 5, 0]))
    }
}
