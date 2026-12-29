#if os(macOS)
import AppKit
import SwiftUI
import XCTest
@testable import HojaConfigApple

@MainActor
final class FaceSequenceEditorRenderTests: XCTestCase {
    private func render(_ mask: Int, _ duration: Int) throws -> Data {
        let view = VStack(alignment: .leading) {
            HojaFaceStepEditor(number: 1, faceMask: .constant(mask),
                               durationMs: .constant(duration), canRemove: true,
                               canMoveUp: false, canMoveDown: true,
                               onRemove: {}, onMoveUp: {}, onMoveDown: {})
            HojaFaceSequenceTimeline(steps: [(mask: mask, durationMs: duration),
                                             (mask: 0, durationMs: 100)])
        }
        .padding()
        .frame(width: 460, height: 170)
        .background(Color.white)
        .environment(\.colorScheme, .light)
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 460, height: 170)
        host.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
    }

    func testFaceSelectionAndDurationChangeVisualEditor() throws {
        let active = try render(0b0101, 300)
        let pause = try render(0, 100)
        XCTAssertGreaterThan(active.count, 3_000)
        XCTAssertNotEqual(active, pause)
        if let directory = ProcessInfo.processInfo.environment["GCU_APP_SCREENSHOT_DIR"] {
            try FileManager.default.createDirectory(atPath: directory,
                                                    withIntermediateDirectories: true)
            try active.write(to: URL(fileURLWithPath: directory)
                .appendingPathComponent("mac-face-sequence-editor-simulated.png"))
        }
    }
}
#endif
