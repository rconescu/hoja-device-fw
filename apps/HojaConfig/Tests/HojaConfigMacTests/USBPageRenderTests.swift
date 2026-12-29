#if os(macOS)
import AppKit
import SwiftUI
import XCTest
@testable import HojaConfigMac

@MainActor
final class USBPageRenderTests: XCTestCase {
    func testDisconnectedUSBAndFirmwarePagesRenderOffscreen() throws {
        try render(HojaUSBReadView(), name: "usb")
        try render(HojaInstallerPlanView(), name: "firmware")
    }

    private func render<V: View>(_ content: V, name: String) throws {
        let view = content.frame(width: 940, height: 660)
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
                .appendingPathComponent("mac-\(name)-disconnected.png"))
        }
    }
}
#endif
