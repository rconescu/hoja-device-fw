import Foundation
import XCTest
@testable import HojaConfigCore

private final class RuntimeTransport: HojaUSBReadTransport {
    var sent: [Data] = []
    var replies = [Data([255]), Data([4, 0, 8, 1, 4, 0, 0, 1, 232, 3])]

    func sendReadRequest(_ request: Data) throws { sent.append(request) }
    func receivePacket(timeoutMs: Int) throws -> Data? {
        replies.isEmpty ? nil : replies.removeFirst()
    }
}

final class GamepadRuntimeStatusTests: XCTestCase {
    func testManufacturerReplyAndInterleavedInput() throws {
        let transport = RuntimeTransport()
        let value = try HojaUSBGamepadRuntimeWorkflow.read(from: transport)
        XCTAssertEqual(transport.sent, [Data([4, 0, 8, 0xFF])])
        XCTAssertEqual(value.transportName, "Bluetooth")
        XCTAssertEqual(value.modeName, "Switch")
        XCTAssertFalse(value.inputsHeld)
        XCTAssertTrue(value.tournamentLock)
        XCTAssertEqual(value.reportsPerSecond, 1000)
    }

    func testPaddedReplyAndMalformedStatusFailClosed() throws {
        let valid = Data([4, 0, 8, 1, 3, 1, 0, 0, 10, 0]) +
                    Data(repeating: 0, count: 54)
        XCTAssertEqual(try HojaGamepadRuntimeStatus(valid).modeName, "XInput")
        for packet in [Data([4, 0, 8, 0, 3, 1, 0, 0, 10, 0]),
                       Data([4, 0, 8, 1, 3, 1, 2, 0, 10, 0]),
                       Data(valid.dropLast()),
                       valid.dropLast() + Data([1])] {
            XCTAssertThrowsError(try HojaGamepadRuntimeStatus(packet))
        }
    }
}
