import Foundation
import XCTest
@testable import HojaConfigCore

final class StickCalibrationTests: XCTestCase {
    private func setDistance(_ data: inout Data, at offset: Int, _ value: Float) {
        let bits = value.bitPattern
        for byte in 0..<4 { data[offset + byte] = UInt8(truncatingIfNeeded: bits >> (byte * 8)) }
    }

    private func fixture(curves: (UInt8, UInt8) = (61, 71)) throws ->
        (Data, [HojaConfigBlock: Data]) {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([1, 2, 3, 4, 5, 6]))
        var analog = blocks[.analog]!
        analog[0] = 0x13
        analog[1] = 1
        analog[696] = curves.0
        analog[697] = curves.1
        for base in [10, 346] {
            for slot in 0..<16 {
                let offset = base + slot * 21
                analog[offset + 20] = 1
                setDistance(&analog, at: offset + 12, 1000)
            }
        }
        blocks[.analog] = analog
        let archive = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005), blocks: blocks).encode()
        return (archive, blocks)
    }

    private func sampled(_ original: Data) -> Data {
        var analog = original
        analog[696] = 51
        analog[697] = 51
        for base in [10, 346] {
            for slot in 0..<16 { setDistance(&analog, at: base + slot * 21 + 12, 1800) }
        }
        return analog
    }

    func testCalibratesBothSticksAndRestoresCurvesBeforeSave() throws {
        let (archive, before) = try fixture()
        var transaction = try HojaStickCalibration(currentArchive: archive)
        try transaction.acceptPreflight(first: before, second: before)
        XCTAssertEqual(transaction.startCommand, Data([4, 2, 1, 0xff]))
        try transaction.acceptStartReply(Data([4, 2, 1, 1]))
        XCTAssertEqual(try transaction.beginFinish(), Data([4, 2, 2, 0xff]))
        try transaction.acceptStopReply(Data([4, 2, 2, 1]))
        let analog = sampled(before[.analog]!)
        try transaction.acceptAnalogRead(analog)
        try transaction.acceptAnalogRead(analog)
        XCTAssertEqual(transaction.phase, .stagingCurves)
        let packets = try transaction.curveRestorePackets()
        XCTAssertEqual(packets.count, 33)
        XCTAssertEqual(packets.last, Data([2, 2, 0, 0xff]))
        try transaction.didSendCurveRestore()
        var desired = analog
        desired[696] = 61
        desired[697] = 71
        XCTAssertThrowsError(try transaction.acceptStagedRead(analog))
        try transaction.acceptStagedRead(desired)
        XCTAssertEqual(transaction.saveCommand, HojaBlockWriter.saveAll)
        XCTAssertThrowsError(try transaction.acceptSaveReply(Data([4, 0, 0xff, 0])))
        try transaction.acceptSaveReply(Data([4, 0, 0xff, 1]))
        var after = before
        after[.analog] = desired
        XCTAssertThrowsError(try transaction.acceptFinalReads(first: after, second: before))
        try transaction.acceptFinalReads(first: after, second: after)
        XCTAssertEqual(transaction.phase, .complete)
    }

    func testLinearCurvesSkipRestaging() throws {
        let (archive, before) = try fixture(curves: (51, 51))
        var transaction = try HojaStickCalibration(currentArchive: archive)
        try transaction.acceptPreflight(first: before, second: before)
        try transaction.acceptStartReply(Data([4, 2, 1, 1]))
        _ = try transaction.beginFinish()
        try transaction.acceptStopReply(Data([4, 2, 2, 1]))
        let analog = sampled(before[.analog]!)
        try transaction.acceptAnalogRead(analog)
        try transaction.acceptAnalogRead(analog)
        XCTAssertEqual(transaction.phase, .awaitingSave)
        XCTAssertThrowsError(try transaction.curveRestorePackets())
    }

    func testRejectsBadCommandsInsufficientTravelAndOtherChanges() throws {
        let (archive, before) = try fixture()
        var transaction = try HojaStickCalibration(currentArchive: archive)
        var stale = before
        stale[.analog]![1] = 0
        XCTAssertThrowsError(try transaction.acceptPreflight(first: stale, second: stale))
        try transaction.acceptPreflight(first: before, second: before)
        XCTAssertThrowsError(try transaction.acceptStartReply(Data([4, 2, 1, 0])))
        try transaction.acceptStartReply(Data([4, 2, 1, 1]))
        _ = try transaction.beginFinish()
        XCTAssertThrowsError(try transaction.acceptStopReply(Data([4, 2, 2, 0])))
        try transaction.acceptStopReply(Data([4, 2, 2, 1]))
        var poor = sampled(before[.analog]!)
        setDistance(&poor, at: 10 + 12, 399)
        XCTAssertThrowsError(try transaction.acceptAnalogRead(poor))
        var changed = sampled(before[.analog]!)
        changed[700] = 1
        XCTAssertThrowsError(try transaction.acceptAnalogRead(changed))
        var inverted = sampled(before[.analog]!)
        inverted[2] = 1
        XCTAssertThrowsError(try transaction.acceptAnalogRead(inverted))
        let first = sampled(before[.analog]!)
        try transaction.acceptAnalogRead(first)
        var second = first
        second[15] = 1
        XCTAssertThrowsError(try transaction.acceptAnalogRead(second))
    }
}
