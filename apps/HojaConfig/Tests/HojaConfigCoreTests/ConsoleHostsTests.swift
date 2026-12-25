import Foundation
import XCTest
@testable import HojaConfigCore

final class ConsoleHostsTests: XCTestCase {
    func testHeaderAndHostMetadata() throws {
        XCTAssertEqual(HojaConsoleHosts.request(), Data([0xB1, 1, 0xFF]))
        let header = Data([0xB1, 1, 0, 1, 0xFF, 0xFF] + Array(repeating: 0, count: 11))
        let info = try HojaConsoleHostInfo.decode(header, requestedIndex: 0xFF)
        XCTAssertEqual(info.count, 1)
        XCTAssertNil(info.address)
        let absent = Data([0xB1, 1, 1, 0, 0, 0xFF] + Array(repeating: 0, count: 11))
        XCTAssertFalse(try HojaConsoleHostInfo.decode(absent, requestedIndex: 0xFF).available)

        let host = Data([0xB1, 1, 0, 1, 0xFF, 0,
                         1, 2, 3, 4, 5, 6, 2, 2, 1, 0, 1])
        let entry = try HojaConsoleHostInfo.decode(host, requestedIndex: 0)
        XCTAssertEqual(entry.address, Data([1, 2, 3, 4, 5, 6]))
        XCTAssertEqual(entry.consoleType, 2)
        XCTAssertEqual(entry.wake, 2)
        XCTAssertEqual(entry.profile, 1)
    }

    func testInvalidAndFutureRepliesFailClosed() throws {
        let valid = Data([0xB1, 1, 0, 1, 0xFF, 0,
                          1, 2, 3, 4, 5, 6, 2, 2, 1, 0, 1])
        XCTAssertThrowsError(try HojaConsoleHostInfo.decode(valid.dropLast(), requestedIndex: 0))
        XCTAssertThrowsError(try HojaConsoleHostInfo.decode(valid, requestedIndex: 1))
        for (offset, value) in [(1, UInt8(2)), (2, 1), (12, 3), (13, 1), (14, 4), (16, 0)] {
            var bad = valid
            bad[offset] = value
            XCTAssertThrowsError(try HojaConsoleHostInfo.decode(bad, requestedIndex: 0))
        }
        var leaked = Data([0xB1, 1, 0, 1, 0xFF, 0xFF] + Array(repeating: 0, count: 11))
        leaked[6] = 99
        XCTAssertThrowsError(try HojaConsoleHostInfo.decode(leaked, requestedIndex: 0xFF))
    }

    func testCaptureStatusHasNoPairingSecrets() throws {
        XCTAssertEqual(HojaConsoleHosts.request(index: HojaConsoleHosts.captureStatus),
                       Data([0xB1, 1, 0xFE]))
        var packet = Data([0xB1, 1, 0, 0, 0, 0xFE, 3] + Array(repeating: 0, count: 10))
        XCTAssertEqual(try HojaHostCaptureStatus.decode(packet), .failed)
        packet[7] = 9
        XCTAssertThrowsError(try HojaHostCaptureStatus.decode(packet))
        packet[7] = 0
        packet[6] = 6
        XCTAssertThrowsError(try HojaHostCaptureStatus.decode(packet))
    }
}
