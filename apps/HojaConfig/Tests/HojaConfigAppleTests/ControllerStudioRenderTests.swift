#if os(macOS)
import AppKit
import HojaConfigCore
import SwiftUI
import XCTest
@testable import HojaConfigApple

@MainActor
final class ControllerStudioRenderTests: XCTestCase {
    func testControllerArtworkRendersOffscreenWithoutWindowServer() throws {
        for angle in StudioView.allCases {
            let studio = GCUControllerStudio(
                selected: .constant(.a),
                ledColors: .constant(GCULEDGroup.allCases.map(\.defaultHex)),
                brightness: .constant(2048), speedMs: .constant(650),
                loadedFromController: false, navigate: { _ in }, snapshotView: angle)
                .background(Color(red: 0.08, green: 0.10, blue: 0.13))
            let renderer = ImageRenderer(content: studio)
            renderer.proposedSize = ProposedViewSize(width: 640, height: 420)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.nsImage)
            let tiff = try XCTUnwrap(image.tiffRepresentation)
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: tiff))
            let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            XCTAssertGreaterThan(png.count, 20_000)
            if let directory = ProcessInfo.processInfo.environment["GCU_STUDIO_SCREENSHOT_DIR"] {
                try FileManager.default.createDirectory(atPath: directory,
                                                        withIntermediateDirectories: true)
                try png.write(to: URL(fileURLWithPath: directory)
                    .appendingPathComponent("controller-\(angle.rawValue).png"))
            }
        }
        let appearance = GCUControllerStudio(
            selected: .constant(nil),
            ledColors: .constant(GCULEDGroup.allCases.map(\.defaultHex)),
            brightness: .constant(0), speedMs: .constant(650),
            loadedFromController: false, navigate: { _ in }, snapshotView: .front)
            .background(Color.white)
        let appearanceRenderer = ImageRenderer(content: appearance)
        appearanceRenderer.proposedSize = ProposedViewSize(width: 640, height: 420)
        appearanceRenderer.scale = 2
        let image = try XCTUnwrap(appearanceRenderer.nsImage)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation)))
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        XCTAssertGreaterThan(png.count, 20_000)
        if let directory = ProcessInfo.processInfo.environment["GCU_STUDIO_SCREENSHOT_DIR"] {
            try png.write(to: URL(fileURLWithPath: directory)
                .appendingPathComponent("controller-front-appearance.png"))
        }
    }
}
#endif
