#if os(macOS)
import Combine
import Foundation
import HojaConfigCore
import XCTest
@testable import HojaConfigMac

final class StatefulUSBDevice: @unchecked Sendable {
    var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
        ($0, Data(repeating: UInt8($0.rawValue + 1), count: $0.byteCount))
    })
    var writes: [Data] = []
    var focusRequests: [Data] = []
    var rawPressScript: [Bool]?
    var failSave = false
    var faceSequenceEnabled = false
    var faceSequenceV2Enabled = false
    var faceSequenceV3Enabled = false
    var faceSequenceReads = 0
    var faceSequenceWrites: [Data] = []
    var loseFaceAck = false
    var hostReadEnabled = false
    var hostControlEnabled = false
    var hostSelected: UInt8 = 0
    var hostType: UInt8 = 2
    var hostWake: UInt8 = 2
    var hostProfile: UInt8 = 0
    var hostPriority: UInt8 = 0
    var hostConfirmation: UInt8 = 2
    var hostMetadataWrites: [Data] = []
    var loseHostAck = false
    var forgetWrites: [Data] = []
    var loseForgetAck = false
    var dongleSaved = false
    var dongleSupported = false
    var runtimeReads = 0
    var runtimeTransport: UInt8 = 4
    var runtimeMode: UInt8 = 0
    var modeSwitches: [Data] = []
    var previewEnabled = false
    var previewCommands: [UInt8] = []
    var failMonitorAfterPreview = false
    var failPreviewCleanup = false
    let hostAddress = Data([1, 2, 3, 4, 5, 6])
    var faceSequences = (0..<4).map { index in
        index == 1 ? HojaFaceSequenceValue(triggerMask: 3,
            steps: [.init(faceMask: 1, durationMs: 100)]) :
            HojaFaceSequenceValue(triggerMask: 0, steps: [])
    }

    init() {
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([1, 2, 3, 4, 5, 6]))
        blocks[.gamepad]![0] = 0x14
    }

    func connection() -> HojaUSBSettingsTransport { StatefulUSBConnection(device: self) }
    func forgetConnection() -> HojaUSBForgetHostTransport {
        StatefulUSBConnection(device: self)
    }
    func modeConnection() -> HojaUSBModeSwitchTransport {
        StatefulUSBConnection(device: self)
    }
}

private final class StatefulUSBConnection: HojaUSBSettingsTransport,
                                           HojaUSBModeSwitchTransport,
                                           HojaUSBForgetHostTransport,
                                           HojaUSBFaceSequenceWriteTransport,
                                           HojaUSBHostMetadataTransport,
                                           HojaUSBMapperPreviewTransport {
    private let device: StatefulUSBDevice
    private var replies: [Data] = []
    private var inputMode: UInt8?

    init(device: StatefulUSBDevice) { self.device = device }

    func sendReadRequest(_ request: Data) throws {
        if request == HojaLEDFrame.request { return }
        if request == HojaGamepadRuntimeStatus.request {
            device.runtimeReads += 1
            replies.append(Data([4, 0, 8, 1, device.runtimeTransport, device.runtimeMode, 0, 0,
                                 UInt8(device.runtimeReads == 1 ? 0 : 220), 0]) +
                           Data(repeating: 0, count: 54))
            return
        }
        if request == HojaUSBHostControlCapability.request {
            if device.hostControlEnabled {
                replies.append(Data([0xB2, 1, 0, 0, 0xFF]) +
                               Data(repeating: 0, count: 59))
            }
            return
        }
        if request.count == 3, request[0] == 0xB1, request[1] == 1 {
            guard device.hostReadEnabled else { throw HojaProtocolError.invalidState }
            let packet: Data
            switch request[2] {
            case 0xFF:
                packet = Data([0xB1, 1, 0, 1, device.hostSelected, 0xFF]) +
                         Data(repeating: 0, count: 11)
            case 0:
                packet = Data([0xB1, 1, 0, 1, device.hostSelected, 0]) +
                         device.hostAddress + Data([device.hostType, device.hostWake,
                                                    device.hostProfile, device.hostPriority,
                                                    device.hostConfirmation])
            default: throw HojaProtocolError.invalidState
            }
            replies.append(packet + Data(repeating: 0, count: 64 - packet.count))
            return
        }
        if request.count == 4, request[0] == 0xB5 {
            if request[1] == 4, request[2] == 0, request[3] == 0 {
                // This fixture implements V1–V3. Newer clients must observe
                // the firmware's INVALID reply before falling back to V3.
                replies.append(Data([0xB5, 4, 0, 1, 0]) + Data(repeating: 0, count: 59))
                return
            }
            if request[1] == 3, request[2] == 0, request[3] == 0,
               !device.faceSequenceV3Enabled {
                replies.append(Data([0xB5, 3, 0, 1, 0]) + Data(repeating: 0, count: 59))
                return
            }
            if request[1] == 2, request[2] == 0, request[3] == 0 {
                if !device.faceSequenceV2Enabled {
                    replies.append(Data([0xB5, 2, 0, 1, 0]) + Data(repeating: 0, count: 59))
                    return
                }
            }
            if request[1] == 2 && !device.faceSequenceV2Enabled {
                throw HojaProtocolError.invalidState
            }
            guard device.faceSequenceEnabled, (request[1] == 1 || request[1] == 2 ||
                  (request[1] == 3 && device.faceSequenceV3Enabled)),
                  request[2] == 0, request[3] < 4 else {
                throw HojaProtocolError.invalidState
            }
            device.faceSequenceReads += 1
            let profile = request[3]
            let value = device.faceSequences[Int(profile)]
            let packet = try HojaFaceSequenceReply(profile: profile, value: value,
                                                    protocolVersion: request[1]).encode()
            replies.append(packet + Data(repeating: 0, count: 64 - packet.count))
            return
        }
        if request.count == 3, request[0] == 5, request[1] == 1,
           request[2] < 36 {
            device.focusRequests.append(request)
            return
        }
        if request.count == 3, request[0] == 5, request[1] == 0,
           HojaLiveInputReport.Mode(rawValue: request[2]) != nil {
            inputMode = request[2]
            return
        }
        guard request.count == 2 else { throw HojaProtocolError.invalidLength }
        let bytes: Data
        switch (request[0], request[1]) {
        case (0xB8, let page) where page <= 2:
            var packet = Data(repeating: 0, count: 64)
            packet[0] = 0xB8
            packet[1] = 1
            packet[2] = page
            packet[4] = 1
            if page == 0 {
                packet[3] = 1
                packet[12] = 1 // Boot event.
            }
            replies.append(packet)
            return
        case (1, let code):
            guard let block = HojaConfigBlock(rawValue: code),
                  let saved = device.blocks[block] else { throw HojaProtocolError.invalidState }
            bytes = saved
        case (3, 0):
            var staticDevice = Data(repeating: 0, count: 802)
            staticDevice.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
            staticDevice.replaceSubrange(704..<708, with: Data([0xD3, 0x2C, 0x35, 0x6B]))
            staticDevice[708] = 7
            bytes = staticDevice
        case (3, 2): bytes = Data([0x4F])
        case (3, 6):
            var radio = Data(repeating: 0, count: 63)
            radio.replaceSubrange(0..<5, with: Data("ESP32".utf8))
            radio[25] = 5
            radio[26] = 0xB0
            radio[56] = 1
            if device.dongleSupported { radio[54] = 1 }
            if device.dongleSaved {
                radio.replaceSubrange(57..<63,
                    with: Data([10, 11, 12, 13, 14, 15]))
            }
            bytes = radio
        case (3, 1):
            var input = Data(repeating: 0, count: 360)
            input[0] = 1
            input.replaceSubrange(1..<6, with: Data("South".utf8))
            input[110] = 2
            input.replaceSubrange(111..<119, with: Data("L travel".utf8))
            bytes = input
        case (3, 3): bytes = Data([3])
        case (3, 4): bytes = Data([15])
        case (3, 5): bytes = Data(repeating: 0, count: 76)
        case (3, 7):
            var rgb = Data(repeating: 0, count: 258)
            rgb[0] = 6
            for (index, name) in ["L Stick", "A", "B", "X", "Y", "Power"].enumerated() {
                let letters = Data(name.utf8)
                rgb.replaceSubrange((1 + index * 8)..<(1 + index * 8 + letters.count),
                                    with: letters)
            }
            bytes = rgb
        default: throw HojaProtocolError.invalidState
        }
        for offset in stride(from: 0, to: bytes.count, by: 32) {
            let length = min(32, bytes.count - offset)
            replies.append(Data([request[0], request[1], UInt8(length), UInt8(offset / 32)]) +
                           bytes[offset..<(offset + length)])
        }
        replies.append(Data([request[0], request[1], 0, 255]))
    }

    func receivePacket(timeoutMs: Int) throws -> Data? {
        if !replies.isEmpty { return replies.removeFirst() }
        if device.failMonitorAfterPreview && device.previewCommands.contains(8) {
            throw HojaProtocolError.invalidState
        }
        guard let inputMode else { return nil }
        var report = Data(repeating: 0, count: 64)
        report[0] = inputMode
        report[2] = 80
        if inputMode == HojaLiveInputReport.Mode.raw.rawValue {
            if var script = device.rawPressScript {
                report[17] = script.isEmpty ? 0 : (script.removeFirst() ? 0x80 : 0)
                device.rawPressScript = script
            } else {
                report[17] = 0x80 // South face button.
            }
            report[28] = 60 // Left trigger travel.
            if !device.focusRequests.isEmpty {
                report[15] = 0x08
                report[16] = 0x00 // focused 2048 / 4095
            }
        }
        Thread.sleep(forTimeInterval: 0.008)
        return report
    }

    func sendModeSwitchRequest(_ request: Data) throws {
        guard request.count == 4, request.prefix(3) == Data([4, 0, 5]),
              request[3] == 0 || request[3] == 6,
              device.runtimeTransport == 3 else { throw HojaProtocolError.invalidState }
        device.modeSwitches.append(request)
        device.runtimeMode = request[3]
        replies.append(Data([4, 0, 5, 1]) + Data(repeating: 0, count: 60))
    }

    func sendMapperPreviewRequest(_ request: Data) throws {
        guard request.count == 4, request[0] == 4, request[1] == 8,
              request[3] == 255 else { throw HojaProtocolError.invalidState }
        device.previewCommands.append(request[2])
        let accepted = device.previewEnabled &&
            !(device.failPreviewCleanup && device.previewCommands.count > 1 && request[2] == 20)
        replies.append(Data([4, 8, request[2], accepted ? 1 : 0]))
    }

    func sendSettingsRequest(_ request: Data) throws {
        device.writes.append(request)
        if request == HojaBlockWriter.saveAll {
            if device.failSave { throw HojaProtocolError.invalidState }
            replies.append(Data([4, 0, 255, 1]))
            return
        }
        guard request.count >= 4, request[0] == 2,
              let block = HojaConfigBlock(rawValue: request[1]),
              var saved = device.blocks[block] else { throw HojaProtocolError.invalidState }
        if request[3] != 255 {
            let offset = Int(request[3]) * 32
            let length = Int(request[2])
            guard length > 0, length <= 32, request.count == 4 + length,
                  offset + length <= saved.count else { throw HojaProtocolError.invalidLength }
            saved.replaceSubrange(offset..<(offset + length), with: request.dropFirst(4))
            device.blocks[block] = saved
        }
    }

    func sendFaceSequenceRequest(_ request: Data) throws {
        guard device.faceSequenceEnabled, request.count == 40,
              request[0] == 0xB5, request[2] == 1,
              (request[1] == 1 || (request[1] == 2 && device.faceSequenceV2Enabled) ||
               (request[1] == 3 && device.faceSequenceV3Enabled)),
              (1...3).contains(request[3]) else { throw HojaProtocolError.invalidState }
        let profile = request[3]
        let value = try HojaFaceSequenceValue.decode(Data(request[4..<40]),
                                                     profile: profile)
        device.faceSequenceWrites.append(request)
        device.faceSequences[Int(profile)] = value
        if !device.loseFaceAck {
            let ack = Data([0xB5, request[1], 1, 0, profile])
            replies.append(ack + Data(repeating: 0, count: 59))
        }
    }

    func sendHostMetadataRequest(_ request: Data) throws {
        guard device.hostControlEnabled, request.count >= 10,
              request.prefix(2) == Data([0xB2, 1]), request[3] == 0,
              Data(request.suffix(6)) == device.hostAddress else {
            throw HojaProtocolError.invalidState
        }
        device.hostMetadataWrites.append(request)
        switch request[2] {
        case 2 where request.count == 12:
            if device.hostType != request[4] || device.hostConfirmation == 0 {
                device.hostConfirmation = 1
            }
            device.hostType = request[4]
            device.hostWake = request[5]
        case 3 where request.count == 11: device.hostProfile = request[4]
        case 4 where request.count == 10:
            device.hostType = 0
            device.hostWake = 0
            device.hostConfirmation = 0
        case 5 where request.count == 11: device.hostPriority = request[4]
        default: throw HojaProtocolError.invalidState
        }
        if !device.loseHostAck {
            replies.append(Data([0xB2, 1, request[2], 0, 0]) +
                           Data(repeating: 0, count: 59))
        }
    }

    func sendForgetHostRequest(_ request: Data) throws {
        guard request == Data([4, 0, 9, 0]) ||
              request == Data([4, 0, 9, 0xFF]) else {
            throw HojaProtocolError.invalidState
        }
        device.forgetWrites.append(request)
        if request[3] == 0xFF { device.dongleSaved = false }
        else {
            device.blocks[.gamepad]!.replaceSubrange(24..<30,
                with: Data(repeating: 0, count: 6))
        }
        if !device.loseForgetAck { replies.append(Data([4, 0, 9, 1])) }
    }
}

@MainActor
final class USBClientLifecycleTests: XCTestCase {
    private func waitUntilIdle(_ client: HojaUSBReadClient) async throws {
        let deadline = Date().addingTimeInterval(5)
        while client.busy || client.restoring {
            guard Date() < deadline else { throw HojaProtocolError.invalidState }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    private func waitForMonitor(_ client: HojaUSBReadClient) async throws {
        let deadline = Date().addingTimeInterval(5)
        while client.monitoring {
            guard Date() < deadline else { throw HojaProtocolError.invalidState }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    func testConfirmedDetachClearsStaleReadbackBeforeNextAttach() async throws {
        let device = StatefulUSBDevice()
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        XCTAssertNotNil(client.snapshot)
        client.noteUSBDetached()
        XCTAssertNil(client.snapshot)
        XCTAssertNil(client.hardwareDetails)
        XCTAssertTrue(client.status.contains("disconnected"))
        client.capture()
        try await waitUntilIdle(client)
        XCTAssertNotNil(client.snapshot)
    }

    func testConfirmedForgetUsesClientCaptureAndClearsOneHost() async throws {
        let device = StatefulUSBDevice()
        device.blocks[.gamepad]!.replaceSubrange(24..<30,
            with: Data([7, 8, 9, 10, 11, 12]))
        let client = HojaUSBReadClient(
            makeSettingsTransport: { device.connection() },
            makeForgetHostTransport: { device.forgetConnection() })
        client.capture()
        try await waitUntilIdle(client)
        client.readHardwareDetails()
        while client.readingHardware { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertEqual(client.hardwareDetails?.hostForget, true)
        guard let exported = client.snapshot?.privateBackup else {
            return XCTFail("Expected a fresh device snapshot")
        }
        client.forgetLegacyHost(.switchPro, exportedCurrentArchive: exported)
        try await waitUntilIdle(client)
        XCTAssertEqual(device.forgetWrites, [Data([4, 0, 9, 0])])
        XCTAssertEqual(try HojaLegacyHostStatus(archive:
            XCTUnwrap(client.snapshot?.privateBackup)).switchAddressSaved, false)
        XCTAssertTrue(client.status.contains("saved address cleared"))
    }

    func testConfirmedDongleForgetUsesPublicStaticReadback() async throws {
        let device = StatefulUSBDevice()
        device.dongleSupported = true
        device.dongleSaved = true
        let client = HojaUSBReadClient(
            makeSettingsTransport: { device.connection() },
            makeForgetHostTransport: { device.forgetConnection() })
        client.capture()
        try await waitUntilIdle(client)
        client.readHardwareDetails()
        while client.readingHardware { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertEqual(client.hardwareDetails?.dongleAddressSaved, true)
        let exported = try XCTUnwrap(client.snapshot?.privateBackup)
        client.forgetLegacyHost(.dongle, exportedCurrentArchive: exported)
        try await waitUntilIdle(client)
        XCTAssertEqual(device.forgetWrites, [Data([4, 0, 9, 0xFF])])
        XCTAssertEqual(client.snapshot?.privateBackup, exported)
        XCTAssertFalse(device.dongleSaved)
    }

    func testManufacturerRuntimeStatusIsReadOnlyAndClearlyMeasured() async throws {
        let device = StatefulUSBDevice()
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.readGamepadRuntime()
        try await waitUntilIdle(client)
        XCTAssertEqual(client.gamepadRuntime?.transportName, "Bluetooth")
        XCTAssertEqual(client.gamepadRuntime?.reportsPerSecond, 0)
        client.readGamepadRuntime()
        try await waitUntilIdle(client)
        XCTAssertEqual(client.gamepadRuntime?.reportsPerSecond, 220)
        XCTAssertEqual(device.runtimeReads, 2)
        XCTAssertTrue(device.writes.isEmpty)
    }

    func testTemporaryUSBModeChangeReidentifiesSameController() async throws {
        let device = StatefulUSBDevice()
        device.runtimeTransport = 3
        device.runtimeMode = 6
        let client = HojaUSBReadClient(
            makeSettingsTransport: { device.connection() },
            makeModeTransport: { device.modeConnection() })
        client.capture()
        try await waitUntilIdle(client)
        let before = try XCTUnwrap(client.snapshot?.privateBackup)
        client.readGamepadRuntime()
        try await waitUntilIdle(client)
        XCTAssertEqual(client.gamepadRuntime?.mode, 6)
        client.switchUSBMode(to: .switchPro)
        try await waitUntilIdle(client)
        XCTAssertEqual(device.modeSwitches, [Data([4, 0, 5, 0])])
        XCTAssertEqual(client.gamepadRuntime?.mode, 0)
        XCTAssertEqual(client.snapshot?.privateBackup, before)
        XCTAssertTrue(client.status.contains("verified"))
        XCTAssertTrue(device.writes.isEmpty)
    }

    func testMappingPreviewClosesInSameUSBSession() async throws {
        let device = StatefulUSBDevice()
        device.previewEnabled = true
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        client.readHardwareDetails()
        while client.readingHardware { try await Task.sleep(nanoseconds: 10_000_000) }
        client.monitorInputs(for: 0.08, previewMode: .switchPro)
        try await waitForMonitor(client)
        XCTAssertEqual(device.previewCommands, [20, 8, 20])
        XCTAssertNil(client.monitoredPreviewMode)
        XCTAssertTrue(client.status.contains("ended"))
    }

    func testOldFirmwareRejectsPreviewBeforeModeCommand() async throws {
        let device = StatefulUSBDevice()
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        client.readHardwareDetails()
        while client.readingHardware { try await Task.sleep(nanoseconds: 10_000_000) }
        client.monitorInputs(for: 0.08, previewMode: .switchPro)
        try await waitForMonitor(client)
        XCTAssertEqual(device.previewCommands, [20])
        XCTAssertTrue(client.status.contains("No preview was started"))
    }

    func testPreviewCleanupRunsAfterInputStreamFailure() async throws {
        let device = StatefulUSBDevice()
        device.previewEnabled = true
        device.failMonitorAfterPreview = true
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        client.readHardwareDetails()
        while client.readingHardware { try await Task.sleep(nanoseconds: 10_000_000) }
        client.monitorInputs(for: 0.08, previewMode: .switchPro)
        try await waitForMonitor(client)
        XCTAssertEqual(device.previewCommands, [20, 8, 20])
    }

    func testUnconfirmedPreviewCleanupRequiresUSBDisconnect() async throws {
        let device = StatefulUSBDevice()
        device.previewEnabled = true
        device.failPreviewCleanup = true
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        client.readHardwareDetails()
        while client.readingHardware { try await Task.sleep(nanoseconds: 10_000_000) }
        client.monitorInputs(for: 0.08, previewMode: .switchPro)
        try await waitForMonitor(client)
        XCTAssertEqual(device.previewCommands, [20, 8, 20])
        XCTAssertTrue(client.status.contains("Disconnect USB"))
    }

    func testMacClientCaptureRestoreAndRestartReadback() async throws {
        let device = StatefulUSBDevice()
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        let before = try XCTUnwrap(client.snapshot?.privateBackup)
        let saved = try HojaBoundConfigurationBackup.decode(before)
        var blocks = saved.blocks
        blocks[.haptic]![1] = 90
        let target = try HojaBoundConfigurationBackup(
            firmware: saved.firmware, blocks: blocks).encode()
        client.restore(targetArchive: target, exportedCurrentArchive: before)
        try await waitUntilIdle(client)
        XCTAssertEqual(client.snapshot?.privateBackup, target)
        XCTAssertEqual(device.writes.last, HojaBlockWriter.saveAll)
        client.capture() // A fresh transport instance simulates a USB reconnect.
        try await waitUntilIdle(client)
        XCTAssertEqual(client.snapshot?.privateBackup, target)
    }

    func testWholeNotchMapEditUsesGuardedUSBSaveAndRestartReadback() async throws {
        let device = StatefulUSBDevice()
        var analog = Data(repeating: 0, count: try XCTUnwrap(device.blocks[.analog]).count)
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
        device.blocks[.analog] = analog
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        let before = try XCTUnwrap(client.snapshot?.privateBackup)
        let map = try HojaNotchOutputMap(archive: before, rightStick: true)
        var points = map.points
        points[2].angleHundredths = 9800
        points[2].distance = 2200
        points[3].angleHundredths = 13750
        points[3].snapTenths = 75
        let target = try map.targetArchive(points: points)
        client.restore(targetArchive: target, exportedCurrentArchive: before)
        try await waitUntilIdle(client)
        XCTAssertEqual(client.snapshot?.privateBackup, target)
        XCTAssertEqual(device.writes.last, HojaBlockWriter.saveAll)
        client.capture()
        try await waitUntilIdle(client)
        XCTAssertEqual(client.snapshot?.privateBackup, target)
        let restored = try XCTUnwrap(client.snapshot?.privateBackup)
        let changed = try HojaNotchOutputMap(archive: restored, rightStick: true)
        XCTAssertEqual(changed.points[2].angleHundredths, 9800)
        XCTAssertEqual(changed.points[2].distance, 2200)
        XCTAssertEqual(changed.points[3].snapTenths, 75)
        XCTAssertEqual(changed.physicalAngles, map.physicalAngles)
    }

    func testMacClientRefusesStaleBackupBeforeSettingsWrite() async throws {
        let device = StatefulUSBDevice()
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        let before = try XCTUnwrap(client.snapshot?.privateBackup)
        let saved = try HojaBoundConfigurationBackup.decode(before)
        var blocks = saved.blocks
        blocks[.haptic]![1] = 90
        let target = try HojaBoundConfigurationBackup(
            firmware: saved.firmware, blocks: blocks).encode()
        device.blocks[.haptic]![1] = 77 // Device changed after the app's read.
        client.restore(targetArchive: target, exportedCurrentArchive: before)
        try await waitUntilIdle(client)
        XCTAssertNil(client.snapshot)
        XCTAssertTrue(device.writes.isEmpty)
    }

    func testMacClientStopsAfterUnacknowledgedSave() async throws {
        let device = StatefulUSBDevice()
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        let before = try XCTUnwrap(client.snapshot?.privateBackup)
        let saved = try HojaBoundConfigurationBackup.decode(before)
        var blocks = saved.blocks
        blocks[.haptic]![1] = 90
        let target = try HojaBoundConfigurationBackup(
            firmware: saved.firmware, blocks: blocks).encode()
        device.failSave = true
        client.restore(targetArchive: target, exportedCurrentArchive: before)
        try await waitUntilIdle(client)
        XCTAssertNil(client.snapshot)
        XCTAssertEqual(device.writes.filter { $0 == HojaBlockWriter.saveAll }.count, 1)
        XCTAssertTrue(client.status.contains("uncertain"))
    }

    func testMacClientReadsOptionalVolatileTrace() async throws {
        let device = StatefulUSBDevice()
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.readGripTrace()
        try await waitUntilIdle(client)
        XCTAssertEqual(client.gripTrace?.events.map(\.label), ["Boot"])
        let document = try HojaGripTraceDocument(trace: XCTUnwrap(client.gripTrace))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: document.contents)
            as? [String: Any])
        XCTAssertEqual(json["kind"] as? String, "volatile-gcu-grip-trace")
        XCTAssertTrue(device.writes.isEmpty)
    }

    func testMacProfileExportFailsClosedOnFirmwareWithoutB6() async throws {
        let device = StatefulUSBDevice()
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        XCTAssertNotNil(client.snapshot)
        client.exportSavedProfiles()
        try await waitUntilIdle(client)
        XCTAssertNil(client.savedProfilesArchive)
        XCTAssertTrue(client.status.contains("unavailable"))
        XCTAssertTrue(device.writes.isEmpty)
    }

    func testMacHostReadFailsClosedOnFirmwareWithoutB1() async throws {
        let device = StatefulUSBDevice()
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.readSavedHosts()
        try await waitUntilIdle(client)
        XCTAssertNil(client.savedHosts)
        XCTAssertTrue(client.status.contains("unavailable"))
        XCTAssertTrue(device.writes.isEmpty)
    }

    func testMacSavedConsoleMetadataLifecycleAndUncertainAck() async throws {
        let device = StatefulUSBDevice()
        device.hostReadEnabled = true
        device.hostControlEnabled = true
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        let backup = try XCTUnwrap(client.snapshot?.privateBackup)
        client.readSavedHosts()
        try await waitUntilIdle(client)
        XCTAssertTrue(client.hostMetadataSupported)
        XCTAssertEqual(client.savedHosts?.first?.wake, 2)
        client.editSavedHost(.classification(index: 0, consoleType: 2, wake: 0),
                             exportedSettings: backup)
        try await waitUntilIdle(client)
        XCTAssertEqual(client.savedHosts?.first?.wake, 0)
        XCTAssertEqual(device.hostMetadataWrites.count, 1)
        XCTAssertEqual(device.hostMetadataWrites[0],
                       Data([0xB2, 1, 2, 0, 2, 0]) + device.hostAddress)
        client.capture() // Reconnect and read persisted metadata.
        try await waitUntilIdle(client)
        client.readSavedHosts()
        try await waitUntilIdle(client)
        XCTAssertEqual(client.savedHosts?.first?.wake, 0)
        device.loseHostAck = true
        client.editSavedHost(.priority(index: 0, priority: 2),
                             exportedSettings: backup)
        try await waitUntilIdle(client)
        XCTAssertNil(client.snapshot)
        XCTAssertNil(client.savedHosts)
        XCTAssertFalse(client.hostMetadataSupported)
        XCTAssertTrue(client.status.contains("uncertain"))
        XCTAssertEqual(device.hostMetadataWrites.count, 2)
    }

    func testMacSavedConsoleReadWithoutControlStaysReadOnly() async throws {
        let device = StatefulUSBDevice()
        device.hostReadEnabled = true
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        let backup = try XCTUnwrap(client.snapshot?.privateBackup)
        client.readSavedHosts()
        try await waitUntilIdle(client)
        XCTAssertEqual(client.savedHosts?.count, 1)
        XCTAssertFalse(client.hostMetadataSupported)
        client.editSavedHost(.priority(index: 0, priority: 2),
                             exportedSettings: backup)
        XCTAssertTrue(device.hostMetadataWrites.isEmpty)
    }

    func testMacFaceSequenceBackupReadAndUnsupportedFirmware() async throws {
        let device = StatefulUSBDevice()
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        client.readFaceSequences()
        try await waitUntilIdle(client)
        XCTAssertNil(client.faceSequenceArchive)
        XCTAssertTrue(client.status.contains("unavailable"))
        device.faceSequenceEnabled = true
        client.readFaceSequences()
        try await waitUntilIdle(client)
        let archive = try XCTUnwrap(client.faceSequenceArchive)
        let document = try HojaUSBFaceSequenceDocument(contents: archive)
        XCTAssertEqual(document.contents, archive)
        XCTAssertEqual(try HojaFaceSequenceBackup.decode(archive).replies[1]
            .value.steps[0].durationMs, 100)
        XCTAssertEqual(device.faceSequenceReads, 8)
        XCTAssertTrue(device.writes.isEmpty)
    }

    func testMacClientFaceSequenceSaveAndUncertainAck() async throws {
        let device = StatefulUSBDevice()
        device.faceSequenceEnabled = true
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        let settings = try XCTUnwrap(client.snapshot?.privateBackup)
        client.readFaceSequences()
        try await waitUntilIdle(client)
        let faces = try XCTUnwrap(client.faceSequenceArchive)
        let next = HojaFaceSequenceValue(triggerMask: 5,
            steps: [.init(faceMask: 4, durationMs: 120)])
        client.updateFaceSequence(profile: 1, value: next,
                                  exportedSettings: settings,
                                  exportedFaceArchive: faces)
        try await waitUntilIdle(client)
        XCTAssertEqual(client.snapshot?.privateBackup, settings)
        XCTAssertEqual(try HojaFaceSequenceBackup.decode(
            XCTUnwrap(client.faceSequenceArchive)).replies[1].value, next)
        XCTAssertEqual(device.faceSequenceWrites.count, 1)
        XCTAssertTrue(device.writes.isEmpty)

        let second = try XCTUnwrap(client.faceSequenceArchive)
        device.loseFaceAck = true
        client.updateFaceSequence(profile: 1,
            value: HojaFaceSequenceValue(triggerMask: 3,
                steps: [.init(faceMask: 2, durationMs: 100)]),
            exportedSettings: settings, exportedFaceArchive: second)
        try await waitUntilIdle(client)
        XCTAssertNil(client.snapshot)
        XCTAssertTrue(client.status.contains("uncertain"))
        XCTAssertEqual(device.faceSequenceWrites.count, 2)
    }

    func testMacClientExtendedMacroUsesV2CapabilityAndDurableReadback() async throws {
        let device = StatefulUSBDevice()
        device.faceSequenceEnabled = true
        device.faceSequenceV2Enabled = true
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        let settings = try XCTUnwrap(client.snapshot?.privateBackup)
        client.readFaceSequences()
        try await waitUntilIdle(client)
        let original = try XCTUnwrap(client.faceSequenceArchive)
        XCTAssertEqual(original[4], 2)
        let macro = HojaFaceSequenceValue(triggerMask: 9,
            steps: [.init(outputMask: 1 << 8, durationMs: 80),
                    .init(outputMask: 1 << 4, durationMs: 100)], extended: true)
        client.updateFaceSequence(profile: 1, value: macro,
                                  exportedSettings: settings,
                                  exportedFaceArchive: original)
        try await waitUntilIdle(client)
        XCTAssertEqual(client.snapshot?.privateBackup, settings)
        XCTAssertEqual(device.faceSequenceWrites.count, 1)
        XCTAssertEqual(device.faceSequenceWrites[0][1], 2)
        XCTAssertEqual(try HojaFaceSequenceBackup.decode(
            XCTUnwrap(client.faceSequenceArchive)).replies[1].value, macro)
        XCTAssertTrue(device.writes.isEmpty)
    }

    func testMacClientSingleButtonMacroUsesV3Capability() async throws {
        let device = StatefulUSBDevice()
        device.faceSequenceEnabled = true
        device.faceSequenceV2Enabled = true
        device.faceSequenceV3Enabled = true
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.capture()
        try await waitUntilIdle(client)
        let settings = try XCTUnwrap(client.snapshot?.privateBackup)
        client.readFaceSequences()
        try await waitUntilIdle(client)
        let original = try XCTUnwrap(client.faceSequenceArchive)
        XCTAssertEqual(original[4], 3)
        let macro = HojaFaceSequenceValue(triggerMask: 1,
            steps: [.init(outputMask: 1 << 8, durationMs: 80)],
            extended: true, singleTrigger: true)
        client.updateFaceSequence(profile: 1, value: macro,
                                  exportedSettings: settings,
                                  exportedFaceArchive: original)
        try await waitUntilIdle(client)
        XCTAssertEqual(device.faceSequenceWrites.count, 1)
        XCTAssertEqual(device.faceSequenceWrites[0][1], 3)
        XCTAssertEqual(try HojaFaceSequenceBackup.decode(
            XCTUnwrap(client.faceSequenceArchive)).replies[1].value, macro)
        XCTAssertTrue(device.writes.isEmpty)
    }

    func testMacInputMonitorPublishesAndStopsWithoutSettingsWrites() async throws {
        let device = StatefulUSBDevice()
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        client.monitorInputs(for: 2, focusedInputCode: 11)
        let deadline = Date().addingTimeInterval(3)
        while client.liveRawInput == nil {
            guard Date() < deadline else { throw HojaProtocolError.invalidState }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(client.liveRawInput?.pressedInputs, ["South"])
        XCTAssertEqual(client.liveRawInput?.triggerTravel.first, 60)
        XCTAssertEqual(client.liveRawInput?.focusedValue, 2048)
        XCTAssertEqual(client.monitoredFocusCode, 11)
        XCTAssertNotNil(client.streamTiming)
        XCTAssertGreaterThan(client.streamTiming?.samples ?? 0, 0)
        client.stopInputMonitor()
        while client.monitoring {
            guard Date() < deadline else { throw HojaProtocolError.invalidState }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNil(client.liveInput) // A stale highlight is never shown as live.
        XCTAssertNil(client.monitoredFocusCode)
        XCTAssertEqual(device.focusRequests, [Data([5, 1, 11])])
        XCTAssertTrue(device.writes.isEmpty)
    }

    func testPhysicalPickerReceivesBriefRawPressBeforeRateWindow() async throws {
        let device = StatefulUSBDevice()
        device.rawPressScript = [false, true, false]
        let client = HojaUSBReadClient(makeSettingsTransport: { device.connection() })
        var picker = HojaLiveControlPicker()
        var selected: GCUVisualControl?
        let observation = client.$liveRawInput.sink { report in
            if let report, let control = picker.observe(report) { selected = control }
        }
        defer { observation.cancel() }
        client.monitorInputs(for: 2, publishEveryRawReport: true)
        let deadline = Date().addingTimeInterval(2)
        while selected == nil {
            guard Date() < deadline else { throw HojaProtocolError.invalidState }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTAssertEqual(selected, .a)
        client.stopInputMonitor()
        while client.monitoring {
            guard Date() < deadline else { throw HojaProtocolError.invalidState }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTAssertTrue(device.writes.isEmpty)
    }
}
#endif
