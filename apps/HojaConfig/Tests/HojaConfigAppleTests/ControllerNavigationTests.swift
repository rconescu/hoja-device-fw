#if os(macOS)
import AppKit
import HojaConfigCore
import SwiftUI
import XCTest
@testable import HojaConfigApple

@MainActor
final class ControllerNavigationTests: XCTestCase {
    func testVerifiedUSBSelectionOpensNativeMappingAndCalibration() {
        XCTAssertEqual(HojaConfigPage.controls.forSelectedControllerControl(
            hasUSBSettings: true), .usb)
        XCTAssertEqual(HojaConfigPage.sticks.forSelectedControllerControl(
            hasUSBSettings: true), .usb)
        XCTAssertEqual(HojaConfigPage.controls.forSelectedControllerControl(
            hasUSBSettings: false), .controls)
        XCTAssertEqual(HojaConfigPage.lighting.forSelectedControllerControl(
            hasUSBSettings: true), .lighting)
    }

    func testAnalogSelectionExposesMappingOnlyWithUSBSettings() throws {
        func render(hasUSBSettings: Bool) throws -> Data {
            let view = GCUControllerStudio(
                selected: .constant(.leftTrigger),
                ledColors: .constant(GCULEDGroup.allCases.map(\.defaultHex)),
                brightness: .constant(2048), speedMs: .constant(650),
                loadedFromController: hasUSBSettings, navigate: { _ in },
                compactHeader: true, usbSettingsAvailable: hasUSBSettings)
                .frame(width: 1180, height: 350)
            let host = NSHostingView(rootView: view)
            host.frame = NSRect(x: 0, y: 0, width: 1180, height: 350)
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        }
        XCTAssertNotEqual(try render(hasUSBSettings: true),
                          try render(hasUSBSettings: false))
    }
}
#endif
