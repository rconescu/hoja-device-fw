import Foundation
import XCTest
@testable import HojaConfigCore

final class FaceSequenceTests: XCTestCase {
    private let off = HojaFaceSequenceValue(triggerMask: 0, steps: [])
    private let on = HojaFaceSequenceValue(triggerMask: 3, steps: [
        .init(faceMask: 4, durationMs: 50),
        .init(faceMask: 8, durationMs: 100),
    ])

    func testStrictWireCodecAndSafeProfile() throws {
        XCTAssertEqual(try HojaFaceSequence.read(profile: 2), Data([0xB5, 1, 0, 2]))
        XCTAssertEqual(try HojaFaceSequence.set(profile: 1, value: on).count, 40)
        XCTAssertThrowsError(try HojaFaceSequence.set(profile: 0, value: on))
        XCTAssertThrowsError(try HojaFaceSequence.read(profile: 4))
        XCTAssertEqual(try HojaFaceSequenceValue.decode(off.encode(profile: 0), profile: 0), off)
        let bytes = try on.encode(profile: 2)
        XCTAssertEqual(try HojaFaceSequenceValue.decode(bytes, profile: 2), on)
        var damaged = bytes
        damaged[15] = 1 // Noncanonical unused step.
        XCTAssertThrowsError(try HojaFaceSequenceValue.decode(damaged, profile: 2))
        damaged = bytes
        damaged[5] = 1 // Reserved byte in active step.
        XCTAssertThrowsError(try HojaFaceSequenceValue.decode(damaged, profile: 2))
        damaged = bytes
        damaged[0] = 1 // Trigger must contain exactly two face bits.
        XCTAssertThrowsError(try HojaFaceSequenceValue.decode(damaged, profile: 2))
        XCTAssertThrowsError(try HojaFaceSequenceValue(triggerMask: 3,
            steps: Array(repeating: .init(faceMask: 1, durationMs: 500), count: 5))
            .encode(profile: 2))
    }

    func testEightStepSequenceRoundTripAndBounds() throws {
        let steps = (0..<8).map { index in
            HojaFaceSequenceStep(faceMask: UInt8(1 << (index % 4)), durationMs: 250)
        }
        let full = HojaFaceSequenceValue(triggerMask: 3, steps: steps)
        let bytes = try full.encode(profile: 1)
        XCTAssertEqual(bytes.count, 36)
        XCTAssertEqual(try HojaFaceSequenceValue.decode(bytes, profile: 1), full)
        XCTAssertThrowsError(try HojaFaceSequenceValue(triggerMask: 3,
            steps: steps + [.init(faceMask: 1, durationMs: 20)]).encode(profile: 1))
        XCTAssertThrowsError(try HojaFaceSequenceValue(triggerMask: 3,
            steps: Array(repeating: .init(faceMask: 1, durationMs: 251), count: 8))
            .encode(profile: 1))
    }

    func testIndependentBackupFormatAndIntegrity() throws {
        let replies = (0..<4).map { index in
            HojaFaceSequenceReply(profile: UInt8(index), value: index == 2 ? on : off)
        }
        let backup = try HojaFaceSequenceBackup.encode(rp2040: 1798120023,
                                                       esp32: 0xB005, replies: replies)
        XCTAssertEqual(backup.count, 207)
        // Golden digest from the independent Python owner backup helper.
        XCTAssertEqual(backup.suffix(32).map { String(format: "%02x", $0) }.joined(),
                       "f2fb22a5b97e8ee45a9a0c669f80ad8539b779d5d9acd45b79eca2961ab70bf6")
        let decoded = try HojaFaceSequenceBackup.decode(backup)
        XCTAssertEqual(decoded.rp2040, 1798120023)
        XCTAssertEqual(decoded.esp32, 0xB005)
        XCTAssertEqual(decoded.replies, replies)
        var damaged = backup
        damaged[14] ^= 1
        XCTAssertThrowsError(try HojaFaceSequenceBackup.decode(damaged))
        XCTAssertThrowsError(try HojaFaceSequenceBackup.encode(rp2040: 1, esp32: 1,
            replies: replies.reversed()))
    }

    func testGuardedEditAckAndTwoMatchingReadbacks() throws {
        let current = (0..<4).map { HojaFaceSequenceReply(profile: UInt8($0), value: off) }
        let backup = try HojaFaceSequenceBackup.encode(rp2040: 1798120023,
                                                       esp32: 0xB005, replies: current)
        XCTAssertThrowsError(try HojaFaceSequenceEdit(profile: 0, value: on,
            current: current, backup: backup, rp2040: 1798120023, esp32: 0xB005))
        XCTAssertThrowsError(try HojaFaceSequenceEdit(profile: 2, value: on,
            current: current, backup: backup, rp2040: 1798120022, esp32: 0xB005))
        var edit = try HojaFaceSequenceEdit(profile: 2, value: on,
            current: current, backup: backup, rp2040: 1798120023, esp32: 0xB005)
        XCTAssertEqual(try edit.writeRequest(), try HojaFaceSequence.set(profile: 2, value: on))
        XCTAssertThrowsError(try edit.acceptAck(Data([0xB5, 1, 1, 1, 2])))
        XCTAssertEqual(try edit.acceptAck(Data([0xB5, 1, 1, 0, 2])),
                       try HojaFaceSequence.read(profile: 2))
        let expected = try HojaFaceSequenceReply(profile: 2, value: on).encode()
        XCTAssertEqual(try edit.acceptRead(expected), try HojaFaceSequence.read(profile: 2))
        XCTAssertNil(try edit.acceptRead(expected))
        XCTAssertEqual(edit.phase, .complete)
        XCTAssertThrowsError(try edit.acceptRead(expected))
    }
}
