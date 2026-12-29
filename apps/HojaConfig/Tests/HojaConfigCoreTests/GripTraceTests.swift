import Foundation
import XCTest
@testable import HojaConfigCore

private final class SimulatedTraceUSB: HojaUSBReadTransport {
    let repliesByRequest: [Data]
    var requests = 0
    private var pending: Data?

    init(repliesByRequest: [Data]) { self.repliesByRequest = repliesByRequest }

    func sendReadRequest(_ request: Data) throws {
        guard request == Data([0xB8, UInt8(requests % 3)]),
              requests < repliesByRequest.count else { throw HojaProtocolError.invalidState }
        pending = repliesByRequest[requests]
        requests += 1
    }

    func receivePacket(timeoutMs: Int) throws -> Data? {
        defer { pending = nil }
        return pending
    }
}

final class GripTraceTests: XCTestCase {
    private func pages(sequence: UInt32 = 16) -> [Data] {
        (0..<3).map { page in
            var packet = Data(repeating: 0, count: 64)
            packet[0] = 0xB8
            packet[1] = 1
            packet[2] = UInt8(page)
            let count = max(0, min(7, 16 - page * 7))
            packet[3] = UInt8(count)
            for offset in 0..<4 {
                packet[4 + offset] = UInt8(truncatingIfNeeded: sequence >> (offset * 8))
            }
            for index in 0..<count {
                let at = 8 + index * 8
                let eventIndex = page * 7 + index
                packet[at] = UInt8(eventIndex)
                packet[at + 4] = eventIndex == 15 ? 10 : 1
                packet[at + 5] = eventIndex == 15 ? 15 : 0
            }
            return packet
        }
    }

    func testParsesProductionPageLayoutAndWakeLabel() throws {
        let trace = try HojaGripTrace.decode(pages())
        XCTAssertEqual(trace.events.count, 16)
        XCTAssertEqual(trace.events.first?.label, "Boot")
        XCTAssertEqual(trace.events.last?.label, "Advertising enabled")
        XCTAssertEqual(trace.nextSequence, 16)
        let export = try trace.redactedJSON()
        XCTAssertTrue(String(decoding: export, as: UTF8.self).contains("Advertising enabled"))
        XCTAssertFalse(String(decoding: export, as: UTF8.self).contains("pairing_key"))
    }

    func testRejectsTornRingUnknownEventAndNonzeroTail() throws {
        var torn = pages()
        torn[1][4] = 17
        XCTAssertThrowsError(try HojaGripTrace.decode(torn))
        var unknown = pages()
        unknown[0][12] = 99
        XCTAssertThrowsError(try HojaGripTrace.decode(unknown))
        var tail = pages()
        tail[2][24] = 1
        XCTAssertThrowsError(try HojaGripTrace.decode(tail))
        XCTAssertThrowsError(try HojaGripTrace.request(page: 3))
    }

    func testRetriesOneTornReadThenAcceptsCoherentSnapshot() throws {
        var torn = pages()
        torn[1][4] = 17
        let usb = SimulatedTraceUSB(repliesByRequest: torn + pages())
        let trace = try HojaGripTraceWorkflow.capture(from: usb)
        XCTAssertEqual(trace.events.count, 16)
        XCTAssertEqual(usb.requests, 6)
    }
}
