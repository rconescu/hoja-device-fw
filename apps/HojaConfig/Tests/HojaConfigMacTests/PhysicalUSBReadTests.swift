#if os(macOS)
import Foundation
import HojaConfigCore
import XCTest
@testable import HojaConfigMac

final class PhysicalUSBReadTests: XCTestCase {
    func testConnectedControllerReadOnlySnapshot() throws {
        guard ProcessInfo.processInfo.environment["GCU_LIVE_USB_READ"] == "YES" else {
            throw XCTSkip("Opt-in, non-writing read of a connected GCU 1")
        }
        let transport = RecordingTransport(base: try HojaUSBConnection())
        let snapshot: HojaUSBReadSnapshot
        do { snapshot = try HojaUSBReadWorkflow.capture(from: transport) }
        catch {
            print("GCU USB read framing: \(transport.headers.suffix(6))")
            throw error
        }
        let decoded = try HojaBoundConfigurationBackup.decode(snapshot.privateBackup)
        XCTAssertEqual(decoded.firmware, snapshot.firmware)
        XCTAssertEqual(decoded.blocks.count, HojaConfigBlock.allCases.count)
        XCTAssertGreaterThan(snapshot.firmware.rp2040, 0)
        XCTAssertGreaterThan(snapshot.firmware.esp32, 0)
        if snapshot.firmware.rp2040 == 1798534805 && snapshot.firmware.esp32 == 0xB005 {
            XCTAssertFalse(snapshot.device.disconnectedShutdown)
            XCTAssertTrue(snapshot.device.autoUSBComputer)
            XCTAssertTrue(snapshot.device.autoHostOrder)
            XCTAssertFalse(snapshot.device.outputReactiveRGB)
            XCTAssertFalse(snapshot.device.dpadMacrosOtherModes)
            XCTAssertNotNil(try? HojaAutoUSBComputerSnapshot(
                archive: snapshot.privateBackup, capabilities: snapshot.device))
            XCTAssertNotNil(try? HojaAutoHostOrderSnapshot(
                archive: snapshot.privateBackup, capabilities: snapshot.device))
        }
        XCTAssertNotNil(try? HojaAnalogDeadzoneSnapshot(archive: snapshot.privateBackup))
        XCTAssertNotNil(try? HojaAnalogCurveSnapshot(archive: snapshot.privateBackup))
        XCTAssertNotNil(try? HojaSnapbackSnapshot(archive: snapshot.privateBackup))
        XCTAssertNotNil(try? HojaHapticSnapshot(archive: snapshot.privateBackup))
        XCTAssertNotNil(try? HojaSwitchFaceRemapSnapshot(archive: snapshot.privateBackup))
        XCTAssertNotNil(try? HojaSwitchDigitalRemapSnapshot(
            archive: snapshot.privateBackup, input: .up))
        XCTAssertNotNil(try? HojaIMUSensitivitySnapshot(archive: snapshot.privateBackup))
        XCTAssertNotNil(try? HojaStickCalibration(currentArchive: snapshot.privateBackup))
        XCTAssertNotNil(try? HojaTriggerCalibration(currentArchive: snapshot.privateBackup))
        let hardware = try HojaUSBHardwareWorkflow.capture(from: transport)
        for mode in [HojaRemapMode.switchPro, .xinput, .gamecube, .steam] {
            XCTAssertNotNil(try? HojaPerModeDigitalRemapSnapshot(
                archive: snapshot.privateBackup, device: snapshot.device,
                hardware: hardware, mode: mode, physicalCode: 0))
        }
        if snapshot.device.mechanicalTriggers {
            XCTAssertNotNil(try? HojaFittedTriggerSnapshot(
                archive: snapshot.privateBackup, capabilities: snapshot.device))
        }
        // No private block, MAC, calibration or pairing bytes are logged.
        print("GCU USB read passed: RP2040 \(snapshot.firmware.rp2040), ESP32 0x\(String(snapshot.firmware.esp32, radix: 16, uppercase: true))")
    }

    func testConnectedControllerLiveInputStream() throws {
        guard ProcessInfo.processInfo.environment["GCU_LIVE_USB_READ"] == "YES" else {
            throw XCTSkip("Opt-in, non-writing input stream read of a connected GCU 1")
        }
        let connection = try HojaUSBConnection()
        try connection.sendReadRequest(HojaStaticBlock.device.readRequest)
        let deadline = Date().addingTimeInterval(3)
        var report: HojaLiveInputReport?
        while Date() < deadline, report == nil {
            if let packet = try connection.receivePacket(timeoutMs: 250),
               packet.count == 64 {
                report = try? HojaLiveInputReport(packet)
            }
        }
        XCTAssertNotNil(report)
        XCTAssertEqual(report?.mode, .raw)
        print("GCU USB live input read passed")
    }

    func testConnectedControllerPublicHardwareInventory() throws {
        guard ProcessInfo.processInfo.environment["GCU_LIVE_USB_READ"] == "YES" else {
            throw XCTSkip("Opt-in, non-writing public hardware inventory")
        }
        let details = try HojaUSBHardwareWorkflow.capture(from: HojaUSBConnection())
        XCTAssertFalse(details.inputs.isEmpty)
        XCTAssertFalse(details.rgbGroups.isEmpty)
        print("GCU USB hardware inventory passed: \(details.inputs.count) inputs, \(details.rgbGroups.count) LED groups")
    }

    func testConnectedControllerProfileInfoReadOnly() throws {
        guard ProcessInfo.processInfo.environment["GCU_LIVE_USB_READ"] == "YES" else {
            throw XCTSkip("Opt-in, non-writing manufacturer profile INFO read")
        }
        let info = try HojaUSBProfileInfoWorkflow.capture(from: HojaUSBConnection())
        if let info {
            XCTAssertEqual(info.names.count, 4)
            XCTAssertTrue((0..<4).contains(info.active))
            print("GCU USB profile INFO read passed; four slots reported")
        } else {
            print("GCU USB profile INFO unsupported or not initialized")
        }
    }

    func testConnectedControllerVolatileLiveInputModes() throws {
        guard ProcessInfo.processInfo.environment["GCU_LIVE_USB_READ"] == "YES" else {
            throw XCTSkip("Opt-in, nonpersistent USB input report mode check")
        }
        let connection = try HojaUSBConnection()
        for mode in [HojaLiveInputReport.Mode.raw, .joysticks] {
            try connection.sendReadRequest(mode.request)
            let deadline = Date().addingTimeInterval(2)
            var observed = false
            while Date() < deadline && !observed {
                if let bytes = try connection.receivePacket(timeoutMs: 200),
                   let report = try? HojaLiveInputReport(bytes), report.mode == mode {
                    observed = true
                }
            }
            XCTAssertTrue(observed, "Manufacturer USB stream did not switch to \(mode.title)")
        }
        try connection.sendReadRequest(HojaLiveInputReport.Mode.raw.request)
        print("GCU USB input report mode check passed; no settings saved")
    }
}

private final class RecordingTransport: HojaUSBReadTransport {
    let base: HojaUSBConnection
    var headers: [String] = []
    init(base: HojaUSBConnection) { self.base = base }
    func sendReadRequest(_ request: Data) throws {
        headers.append("request \(request.map(String.init).joined(separator: "/"))")
        try base.sendReadRequest(request)
    }
    func receivePacket(timeoutMs: Int) throws -> Data? {
        let packet = try base.receivePacket(timeoutMs: timeoutMs)
        if let packet {
            let header = (packet.first == 1 || packet.first == 3) ? packet.prefix(4) : packet.prefix(1)
            headers.append("frame \(packet.count):\(header.map(String.init).joined(separator: "/"))")
        }
        return packet
    }
}
#endif
