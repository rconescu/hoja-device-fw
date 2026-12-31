import Foundation
import HojaConfigCore
import XCTest

final class FaceSequenceV5SnapshotTests: XCTestCase {
    private func record() -> Data {
        var bytes = Data(repeating: 0, count: 156)
        bytes.replaceSubrange(0..<6, with: [0x46, 0x45, 0x53, 0x51, 5, 0])
        return bytes
    }

    private func u32(_ value: UInt32) -> [UInt8] {
        [UInt8(truncatingIfNeeded: value), UInt8(truncatingIfNeeded: value >> 8),
         UInt8(truncatingIfNeeded: value >> 16), UInt8(truncatingIfNeeded: value >> 24)]
    }

    func testExactV5SnapshotAndPrivateArchive() throws {
        let saved = record()
        let crc = crc32(saved)
        var reader = HojaFaceSequenceV5SnapshotReader()
        XCTAssertEqual(reader.request, Data([0xB5, 5, 2]))
        try XCTAssertNil(reader.accept(Data([0xB5, 5, 2, 0, 156, 0] + u32(crc))))
        var recovered: Data?
        for part in 0..<5 {
            let offset = part * 32
            let count = min(32, saved.count - offset)
            XCTAssertEqual(reader.request, Data([0xB5, 5, 3, UInt8(part)]))
            var reply = Data([0xB5, 5, 3, 0, UInt8(part), UInt8(count)] + u32(crc))
            reply.append(saved[offset..<(offset + count)])
            if part == 1 { reply.append(Data(repeating: 0, count: 64 - reply.count)) }
            recovered = try reader.accept(reply)
        }
        XCTAssertEqual(recovered, saved)
        XCTAssertNil(reader.request)
        let backup = try HojaFaceSequenceV5Backup(
            firmware: .init(rp2040: 1798534809, esp32: 0xB005),
            deviceMAC: Data([1, 2, 3, 4, 5, 6]), record: saved)
        XCTAssertEqual(try HojaFaceSequenceV5Backup.decode(backup.encode()), backup)
        var corrupted = backup.encode()
        corrupted[27] ^= 1
        XCTAssertThrowsError(try HojaFaceSequenceV5Backup.decode(corrupted))
    }

    func testLegacyAndCorruptedFramesAreRejected() throws {
        var reader = HojaFaceSequenceV5SnapshotReader()
        XCTAssertThrowsError(try reader.accept(Data([0xB5, 5, 2, 1, 0, 0, 0, 0, 0, 0])))
        var wrongVersion = record()
        wrongVersion[4] = 4
        XCTAssertFalse(HojaFaceSequenceV5SnapshotReader.validRecord(wrongVersion))
        var badCount = record()
        badCount[152] = 1
        XCTAssertFalse(HojaFaceSequenceV5SnapshotReader.validRecord(badCount))
        let saved = record()
        let crc = crc32(saved)
        reader = HojaFaceSequenceV5SnapshotReader()
        try XCTAssertNil(reader.accept(Data([0xB5, 5, 2, 0, 156, 0] + u32(crc))))
        XCTAssertThrowsError(try reader.accept(Data([0xB5, 5, 3, 0, 1, 32] +
                                                 u32(crc) + Array(saved.prefix(32)))))
        reader = HojaFaceSequenceV5SnapshotReader()
        try XCTAssertNil(reader.accept(Data([0xB5, 5, 2, 0, 156, 0] + u32(crc ^ 1))))
        for part in 0..<4 {
            let offset = part * 32
            let reply = Data([0xB5, 5, 3, 0, UInt8(part), 32] + u32(crc ^ 1) +
                             Array(saved[offset..<(offset + 32)]))
            try XCTAssertNil(reader.accept(reply))
        }
        let tail = Data([0xB5, 5, 3, 0, 4, 28] + u32(crc ^ 1) + Array(saved[128..<156]))
        XCTAssertThrowsError(try reader.accept(tail))
    }

    private func crc32(_ bytes: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in bytes {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = (crc >> 1) ^ (crc & 1 == 0 ? 0 : 0xEDB88320)
            }
        }
        return ~crc
    }
}
