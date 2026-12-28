import Foundation
import XCTest
@testable import HojaConfigCore

final class ProfileCopyTests: XCTestCase {
    private let pair = HojaFirmwarePair(rp2040: 1798360006, esp32: 0xB005)

    private func fixture() throws -> ([HojaProfileInfo], HojaPrivateProfilesBackup) {
        let names = ["Default", "Arcade", "Travel", "Quiet"]
        let records = names.enumerated().map { index, name in
            Data(name.utf8) + Data(repeating: 0, count: 24 - name.utf8.count) +
                Data(repeating: UInt8(index + 1), count: 41)
        }
        let profiles = try names.enumerated().map { index, name in
            try HojaProfileInfo.decode(
                Data([7, 0, 1, 4, 0, UInt8(index)]) + records[index].prefix(24),
                requestedIndex: UInt8(index))
        }
        let backup = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: Data([1, 2, 3, 4, 5, 6]), records: records)
        return (profiles, backup)
    }

    private func reply(_ request: Data, record: Data) -> Data {
        let checksum = HojaProfileSnapshotReader.crc32(record)
        let crc = Data((0..<4).map { UInt8(truncatingIfNeeded: checksum >> ($0 * 8)) })
        if request[3] == 0xFF {
            return Data([0xB6, 1, request[2], 0xFF, 0,
                         UInt8(record.count), UInt8(record.count >> 8)]) + crc
        }
        let start = Int(request[3]) * 32
        let slice = record[start..<min(start + 32, record.count)]
        return Data([0xB6, 1, request[2], request[3], 0, UInt8(slice.count)]) +
            crc + slice
    }

    func testInactiveCopyRequiresExactBackupAckAndTwoDurableReads() throws {
        let (profiles, backup) = try fixture()
        var copy = try HojaProfileCopy(source: 1, target: 2, profiles: profiles, saved: backup)
        let expected = Data(backup.records[2].prefix(24)) + backup.records[1].dropFirst(24)
        var sawAck = false
        var steps = 0
        while let request = copy.request {
            if request[0] == 7 {
                XCTAssertEqual(copy.phase, .awaitingAck)
                XCTAssertEqual(request, Data([7, 3, 2, 1]))
                let ack = Data([7, 3, 1, 4, 0, 2]) + backup.records[2].prefix(24)
                XCTAssertFalse(try copy.accept(ack))
                sawAck = true
            } else {
                let record = sawAck ? expected : backup.records[Int(request[2])]
                _ = try copy.accept(reply(request, record: record))
            }
            steps += 1
            XCTAssertLessThan(steps, 40)
        }
        XCTAssertTrue(sawAck)
        XCTAssertEqual(copy.phase, .complete)
        XCTAssertThrowsError(try copy.accept(Data()))
    }

    func testCopyRejectsActiveSlotsStaleBackupAndChangedReadback() throws {
        let (profiles, backup) = try fixture()
        XCTAssertThrowsError(try HojaProfileCopy(source: 0, target: 2, profiles: profiles, saved: backup))
        XCTAssertThrowsError(try HojaProfileCopy(source: 1, target: 0, profiles: profiles, saved: backup))
        XCTAssertThrowsError(try HojaProfileCopy(source: 1, target: 1, profiles: profiles, saved: backup))
        var stale = backup.records
        stale[3][0] = 88
        let old = try HojaPrivateProfilesBackup(firmware: pair, deviceMAC: backup.deviceMAC,
                                                records: stale)
        XCTAssertThrowsError(try HojaProfileCopy(source: 1, target: 2, profiles: profiles, saved: old))

        var copy = try HojaProfileCopy(source: 1, target: 2, profiles: profiles, saved: backup)
        var changed = backup.records[1]
        changed[30] ^= 1
        while copy.phase == .sourcePreflight, let request = copy.request {
            if request[3] == 2 {
                XCTAssertThrowsError(try copy.accept(reply(request, record: changed)))
                break
            }
            XCTAssertFalse(try copy.accept(reply(request, record: changed)))
        }

        var invalidAck = try HojaProfileCopy(source: 1, target: 2,
                                              profiles: profiles, saved: backup)
        while invalidAck.phase != .awaitingAck, let request = invalidAck.request {
            XCTAssertFalse(try invalidAck.accept(
                reply(request, record: backup.records[Int(request[2])])))
        }
        let wrongActive = Data([7, 3, 1, 4, 1, 2]) + backup.records[2].prefix(24)
        XCTAssertThrowsError(try invalidAck.accept(wrongActive))
        let rejected = Data([7, 3, 0, 4, 0, 2]) + backup.records[2].prefix(24)
        XCTAssertThrowsError(try invalidAck.accept(rejected))
        let ack = Data([7, 3, 1, 4, 0, 2]) + backup.records[2].prefix(24)
        XCTAssertFalse(try invalidAck.accept(ack))
        let unchanged = backup.records[2]
        while invalidAck.phase == .targetRead, let request = invalidAck.request {
            if request[3] == 2 {
                XCTAssertThrowsError(try invalidAck.accept(reply(request, record: unchanged)))
                break
            }
            XCTAssertFalse(try invalidAck.accept(reply(request, record: unchanged)))
        }
    }
}
