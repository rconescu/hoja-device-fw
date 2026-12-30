import XCTest
@testable import HojaConfigCore

final class USBStreamTimingTests: XCTestCase {
    func testPercentilesGapsAndModeSwitch() throws {
        var timing = HojaUSBStreamTiming()
        XCTAssertNil(timing.summary())
        timing.note(arrivalUptime: 10, mode: 0)
        timing.note(arrivalUptime: 10.001, mode: 0)  // 1 ms
        timing.note(arrivalUptime: 10.003, mode: 0)  // 2 ms
        timing.note(arrivalUptime: 10.103, mode: 1)  // mode switch ignored
        timing.note(arrivalUptime: 10.107, mode: 1)  // 4 ms
        timing.note(arrivalUptime: 10.157, mode: 1)  // 50 ms
        let summary = try XCTUnwrap(timing.summary())
        XCTAssertEqual(summary.samples, 4)
        XCTAssertEqual(summary.minimumMs, 1, accuracy: 0.001)
        XCTAssertEqual(summary.medianMs, 2, accuracy: 0.001)
        XCTAssertEqual(summary.p95Ms, 50, accuracy: 0.001)
        XCTAssertEqual(summary.p99Ms, 50, accuracy: 0.001)
        XCTAssertEqual(summary.worstMs, 50, accuracy: 0.001)
        XCTAssertEqual(summary.gapsOver20Ms, 1)
    }

    func testInvalidClockAndBoundedRecentWindow() throws {
        var timing = HojaUSBStreamTiming()
        timing.note(arrivalUptime: .nan, mode: 0)
        XCTAssertNil(timing.summary())
        timing.note(arrivalUptime: 1, mode: 0)
        timing.note(arrivalUptime: 0.5, mode: 0)
        timing.note(arrivalUptime: 0.501, mode: 0)
        XCTAssertEqual(try XCTUnwrap(timing.summary()).samples, 1)
        for index in 1...2_100 {
            timing.note(arrivalUptime: 1 + Double(index) * 0.002, mode: 1)
        }
        let summary = try XCTUnwrap(timing.summary())
        XCTAssertEqual(summary.samples, 2_048)
        XCTAssertEqual(summary.gapsOver20Ms, 0)
        XCTAssertEqual(summary.medianMs, 2, accuracy: 0.001)
    }
}
