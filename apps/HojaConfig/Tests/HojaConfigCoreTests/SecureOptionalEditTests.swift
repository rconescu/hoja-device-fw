import Foundation
import XCTest
@testable import HojaConfigCore

final class SecureOptionalEditTests: XCTestCase {
    private let pair = HojaFirmwarePair(rp2040: 1798360006, esp32: 0xB005)
    private let turbo = [
        HojaTurboSetting(faceMask: 0, dutyPercent: 0, periodMs: 0),
        HojaTurboSetting(faceMask: 1, dutyPercent: 50, periodMs: 100),
        HojaTurboSetting(faceMask: 0, dutyPercent: 0, periodMs: 0),
        HojaTurboSetting(faceMask: 0, dutyPercent: 0, periodMs: 0),
    ]

    private func settings(mac: [UInt8] = [2, 3, 4, 5, 6, 7]) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: $0.rawValue, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data(mac))
        return try HojaBoundConfigurationBackup(firmware: pair, blocks: blocks).encode()
    }

    private func faceRead() throws -> HojaSecureFaceRead {
        let off = HojaFaceSequenceValue(triggerMask: 0, steps: [])
        var read = HojaSecureFaceRead()
        for profile in 0..<4 {
            try read.accept(HojaFaceSequenceReply(profile: UInt8(profile),
                                                   value: off).encode())
        }
        return read
    }

    func testExactPrivateIdentityAndTurboBackupAdmitGuardedEdit() throws {
        let identity = try settings()
        let backup = try HojaTurboBackup.encode(rp2040: pair.rp2040,
                                               esp32: pair.esp32, settings: turbo)
        var edit = try HojaSecureOptionalEdit.turbo(
            profile: 1,
            setting: HojaTurboSetting(faceMask: 2, dutyPercent: 50, periodMs: 100),
            exportedSettings: identity, liveSettings: identity,
            exportedTurbo: backup,
            liveTurbo: try HojaTurboSnapshot.decode(HojaTurboSnapshot.encode(turbo)),
            firmware: pair)
        XCTAssertEqual(try edit.writeRequest().prefix(4), Data([0xB3, 1, 1, 1]))
        XCTAssertEqual(try edit.acceptAck(Data([0xB3, 1, 1, 0, 1])), HojaTurbo.read())
        let changed = edit.expected
        let reply = try HojaTurboSnapshot.encode(changed)
        XCTAssertEqual(try edit.acceptRead(reply), HojaTurbo.read())
        XCTAssertNil(try edit.acceptRead(reply))
        XCTAssertEqual(edit.phase, .complete)
    }

    func testWrongControllerOrChangedSnapshotNeverStartsWrite() throws {
        let identity = try settings()
        let other = try settings(mac: [2, 3, 4, 5, 6, 8])
        let backup = try HojaTurboBackup.encode(rp2040: pair.rp2040,
                                               esp32: pair.esp32, settings: turbo)
        let snapshot = try HojaTurboSnapshot.decode(HojaTurboSnapshot.encode(turbo))
        let value = HojaTurboSetting(faceMask: 2, dutyPercent: 50, periodMs: 100)
        XCTAssertThrowsError(try HojaSecureOptionalEdit.turbo(
            profile: 1, setting: value, exportedSettings: identity,
            liveSettings: other, exportedTurbo: backup, liveTurbo: snapshot,
            firmware: pair))
        XCTAssertThrowsError(try HojaSecureOptionalEdit.turbo(
            profile: 1, setting: value, exportedSettings: identity,
            liveSettings: identity, exportedTurbo: backup, liveTurbo: snapshot,
            firmware: .init(rp2040: pair.rp2040 + 1, esp32: pair.esp32)))
        var changedTurbo = turbo
        changedTurbo[2] = HojaTurboSetting(faceMask: 4, dutyPercent: 50, periodMs: 100)
        XCTAssertThrowsError(try HojaSecureOptionalEdit.turbo(
            profile: 1, setting: value, exportedSettings: identity,
            liveSettings: identity, exportedTurbo: backup,
            liveTurbo: try HojaTurboSnapshot.decode(HojaTurboSnapshot.encode(changedTurbo)),
            firmware: pair))
    }

    func testAuthenticatedWriteAckAndTwoFreshReadbacks() throws {
        let identity = try settings()
        let backup = try HojaTurboBackup.encode(rp2040: pair.rp2040,
                                               esp32: pair.esp32, settings: turbo)
        var edit = try HojaSecureOptionalEdit.turbo(
            profile: 1, setting: HojaTurboSetting(faceMask: 2, dutyPercent: 50, periodMs: 100),
            exportedSettings: identity, liveSettings: identity,
            exportedTurbo: backup,
            liveTurbo: try HojaTurboSnapshot.decode(HojaTurboSnapshot.encode(turbo)),
            firmware: pair)
        var codec = try HojaSecureBLEFrame(authenticatedNonce: Data([1, 2, 3, 4, 5, 6, 7, 8]))
        let write = try codec.encode(.webPacket(edit.writeRequest()))
        let writeReply = Data(write.prefix(14)) + Data([0, 5, 0xB3, 1, 1, 0, 1])
        let ack = try HojaSecureBLEFrame.parseWebPacketReply(writeReply, matches: write)
        XCTAssertEqual(try edit.acceptAck(ack), HojaTurbo.read())
        let writeSequence = UInt32(write[10]) | UInt32(write[11]) << 8 |
                            UInt32(write[12]) << 16 | UInt32(write[13]) << 24
        _ = try codec.encode(.acknowledge(writeSequence))
        let expected = try HojaTurboSnapshot.encode(edit.expected)
        for pass in 0..<2 {
            let read = try codec.encode(.webPacket(HojaTurbo.read()))
            let readReply = Data(read.prefix(14)) + Data([0, UInt8(expected.count)]) + expected
            let packet = try HojaSecureBLEFrame.parseWebPacketReply(readReply, matches: read)
            let next = try edit.acceptRead(packet)
            XCTAssertEqual(next, pass == 0 ? HojaTurbo.read() : nil)
            let sequence = UInt32(read[10]) | UInt32(read[11]) << 8 |
                           UInt32(read[12]) << 16 | UInt32(read[13]) << 24
            _ = try codec.encode(.acknowledge(sequence))
        }
        XCTAssertEqual(edit.phase, .complete)
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseWebPacketReply(writeReply,
                                                                        matches: Data([0])))
    }

    func testFaceSequenceEditRequiresMatchingDeviceAndLiveValues() throws {
        let identity = try settings()
        let live = try faceRead()
        let backup = try HojaFaceSequenceBackup.encode(rp2040: pair.rp2040,
                                                       esp32: pair.esp32,
                                                       replies: live.replies)
        let value = HojaFaceSequenceValue(triggerMask: 3,
            steps: [HojaFaceSequenceStep(faceMask: 4, durationMs: 100)])
        var edit = try HojaSecureOptionalEdit.faceSequence(
            profile: 2, value: value, exportedSettings: identity,
            liveSettings: identity, exportedSequences: backup,
            liveSequences: live, firmware: pair)
        XCTAssertEqual(try edit.writeRequest().prefix(4), Data([0xB5, 1, 1, 2]))
        XCTAssertEqual(try edit.acceptAck(Data([0xB5, 1, 1, 0, 2])),
                       try HojaFaceSequence.read(profile: 2))
        let changed = try HojaFaceSequenceReply(profile: 2, value: value).encode()
        XCTAssertEqual(try edit.acceptRead(changed), try HojaFaceSequence.read(profile: 2))
        XCTAssertNil(try edit.acceptRead(changed))
        XCTAssertEqual(edit.phase, .complete)
        var after = HojaSecureFaceRead()
        for profile in 0..<4 {
            try after.accept(HojaFaceSequenceReply(profile: UInt8(profile),
                value: profile == 2 ? value : live.replies[profile].value).encode())
        }
        XCTAssertNoThrow(try HojaSecureOptionalEdit.verifyFacePostWrite(
            before: live, first: after, second: after, edit: edit))
        var alteredOther = HojaSecureFaceRead()
        for profile in 0..<4 {
            try alteredOther.accept(HojaFaceSequenceReply(profile: UInt8(profile),
                value: profile == 1 || profile == 2 ? value : live.replies[profile].value).encode())
        }
        XCTAssertThrowsError(try HojaSecureOptionalEdit.verifyFacePostWrite(
            before: live, first: alteredOther, second: alteredOther, edit: edit))
        XCTAssertThrowsError(try HojaSecureOptionalEdit.verifyFacePostWrite(
            before: live, first: after, second: alteredOther, edit: edit))

        XCTAssertThrowsError(try HojaSecureOptionalEdit.faceSequence(
            profile: 2, value: value, exportedSettings: identity,
            liveSettings: settings(mac: [2, 3, 4, 5, 6, 8]),
            exportedSequences: backup, liveSequences: live, firmware: pair))
        var incomplete = HojaSecureFaceRead()
        try incomplete.accept(live.replies[0].encode())
        XCTAssertThrowsError(try HojaSecureOptionalEdit.faceSequence(
            profile: 2, value: value, exportedSettings: identity,
            liveSettings: identity, exportedSequences: backup,
            liveSequences: incomplete, firmware: pair))
        var changedBackup = backup
        changedBackup[12] ^= 1
        XCTAssertThrowsError(try HojaSecureOptionalEdit.faceSequence(
            profile: 2, value: value, exportedSettings: identity,
            liveSettings: identity, exportedSequences: changedBackup,
            liveSequences: live, firmware: pair))
        var changedLive = HojaSecureFaceRead()
        for profile in 0..<4 {
            let stored = profile == 1 ? value : live.replies[profile].value
            try changedLive.accept(HojaFaceSequenceReply(profile: UInt8(profile),
                                                          value: stored).encode())
        }
        XCTAssertThrowsError(try HojaSecureOptionalEdit.faceSequence(
            profile: 2, value: value, exportedSettings: identity,
            liveSettings: identity, exportedSequences: backup,
            liveSequences: changedLive, firmware: pair))
        XCTAssertThrowsError(try HojaSecureOptionalEdit.faceSequence(
            profile: 2, value: value, exportedSettings: identity,
            liveSettings: identity, exportedSequences: backup,
            liveSequences: live,
            firmware: .init(rp2040: pair.rp2040 + 1, esp32: pair.esp32)))
    }
}
