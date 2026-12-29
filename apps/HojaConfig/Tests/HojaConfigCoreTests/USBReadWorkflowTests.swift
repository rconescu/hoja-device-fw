import Foundation
import XCTest
@testable import HojaConfigCore

private final class SimulatedUSB: HojaUSBReadTransport {
    var requests: [Data] = []
    var replies: [Data] = []
    var corruptSecondPass = false
    var rejectRequest = false
    var padToUSBReport = false
    let blocks: [HojaConfigBlock: Data]
    let statics: [HojaStaticBlock: Data]
    private var readCount: [UInt8: Int] = [:]

    init() {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: UInt8($0.rawValue + 1), count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        self.blocks = blocks
        var device = Data(repeating: 0, count: 802)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        device.replaceSubrange(704..<708, with: Data([0xD3, 0x2C, 0x35, 0x6B]))
        device[708] = 7
        var radio = Data(repeating: 0, count: 63)
        radio.replaceSubrange(0..<5, with: Data("ESP32".utf8))
        radio[25] = 5
        radio[26] = 0xB0
        statics = [.device: device, .analog: Data([0x4F]), .bluetooth: radio]
    }

    func sendReadRequest(_ request: Data) throws {
        requests.append(request)
        guard !rejectRequest, request.count == 2 else {
            throw HojaProtocolError.invalidState
        }
        let key = request[0] << 4 | request[1]
        readCount[key, default: 0] += 1
        var bytes: Data
        if request[0] == 3, let block = HojaStaticBlock(rawValue: request[1]),
           let available = statics[block] { bytes = available }
        else if request[0] == 1, let block = HojaConfigBlock(rawValue: request[1]),
                let available = blocks[block] { bytes = available }
        else { throw HojaProtocolError.invalidState }
        if corruptSecondPass && request == HojaConfigBlock.hover.readRequest &&
            readCount[key] == 2 { bytes[10] ^= 1 }
        replies.append(Data([255]) + Data(repeating: 0, count: 63)) // live input interleave
        for offset in stride(from: 0, to: bytes.count, by: 32) {
            let length = min(32, bytes.count - offset)
            let chunk = Data([request[0], request[1], UInt8(length), UInt8(offset / 32)]) +
                        bytes.subdata(in: offset..<(offset + length))
            replies.append(padToUSBReport ? chunk + Data(repeating: 0, count: 64 - chunk.count) : chunk)
        }
        let terminal = Data([request[0], request[1], 0, 255])
        replies.append(padToUSBReport ? terminal + Data(repeating: 0, count: 60) : terminal)
    }

    func receivePacket(timeoutMs: Int) throws -> Data? {
        replies.isEmpty ? nil : replies.removeFirst()
    }
}

final class USBReadWorkflowTests: XCTestCase {
    func testStatefulReadOnlySnapshotAndInterleavedInput() throws {
        let usb = SimulatedUSB()
        let snapshot = try HojaUSBReadWorkflow.capture(from: usb)
        XCTAssertEqual(snapshot.firmware.esp32, 0xB005)
        XCTAssertTrue(snapshot.device.mechanicalTriggers)
        XCTAssertTrue(snapshot.analog.invertAllowed)
        XCTAssertEqual(try HojaBoundConfigurationBackup.decode(snapshot.privateBackup).blocks,
                       usb.blocks)
        XCTAssertEqual(usb.requests.count, 3 + 2 * HojaConfigBlock.allCases.count)
        XCTAssertTrue(usb.requests.allSatisfy { $0.count == 2 && ($0[0] == 1 || $0[0] == 3) })
    }

    func testSecondPassCorruptionAndRequestFailureFailClosed() {
        let corrupted = SimulatedUSB()
        corrupted.corruptSecondPass = true
        XCTAssertThrowsError(try HojaUSBReadWorkflow.capture(from: corrupted))
        let rejected = SimulatedUSB()
        rejected.rejectRequest = true
        XCTAssertThrowsError(try HojaUSBReadWorkflow.capture(from: rejected))
    }

    func testPaddedTinyUSBReportsAndNonzeroPadding() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        XCTAssertNoThrow(try HojaUSBReadWorkflow.capture(from: usb))
        let bad = SimulatedUSB()
        bad.padToUSBReport = true
        try bad.sendReadRequest(HojaStaticBlock.device.readRequest)
        bad.replies[1][63] = 1
        XCTAssertThrowsError(try HojaUSBReadWorkflow.capture(from: bad))
    }
}
