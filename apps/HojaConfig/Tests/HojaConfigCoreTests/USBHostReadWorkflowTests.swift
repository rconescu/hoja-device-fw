import Foundation
import XCTest
@testable import HojaConfigCore

private final class SimulatedHostUSB: HojaUSBReadTransport {
    var requests: [Data] = []
    var replies: [Data] = []
    var changedSecondPass = false
    var corruptPadding = false
    var reject = false

    func sendReadRequest(_ request: Data) throws {
        requests.append(request)
        guard !reject, request.count == 3, request[0] == 0xB1,
              request[1] == 1 else { throw HojaProtocolError.invalidState }
        let index = request[2]
        let packet: Data
        if index == 0xFF {
            packet = Data([0xB1, 1, 0, 2, 0, 0xFF]) +
                     Data(repeating: 0, count: 11)
        } else {
            guard index < 2 else { throw HojaProtocolError.invalidState }
            var address = Data([1, 2, 3, 4, 5, index + 6])
            if changedSecondPass && requests.count > 3 && index == 0 {
                address[0] ^= 1
            }
            packet = Data([0xB1, 1, 0, 2, 0, index]) + address +
                     Data([2, 2, 1, index, 2])
        }
        var padded = packet + Data(repeating: 0, count: 64 - packet.count)
        if corruptPadding { padded[63] = 1 }
        replies.append(padded)
    }

    func receivePacket(timeoutMs: Int) throws -> Data? {
        replies.isEmpty ? nil : replies.removeFirst()
    }
}

final class USBHostReadWorkflowTests: XCTestCase {
    func testTwoPassUSBHostRead() throws {
        let usb = SimulatedHostUSB()
        let hosts = try HojaUSBHostReadWorkflow.capture(from: usb)
        XCTAssertEqual(hosts.count, 2)
        XCTAssertEqual(hosts[0].consoleType, 2)
        XCTAssertEqual(hosts[1].priority, 1)
        XCTAssertEqual(usb.requests.count, 6)
        XCTAssertTrue(usb.requests.allSatisfy { $0.count == 3 && $0[0] == 0xB1 })
    }

    func testChangedHostsCorruptPaddingAndUnsupportedFirmwareFailClosed() {
        let changed = SimulatedHostUSB()
        changed.changedSecondPass = true
        XCTAssertThrowsError(try HojaUSBHostReadWorkflow.capture(from: changed))
        let padded = SimulatedHostUSB()
        padded.corruptPadding = true
        XCTAssertThrowsError(try HojaUSBHostReadWorkflow.capture(from: padded))
        let unsupported = SimulatedHostUSB()
        unsupported.reject = true
        XCTAssertThrowsError(try HojaUSBHostReadWorkflow.capture(from: unsupported))
    }
}
