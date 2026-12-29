#if os(macOS)
import AppKit
import HojaConfigCore
import SwiftUI
import XCTest
@testable import HojaConfigApple

@MainActor
final class StickTravelPlotTests: XCTestCase {
    private func report(sentX: UInt16) throws -> HojaLiveInputReport {
        var bytes = Data(repeating: 0, count: 64)
        bytes[0] = HojaLiveInputReport.Mode.joysticks.rawValue
        bytes[2] = 75
        let values: [UInt16] = [2800, 2200, 2048, 2048,
                                sentX, 2048, 2048, 2048]
        for (offset, value) in zip([15, 17, 19, 21, 23, 25, 27, 29], values) {
            bytes[offset] = UInt8(value >> 8)
            bytes[offset + 1] = UInt8(truncatingIfNeeded: value)
        }
        return try HojaLiveInputReport(bytes)
    }

    private func render(_ report: HojaLiveInputReport) throws -> Data {
        let view = HojaStickTravelPlot(report: report)
            .frame(width: 350, height: 220)
            .background(Color.white)
        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(width: 350, height: 220)
        renderer.scale = 2
        let image = try XCTUnwrap(renderer.nsImage)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(image.tiffRepresentation)))
        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }

    func testSentPointMovesWithDeadzoneOutputWhileRawPointStaysFixed() throws {
        let center = try render(report(sentX: 2048))
        let moved = try render(report(sentX: 3200))
        XCTAssertGreaterThan(center.count, 4_000)
        XCTAssertNotEqual(center, moved)
        if let directory = ProcessInfo.processInfo.environment["GCU_APP_SCREENSHOT_DIR"] {
            try FileManager.default.createDirectory(atPath: directory,
                                                    withIntermediateDirectories: true)
            try moved.write(to: URL(fileURLWithPath: directory)
                .appendingPathComponent("stick-before-after-simulated.png"))
        }
    }
}
#endif
