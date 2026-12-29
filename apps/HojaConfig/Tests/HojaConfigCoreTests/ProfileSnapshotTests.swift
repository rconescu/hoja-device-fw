import Foundation
import XCTest
@testable import HojaConfigCore

final class ProfileSnapshotTests: XCTestCase {
    private func header(_ profile: UInt8 = 0) -> Data {
        Data([0xB6, 1, profile, 0xFF, 0, 65, 0, 0xD8, 0x6F, 0xC0, 0x40])
    }

    private func chunk(_ profile: UInt8, _ part: UInt8, _ bytes: Data) -> Data {
        Data([0xB6, 1, profile, part, 0, UInt8(bytes.count), 0xD8, 0x6F, 0xC0, 0x40]) + bytes
    }

    func testCompleteSnapshotAndCRC() throws {
        let content = Data(0...64)
        var reader = try HojaProfileSnapshotReader(profile: 0)
        XCTAssertEqual(reader.request, Data([0xB6, 1, 0, 0xFF]))
        XCTAssertNil(try reader.accept(header()))
        XCTAssertEqual(reader.request, Data([0xB6, 1, 0, 0]))
        XCTAssertNil(try reader.accept(chunk(0, 0, Data(content[0..<32]))))
        XCTAssertNil(try reader.accept(chunk(0, 1, Data(content[32..<64]))))
        XCTAssertEqual(try reader.accept(chunk(0, 2, Data(content[64..<65]))), content)
        XCTAssertNil(reader.request)
        XCTAssertThrowsError(try reader.accept(chunk(0, 2, Data(content[64..<65]))))
    }

    func testMismatchAndTornProfileFailClosed() throws {
        XCTAssertThrowsError(try HojaProfileSnapshotReader(profile: 4))
        var reader = try HojaProfileSnapshotReader(profile: 1)
        XCTAssertThrowsError(try reader.accept(header()))
        XCTAssertNil(try reader.accept(header(1)))
        XCTAssertThrowsError(try reader.accept(chunk(1, 1, Data(repeating: 0, count: 32))))
        XCTAssertThrowsError(try reader.accept(chunk(1, 0, Data(repeating: 0, count: 31))))
        XCTAssertNil(try reader.accept(chunk(1, 0, Data(repeating: 0, count: 32))))
        XCTAssertNil(try reader.accept(chunk(1, 1, Data(repeating: 0, count: 32))))
        XCTAssertThrowsError(try reader.accept(chunk(1, 2, Data([0]))))
    }

    func testPrivateArchiveBindsDeviceAndRequiresTwoReads() throws {
        let pair = HojaFirmwarePair(rp2040: 1798120004, esp32: 0xB005)
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: $0.rawValue, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        let bound = try HojaBoundConfigurationBackup(firmware: pair, blocks: blocks)
        let records = (0..<4).map { Data(repeating: UInt8($0), count: 65) }
        let archive = try HojaPrivateProfilesBackup.capture(first: records, second: records,
                                                             boundSettings: bound)
        let parsed = try HojaPrivateProfilesBackup.decode(archive)
        XCTAssertEqual(parsed.firmware, pair)
        XCTAssertEqual(parsed.deviceMAC, bound.deviceMAC)
        XCTAssertEqual(parsed.records, records)
        var changed = records
        changed[2][1] ^= 1
        XCTAssertThrowsError(try HojaPrivateProfilesBackup.capture(
            first: records, second: changed, boundSettings: bound))
        var corrupt = archive
        corrupt[40] ^= 1
        XCTAssertThrowsError(try HojaPrivateProfilesBackup.decode(corrupt))
        XCTAssertThrowsError(try HojaPrivateProfilesBackup.decode(archive.dropLast()))

        XCTAssertEqual(try HojaPrivateProfilesBackup.changedProfiles(
            imported: archive, current: archive), [])
        let updated = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: bound.deviceMAC, records: changed).encode()
        XCTAssertEqual(try HojaPrivateProfilesBackup.changedProfiles(
            imported: archive, current: updated), [2])
        let otherDevice = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: Data([9, 8, 7, 6, 5, 4]), records: records).encode()
        XCTAssertThrowsError(try HojaPrivateProfilesBackup.changedProfiles(
            imported: otherDevice, current: archive))
        let otherFirmware = try HojaPrivateProfilesBackup(
            firmware: .init(rp2040: pair.rp2040 + 1, esp32: pair.esp32),
            deviceMAC: bound.deviceMAC, records: records).encode()
        XCTAssertThrowsError(try HojaPrivateProfilesBackup.changedProfiles(
            imported: otherFirmware, current: archive))
        XCTAssertThrowsError(try HojaPrivateProfilesBackup.changedProfiles(
            imported: corrupt, current: archive))
    }

    func testRenameBackupMustMatchAllCurrentProfileNames() throws {
        let pair = HojaFirmwarePair(rp2040: 1798360006, esp32: 0xB005)
        let names = ["Default", "Arcade", "Travel", "Quiet"]
        let records = names.map { name -> Data in
            Data(name.utf8) + Data(repeating: 0, count: 24 - name.utf8.count) +
                Data(repeating: 0xA5, count: 41)
        }
        let backup = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: Data([1, 2, 3, 4, 5, 6]), records: records)
        func info(_ values: [String], active: UInt8 = 1) throws -> [HojaProfileInfo] {
            try values.enumerated().map { index, name in
                let packet = Data([7, 0, 1, 4, active, UInt8(index)]) + Data(name.utf8) +
                    Data(repeating: 0, count: 24 - name.utf8.count)
                return try HojaProfileInfo.decode(packet, requestedIndex: UInt8(index))
            }
        }
        XCTAssertTrue(try backup.matchesProfileNames(info(names)))
        var changed = names
        changed[3] = "Other"
        XCTAssertFalse(try backup.matchesProfileNames(info(changed)))
        XCTAssertTrue(try backup.matchesProfileNames(info(names, active: 2)))
        XCTAssertThrowsError(try backup.matchesProfileNames(Array(info(names).dropLast())))
    }

    func testSameDeviceProfileImportCanRetargetInactiveSlotWithoutChangingItsName() throws {
        let pair = HojaFirmwarePair(rp2040: 1798360006, esp32: 0xB005)
        let mac = Data([1, 2, 3, 4, 5, 6])
        func record(_ name: String, _ fill: UInt8) -> Data {
            Data(name.utf8) + Data(repeating: 0, count: 24 - name.utf8.count) +
                Data(repeating: fill, count: 41)
        }
        let archived = [record("Default", 1), record("Arcade", 2),
                        record("Travel", 3), record("Quiet", 4)]
        var live = archived
        live[1] = record("Custom", 9)
        let imported = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: mac, records: archived).encode()
        let current = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: mac, records: live).encode()
        let prepared = try HojaPrivateProfilesBackup.importTarget(
            imported: imported, current: current, source: 2, destination: 1)
        let target = try HojaPrivateProfilesBackup.decode(prepared)
        XCTAssertEqual(target.records[1].prefix(24), live[1].prefix(24))
        XCTAssertEqual(target.records[1].dropFirst(24), archived[2].dropFirst(24))
        XCTAssertEqual(target.records[0], live[0])
        XCTAssertEqual(target.records[2], live[2])
        let copiedCurrent = try HojaPrivateProfilesBackup.importTarget(
            imported: current, current: current, source: 2, destination: 1)
        let copied = try HojaPrivateProfilesBackup.decode(copiedCurrent)
        XCTAssertEqual(copied.records[1].prefix(24), live[1].prefix(24))
        XCTAssertEqual(copied.records[1].dropFirst(24), live[2].dropFirst(24))
        XCTAssertEqual(copied.records[2], live[2])
        _ = try HojaProfileRestoreTransaction(
            targetArchive: prepared, currentArchive: current,
            exportedCurrentArchive: current, firmware: pair,
            activeProfile: 0, profile: 1, token: 1)

        let sameSlot = try HojaPrivateProfilesBackup.importTarget(
            imported: imported, current: current, source: 1, destination: 1)
        XCTAssertEqual(try HojaPrivateProfilesBackup.decode(sameSlot).records[1], archived[1])
        XCTAssertThrowsError(try HojaPrivateProfilesBackup.importTarget(
            imported: current, current: current, source: 1, destination: 1))
        XCTAssertThrowsError(try HojaPrivateProfilesBackup.importTarget(
            imported: imported, current: current, source: 4, destination: 1))
        let foreign = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: Data([9, 8, 7, 6, 5, 4]), records: archived).encode()
        XCTAssertThrowsError(try HojaPrivateProfilesBackup.importTarget(
            imported: foreign, current: current, source: 2, destination: 1))
    }

    func testEightRecordTransactionRejectsChangedSecondPass() throws {
        let pair = HojaFirmwarePair(rp2040: 1798120004, esp32: 0xB005)
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: $0.rawValue, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        let bound = try HojaBoundConfigurationBackup(firmware: pair, blocks: blocks)
        let records = (0..<4).map { Data(repeating: UInt8($0), count: 65) }

        func reply(_ request: Data, content: Data) -> Data {
            var crc: UInt32 = 0xFFFFFFFF
            for byte in content {
                crc ^= UInt32(byte)
                for _ in 0..<8 {
                    crc = (crc >> 1) ^ (crc & 1 == 0 ? 0 : 0xEDB88320)
                }
            }
            let sum = ~crc
            let crcBytes = (0..<4).map { UInt8(truncatingIfNeeded: sum >> ($0 * 8)) }
            let part = request[3]
            if part == 0xFF {
                return Data([0xB6, 1, request[2], part, 0,
                             UInt8(content.count), 0] + crcBytes)
            }
            let start = Int(part) * 32
            let end = min(start + 32, content.count)
            return Data([0xB6, 1, request[2], part, 0, UInt8(end - start)] + crcBytes)
                + content[start..<end]
        }

        var transaction = try HojaProfileSnapshotTransaction(boundSettings: bound)
        var archive: Data?
        var count = 0
        while let request = transaction.request {
            XCTAssertEqual(request.prefix(2), Data([0xB6, 1]))
            archive = try transaction.accept(reply(request, content: records[Int(request[2])]))
            count += 1
            XCTAssertLessThanOrEqual(count, 32)
        }
        XCTAssertEqual(count, 32)
        XCTAssertEqual(try HojaPrivateProfilesBackup.decode(XCTUnwrap(archive)).records, records)
        XCTAssertThrowsError(try transaction.accept(Data()))

        var changed = try HojaProfileSnapshotTransaction(boundSettings: bound)
        count = 0
        while let request = changed.request {
            var record = records[Int(request[2])]
            if count >= 16 && request[2] == 2 { record[0] ^= 1 }
            if count == 27 {
                XCTAssertThrowsError(try changed.accept(reply(request, content: record)))
                break
            }
            _ = try changed.accept(reply(request, content: record))
            count += 1
        }
        XCTAssertEqual(count, 27)
    }
}
