#if os(macOS)
import AppKit
import HojaConfigApple
import SwiftUI
import XCTest
@testable import HojaConfigMac

@MainActor
final class WorkspaceLayoutRenderTests: XCTestCase {
    func testControllerCentricPagesRenderInLightAppearance() throws {
        for page in HojaConfigPage.allCases {
            try render(page: page, width: 1180, height: 760, scheme: .light,
                       name: "workspace-\(page.rawValue)-light")
        }
        try render(page: .overview, width: 1000, height: 680, scheme: .light,
                   name: "workspace-overview-small-light")
        try render(page: .overview, width: 1440, height: 900, scheme: .light,
                   name: "workspace-overview-large-light")
    }

    func testDarkAppearanceRetainsThreeRegions() throws {
        for page in [HojaConfigPage.overview, .lighting, .firmware] {
            try render(page: page, width: 1180, height: 760, scheme: .dark,
                       name: "workspace-\(page.rawValue)-dark")
        }
    }

    private func render(page: HojaConfigPage, width: CGFloat, height: CGFloat,
                        scheme: ColorScheme, name: String) throws {
        let view = HojaMacWorkspace(initialPage: page)
            .frame(width: width, height: height)
            .environment(\.colorScheme, scheme)
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: width, height: height)
        host.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        XCTAssertGreaterThan(data.count, 12_000, "\(name) rendered empty")
        if let directory = ProcessInfo.processInfo.environment["GCU_APP_SCREENSHOT_DIR"] {
            try FileManager.default.createDirectory(atPath: directory,
                                                    withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: directory)
                .appendingPathComponent("\(name).png"))
        }
    }
}
#endif
