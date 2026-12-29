import Foundation
import XCTest
@testable import HojaConfigCore

private final class ProfileRenameUSB: HojaUSBProfileRenameTransport {
    var active = 0
    var names = ["Profile 1", "Profile 2", "Profile 3", "Profile 4"]
    var renames = 0
    var malformedAck = false
    var refuseRename = false
    private var pending: Data?

    func sendReadRequest(_ request: Data) throws {
        guard request.count == 3, request[0] == 7, request[1] == 0,
              request[2] < 4 else { throw HojaProtocolError.invalidState }
        pending = response(op: 0, index: Int(request[2]))
    }

    func sendProfileRenameRequest(_ request: Data) throws {
        guard request.count == 28, request[0] == 7, request[1] == 2,
              request[2] < 4 else { throw HojaProtocolError.invalidState }
        renames += 1
        let target = Int(request[2])
        let name = String(decoding: request[4..<28].prefix { $0 != 0 }, as: UTF8.self)
        if !refuseRename { names[target] = name }
        var packet = response(op: 2, index: target)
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

final class USBProfileRenameTests: XCTestCase {
    private let expected = HojaUSBProfileInfo(
        active: 0, names: ["Profile 1", "Profile 2", "Profile 3", "Profile 4"])

    func testRenameRequiresPreflightAckAndDoubleReadback() throws {
        let transport = ProfileRenameUSB()
        let result = try HojaUSBProfileRenameWorkflow.perform(
            on: transport, expected: expected, target: 1, name: "Tournament")
        XCTAssertEqual(transport.renames, 1)
        XCTAssertEqual(result.active, 0)
        XCTAssertEqual(result.names[1], "Tournament")
        XCTAssertEqual(try HojaUSBProfileRenameWorkflow.request(
            target: 1, name: "Tournament").count, 28)
    }

    func testInvalidOrStaleNameSendsNothing() {
        for name in ["", "  ", "line\nbreak", String(repeating: "x", count: 25)] {
            XCTAssertThrowsError(try HojaUSBProfileRenameWorkflow.request(target: 1, name: name))
        }
        XCTAssertThrowsError(try HojaUSBProfileRenameWorkflow.request(target: 4, name: "Test"))
        let transport = ProfileRenameUSB()
        transport.active = 1
        XCTAssertThrowsError(try HojaUSBProfileRenameWorkflow.perform(
            on: transport, expected: expected, target: 1, name: "Test")) {
            XCTAssertEqual($0 as? HojaUSBProfileSwitchError, .preflight)
        }
        XCTAssertEqual(transport.renames, 0)
        XCTAssertThrowsError(try HojaUSBProfileRenameWorkflow.perform(
            on: ProfileRenameUSB(), expected: expected, target: 1, name: "Profile 2"))
    }

    func testFailedMutationIsUncertainAndNeverRetried() {
        let malformed = ProfileRenameUSB()
        malformed.malformedAck = true
        XCTAssertThrowsError(try HojaUSBProfileRenameWorkflow.perform(
            on: malformed, expected: expected, target: 1, name: "Arcade")) {
            XCTAssertEqual($0 as? HojaUSBProfileSwitchError, .uncertain)
        }
        XCTAssertEqual(malformed.renames, 1)
        let unchanged = ProfileRenameUSB()
        unchanged.refuseRename = true
        XCTAssertThrowsError(try HojaUSBProfileRenameWorkflow.perform(
            on: unchanged, expected: expected, target: 1, name: "Arcade"))
        XCTAssertEqual(unchanged.renames, 1)
    }
}
