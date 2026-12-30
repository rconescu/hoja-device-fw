#if os(macOS)
import AppKit
import SwiftUI
import XCTest
@testable import HojaConfigCore
@testable import HojaConfigMac

@MainActor
final class USBPageRenderTests: XCTestCase {
    func testNotchPlotPointerAnglesAndDeadCenter() {
        let size = CGSize(width: 200, height: 200)
        XCTAssertNil(NotchDirectionPreview.angle(at: CGPoint(x: 100, y: 100), in: size))
        XCTAssertEqual(NotchDirectionPreview.angle(at: CGPoint(x: 180, y: 100), in: size), 0)
        XCTAssertEqual(NotchDirectionPreview.angle(at: CGPoint(x: 100, y: 20), in: size), 90)
        XCTAssertEqual(NotchDirectionPreview.angle(at: CGPoint(x: 20, y: 100), in: size), 180)
        XCTAssertEqual(NotchDirectionPreview.angle(at: CGPoint(x: 100, y: 180), in: size), 270)
    }
    func testFittedNotchEditorRendersFromValidatedMap() throws {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([1, 2, 3, 4, 5, 6]))
        var analog = blocks[.analog]!
        analog[0] = 0x13
        analog[1] = 1
        func put(_ value: Float, at offset: Int) {
            withUnsafeBytes(of: value.bitPattern.littleEndian) {
                analog.replaceSubrange(offset..<offset + 4, with: $0)
            }
        }
        for base in [10, 346] {
            for slot in 0..<8 {
                let offset = base + slot * 21
                put(Float(slot * 45), at: offset)
                put(Float(slot * 45), at: offset + 4)
                put(2.5, at: offset + 8)
                put(2000, at: offset + 12)
                put(2048, at: offset + 16)
                analog[offset + 20] = 1
            }
        }
        blocks[.analog] = analog
        let firmware = HojaFirmwarePair(rp2040: 1798534803, esp32: 0xB005)
        let archive = try HojaBoundConfigurationBackup(
            firmware: firmware, blocks: blocks).encode()
        var device = Data(repeating: 0, count: 802)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        let snapshot = HojaUSBReadSnapshot(
            firmware: firmware,
            device: try HojaDeviceCapabilities(device: device),
            analog: try HojaAnalogHardwareCapabilities(staticBlock: Data([0])),
            privateBackup: archive)
        let left = try render(Form {
            HojaUSBNotchSettingsView(snapshot: snapshot, canPrepare: false,
                                     onTarget: { _, _ in })
        }.formStyle(.grouped), name: "usb-left-notch-simulated")
        let right = try render(Form {
            HojaUSBNotchSettingsView(snapshot: snapshot, preferRightStick: true,
                                     canPrepare: false, onTarget: { _, _ in })
        }.formStyle(.grouped), name: "usb-c-stick-notch-simulated")
        XCTAssertGreaterThan(left.count, 12_000)
        XCTAssertGreaterThan(right.count, 12_000)
        let whole = try render(Form {
            HojaUSBNotchSettingsView(snapshot: snapshot, initialWholeMap: true,
                                     canPrepare: true, onTarget: { _, _ in })
        }.formStyle(.grouped), name: "usb-whole-notch-map-simulated")
        XCTAssertGreaterThan(whole.count, 12_000)
    }
    func testFirmwareCenterShowsReadOnlyState() throws {
        try render(HojaInstallerPlanView(), name: "firmware-plan-only", height: 900)
    }
    func testUSBStreamTimingRendersWithExplicitMeasurementBoundary() throws {
        var timing = HojaUSBStreamTiming()
        timing.note(arrivalUptime: 1, mode: 0)
        timing.note(arrivalUptime: 1.004, mode: 0)
        timing.note(arrivalUptime: 1.030, mode: 0)
        let summary = try XCTUnwrap(timing.summary())
        let png = try render(Form {
            Section("USB input timing") { HojaUSBStreamTimingView(timing: summary) }
        }.formStyle(.grouped), name: "usb-receive-timing-simulated", height: 480)
        XCTAssertGreaterThan(png.count, 8_000)
    }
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
        blocks[.gamepad]![36] = 1
        blocks[.gamepad]![47] = 1
        blocks[.gamepad]!.replaceSubrange(48..<52, with: Data([0, 1, 2, 3]))
        blocks[.gamepad]![52] = HojaDefaultMode.steamInput.rawValue
        blocks[.gamepad]!.replaceSubrange(53..<64,
            with: Data("GID2".utf8) + Data([44, 1, 211, 254, 10, 245, 0]))
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([1, 2, 3, 4, 5, 6]))
        for (offset, color) in zip([8, 12, 16, 20],
                                   [0x00B3BC, 0xEEEEEE, 0x00A6B5, 0x0095A3] as [UInt32]) {
            for byte in 0..<4 {
                blocks[.gamepad]![offset + byte] =
                    UInt8(truncatingIfNeeded: color >> (8 * byte))
            }
        }
        blocks[.hover]![146] = 1
        blocks[.input]![0] = 0x14
        for (code, output) in [(0, 0), (1, 2), (2, 1), (3, 3),
                               (4, 4), (5, 5), (6, 6), (7, 7),
                               (8, 8), (9, 9), (18, 12), (19, 13)] {
            blocks[.input]![1 + code * 5 + 4] = UInt8(output)
        }
        let analogSlot = 1 + 11 * 5
        blocks[.input]![analogSlot] = 2
        blocks[.input]![analogSlot + 2] = 0
        blocks[.input]![analogSlot + 3] = 8
        blocks[.input]![analogSlot + 4] = 18
        blocks[.input]![1] = 0 // Digital South drives full analog output
        blocks[.input]![2] = 128
        blocks[.input]![5] = 18
        blocks[.input]![1 + 1 * 5 + 4] = 0 // East and West share a synthetic output.
        blocks[.input]![1 + 2 * 5 + 4] = 0
        blocks[.analog]![0] = 0x13
        blocks[.analog]![692] = 88
        blocks[.analog]![693] = 2
        blocks[.analog]![694] = 88
        blocks[.analog]![695] = 2
        blocks[.analog]![696] = 51
        blocks[.analog]![697] = 51
        blocks[.imu]![0] = 0x14
        for offset in 14..<20 { blocks[.imu]![offset] = 100 }
        blocks[.rgb]![0] = 0x12
        blocks[.rgb]![2] = 44
        blocks[.rgb]![3] = 1
        blocks[.rgb]![133] = 8 // 50% brightness in the synthetic preview
        for group in GCULEDGroup.allCases {
            let color = group.defaultHex
            let offset = 4 + group.rawValue * 4
            for byte in 0..<4 {
                blocks[.rgb]![offset + byte] = UInt8(truncatingIfNeeded: color >> (byte * 8))
            }
        }
        blocks[.haptic] = Data([0x11, 128, 1, 0, 0, 0, 0, 0])
        let firmware = HojaFirmwarePair(rp2040: 1798534803, esp32: 0xB005)
        let archive = try HojaBoundConfigurationBackup(
            firmware: firmware, blocks: blocks).encode()
        var device = Data(repeating: 0, count: 802)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        device[708] = 0x07
        device.replaceSubrange(709..<721, with: Data("GID2AUC1AOR1".utf8))
        let snapshot = HojaUSBReadSnapshot(
            firmware: firmware,
            device: try HojaDeviceCapabilities(device: device),
            analog: try HojaAnalogHardwareCapabilities(staticBlock: Data([0])),
            privateBackup: archive)
        try render(Form {
            HojaUSBQuickSettings(snapshot: snapshot, hardware: nil, canPrepare: true,
                                 onTarget: { _, _ in })
        }.formStyle(.grouped), name: "usb-settings-simulated", height: 2800)
        try render(Form {
            HojaUSBQuickSettings(snapshot: snapshot, hardware: nil, canPrepare: true,
                                 onTarget: { _, _ in })
        }.formStyle(.grouped), name: "usb-switch-menu-colors-simulated", height: 2200)
        try render(Form {
            HojaUSBQuickSettings(snapshot: snapshot, hardware: nil, canPrepare: true,
                                 onTarget: { _, _ in })
        }.formStyle(.grouped).environment(\.colorScheme, .dark),
                   name: "usb-automatic-host-order-dark-simulated", height: 2800)
        try render(Form {
            HojaUSBQuickSettings(snapshot: snapshot, hardware: nil, canPrepare: true,
                                 onTarget: { _, _ in })
        }.formStyle(.grouped).environment(\.colorScheme, .light),
                   name: "usb-automatic-host-order-light-simulated", height: 2800)
        try render(Form {
            HojaUSBSwitchMappingView(snapshot: snapshot, canPrepare: true,
                                     onTarget: { _, _ in })
        }.formStyle(.grouped), name: "usb-switch-mapping-simulated", height: 780)
        try render(Form {
            HojaUSBMotionSettingsView(snapshot: snapshot, canPrepare: true,
                                      onTarget: { _, _ in })
        }.formStyle(.grouped), name: "usb-motion-settings-simulated")
        var inputStatic = Data(repeating: 0, count: 360)
        inputStatic[0] = 1
        inputStatic.replaceSubrange(1..<6, with: Data("South".utf8))
        inputStatic[10] = 1
        inputStatic.replaceSubrange(11..<15, with: Data("East".utf8))
        inputStatic[20] = 1
        inputStatic.replaceSubrange(21..<25, with: Data("West".utf8))
        inputStatic[110] = 2
        inputStatic.replaceSubrange(111..<119, with: Data("L travel".utf8))
        inputStatic[270] = 3
        inputStatic.replaceSubrange(271..<278, with: Data("Stick X".utf8))
        var bluetoothStatic = Data(repeating: 0, count: 63)
        bluetoothStatic[55] = 1
        var rgbStatic = Data(repeating: 0, count: 258)
        rgbStatic[0] = 6
        for (index, name) in ["L Stick", "A", "B", "X", "Y", "Power"].enumerated() {
            let bytes = Array(name.utf8)
            rgbStatic.replaceSubrange((1 + index * 8)..<(1 + index * 8 + bytes.count),
                                      with: bytes)
        }
        let hardware = try HojaUSBHardwareDetails(
            input: inputStatic, haptic: Data([1]), imu: Data([15]),
            battery: Data(repeating: 0, count: 76), bluetooth: bluetoothStatic,
            rgb: rgbStatic)
        try render(Form {
            HojaUSBQuickSettings(snapshot: snapshot, hardware: hardware,
                                 canPrepare: true, onTarget: { _, _ in })
        }.formStyle(.grouped), name: "usb-rgb-groups-simulated", height: 1800)
        let southSelected = try render(Form {
            HojaUSBPerModeMappingView(snapshot: snapshot, hardware: hardware,
                                      preferredPhysicalCode: 0,
                                      canPrepare: true, onTarget: { _, _ in },
                                      onReset: { _ in })
        }.formStyle(.grouped), name: "usb-per-mode-mapping-simulated")
        let eastSelected = try render(Form {
            HojaUSBPerModeMappingView(snapshot: snapshot, hardware: hardware,
                                      preferredPhysicalCode: 1,
                                      canPrepare: true, onTarget: { _, _ in },
                                      onReset: { _ in })
        }.formStyle(.grouped), name: "usb-per-mode-east-selected-simulated")
        XCTAssertNotEqual(southSelected, eastSelected,
                          "Selecting a photographed control must change the USB editor")
        let analogSelected = try render(Form {
            HojaUSBPerModeMappingView(snapshot: snapshot, hardware: hardware,
                                      preferredPhysicalCode: 11,
                                      canPrepare: true, onTarget: { _, _ in },
                                      onReset: { _ in })
        }.formStyle(.grouped), name: "usb-per-mode-analog-selected-simulated", height: 760)
        XCTAssertNotEqual(eastSelected, analogSelected,
                          "An analog control must open its analog route")
        try render(Form {
            HojaUSBPerModeDigitalAnalogView(snapshot: snapshot, hardware: hardware,
                                            mode: .switchPro, canPrepare: true,
                                            onTarget: { _, _ in })
        }.formStyle(.grouped), name: "usb-button-analog-simulated")
        try render(Form {
            HojaUSBPerModeAnalogOutputView(snapshot: snapshot, hardware: hardware,
                                           mode: .switchPro, canPrepare: true,
                                           onTarget: { _, _ in })
        }.formStyle(.grouped), name: "usb-analog-routing-simulated")
    }

    @discardableResult
    private func render<V: View>(_ content: V, name: String,
                                 height: CGFloat = 660) throws -> Data {
        let view = content.frame(width: 940, height: height)
            .background(Color(nsColor: .windowBackgroundColor))
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 940, height: height)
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
        return png
    }
}
#endif
