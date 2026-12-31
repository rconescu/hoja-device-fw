import Foundation
import HojaConfigCore
import XCTest

final class FaceSequenceV5SnapshotTests: XCTestCase {
    func testLegacyMigrationMetadataRejectsV5AndMalformedReplies() throws {
        let legacy = Data([0xB5, 5, 2, 1, 152, 0, 1, 2, 3, 4])
        let parsed = try HojaFaceSequenceV5LegacyState(packet: legacy)
        XCTAssertEqual(parsed.length, 152)
        XCTAssertEqual(parsed.crc, 0x04030201)
        XCTAssertEqual(try HojaFaceSequenceV5LegacyState(
            packet: Data([0xB5, 5, 2, 2, 0, 0, 0, 0, 0, 0])).length, 0)
        XCTAssertThrowsError(try HojaFaceSequenceV5LegacyState(
            packet: Data([0xB5, 5, 2, 0, 156, 0, 1, 2, 3, 4])))
        XCTAssertThrowsError(try HojaFaceSequenceV5LegacyState(
            packet: Data([0xB5, 5, 2, 2, 0, 0, 1, 0, 0, 0])))
        XCTAssertThrowsError(try HojaFaceSequenceV5LegacyState(
            packet: legacy + Data([0xFF])))
    }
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

    func testPrivateV5RestoreRequiresMatchingDeviceFirmwareAndHardwareModes() throws {
        let legacy = (0..<4).map { _ in
            HojaFaceSequenceValue(triggerMask: 0, steps: [])
        }
        let current = try HojaV5MacroRecord(legacy: legacy, assignments: []).encode()
        var previousLegacy = legacy
        previousLegacy[2] = HojaFaceSequenceValue(triggerMask: 3,
            steps: [.init(faceMask: 1, durationMs: 100)])
        let changed = try HojaV5MacroRecord(legacy: previousLegacy, assignments: [
            .init(profile: 1, mode: .wiiNunchuk, triggerCode: 0,
                  steps: [.init(digitalMask: 1 << 1, durationMs: 100)])
        ]).encode()
        let firmware = HojaFirmwarePair(rp2040: 1798534809, esp32: 0xB005)
        let mac = Data([1, 2, 3, 4, 5, 6])
        func archive(_ record: Data, _ firmware: HojaFirmwarePair,
                     _ mac: Data) throws -> Data {
            try HojaFaceSequenceV5Backup(firmware: firmware,
                                         deviceMAC: mac, record: record).encode()
        }
        let live = try archive(current, firmware, mac)
        let prior = try archive(changed, firmware, mac)
        let restored = try HojaFaceSequenceV5Restore.target(
            importedArchive: prior, currentArchive: live,
            allowedModes: [.wiiNunchuk])
        XCTAssertEqual(restored.assignments.count, 1)
        XCTAssertEqual(restored.legacy, previousLegacy)
        XCTAssertThrowsError(try HojaFaceSequenceV5Restore.target(
            importedArchive: live, currentArchive: live,
            allowedModes: [.wiiNunchuk]))
        XCTAssertThrowsError(try HojaFaceSequenceV5Restore.target(
            importedArchive: prior, currentArchive: live,
            allowedModes: [.switchPro]))
        XCTAssertThrowsError(try HojaFaceSequenceV5Restore.target(
            importedArchive: archive(changed, firmware,
                                     Data([6, 5, 4, 3, 2, 1])),
            currentArchive: live, allowedModes: [.wiiNunchuk]))
        XCTAssertThrowsError(try HojaFaceSequenceV5Restore.target(
            importedArchive: archive(changed,
                                     .init(rp2040: 1798534810, esp32: 0xB005), mac),
            currentArchive: live, allowedModes: [.wiiNunchuk]))
        var corrupt = prior
        corrupt[30] ^= 1
        XCTAssertThrowsError(try HojaFaceSequenceV5Restore.target(
            importedArchive: corrupt, currentArchive: live,
            allowedModes: [.wiiNunchuk]))
    }

    func testModeSpecificRecordCodecAndProtectedOutputPolicy() throws {
        let legacy = (0..<4).map { _ in HojaFaceSequenceValue(triggerMask: 0, steps: []) }
        for mode in HojaV5Mode.allCases {
            XCTAssertEqual(Set(mode.digitalOutputChoices.map(\.code)), mode.digitalCodes)
            XCTAssertEqual(Set(mode.analogOutputChoices.map(\.code)), mode.analogCodes)
            let digital = try XCTUnwrap(mode.digitalCodes.min())
            let analog = mode.analogCodes.min()
            let assignment = HojaV5MacroAssignment(
                profile: 1, mode: mode, triggerCode: UInt8(digital),
                steps: [.init(digitalMask: UInt64(1) << digital,
                              analogCode: analog.map(UInt8.init) ?? 0xFF,
                              analogValue: analog == nil ? 0 : 2048,
                              durationMs: 100)])
            let record = try HojaV5MacroRecord(legacy: legacy, assignments: [assignment])
            let bytes = try record.encode()
            XCTAssertEqual(bytes.count, 264)
            XCTAssertEqual(try HojaV5MacroRecord.decode(bytes), record)
            var corrupted = bytes
            corrupted[160 + 7] = 0x80 // A protected high output bit.
            XCTAssertThrowsError(try HojaV5MacroRecord.decode(corrupted))
        }
        let protected = HojaV5MacroAssignment(profile: 1, mode: .switchPro,
            triggerCode: 14, steps: [.init(digitalMask: 1, durationMs: 100)])
        XCTAssertThrowsError(try HojaV5MacroRecord(
            legacy: legacy, assignments: [protected]))
        let opposing = HojaV5MacroAssignment(profile: 1, mode: .n64,
            triggerCode: 0, steps: [.init(digitalMask: (1 << 6) | (1 << 7),
                                         durationMs: 100)])
        XCTAssertThrowsError(try HojaV5MacroRecord(
            legacy: legacy, assignments: [opposing]))
        let duplicate = HojaV5MacroAssignment(profile: 1, mode: .wiiNunchuk,
            triggerCode: 0, steps: [.init(digitalMask: 1 << 1, durationMs: 100)])
        let sharedFixture = try HojaV5MacroRecord(
            legacy: legacy, assignments: [duplicate]).encode()
        XCTAssertEqual(sharedFixture.count, 264)
        XCTAssertEqual(crc32(sharedFixture), 0xEB268198) // Production C fixture.
        let draft = try HojaV5MacroRecord(legacy: legacy, assignments: [])
        let added = try draft.replacingAssignment(at: nil, with: duplicate)
        XCTAssertEqual(added.assignments, [duplicate])
        XCTAssertEqual(try added.removingAssignment(at: 0), draft)
        XCTAssertThrowsError(try added.removingAssignment(at: 1))
        XCTAssertThrowsError(try added.replacingAssignment(at: nil, with: duplicate))
        XCTAssertThrowsError(try HojaV5MacroRecord(
            legacy: legacy, assignments: [duplicate, duplicate]))
        let old = [legacy[0], HojaFaceSequenceValue(triggerMask: 3,
            steps: [.init(faceMask: 1, durationMs: 100)]), legacy[2], legacy[3]]
        let collision = HojaV5MacroAssignment(profile: 1, mode: .switchPro,
            triggerCode: 0, steps: [.init(digitalMask: 1 << 1, durationMs: 100)])
        XCTAssertThrowsError(try HojaV5MacroRecord(
            legacy: old, assignments: [collision]))
        XCTAssertNoThrow(try HojaV5MacroRecord(
            legacy: old, assignments: [duplicate]))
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
