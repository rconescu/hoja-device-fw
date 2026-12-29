#if os(macOS)
import AppKit
import HojaConfigCore
import SwiftUI
import XCTest
@testable import HojaConfigApple

@MainActor
final class ControllerStudioRenderTests: XCTestCase {
    func testRequestedLEDFrameChangesRenderedLightWithoutChangingDraft() throws {
        var bytes = [UInt8](repeating: 0, count: HojaLEDFrame.payloadLength)
        bytes[0...3] = [0xB9, 1, 1, 12]
        bytes[6 + 7 * 3] = 255 // A button's physical LED, red
        let liveFrame = try XCTUnwrap(HojaLEDFrame(Data(bytes)))
        let draft = GCULEDGroup.allCases.map(\.defaultHex)
        func render(_ frame: HojaLEDFrame?) throws -> Data {
            let studio = GCUControllerStudio(
                selected: .constant(nil), ledColors: .constant(draft),
                brightness: .constant(4096), speedMs: .constant(650),
                loadedFromController: false, navigate: { _ in },
                snapshotView: .front, liveLEDFrame: frame)
                .background(Color.white)
            let renderer = ImageRenderer(content: studio)
            renderer.proposedSize = ProposedViewSize(width: 640, height: 420)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.nsImage)
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation)))
            return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        }
        let preview = try render(nil)
        let deviceFrame = try render(liveFrame)
        XCTAssertNotEqual(preview, deviceFrame)
        XCTAssertEqual(draft, GCULEDGroup.allCases.map(\.defaultHex))
        if let directory = ProcessInfo.processInfo.environment["GCU_STUDIO_SCREENSHOT_DIR"] {
            try FileManager.default.createDirectory(atPath: directory,
                                                    withIntermediateDirectories: true)
            try deviceFrame.write(to: URL(fileURLWithPath: directory)
                .appendingPathComponent("controller-emeraldBlue-requested-led-frame.png"))
        }
    }

    func testLiveInputOverlayRendersSeparatelyFromLighting() throws {
        var rawBytes = [UInt8](repeating: 0, count: 64)
        rawBytes[0] = HojaLiveInputReport.Mode.raw.rawValue
        rawBytes[2] = 78
        rawBytes[17] = 0x80 // physical A / South
        rawBytes[17 + 4] = 0x80 // D-pad Up
        rawBytes[17 + 11] = 90 // L travel
        let raw = try HojaLiveInputReport(Data(rawBytes))
        var stickBytes = [UInt8](repeating: 0, count: 64)
        stickBytes[0] = HojaLiveInputReport.Mode.joysticks.rawValue
        stickBytes[2] = 78
        for (offset, value) in zip([23, 25, 27, 29], [3500, 900, 2100, 2048]) {
            stickBytes[offset] = UInt8(value >> 8)
            stickBytes[offset + 1] = UInt8(value & 0xff)
        }
        let sticks = try HojaLiveInputReport(Data(stickBytes))
        let view = GCUControllerStudio(
            selected: .constant(nil),
            ledColors: .constant(GCULEDGroup.allCases.map(\.defaultHex)),
            brightness: .constant(2048), speedMs: .constant(650),
            loadedFromController: false, navigate: { _ in },
            compactHeader: true, liveRaw: raw, liveSticks: sticks)
            .frame(width: 1180, height: 350)
            .environment(\.colorScheme, .light)
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 1180, height: 350)
        host.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        XCTAssertGreaterThan(png.count, 20_000)
        var releasedBytes = rawBytes
        releasedBytes[17 + 11] = 0
        let released = try HojaLiveInputReport(Data(releasedBytes))
        let releasedView = GCUControllerStudio(
            selected: .constant(nil),
            ledColors: .constant(GCULEDGroup.allCases.map(\.defaultHex)),
            brightness: .constant(2048), speedMs: .constant(650),
            loadedFromController: false, navigate: { _ in },
            compactHeader: true, liveRaw: released, liveSticks: sticks)
            .frame(width: 1180, height: 350)
            .environment(\.colorScheme, .light)
        let releasedHost = NSHostingView(rootView: releasedView)
        releasedHost.frame = host.frame
        releasedHost.layoutSubtreeIfNeeded()
        let releasedBitmap = try XCTUnwrap(releasedHost.bitmapImageRepForCachingDisplay(in: releasedHost.bounds))
        releasedHost.cacheDisplay(in: releasedHost.bounds, to: releasedBitmap)
        let releasedPNG = try XCTUnwrap(releasedBitmap.representation(using: .png, properties: [:]))
        XCTAssertNotEqual(png, releasedPNG, "Analog trigger travel must change the controller image")
        if let directory = ProcessInfo.processInfo.environment["GCU_APP_SCREENSHOT_DIR"] {
            try FileManager.default.createDirectory(atPath: directory,
                                                    withIntermediateDirectories: true)
            try png.write(to: URL(fileURLWithPath: directory)
                .appendingPathComponent("workspace-live-input-simulated.png"))
        }
    }

    func testPhotographicHousingAndLightingVariantsRenderOffscreen() throws {
        let defaults = UserDefaults.standard
        let key = "gcu.appearance.housing"
        let previous = defaults.object(forKey: key)
        defer {
            if let previous { defaults.set(previous, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
        var unique = Set<Data>()
        for housing in GCUHousing.allCases where housing.isOfficial {
            defaults.set(housing.rawValue, forKey: key)
            let studio = GCUControllerStudio(
                selected: .constant(nil),
                ledColors: .constant(GCULEDGroup.allCases.map(\.defaultHex)),
                brightness: .constant(4096), speedMs: .constant(650),
                loadedFromController: false, navigate: { _ in }, snapshotView: .front)
                .background(Color.white)
            let renderer = ImageRenderer(content: studio)
            renderer.proposedSize = ProposedViewSize(width: 640, height: 420)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.nsImage)
            let tiff = try XCTUnwrap(image.tiffRepresentation)
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: tiff))
            let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            XCTAssertGreaterThan(png.count, 100_000)
            unique.insert(png)
            if let directory = ProcessInfo.processInfo.environment["GCU_STUDIO_SCREENSHOT_DIR"] {
                try FileManager.default.createDirectory(atPath: directory,
                                                        withIntermediateDirectories: true)
                try png.write(to: URL(fileURLWithPath: directory)
                    .appendingPathComponent("controller-\(housing.rawValue)-lit.png"))
            }
        }
        XCTAssertEqual(unique.count, 7, "Each official housing needs its own render")
        defaults.set(GCUHousing.emeraldBlue.rawValue, forKey: key)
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
                .appendingPathComponent("controller-emeraldBlue-unlit.png"))
        }
    }
}
#endif
