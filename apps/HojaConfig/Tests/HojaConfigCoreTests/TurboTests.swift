import Foundation
import XCTest
@testable import HojaConfigCore

final class TurboTests: XCTestCase {
    func testStrictCodecAndSafeProfile() throws {
        XCTAssertEqual(HojaTurbo.read(), Data([0xB3, 1, 0]))
        XCTAssertEqual(HojaTurbo.capabilities(), Data([0xB3, 1, 2]))
        XCTAssertTrue(HojaTurbo.supportsToggle(Data([0xB3, 1, 2, 0, 0x10])))
        XCTAssertFalse(HojaTurbo.supportsToggle(Data([0xB3, 1, 2, 1, 0x10])))
        let off = HojaTurboSetting(faceMask: 0, dutyPercent: 0, periodMs: 0)
        let enabled = HojaTurboSetting(faceMask: 2, dutyPercent: 50, periodMs: 100)
        XCTAssertEqual(try HojaTurbo.set(profile: 0, setting: off),
                       Data([0xB3, 1, 1, 0, 0, 0, 0, 0]))
        XCTAssertEqual(try HojaTurbo.set(profile: 2, setting: enabled),
                       Data([0xB3, 1, 1, 2, 2, 50, 100, 0]))
        XCTAssertThrowsError(try HojaTurbo.set(profile: 0, setting: enabled))
        XCTAssertThrowsError(try HojaTurbo.set(profile: 4, setting: off))
        XCTAssertThrowsError(try HojaTurbo.set(profile: 1,
                           setting: .init(faceMask: 0x10, dutyPercent: 50, periodMs: 100)))
        let toggle = HojaTurboSetting(faceMask: 0x12, dutyPercent: 50, periodMs: 100)
        XCTAssertTrue(toggle.toggle)
        XCTAssertEqual(toggle.selectedFaces, 2)
        XCTAssertEqual(try HojaTurbo.set(profile: 2, setting: toggle),
                       Data([0xB3, 1, 1, 2, 0x12, 50, 100, 0]))
        XCTAssertThrowsError(try HojaTurbo.set(profile: 0, setting: toggle))
        XCTAssertThrowsError(try HojaTurbo.set(profile: 2,
                           setting: .init(faceMask: 0x22, dutyPercent: 50, periodMs: 100)))
        XCTAssertThrowsError(try HojaTurbo.set(profile: 1,
                           setting: .init(faceMask: 1, dutyPercent: 50, periodMs: 39)))

        let packet = Data([0xB3, 1, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 2, 50, 100, 0,
                           0, 0, 0, 0])
        let snapshot = try HojaTurboSnapshot.decode(packet)
        XCTAssertEqual(snapshot.settings[2], enabled)
        var togglePacket = packet
        togglePacket[12] = 0x12
        XCTAssertEqual(try HojaTurboSnapshot.decode(togglePacket).settings[2], toggle)
        XCTAssertThrowsError(try HojaTurboSnapshot.decode(Data(packet.dropLast())))
        var corrupt = packet
        corrupt[4] = 1
        XCTAssertThrowsError(try HojaTurboSnapshot.decode(corrupt))
        corrupt = packet
        corrupt[1] = 2
        XCTAssertThrowsError(try HojaTurboSnapshot.decode(corrupt))

        XCTAssertEqual(try HojaTurboResult.decode(Data([0xB3, 1, 1, 0, 2]), profile: 2).status, 0)
        XCTAssertThrowsError(try HojaTurboResult.decode(Data([0xB3, 1, 1, 0, 1]), profile: 2))
    }

    func testSharedPrivateTurboBackupFormat() throws {
        let off = HojaTurboSetting(faceMask: 0, dutyPercent: 0, periodMs: 0)
        let enabled = HojaTurboSetting(faceMask: 2, dutyPercent: 50, periodMs: 100)
        let settings = [off, off, enabled, off]
        let encoded = try HojaTurboBackup.encode(rp2040: 1798120022, esp32: 0xB005,
                                                 settings: settings)
        let expected = "474354420156222d6b05b0b3010000000000000000000002326400000000002d7a16f0f6c696c9782d0eb660f7be281c613d979bdff0a47df87c4ca8e4064d"
        XCTAssertEqual(encoded.map { String(format: "%02x", $0) }.joined(), expected)
        let decoded = try HojaTurboBackup.decode(encoded)
        XCTAssertEqual(decoded.rp2040, 1798120022)
        XCTAssertEqual(decoded.esp32, 0xB005)
        XCTAssertEqual(decoded.settings, settings)
        var damaged = encoded
        damaged[12] ^= 1
        XCTAssertThrowsError(try HojaTurboBackup.decode(damaged))
        XCTAssertThrowsError(try HojaTurboBackup.encode(rp2040: 1, esp32: 1,
                                                       settings: [off, enabled]))
    }

    func testGuardedEditRequiresBackupAckAndTwoMatchingReadbacks() throws {
        let off = HojaTurboSetting(faceMask: 0, dutyPercent: 0, periodMs: 0)
        let on = HojaTurboSetting(faceMask: 2, dutyPercent: 50, periodMs: 100)
        let original = [off, off, off, off]
        let backup = try HojaTurboBackup.encode(rp2040: 1798120022, esp32: 0xB005,
                                                settings: original)
        XCTAssertThrowsError(try HojaTurboEdit(profile: 2, setting: on, current: original,
                                                backup: backup, rp2040: 1798120023,
                                                esp32: 0xB005))
        XCTAssertThrowsError(try HojaTurboEdit(profile: 0, setting: on, current: original,
                                                backup: backup, rp2040: 1798120022,
                                                esp32: 0xB005))
        var edit = try HojaTurboEdit(profile: 2, setting: on, current: original,
                                     backup: backup, rp2040: 1798120022, esp32: 0xB005)
        XCTAssertEqual(try edit.writeRequest(), try HojaTurbo.set(profile: 2, setting: on))
        XCTAssertThrowsError(try edit.acceptAck(Data([0xB3, 1, 1, 1, 2])))
        XCTAssertEqual(try edit.acceptAck(Data([0xB3, 1, 1, 0, 2])), HojaTurbo.read())
        let expected = try HojaTurboSnapshot.encode([off, off, on, off])
        XCTAssertEqual(try edit.acceptRead(expected), HojaTurbo.read())
        XCTAssertNil(try edit.acceptRead(expected))
        XCTAssertEqual(edit.phase, .complete)
        XCTAssertThrowsError(try edit.acceptRead(expected))

        edit = try HojaTurboEdit(profile: 2, setting: on, current: original,
                                 backup: backup, rp2040: 1798120022, esp32: 0xB005)
        _ = try edit.acceptAck(Data([0xB3, 1, 1, 0, 2]))
        _ = try edit.acceptRead(expected)
        XCTAssertThrowsError(try edit.acceptRead(try HojaTurboSnapshot.encode(original)))
    }
}
