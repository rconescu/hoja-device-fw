import Foundation
import XCTest
@testable import HojaConfigCore

private final class SimulatedHostUSB: HojaUSBHostSelectionTransport,
                                      HojaUSBHostMetadataTransport {
    var requests: [Data] = []
    var replies: [Data] = []
    var selections: [Data] = []
    var selected: UInt8 = 0
    var loseSelectionAck = false
    var changedSecondPass = false
    var corruptPadding = false
    var reject = false
    var metadataWrites: [Data] = []
    var loseMetadataAck = false
    var alterOtherHostOnWrite = false
    var types: [UInt8] = [2, 2]
    var wakes: [UInt8] = [2, 2]
    var profiles: [UInt8] = [1, 1]
    var priorities: [UInt8] = [0, 1]
    var confirmations: [UInt8] = [2, 2]
    var supportControl = true
    var malformedControlProbe = false

    func sendReadRequest(_ request: Data) throws {
        requests.append(request)
        if request == HojaUSBHostControlCapability.request {
            if supportControl {
                let reply = Data([0xB2, 1, 0, malformedControlProbe ? 1 : 0, 0xFF])
                replies.append(reply + Data(repeating: 0, count: 59))
            }
            return
        }
        if request.count == 2 {
            let data: Data
            if request[0] == 1, let block = HojaConfigBlock(rawValue: request[1]) {
                var value = Data(repeating: block.rawValue + 1, count: block.byteCount)
                if block == .gamepad {
                    value.replaceSubrange(2..<8, with: Data([1, 2, 3, 4, 5, 6]))
                }
                data = value
            } else if request == Data([3, 0]) {
                var value = Data(repeating: 0, count: 802)
                value.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
                value.replaceSubrange(704..<708, with: Data([0xD3, 0x2C, 0x35, 0x6B]))
                value[708] = 7
                data = value
            } else if request == Data([3, 2]) {
                data = Data([0x4F])
            } else if request == Data([3, 6]) {
                var value = Data(repeating: 0, count: 63)
                value.replaceSubrange(0..<5, with: Data("ESP32".utf8))
                value[25] = 5
                value[26] = 0xB0
                data = value
            } else { throw HojaProtocolError.invalidState }
            for offset in stride(from: 0, to: data.count, by: 32) {
                let count = min(32, data.count - offset)
                replies.append(Data([request[0], request[1], UInt8(count),
                                     UInt8(offset / 32)]) + data[offset..<(offset + count)])
            }
            replies.append(Data([request[0], request[1], 0, 0xFF]))
            return
        }
        guard !reject, request.count == 3, request[0] == 0xB1,
              request[1] == 1 else { throw HojaProtocolError.invalidState }
        let index = request[2]
        let packet: Data
        if index == 0xFF {
            packet = Data([0xB1, 1, 0, 2, selected, 0xFF]) +
                     Data(repeating: 0, count: 11)
        } else {
            guard index < 2 else { throw HojaProtocolError.invalidState }
            var address = Data([1, 2, 3, 4, 5, index + 6])
            if changedSecondPass && requests.count > 3 && index == 0 {
                address[0] ^= 1
            }
            let slot = Int(index)
            packet = Data([0xB1, 1, 0, 2, selected, index]) + address +
                     Data([types[slot], wakes[slot], profiles[slot],
                           priorities[slot], confirmations[slot]])
        }
        var padded = packet + Data(repeating: 0, count: 64 - packet.count)
        if corruptPadding { padded[63] = 1 }
        replies.append(padded)
    }

    func receivePacket(timeoutMs: Int) throws -> Data? {
        replies.isEmpty ? nil : replies.removeFirst()
    }

    func sendHostSelectionRequest(_ request: Data) throws {
        guard request.count == 4 || request.count == 10,
              request.prefix(3) == Data([0xB2, 1, 1]),
              request[3] == 0xFF || request[3] < 2 else {
            throw HojaProtocolError.invalidState
        }
        selections.append(request)
        selected = request[3]
        if !loseSelectionAck {
            let ack = Data([0xB2, 1, 1, 0, selected])
            replies.append(ack + Data(repeating: 0, count: 64 - ack.count))
        }
    }

    func sendHostMetadataRequest(_ request: Data) throws {
        guard request.count >= 10, request.prefix(2) == Data([0xB2, 1]),
              (2...5).contains(request[2]), request[3] < 2 else {
            throw HojaProtocolError.invalidState
        }
        let slot = Int(request[3])
        let address = Data([1, 2, 3, 4, 5, request[3] + 6])
        let prefix = request[2] == 2 ? 6 : request[2] == 3 || request[2] == 5 ? 5 : 4
        guard request.count == prefix + 6,
              Data(request.suffix(6)) == address else {
            throw HojaProtocolError.invalidState
        }
        metadataWrites.append(request)
        switch request[2] {
        case 2:
            if types[slot] != request[4] || confirmations[slot] == 0 {
                confirmations[slot] = 1 // Owner assertion, not USB evidence.
            }
            types[slot] = request[4]
            wakes[slot] = request[5]
        case 3: profiles[slot] = request[4]
        case 4:
            types[slot] = 0
            wakes[slot] = 0
            confirmations[slot] = 0
        case 5: priorities[slot] = request[4]
        default: throw HojaProtocolError.invalidState
        }
        if alterOtherHostOnWrite { priorities[1 - slot] ^= 1 }
        if !loseMetadataAck {
            let ack = Data([0xB2, 1, request[2], 0, request[3]])
            replies.append(ack + Data(repeating: 0, count: 59))
        }
    }
}

final class USBHostReadWorkflowTests: XCTestCase {
    func testOptionalB2CapabilityProbe() throws {
        let supported = SimulatedHostUSB()
        try HojaUSBHostControlCapability.probe(on: supported)
        XCTAssertEqual(supported.requests, [HojaUSBHostControlCapability.request])
        let rejected = SimulatedHostUSB()
        rejected.malformedControlProbe = true
        XCTAssertThrowsError(try HojaUSBHostControlCapability.probe(on: rejected))
        let absent = SimulatedHostUSB()
        absent.supportControl = false
        XCTAssertThrowsError(try HojaUSBHostControlCapability.probe(on: absent))
    }
    func testGuardedUSBHostSelectionAndLostAck() throws {
        let usb = SimulatedHostUSB()
        let snapshot = try HojaUSBReadWorkflow.capture(from: usb)
        let before = try HojaUSBHostReadWorkflow.capture(from: usb)
        let after = try HojaUSBHostSelectionWorkflow.perform(
            on: usb, expectedFirmware: snapshot.firmware,
            expectedSettings: snapshot.privateBackup, expectedHosts: before,
            selected: 1)
        XCTAssertEqual(after.first?.selected, 1)
        XCTAssertEqual(usb.selections.count, 1)
        XCTAssertEqual(usb.selections[0], Data([0xB2, 1, 1, 1, 1, 2, 3, 4, 5, 7]))
        XCTAssertThrowsError(try HojaUSBHostSelectionWorkflow.perform(
            on: usb, expectedFirmware: snapshot.firmware,
            expectedSettings: snapshot.privateBackup, expectedHosts: before,
            selected: 0))
        XCTAssertEqual(usb.selections.count, 1)
        let lost = SimulatedHostUSB()
        let lostSnapshot = try HojaUSBReadWorkflow.capture(from: lost)
        let lostBefore = try HojaUSBHostReadWorkflow.capture(from: lost)
        lost.loseSelectionAck = true
        XCTAssertThrowsError(try HojaUSBHostSelectionWorkflow.perform(
            on: lost, expectedFirmware: lostSnapshot.firmware,
            expectedSettings: lostSnapshot.privateBackup, expectedHosts: lostBefore,
            selected: 1))
        XCTAssertEqual(lost.selected, 1)
        XCTAssertEqual(lost.selections.count, 1)
    }
    func testTwoPassUSBHostRead() throws {
        let usb = SimulatedHostUSB()
        let hosts = try HojaUSBHostReadWorkflow.capture(from: usb)
        XCTAssertEqual(hosts.count, 2)
        XCTAssertEqual(hosts[0].consoleType, 2)
        XCTAssertEqual(hosts[1].priority, 1)
        XCTAssertEqual(usb.requests.count, 6)
        XCTAssertTrue(usb.requests.allSatisfy { $0.count == 3 && $0[0] == 0xB1 })
    }

    func testChangedHostsCorruptPaddingAndUnsupportedFirmwareFailClosed() {
        let changed = SimulatedHostUSB()
        changed.changedSecondPass = true
        XCTAssertThrowsError(try HojaUSBHostReadWorkflow.capture(from: changed))
        let padded = SimulatedHostUSB()
        padded.corruptPadding = true
        XCTAssertThrowsError(try HojaUSBHostReadWorkflow.capture(from: padded))
        let unsupported = SimulatedHostUSB()
        unsupported.reject = true
        XCTAssertThrowsError(try HojaUSBHostReadWorkflow.capture(from: unsupported))
    }

    func testGuardedUSBHostClassificationProfileAndPriority() throws {
        let usb = SimulatedHostUSB()
        let settings = try HojaUSBReadWorkflow.capture(from: usb)
        let original = try HojaUSBHostReadWorkflow.capture(from: usb)
        let noWake = try HojaUSBHostMetadataWorkflow.perform(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup, expectedHosts: original,
            change: .classification(index: 0, consoleType: 2, wake: 0))
        XCTAssertEqual(noWake[0].wake, 0)
        let linked = try HojaUSBHostMetadataWorkflow.perform(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup, expectedHosts: noWake,
            change: .profile(index: 0, profile: 2))
        XCTAssertEqual(linked[0].profile, 2)
        let ordered = try HojaUSBHostMetadataWorkflow.perform(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup, expectedHosts: linked,
            change: .priority(index: 0, priority: 3))
        XCTAssertEqual(ordered[0].priority, 3)
        let cleared = try HojaUSBHostMetadataWorkflow.perform(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup, expectedHosts: ordered,
            change: .classification(index: 0, consoleType: 0, wake: 0))
        XCTAssertEqual(cleared[0].consoleType, 0)
        XCTAssertEqual(usb.metadataWrites.map { $0[2] }, [2, 3, 5, 4])
        XCTAssertTrue(usb.selections.isEmpty)
    }

    func testUnconfirmedHostBecomesOwnerClassifiedWithoutInventingUSBEvidence() throws {
        let usb = SimulatedHostUSB()
        usb.types[0] = 0
        usb.wakes[0] = 0
        usb.confirmations[0] = 0
        let settings = try HojaUSBReadWorkflow.capture(from: usb)
        let before = try HojaUSBHostReadWorkflow.capture(from: usb)
        let after = try HojaUSBHostMetadataWorkflow.perform(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup, expectedHosts: before,
            change: .classification(index: 0, consoleType: 2, wake: 2))
        XCTAssertEqual(after[0].consoleType, 2)
        XCTAssertEqual(after[0].wake, 2)
        XCTAssertEqual(after[0].confirmation, 1)
        XCTAssertEqual(usb.metadataWrites.count, 1)
    }

    func testGuardedUSBHostMetadataFailsClosedBeforeAndAfterWrite() throws {
        let stale = SimulatedHostUSB()
        let settings = try HojaUSBReadWorkflow.capture(from: stale)
        let hosts = try HojaUSBHostReadWorkflow.capture(from: stale)
        stale.priorities[1] = 3
        XCTAssertThrowsError(try HojaUSBHostMetadataWorkflow.perform(
            on: stale, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup, expectedHosts: hosts,
            change: .profile(index: 0, profile: 2))) { error in
            XCTAssertEqual(error as? HojaUSBHostMetadataError, .preflight)
        }
        XCTAssertTrue(stale.metadataWrites.isEmpty)
        for fault in 0..<2 {
            let usb = SimulatedHostUSB()
            let current = try HojaUSBReadWorkflow.capture(from: usb)
            let before = try HojaUSBHostReadWorkflow.capture(from: usb)
            usb.loseMetadataAck = fault == 0
            usb.alterOtherHostOnWrite = fault == 1
            XCTAssertThrowsError(try HojaUSBHostMetadataWorkflow.perform(
                on: usb, expectedFirmware: current.firmware,
                expectedSettings: current.privateBackup, expectedHosts: before,
                change: .priority(index: 0, priority: 3))) { error in
                XCTAssertEqual(error as? HojaUSBHostMetadataError, .uncertain)
            }
            XCTAssertEqual(usb.metadataWrites.count, 1)
        }
    }
}
