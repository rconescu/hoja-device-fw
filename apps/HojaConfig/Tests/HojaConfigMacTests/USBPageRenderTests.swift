#if os(macOS)
import AppKit
import SwiftUI
import XCTest
@testable import HojaConfigCore
@testable import HojaConfigMac

@MainActor
final class USBPageRenderTests: XCTestCase {
    func testDisconnectedUSBAndFirmwarePagesRenderOffscreen() throws {
        try render(HojaUSBReadView(), name: "usb-disconnected")
        try render(HojaInstallerPlanView(), name: "firmware-disconnected")
    }

    func testPopulatedUSBSettingsRenderFromSyntheticArchive() throws {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0, count: $0.byteCount))
        })
        blocks[.gamepad]![0] = 0x14
        blocks[.gamepad]![1] = 0
        blocks[.gamepad]![45] = 0
        blocks[.gamepad]![46] = 1
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([1, 2, 3, 4, 5, 6]))
        blocks[.hover]![146] = 1
        blocks[.analog]![0] = 0x13
        blocks[.analog]![692] = 88
        blocks[.analog]![693] = 2
        blocks[.analog]![694] = 88
        blocks[.analog]![695] = 2
        blocks[.analog]![696] = 51
        blocks[.analog]![697] = 51
        blocks[.rgb]![0] = 0x12
        blocks[.rgb]![2] = 44
        blocks[.rgb]![3] = 1
        blocks[.haptic] = Data([0x11, 128, 1, 0, 0, 0, 0, 0])
        let firmware = HojaFirmwarePair(rp2040: 1798534803, esp32: 0xB005)
        let archive = try HojaBoundConfigurationBackup(
            firmware: firmware, blocks: blocks).encode()
        var device = Data(repeating: 0, count: 802)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        device[708] = 0x04
        let snapshot = HojaUSBReadSnapshot(
            firmware: firmware,
            device: try HojaDeviceCapabilities(device: device),
            analog: try HojaAnalogHardwareCapabilities(staticBlock: Data([0])),
            privateBackup: archive)
        try render(Form {
            HojaUSBQuickSettings(snapshot: snapshot, canPrepare: true,
                                 onTarget: { _, _ in })
        }.formStyle(.grouped), name: "usb-settings-simulated")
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
                .appendingPathComponent("mac-\(name).png"))
        }
    }
}
#endif
