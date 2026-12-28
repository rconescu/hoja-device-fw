import Foundation
import XCTest
@testable import HojaConfigCore

final class TriggerCalibrationTests: XCTestCase {
    private func original() throws -> (Data, [HojaConfigBlock: Data]) {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([1, 2, 3, 4, 5, 6]))
        var hover = blocks[.hover]!
        hover[0] = 0x15
        hover[1] = 1
        hover[146] = 1
        blocks[.hover] = hover
        let archive = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005), blocks: blocks).encode()
        return (archive, blocks)
    }

    private func calibrated(_ original: Data, minimum: UInt16 = 100,
                            maximum: UInt16 = 3800) -> Data {
        var hover = original
        for slot in [11, 13] {
            let offset = 2 + slot * 4
            let packed = minimum << 1
            hover[offset] = UInt8(truncatingIfNeeded: packed)
            hover[offset + 1] = UInt8(truncatingIfNeeded: packed >> 8)
            hover[offset + 2] = UInt8(truncatingIfNeeded: maximum)
            hover[offset + 3] = UInt8(truncatingIfNeeded: maximum >> 8)
        }
        return hover
    }

    func testTwoStepCalibrationAndSave() throws {
        let (archive, before) = try original()
        var transaction = try HojaTriggerCalibration(currentArchive: archive)
        XCTAssertNil(transaction.startCommand)
        try transaction.acceptPreflight(first: before, second: before)
        XCTAssertEqual(transaction.startCommand, Data([4, 1, 0x7f, 0xff]))
        try transaction.acceptStartReply(Data([4, 1, 0x7f, 1]))
        XCTAssertEqual(try transaction.beginFinish(), Data([4, 1, 0, 0xff]))
        try transaction.acceptStopReply(Data([4, 1, 0, 1]))
        let hover = calibrated(before[.hover]!)
        try transaction.acceptHoverRead(hover)
        XCTAssertNil(transaction.saveCommand)
        try transaction.acceptHoverRead(hover)
        XCTAssertEqual(transaction.saveCommand, HojaBlockWriter.saveAll)
        try transaction.acceptSaveReply(Data([4, 0, 0xff, 1]))
        var after = before
        after[.hover] = hover
        try transaction.acceptFinalReads(first: after, second: after)
        XCTAssertEqual(transaction.phase, .complete)
    }

    func testRejectsStaleBackupBadRepliesAndUnknownLayout() throws {
        let (archive, before) = try original()
        var transaction = try HojaTriggerCalibration(currentArchive: archive)
        var changed = before
        changed[.hover]![1] = 0
        XCTAssertThrowsError(try transaction.acceptPreflight(first: changed, second: changed))
        try transaction.acceptPreflight(first: before, second: before)
        XCTAssertThrowsError(try transaction.acceptStartReply(Data([4, 1, 0x7f, 0])))
        try transaction.acceptStartReply(Data([4, 1, 0x7f, 1]))
        XCTAssertThrowsError(try transaction.acceptStopReply(Data([4, 1, 0, 1])))
        _ = try transaction.beginFinish()
        XCTAssertThrowsError(try transaction.acceptStopReply(Data([4, 1, 0, 0])))
        changed[.hover]![0] = 0x14
        let unsupported = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005), blocks: changed).encode()
        XCTAssertThrowsError(try HojaTriggerCalibration(currentArchive: unsupported))
    }

    func testRejectsPoorTravelUnrelatedEditsAndUnstableRead() throws {
        let (archive, before) = try original()
        var transaction = try HojaTriggerCalibration(currentArchive: archive)
        try transaction.acceptPreflight(first: before, second: before)
        try transaction.acceptStartReply(Data([4, 1, 0x7f, 1]))
        _ = try transaction.beginFinish()
        try transaction.acceptStopReply(Data([4, 1, 0, 1]))
        XCTAssertThrowsError(try transaction.acceptHoverRead(
            calibrated(before[.hover]!, minimum: 100, maximum: 228)))
        var unrelated = calibrated(before[.hover]!)
        unrelated[149] = 1
        XCTAssertThrowsError(try transaction.acceptHoverRead(unrelated))
        let first = calibrated(before[.hover]!)
        try transaction.acceptHoverRead(first)
        var second = first
        second[46] = 42
        XCTAssertThrowsError(try transaction.acceptHoverRead(second))
    }

    func testMechanicalChoiceAllowsNoAnalogTravelButPreservesChoice() throws {
        let (archive, before) = try original()
        var mechanical = before
        mechanical[.hover]![147] = 2
        mechanical[.hover]![148] = 2
        let mechanicalArchive = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005),
            blocks: mechanical).encode()
        var transaction = try HojaTriggerCalibration(currentArchive: mechanicalArchive)
        try transaction.acceptPreflight(first: mechanical, second: mechanical)
        try transaction.acceptStartReply(Data([4, 1, 0x7f, 1]))
        _ = try transaction.beginFinish()
        try transaction.acceptStopReply(Data([4, 1, 0, 1]))
        var hover = mechanical[.hover]!
        hover[147] = 0x82 // detection bit may change, owner choice stays mechanical
        try transaction.acceptHoverRead(hover)
        try transaction.acceptHoverRead(hover)
        XCTAssertEqual(transaction.phase, .awaitingSave)
        XCTAssertNotEqual(archive, mechanicalArchive)
    }
}
