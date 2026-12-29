import Foundation
import XCTest
@testable import HojaConfigCore

private final class ProfileCopyUSB: HojaUSBProfileCopyTransport {
    var active = 0
    var names = ["Profile 1", "Profile 2", "Profile 3", "Profile 4"]
    var copies = 0
    var malformedAck = false
    private var pending: Data?

    func sendReadRequest(_ request: Data) throws {
        guard request.count == 3, request[0] == 7, request[1] == 0,
              request[2] < 4 else { throw HojaProtocolError.invalidState }
        pending = response(op: 0, index: Int(request[2]))
    }

    func sendProfileCopyRequest(_ request: Data) throws {
        guard request.count == 4, request[0] == 7, request[1] == 3,
              request[2] == active, request[3] < 4,
              request[3] != request[2] else { throw HojaProtocolError.invalidState }
        copies += 1
        var packet = response(op: 3, index: active)
        if malformedAck { packet[2] = 0 }
        pending = packet
    }

    func receivePacket(timeoutMs: Int) throws -> Data? {
        defer { pending = nil }
        return pending
    }

    private func response(op: UInt8, index: Int) -> Data {
        var packet = [UInt8](repeating: 0, count: 64)
        packet[0...5] = [7, op, 1, 4, UInt8(active), UInt8(index)]
        for (offset, byte) in names[index].utf8.enumerated() {
            packet[6 + offset] = byte
        }
        return Data(packet)
    }
}

final class USBProfileCopyTests: XCTestCase {
    private let expected = HojaUSBProfileInfo(
        active: 0, names: ["Profile 1", "Profile 2", "Profile 3", "Profile 4"])

    func testCopyIntoBackedUpActiveSlotVerifiesAckAndProfileInfo() throws {
        let transport = ProfileCopyUSB()
        let result = try HojaUSBProfileCopyWorkflow.perform(
            on: transport, expected: expected, source: 1, target: 0)
        XCTAssertEqual(transport.copies, 1)
        XCTAssertEqual(result, expected)
    }

    func testInactiveDestinationAndStaleInfoNeverSendCopy() {
        let transport = ProfileCopyUSB()
        for (source, target) in [(0, 1), (1, 1), (4, 0)] {
            XCTAssertThrowsError(try HojaUSBProfileCopyWorkflow.perform(
                on: transport, expected: expected, source: source, target: target)) {
                XCTAssertEqual($0 as? HojaUSBProfileSwitchError, .preflight)
            }
        }
        transport.active = 2
        XCTAssertThrowsError(try HojaUSBProfileCopyWorkflow.perform(
            on: transport, expected: expected, source: 1, target: 0))
        XCTAssertEqual(transport.copies, 0)
    }

    func testMalformedAckIsUncertainWithoutRetry() {
        let transport = ProfileCopyUSB()
        transport.malformedAck = true
        XCTAssertThrowsError(try HojaUSBProfileCopyWorkflow.perform(
            on: transport, expected: expected, source: 2, target: 0)) {
            XCTAssertEqual($0 as? HojaUSBProfileSwitchError, .uncertain)
        }
        XCTAssertEqual(transport.copies, 1)
    }
}
