#if os(macOS)
import AppKit
import SwiftUI
import XCTest
@testable import HojaConfigApple
import HojaConfigCore

@MainActor
final class ConfigurationPagesRenderTests: XCTestCase {
    func testNewConfigurationPagesRenderDisconnected() throws {
        for page in [HojaConfigPage.hardware, .sticks, .diagnostics] {
            let view = HojaConfigView(page: page, showGuidance: true)
                .frame(width: 940, height: 660)
                .background(Color(nsColor: .windowBackgroundColor))
            let host = NSHostingView(rootView: view)
            host.frame = NSRect(x: 0, y: 0, width: 940, height: 660)
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            XCTAssertGreaterThan(png.count, 10_000)
            if let directory = ProcessInfo.processInfo.environment["GCU_APP_SCREENSHOT_DIR"] {
                try FileManager.default.createDirectory(atPath: directory,
                                                        withIntermediateDirectories: true)
                try png.write(to: URL(fileURLWithPath: directory)
                    .appendingPathComponent("mac-\(page.rawValue)-disconnected.png"))
            }
        }
    }

    func testUSBOnlyDiagnosticsRenderWithExportAvailable() throws {
        var device = Data(repeating: 0, count: 802)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        let view = HojaConfigView(
            page: .diagnostics, showGuidance: true,
            usbFirmware: .init(rp2040: 1798534805, esp32: 0xB005),
            usbHardware: try HojaDeviceCapabilities(device: device),
            usbAnalog: try HojaAnalogHardwareCapabilities(staticBlock: Data([0])))
            .frame(width: 940, height: 660)
        let hardware = try HojaDeviceCapabilities(device: device)
        let firmware = HojaFirmwarePair(rp2040: 1798534805, esp32: 0xB005)
        XCTAssertTrue(HojaConfigView.diagnosticExportAvailable(
            bleReady: false, bleFirmware: nil, bleHardware: nil,
            usbFirmware: firmware, usbHardware: hardware))
        XCTAssertTrue(HojaConfigView.diagnosticExportAvailable(
            bleReady: true, bleFirmware: firmware, bleHardware: nil,
            usbFirmware: firmware, usbHardware: hardware))
        XCTAssertFalse(HojaConfigView.diagnosticExportAvailable(
            bleReady: false, bleFirmware: nil, bleHardware: nil,
            usbFirmware: firmware, usbHardware: nil))
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 940, height: 660)
        host.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        XCTAssertGreaterThan(png.count, 10_000)
        if let directory = ProcessInfo.processInfo.environment["GCU_APP_SCREENSHOT_DIR"] {
            try FileManager.default.createDirectory(atPath: directory,
                                                    withIntermediateDirectories: true)
            try png.write(to: URL(fileURLWithPath: directory)
                .appendingPathComponent("mac-diagnostics-usb-only.png"))
        }
    }
}
#endif
