import Foundation
import XCTest
@testable import HojaConfigCore

private final class SimulatedHostUSB: HojaUSBHostSelectionTransport {
    var requests: [Data] = []
    var replies: [Data] = []
    var selections: [Data] = []
    var selected: UInt8 = 0
    var loseSelectionAck = false
    var changedSecondPass = false
    var corruptPadding = false
    var reject = false

    func sendReadRequest(_ request: Data) throws {
        requests.append(request)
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
            packet = Data([0xB1, 1, 0, 2, selected, index]) + address +
                     Data([2, 2, 1, index, 2])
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
}

final class USBHostReadWorkflowTests: XCTestCase {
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
}
