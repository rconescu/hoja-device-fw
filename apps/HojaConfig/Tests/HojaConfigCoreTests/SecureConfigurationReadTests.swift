import Foundation
import XCTest
@testable import HojaConfigCore

final class SecureConfigurationReadTests: XCTestCase {
    private let firmware = HojaFirmwarePair(rp2040: 1798360006, esp32: 0xB005)

    private func blocks() -> [HojaConfigBlock: Data] {
        var values = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: $0.rawValue, count: $0.byteCount))
        })
        values[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        return values
    }

    func testTwoFullPassesProduceBoundPrivateArchive() throws {
        let expected = blocks()
        var reader = HojaSecureConfigurationRead()
        XCTAssertEqual(reader.nextBlock, .gamepad)
        XCTAssertEqual(reader.completedBlocks, 0)
        XCTAssertEqual(HojaSecureConfigurationRead.totalBlocks, 18)
        XCTAssertThrowsError(try reader.archive(firmware: firmware))
        for pass in 0..<2 {
            for block in HojaConfigBlock.allCases {
                XCTAssertEqual(reader.nextBlock, block, "pass \(pass)")
                try reader.accept(block: block, bytes: expected[block]!)
            }
            XCTAssertEqual(reader.complete, pass == 1)
            XCTAssertEqual(reader.completedBlocks, (pass + 1) * 9)
        }
        XCTAssertNil(reader.nextBlock)
        let archive = try reader.archive(firmware: firmware)
        let decoded = try HojaBoundConfigurationBackup.decode(archive)
        XCTAssertEqual(decoded.firmware, firmware)
        XCTAssertEqual(decoded.blocks, expected)
        XCTAssertThrowsError(try reader.accept(block: .gamepad, bytes: expected[.gamepad]!))
    }

    func testWrongOrderLengthOrSecondPassChangeFailsClosed() throws {
        let expected = blocks()
        var reader = HojaSecureConfigurationRead()
        XCTAssertThrowsError(try reader.accept(block: .input, bytes: expected[.input]!))
        XCTAssertEqual(reader.nextBlock, .gamepad)
        XCTAssertThrowsError(try reader.accept(block: .gamepad, bytes: Data(repeating: 0, count: 63)))
        XCTAssertEqual(reader.nextBlock, .gamepad)
        for block in HojaConfigBlock.allCases {
            try reader.accept(block: block, bytes: expected[block]!)
        }
        var changed = expected[.gamepad]!
        changed[8] ^= 1
        XCTAssertThrowsError(try reader.accept(block: .gamepad, bytes: changed))
        XCTAssertEqual(reader.nextBlock, .gamepad)
        XCTAssertThrowsError(try reader.archive(firmware: firmware))
    }

    func testInvalidDeviceBindingFailsOnlyAtArchive() throws {
        var expected = blocks()
        expected[.gamepad]!.replaceSubrange(2..<8, with: Data(repeating: 0, count: 6))
        var reader = HojaSecureConfigurationRead()
        for _ in 0..<2 {
            for block in HojaConfigBlock.allCases {
                try reader.accept(block: block, bytes: expected[block]!)
            }
        }
        XCTAssertTrue(reader.complete)
        XCTAssertThrowsError(try reader.archive(firmware: firmware))
    }

    func testAllNineBlocksThroughAuthenticatedChunkCodec() throws {
        let expected = blocks()
        var codec = try HojaSecureBLEFrame(authenticatedNonce:
            Data([1, 2, 3, 4, 5, 6, 7, 8]))
        var snapshot = HojaSecureConfigurationRead()
        var chunkCount = 0
        for _ in 0..<2 {
            for block in HojaConfigBlock.allCases {
                let source = expected[block]!
                let crc = HojaProfileSnapshotReader.crc32(source)
                var assembler = HojaSecureConfigBlockReader(block: block.rawValue)
                for offset in stride(from: 0, to: source.count, by: 32) {
                    let part = UInt8(offset / 32)
                    let request = try codec.encode(.configChunk(block: block.rawValue,
                                                                part: part))
                    let bytes = Data(source.dropFirst(offset).prefix(32))
                    let reply = request + Data([0, UInt8(truncatingIfNeeded: source.count),
                                                UInt8(truncatingIfNeeded: source.count >> 8)]) +
                                Data((0..<4).map { UInt8(truncatingIfNeeded: crc >> ($0 * 8)) }) +
                                Data([UInt8(bytes.count)]) + bytes
                    let chunk = try HojaSecureBLEFrame.parseConfigChunk(reply, matches: request)
                    if let complete = try assembler.append(chunk) {
                        try snapshot.accept(block: block, bytes: complete)
                    }
                    chunkCount += 1
                }
            }
        }
        XCTAssertEqual(chunkCount, 240)
        XCTAssertEqual(try HojaBoundConfigurationBackup.decode(
            snapshot.archive(firmware: firmware)).blocks, expected)
    }
}
