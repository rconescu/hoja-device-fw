#if os(macOS)
import AppKit
import HojaConfigCore
import SwiftUI
import XCTest
@testable import HojaConfigMac

@MainActor
final class V5MacroEditorRenderTests: XCTestCase {
    func testModeSpecificEditorRendersSavedAssignmentAndOutputs() throws {
        let legacy = (0..<4).map { _ in
            HojaFaceSequenceValue(triggerMask: 0, steps: [])
        }
        let record = try HojaV5MacroRecord(legacy: legacy,
            assignments: [.init(profile: 1, mode: .wiiNunchuk, triggerCode: 0,
                                steps: [.init(digitalMask: 1 << 1, durationMs: 100)])])
        let view = HojaV5MacroEditor(current: record,
            modes: [.switchPro, .wiiNunchuk], canSave: true, onSave: { _ in })
            .padding()
            .frame(width: 900, height: 850, alignment: .top)
            .background(Color.white)
            .environment(\.colorScheme, .light)
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 900, height: 850)
        host.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        XCTAssertGreaterThan(png.count, 8_000)
        if let directory = ProcessInfo.processInfo.environment["GCU_APP_SCREENSHOT_DIR"] {
            try FileManager.default.createDirectory(atPath: directory,
                                                    withIntermediateDirectories: true)
            try png.write(to: URL(fileURLWithPath: directory)
                .appendingPathComponent("leviathan-v5-macro-editor-simulated.png"))
        }
    }
}
#endif
