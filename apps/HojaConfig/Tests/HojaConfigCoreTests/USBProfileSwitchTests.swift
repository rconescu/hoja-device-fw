import Foundation
@testable import HojaConfigCore
import XCTest

private final class ProfileSwitchUSB: HojaUSBProfileSwitchTransport {
    var active = 0
    var switches = 0
    var malformedAck = false
    var refuseActivation = false
    private var pending: Data?

    func sendReadRequest(_ request: Data) throws {
        guard request.count == 3, request[0] == 7, request[1] == 0,
              request[2] < 4 else { throw HojaProtocolError.invalidState }
        pending = response(op: 0, index: Int(request[2]))
    }

    func sendProfileSwitchRequest(_ request: Data) throws {
        guard request.count == 3, request[0] == 7, request[1] == 1,
              request[2] < 4 else { throw HojaProtocolError.invalidState }
        switches += 1
        let target = Int(request[2])
        if !refuseActivation { active = target }
        var packet = response(op: 1, index: target)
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
        for (offset, byte) in "Profile \(index + 1)".utf8.enumerated() {
            packet[6 + offset] = byte
        }
        return Data(packet)
    }
}

final class USBProfileSwitchTests: XCTestCase {
    private let expected = HojaUSBProfileInfo(
        active: 0, names: ["Profile 1", "Profile 2", "Profile 3", "Profile 4"])

    func testManufacturerSwitchRequiresPreflightAckAndTwoFinalPasses() throws {
        let transport = ProfileSwitchUSB()
        let result = try HojaUSBProfileSwitchWorkflow.perform(
            on: transport, expected: expected, target: 2)
        XCTAssertEqual(transport.switches, 1)
        XCTAssertEqual(result.active, 2)
        XCTAssertEqual(result.names, expected.names)
    }

    func testStaleProfilePreflightSendsNoMutation() {
        let transport = ProfileSwitchUSB()
        transport.active = 1
        XCTAssertThrowsError(try HojaUSBProfileSwitchWorkflow.perform(
            on: transport, expected: expected, target: 2)) {
            XCTAssertEqual($0 as? HojaUSBProfileSwitchError, .preflight)
        }
        XCTAssertEqual(transport.switches, 0)
        XCTAssertThrowsError(try HojaUSBProfileSwitchWorkflow.perform(
            on: ProfileSwitchUSB(), expected: expected, target: 0))
    }

    func testMalformedAckAndFailedPostReadDoNotRetry() {
        let malformed = ProfileSwitchUSB()
        malformed.malformedAck = true
        XCTAssertThrowsError(try HojaUSBProfileSwitchWorkflow.perform(
            on: malformed, expected: expected, target: 1)) {
            XCTAssertEqual($0 as? HojaUSBProfileSwitchError, .uncertain)
        }
        XCTAssertEqual(malformed.switches, 1)
        let unchanged = ProfileSwitchUSB()
        unchanged.refuseActivation = true
        XCTAssertThrowsError(try HojaUSBProfileSwitchWorkflow.perform(
            on: unchanged, expected: expected, target: 1))
        XCTAssertEqual(unchanged.switches, 1)
    }
}
