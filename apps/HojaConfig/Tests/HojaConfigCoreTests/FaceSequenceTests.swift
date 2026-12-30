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

    func testExtendedSwitchOutputsAndLegacyBackupIsolation() throws {
        let macro = HojaFaceSequenceValue(triggerMask: 9, steps: [
            .init(outputMask: 1 << 8, durationMs: 80),
            .init(outputMask: (1 << 4) | 1, durationMs: 80),
        ], extended: true)
        let bytes = try macro.encode(profile: 1)
        XCTAssertEqual(bytes[2], 2)
        XCTAssertEqual(bytes[5], 1)
        XCTAssertEqual(try HojaFaceSequenceValue.decode(bytes, profile: 1), macro)
        XCTAssertEqual(try HojaFaceSequence.set(profile: 1, value: macro).prefix(4),
                       Data([0xB5, 2, 1, 1]))
        XCTAssertThrowsError(try HojaFaceSequenceValue(triggerMask: 9,
            steps: [.init(outputMask: 1 << 12, durationMs: 80)], extended: true)
            .encode(profile: 1))
        XCTAssertThrowsError(try HojaFaceSequenceValue(triggerMask: 9,
            steps: [.init(outputMask: (1 << 4) | (1 << 5), durationMs: 80)], extended: true)
            .encode(profile: 1))
        let legacy = (0..<4).map { HojaFaceSequenceReply(profile: UInt8($0), value: off) }
        let legacyBackup = try HojaFaceSequenceBackup.encode(rp2040: 1, esp32: 2,
                                                              replies: legacy)
        XCTAssertThrowsError(try HojaFaceSequenceEdit(profile: 1, value: macro,
            current: legacy, backup: legacyBackup, rp2040: 1, esp32: 2))
        let capable = (0..<4).map {
            HojaFaceSequenceReply(profile: UInt8($0), value: off, protocolVersion: 2)
        }
        let backup = try HojaFaceSequenceBackup.encode(rp2040: 1, esp32: 2,
                                                       replies: capable)
        XCTAssertEqual(backup[4], 2)
        XCTAssertEqual(try HojaFaceSequenceBackup.decode(backup).replies, capable)
        var edit = try HojaFaceSequenceEdit(profile: 1, value: macro,
            current: capable, backup: backup, rp2040: 1, esp32: 2)
        XCTAssertEqual(try edit.acceptAck(Data([0xB5, 2, 1, 0, 1])),
                       try HojaFaceSequence.read(profile: 1, version: 2))
        let reply = try HojaFaceSequenceReply(profile: 1, value: macro,
                                               protocolVersion: 2).encode()
        XCTAssertEqual(try edit.acceptRead(reply), try HojaFaceSequence.read(profile: 1, version: 2))
        XCTAssertNil(try edit.acceptRead(reply))
    }

    func testSingleFaceTriggerRequiresV3AndRoundTrips() throws {
        let macro = HojaFaceSequenceValue(triggerMask: 1, steps: [
            .init(outputMask: 1 << 8, durationMs: 80),
            .init(outputMask: 1 << 2, durationMs: 80),
        ], extended: true, singleTrigger: true)
        let bytes = try macro.encode(profile: 1)
        XCTAssertEqual(bytes[2], 3)
        XCTAssertEqual(try HojaFaceSequenceValue.decode(bytes, profile: 1), macro)
        XCTAssertEqual(try HojaFaceSequence.set(profile: 1, value: macro).prefix(4),
                       Data([0xB5, 3, 1, 1]))
        XCTAssertThrowsError(try HojaFaceSequenceValue(triggerMask: 3,
            steps: macro.steps, extended: true, singleTrigger: true).encode(profile: 1))
        let v2 = (0..<4).map {
            HojaFaceSequenceReply(profile: UInt8($0), value: off, protocolVersion: 2)
        }
        XCTAssertThrowsError(try HojaFaceSequenceEdit(profile: 1, value: macro,
            current: v2, backup: HojaFaceSequenceBackup.encode(rp2040: 1, esp32: 2,
                replies: v2), rp2040: 1, esp32: 2))
        let v3 = (0..<4).map {
            HojaFaceSequenceReply(profile: UInt8($0), value: off, protocolVersion: 3)
        }
        let backup = try HojaFaceSequenceBackup.encode(rp2040: 1, esp32: 2, replies: v3)
        XCTAssertEqual(backup[4], 3)
        XCTAssertEqual(try HojaFaceSequenceBackup.decode(backup).replies, v3)
        var edit = try HojaFaceSequenceEdit(profile: 1, value: macro,
            current: v3, backup: backup, rp2040: 1, esp32: 2)
        XCTAssertEqual(try edit.acceptAck(Data([0xB5, 3, 1, 0, 1])),
                       try HojaFaceSequence.read(profile: 1, version: 3))
        let reply = try HojaFaceSequenceReply(profile: 1, value: macro,
                                               protocolVersion: 3).encode()
        XCTAssertEqual(try edit.acceptRead(reply), try HojaFaceSequence.read(profile: 1, version: 3))
        XCTAssertNil(try edit.acceptRead(reply))
    }

    func testButtonTriggerV4PreservesRecordAndRejectsSystemControls() throws {
        let macro = HojaFaceSequenceValue(triggerMask: 8, steps: [
            .init(outputMask: 1 << 1, durationMs: 80),
        ], extended: true, buttonTrigger: true)
        let bytes = try macro.encode(profile: 2)
        XCTAssertEqual(bytes.count, 36)
        XCTAssertEqual(bytes[0], 8)
        XCTAssertEqual(bytes[2], 4)
        XCTAssertEqual(try HojaFaceSequenceValue.decode(bytes, profile: 2), macro)
        XCTAssertEqual(try HojaFaceSequence.set(profile: 2, value: macro).prefix(4),
                       Data([0xB5, 4, 1, 2]))
        XCTAssertThrowsError(try HojaFaceSequenceValue(triggerMask: 10,
            steps: macro.steps, extended: true, buttonTrigger: true).encode(profile: 2))
        XCTAssertThrowsError(try HojaFaceSequenceValue(triggerMask: 8,
            steps: macro.steps, extended: true, buttonTrigger: true).encode(profile: 0))
        let v3 = (0..<4).map {
            HojaFaceSequenceReply(profile: UInt8($0), value: off, protocolVersion: 3)
        }
        XCTAssertThrowsError(try HojaFaceSequenceEdit(profile: 2, value: macro,
            current: v3, backup: HojaFaceSequenceBackup.encode(rp2040: 1, esp32: 2,
                replies: v3), rp2040: 1, esp32: 2))
        let v4 = (0..<4).map {
            HojaFaceSequenceReply(profile: UInt8($0), value: off, protocolVersion: 4)
        }
        let backup = try HojaFaceSequenceBackup.encode(rp2040: 1, esp32: 2, replies: v4)
        XCTAssertEqual(try HojaFaceSequenceBackup.decode(backup).replies, v4)
    }
}
