import Foundation
import XCTest
@testable import HojaConfigCore

final class ConfigurationBlocksTests: XCTestCase {
    func testStaticFirmwareIdentityUsesSameStrictChunks() throws {
        var device = Data(repeating: 0, count: 802)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        device.replaceSubrange(704..<708, with: Data([0x56, 0x22, 0x2d, 0x6b]))
        var radio = Data(repeating: 0, count: 63)
        radio.replaceSubrange(0..<9, with: Data("ESP32 HCI".utf8))
        radio.replaceSubrange(25..<27, with: Data([0x05, 0xb0]))
        XCTAssertEqual(try HojaFirmwarePair.decode(device: device, bluetooth: radio).esp32,
                       0xB005)
        var reader = HojaStaticBlockReader(block: .bluetooth)
        XCTAssertEqual(HojaStaticBlock.bluetooth.readRequest, Data([0x03, 6]))
        XCTAssertNil(try reader.accept(Data([0x03, 6, 32, 0]) + radio.prefix(32)))
        XCTAssertNil(try reader.accept(Data([0x03, 6, 31, 1]) + radio.suffix(31)))
        XCTAssertEqual(try reader.accept(Data([0x03, 6, 0, 0xff])), radio)
        XCTAssertThrowsError(try reader.accept(Data([0x03, 6, 0, 0xff])))
        XCTAssertEqual(HojaStaticBlock.analog.readRequest, Data([0x03, 2]))
        var analogReader = HojaStaticBlockReader(block: .analog)
        XCTAssertNil(try analogReader.accept(Data([0x03, 2, 1, 0, 0x4f])))
        XCTAssertEqual(try analogReader.accept(Data([0x03, 2, 0, 0xff])), Data([0x4f]))
        var invalid = radio
        invalid[0] = 0
        XCTAssertThrowsError(try HojaFirmwarePair.decode(device: device, bluetooth: invalid))
    }

    func testLeviathanPresentationKeepsExistingFirmwareIdentity() throws {
        var device = Data(repeating: 0, count: 802)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        var radio = Data(repeating: 0, count: 63)
        radio.replaceSubrange(0..<5, with: Data("ESP32".utf8))
        radio[25] = 0x05
        radio[26] = 0xB0
        for version in [UInt32(1798534805), 1798534806] {
            for byte in 0..<4 {
                device[704 + byte] = UInt8(truncatingIfNeeded: version >> (byte * 8))
            }
            XCTAssertEqual(try HojaFirmwarePair.decode(device: device, bluetooth: radio),
                           HojaFirmwarePair(rp2040: version, esp32: 0xB005))
        }
        device.replaceSubrange(0..<5, with: Data("Levia".utf8))
        XCTAssertThrowsError(try HojaFirmwarePair.decode(device: device, bluetooth: radio),
                             "The visible brand must not become a USB identity alias")
    }
    func testEveryManufacturerBlockRoundTrips() throws {
        for block in HojaConfigBlock.allCases {
            let original = Data((0..<block.byteCount).map { UInt8($0 & 0xff) })
            let writes = try HojaBlockWriter.packets(block: block, bytes: original)
            XCTAssertEqual(writes.last, Data([0x02, block.rawValue, 0, 0xff]))
            XCTAssertEqual(writes.count, (block.byteCount + 31) / 32 + 1)
            var reader = HojaBlockReader(block: block)
            for packet in writes.dropLast() {
                var response = packet
                response[0] = 0x01
                XCTAssertNil(try reader.accept(response))
            }
            XCTAssertEqual(try reader.accept(Data([0x01, block.rawValue, 0, 0xff])), original)
        }
    }

    func testTornAndConflictingReadsFailClosed() throws {
        var reader = HojaBlockReader(block: .gamepad)
        XCTAssertThrowsError(try reader.accept(Data([0x01, 0, 0, 0xff])))
        let chunk = Data([0x01, 0, 32, 0]) + Data(repeating: 7, count: 32)
        XCTAssertNil(try reader.accept(chunk))
        XCTAssertNil(try reader.accept(chunk))
        var conflict = chunk
        conflict[4] = 8
        XCTAssertThrowsError(try reader.accept(conflict))
        XCTAssertThrowsError(try reader.accept(Data([0x01, 0, 33, 0]) + Data(repeating: 1, count: 33)))
        XCTAssertThrowsError(try reader.accept(Data([0x01, 0, 1, 2, 9])))
    }

    func testWriteGuardAndSaveCommand() throws {
        XCTAssertThrowsError(try HojaBlockWriter.packets(block: .imu, bytes: Data(repeating: 0, count: 31)))
        XCTAssertEqual(HojaBlockWriter.saveAll, Data([0x04, 0, 0xff, 0xff]))
        XCTAssertEqual(HojaConfigBlock.input.readRequest, Data([0x01, 8]))
    }
}
