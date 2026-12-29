import Foundation
import XCTest
@testable import HojaConfigCore

final class DiagnosticReportTests: XCTestCase {
    func testExportContainsTelemetryButNoIdentityOrPrivateConfiguration() throws {
        var device = Data(repeating: 0xA5, count: 802)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        device[708] = 0x07
        var input = Data(repeating: 0, count: 64)
        input[0] = 255
        input[2] = 73
        input[17 + 20] = 0x80 // HOME pressed: must not appear in export
        let report = try HojaDiagnosticReport(
            captured: Date(timeIntervalSince1970: 0),
            firmware: .init(rp2040: 1798534803, esp32: 0xB005),
            hardware: HojaDeviceCapabilities(device: device),
            analog: HojaAnalogHardwareCapabilities(staticBlock: Data([0x4f])),
            input: HojaLiveInputReport(input), link: nil, reportsPerSecond: 62.5)
        let data = try report.encode()
        let json = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(json.contains("1798534803"))
        XCTAssertTrue(json.contains("\"batteryPercent\" : 73"))
        XCTAssertTrue(json.contains("\"configurationReportsPerSecond\" : 62.5"))
        for forbidden in ["HOME", "pressedInputs", "MAC", "token", "pairing", "calibration", "device[708]"] {
            XCTAssertFalse(json.contains(forbidden))
        }
        XCTAssertThrowsError(try HojaDiagnosticReport(
            captured: Date(), firmware: .init(rp2040: 1, esp32: 1),
            hardware: HojaDeviceCapabilities(device: device), analog: nil,
            input: nil, link: nil, reportsPerSecond: .infinity))
    }
}
