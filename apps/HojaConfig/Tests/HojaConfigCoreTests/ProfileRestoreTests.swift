import Foundation
import XCTest
@testable import HojaConfigCore

final class ProfileRestoreTests: XCTestCase {
    private let pair = HojaFirmwarePair(rp2040: 1798120004, esp32: 0xB005)
    private let mac = Data([1, 2, 3, 4, 5, 6])
    private let token: UInt32 = 0x12345678

    private func archives() throws -> (Data, Data, Data) {
        let original = (0..<4).map { Data(repeating: UInt8($0), count: 65) }
        var changed = original
        changed[2][0] ^= 1
        let current = try HojaPrivateProfilesBackup(firmware: pair, deviceMAC: mac,
                                                     records: original).encode()
        let target = try HojaPrivateProfilesBackup(firmware: pair, deviceMAC: mac,
                                                    records: changed).encode()
        return (current, target, changed[2])
    }

    private func crc(_ data: Data) -> [UInt8] {
        let value = HojaProfileSnapshotReader.crc32(data)
        return (0..<4).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) }
    }

    private func reply(_ request: Data, record: Data) -> Data {
        if request[0] == 0xB7 {
            let next: UInt8 = request[2] == 1 ? request[8] + 1 : 0
            return Data([0xB7, 1, request[2], 0, 2, next]) + request[4..<8]
        }
        let part = request[3]
        if part == 0xFF {
            return Data([0xB6, 1, 2, 0xFF, 0, UInt8(record.count), 0] + crc(record))
        }
        let start = Int(part) * 32
        let content = record[start..<min(start + 32, record.count)]
        return Data([0xB6, 1, 2, part, 0, UInt8(content.count)] + crc(record)) + content
    }

    func testBoundRestoreStagesAndVerifiesTwoReadbacks() throws {
        let (current, saved, target) = try archives()
        var transaction = try HojaProfileRestoreTransaction(
            targetArchive: saved, currentArchive: current, exportedCurrentArchive: current,
            firmware: pair, activeProfile: 0, profile: 2, token: token)
        XCTAssertEqual(transaction.request?.prefix(4), Data([0xB7, 1, 0, 2]))
        var count = 0
        var complete = false
        while let request = transaction.request {
            let response = reply(request, record: target)
            complete = try transaction.accept(response)
            count += 1
            XCTAssertLessThanOrEqual(count, 16)
        }
        XCTAssertTrue(complete)
        XCTAssertEqual(count, 13)
        XCTAssertEqual(transaction.phase, .complete)
        XCTAssertThrowsError(try transaction.accept(Data()))
    }

    func testWrongBackupPairActiveTargetOrAcknowledgementFails() throws {
        let (current, saved, target) = try archives()
        XCTAssertThrowsError(try HojaProfileRestoreTransaction(
            targetArchive: saved, currentArchive: current, exportedCurrentArchive: Data(),
            firmware: pair, activeProfile: 0, profile: 2, token: token))
        XCTAssertThrowsError(try HojaProfileRestoreTransaction(
            targetArchive: saved, currentArchive: current, exportedCurrentArchive: current,
            firmware: pair, activeProfile: 2, profile: 2, token: token))
        XCTAssertThrowsError(try HojaProfileRestoreTransaction(
            targetArchive: saved, currentArchive: current, exportedCurrentArchive: current,
            firmware: .init(rp2040: pair.rp2040 + 1, esp32: pair.esp32),
            activeProfile: 0, profile: 2, token: token))
        var transaction = try HojaProfileRestoreTransaction(
            targetArchive: saved, currentArchive: current, exportedCurrentArchive: current,
            firmware: pair, activeProfile: 0, profile: 2, token: token)
        var ack = reply(try XCTUnwrap(transaction.request), record: target)
        ack[6] ^= 1
        XCTAssertThrowsError(try transaction.accept(ack))
        ack[6] ^= 1
        XCTAssertFalse(try transaction.accept(ack))
        XCTAssertEqual(transaction.phase, .sendingPart)
        var rejected = reply(try XCTUnwrap(transaction.request), record: target)
        rejected[3] = 3
        XCTAssertThrowsError(try transaction.accept(rejected))
    }

    func testMismatchedFinalRecordNeverCompletes() throws {
        let (current, saved, target) = try archives()
        var transaction = try HojaProfileRestoreTransaction(
            targetArchive: saved, currentArchive: current, exportedCurrentArchive: current,
            firmware: pair, activeProfile: 0, profile: 2, token: token)
        while let request = transaction.request, request[0] == 0xB7 {
            XCTAssertFalse(try transaction.accept(reply(request, record: target)))
        }
        let stale = Data(repeating: 2, count: target.count)
        var caught = false
        while let request = transaction.request {
            do { _ = try transaction.accept(reply(request, record: stale)) }
            catch { caught = true; break }
        }
        XCTAssertTrue(caught)
        XCTAssertNotEqual(transaction.phase, .complete)
    }
}
