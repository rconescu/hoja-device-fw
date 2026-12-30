#if os(macOS)
import AppKit
import HojaConfigApple
import HojaConfigCore
import SwiftUI
import XCTest
@testable import HojaConfigMac

@MainActor
final class WorkspaceLayoutRenderTests: XCTestCase {
    func testLeviathanAboutRendersWithAndWithoutController() throws {
        XCTAssertTrue(LeviathanBrand.registerFonts())
        XCTAssertNotNil(LeviathanBrand.artwork("Leviathan-Horizontal-On-Light"))
        XCTAssertNotNil(LeviathanBrand.artwork("Leviathan-Horizontal-On-Dark"))
        let cases: [(ColorScheme, HojaFirmwarePair?, String)] = [
            (.light, nil, "leviathan-about-disconnected-light"),
            (.dark, .init(rp2040: 1798534805, esp32: 0xB005),
             "leviathan-about-connected-dark")
        ]
        for (scheme, firmware, name) in cases {
            let view = LeviathanAboutView(firmware: firmware, applicationVersion: "0.2.0")
                .environment(\.colorScheme, scheme)
            let host = NSHostingView(rootView: view)
            host.frame = NSRect(x: 0, y: 0, width: 500, height: 380)
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            XCTAssertGreaterThan(data.count, 8_000)
            if let directory = ProcessInfo.processInfo.environment["GCU_APP_SCREENSHOT_DIR"] {
                try FileManager.default.createDirectory(atPath: directory,
                                                        withIntermediateDirectories: true)
                try data.write(to: URL(fileURLWithPath: directory)
                    .appendingPathComponent("\(name).png"))
            }
        }
    }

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

    func testLiveInputKeepsFullControllerCentricLayout() throws {
        var rawBytes = [UInt8](repeating: 0, count: 64)
        rawBytes[0] = HojaLiveInputReport.Mode.raw.rawValue
        rawBytes[2] = 76
        rawBytes[17] = 0x80 // physical A
        rawBytes[17 + 4] = 0x80 // D-pad up
        rawBytes[17 + 11] = 90 // L trigger travel
        let raw = try HojaLiveInputReport(Data(rawBytes))
        var stickBytes = [UInt8](repeating: 0, count: 64)
        stickBytes[0] = HojaLiveInputReport.Mode.joysticks.rawValue
        stickBytes[2] = 76
        for (offset, value) in zip([23, 25, 27, 29], [3500, 900, 2100, 2048]) {
            stickBytes[offset] = UInt8(value >> 8)
            stickBytes[offset + 1] = UInt8(value & 0xff)
        }
        let sticks = try HojaLiveInputReport(Data(stickBytes))
        var frameBytes = [UInt8](repeating: 0, count: HojaLEDFrame.payloadLength)
        frameBytes[0...3] = [0xB9, 1, 1, 12]
        frameBytes[6 + 7 * 3] = 255 // requested A LED, red
        let led = try XCTUnwrap(HojaLEDFrame(Data(frameBytes)))
        func image(_ rawInput: HojaLiveInputReport?, _ ledFrame: HojaLEDFrame?) throws -> Data {
            let view = HojaConfigView(page: .diagnostics,
                                      usbRawInput: rawInput, usbStickInput: sticks,
                                      usbLEDFrame: ledFrame,
                                      usbFirmware: rawInput == nil ? nil :
                                          HojaFirmwarePair(rp2040: 1798534803, esp32: 0xB005),
                                      readUSB: {}, usbTesting: true,
                                      startUSBTest: {}, stopUSBTest: {})
                .frame(width: 1180, height: 760)
                .environment(\.colorScheme, .light)
            let host = NSHostingView(rootView: view)
            host.frame = NSRect(x: 0, y: 0, width: 1180, height: 760)
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        }
        let live = try image(raw, led)
        XCTAssertGreaterThan(live.count, 12_000)
        XCTAssertNotEqual(live, try image(nil, nil),
                          "Live physical inputs and requested LEDs must change the full workspace")
        if let directory = ProcessInfo.processInfo.environment["GCU_APP_SCREENSHOT_DIR"] {
            try FileManager.default.createDirectory(atPath: directory,
                                                    withIntermediateDirectories: true)
            try live.write(to: URL(fileURLWithPath: directory)
                .appendingPathComponent("workspace-diagnostics-live-simulated.png"))
        }
    }

    func testCapturedVirtualControllerAppearsInSharedFirmwareWorkspace() async throws {
        let device = StatefulUSBDevice()
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        let deadline = Date().addingTimeInterval(5)
        while client.busy {
            guard Date() < deadline else { throw HojaProtocolError.invalidState }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNotNil(client.snapshot)
        let view = HojaMacWorkspace(initialPage: .firmware, usbClient: client,
                                    autoDiscoverUSB: false)
            .frame(width: 1180, height: 760)
            .environment(\.colorScheme, .light)
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 1180, height: 760)
        host.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        XCTAssertGreaterThan(data.count, 12_000)
        XCTAssertTrue(device.writes.isEmpty)
        if let directory = ProcessInfo.processInfo.environment["GCU_APP_SCREENSHOT_DIR"] {
            try FileManager.default.createDirectory(atPath: directory,
                                                    withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: directory)
                .appendingPathComponent("workspace-firmware-connected-simulated.png"))
        }
    }

    func testSelectedControlOpensNativeUSBEditorWithVirtualHardware() async throws {
        let device = StatefulUSBDevice()
        var fittedInput = Data(repeating: 0, count: try XCTUnwrap(device.blocks[.input]).count)
        fittedInput[0] = 0x14
        device.blocks[.input] = fittedInput
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        let deadline = Date().addingTimeInterval(5)
        while client.busy {
            guard Date() < deadline else { throw HojaProtocolError.invalidState }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNotNil(client.snapshot)
        client.readHardwareDetails()
        while client.readingHardware {
            guard Date() < deadline else { throw HojaProtocolError.invalidState }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(try XCTUnwrap(client.hardwareDetails).hasGCU1PaletteOrder)
        func image(_ action: HojaConfigPage?) throws -> Data {
            let view = HojaUSBReadView(client: client, studioSelection: .constant(.a),
                                       controllerAction: action)
                .frame(width: 1000, height: 900)
                .environment(\.colorScheme, .light)
            let host = NSHostingView(rootView: view)
            host.frame = NSRect(x: 0, y: 0, width: 1000, height: 900)
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        }
        let selected = try image(.controls)
        XCTAssertNotEqual(selected, try image(nil))
        let calibration = try image(.sticks)
        XCTAssertNotEqual(selected, calibration)
        XCTAssertTrue(device.writes.isEmpty)
        if let directory = ProcessInfo.processInfo.environment["GCU_APP_SCREENSHOT_DIR"] {
            try FileManager.default.createDirectory(atPath: directory,
                                                    withIntermediateDirectories: true)
            try selected.write(to: URL(fileURLWithPath: directory)
                .appendingPathComponent("usb-selected-control-simulated.png"))
            try calibration.write(to: URL(fileURLWithPath: directory)
                .appendingPathComponent("usb-selected-calibration-simulated.png"))
        }
    }

    private func render(page: HojaConfigPage, width: CGFloat, height: CGFloat,
                        scheme: ColorScheme, name: String) throws {
        let view = HojaMacWorkspace(initialPage: page, autoDiscoverUSB: false)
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
