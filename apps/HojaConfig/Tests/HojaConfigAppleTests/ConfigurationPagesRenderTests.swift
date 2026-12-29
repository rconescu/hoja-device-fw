#if os(macOS)
import AppKit
import SwiftUI
import XCTest
@testable import HojaConfigApple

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
}
#endif
