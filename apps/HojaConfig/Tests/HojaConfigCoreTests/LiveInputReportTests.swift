import Foundation
import XCTest
@testable import HojaConfigCore

final class LiveInputReportTests: XCTestCase {
    private func base(_ mode: HojaLiveInputReport.Mode) -> Data {
        var bytes = Data(repeating: 0, count: 64)
        bytes[0] = mode.rawValue
        bytes[1] = 1
        bytes[2] = 73
        bytes[3] = 0xFE // signed little-endian acceleration x = -2
        bytes[4] = 0xFF
        return bytes
    }

    func testRawReportFollowsProductionLayout() throws {
        var bytes = base(.raw)
        bytes[17] = 0x80 // south pressed
        bytes[17 + 11] = 0xBF // L analog travel with digital stage
        bytes[17 + 20] = 0x80 // HOME pressed
        bytes[15] = 0x88 // focused analog value 2048 with pressed flag
        let report = try HojaLiveInputReport(bytes)
        XCTAssertEqual(report.batteryPercent, 73)
        XCTAssertTrue(report.charging)
        XCTAssertEqual(report.acceleration[0], -2)
        XCTAssertEqual(report.pressedInputs, ["South", "L travel", "HOME"])
        XCTAssertEqual(report.activeCodes, [0, 11, 20])
        XCTAssertEqual(report.triggerTravel, [63, 0])
        XCTAssertEqual(report.focusedValue, 2048)
        XCTAssertEqual(report.focusedPressed, true)
        XCTAssertEqual(HojaLiveInputReport.Mode.raw.request, Data([5, 0, 255]))
    }

    func testStickReportAndValidation() throws {
        var bytes = base(.joysticks)
        for offset in [15, 17, 19, 21, 23, 25, 27, 29] {
            bytes[offset] = 0x08
            bytes[offset + 1] = 0x00
        }
        let report = try HojaLiveInputReport(bytes)
        XCTAssertEqual(report.sticksBeforeDeadzone, [2048, 2048, 2048, 2048])
        XCTAssertEqual(report.sticksAfterDeadzone, [2048, 2048, 2048, 2048])
        XCTAssertNil(report.focusedValue)
        XCTAssertNil(report.focusedPressed)
        XCTAssertTrue(report.activeCodes.isEmpty)
        XCTAssertEqual(HojaLiveInputReport.Mode.joysticks.request, Data([5, 0, 254]))
        bytes[15] = 0x10
        XCTAssertThrowsError(try HojaLiveInputReport(bytes))
        XCTAssertThrowsError(try HojaLiveInputReport(Data(bytes.dropLast())))
        bytes = base(.raw)
        bytes[2] = 101
        XCTAssertThrowsError(try HojaLiveInputReport(bytes))
    }

    func testTriggerTravelIsIndependentOfDigitalClickAndLighting() throws {
        var bytes = base(.raw)
        bytes[17 + 11] = 64 // half travel, no mechanical click
        bytes[17 + 12] = 0x80 // R mechanical click
        bytes[17 + 13] = 127 // full R travel
        let report = try HojaLiveInputReport(bytes)
        XCTAssertEqual(GCUVisualControl.leftTrigger.triggerTravelFraction(in: report),
                       64.0 / 127.0)
        XCTAssertEqual(GCUVisualControl.rightTrigger.triggerTravelFraction(in: report), 1)
        XCTAssertFalse(GCUVisualControl.leftTrigger.isPressed(in: report))
        XCTAssertTrue(GCUVisualControl.rightTrigger.isPressed(in: report))
        XCTAssertNil(GCUVisualControl.a.triggerTravelFraction(in: report))
        XCTAssertNil(GCUVisualControl.leftTrigger.triggerTravelFraction(in: nil))
    }
}
