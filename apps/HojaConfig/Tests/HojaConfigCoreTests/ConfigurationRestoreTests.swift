import Foundation
import XCTest
@testable import HojaConfigCore

final class ConfigurationRestoreTests: XCTestCase {
    private let pair = HojaFirmwarePair(rp2040: 1798120004, esp32: 0xB005)

    private func blocks() -> [HojaConfigBlock: Data] {
        var result = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map { block in
            (block, Data(repeating: block.rawValue, count: block.byteCount))
        })
        result[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        return result
    }

    private func archive(_ blocks: [HojaConfigBlock: Data],
                         pair: HojaFirmwarePair? = nil) throws -> Data {
        try HojaBoundConfigurationBackup(firmware: pair ?? self.pair, blocks: blocks).encode()
    }

    func testChangedBlockIsWrittenReadBackThenSavedAndVerified() throws {
        let before = blocks()
        var after = before
        after[.rgb]![1] ^= 1
        var restore = try HojaConfigurationRestore(targetArchive: archive(after),
                                                   currentArchive: archive(before))
        XCTAssertEqual(restore.changedBlocks, [.rgb])
        XCTAssertEqual(restore.phase, .preflight)
        XCTAssertNil(restore.nextBlock)
        XCTAssertThrowsError(try restore.writePacketsForNextBlock())
        XCTAssertThrowsError(try restore.acceptPreflightReads(first: before, second: after))
        try restore.acceptPreflightReads(first: before, second: before)
        XCTAssertThrowsError(try restore.acceptPreflightReads(first: before, second: before))
        XCTAssertEqual(restore.nextBlock, .rgb)
        let packets = try restore.writePacketsForNextBlock()
        XCTAssertEqual(packets.first?.prefix(4), Data([2, 3, 32, 0]))
        XCTAssertEqual(packets.last, Data([2, 3, 0, 0xff]))
        XCTAssertThrowsError(try restore.acceptStagedRead(block: .rgb, bytes: before[.rgb]!))
        try restore.acceptStagedRead(block: .rgb, bytes: after[.rgb]!)
        XCTAssertEqual(restore.phase, .awaitingSave)
        XCTAssertEqual(restore.saveCommand, Data([4, 0, 0xff, 0xff]))
        XCTAssertThrowsError(try restore.acceptSaveReply(Data([4, 0, 0xff, 0])))
        try restore.acceptSaveReply(Data([4, 0, 0xff, 1]))
        XCTAssertThrowsError(try restore.acceptFinalReads(first: before, second: after))
        try restore.acceptFinalReads(first: after, second: after)
        XCTAssertEqual(restore.phase, .complete)
    }

    func testIdentityMismatchAndNoOp() throws {
        let before = blocks()
        let same = try HojaConfigurationRestore(targetArchive: archive(before),
                                                currentArchive: archive(before))
        XCTAssertEqual(same.phase, .complete)
        XCTAssertNil(same.saveCommand)
        var otherDevice = before
        otherDevice[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 8]))
        XCTAssertThrowsError(try HojaConfigurationRestore(targetArchive: archive(otherDevice),
                                                           currentArchive: archive(before)))
        XCTAssertThrowsError(try HojaConfigurationRestore(
            targetArchive: archive(before, pair: .init(rp2040: pair.rp2040 + 1, esp32: pair.esp32)),
            currentArchive: archive(before)))
    }

    func testStaleCurrentSnapshotStopsBeforeWrites() throws {
        let before = blocks()
        var target = before
        target[.rgb]![1] ^= 1
        var changedWhileImporting = before
        changedWhileImporting[.input]![10] ^= 1
        var restore = try HojaConfigurationRestore(targetArchive: archive(target),
                                                   currentArchive: archive(before))
        XCTAssertThrowsError(try restore.acceptPreflightReads(
            first: changedWhileImporting, second: changedWhileImporting))
        XCTAssertEqual(restore.phase, .preflight)
        XCTAssertNil(restore.nextBlock)
        XCTAssertThrowsError(try restore.writePacketsForNextBlock())
    }

    func testMultipleBlocksMustBeVerifiedInManufacturerOrder() throws {
        let before = blocks()
        var after = before
        after[.hover]![0] ^= 1
        after[.input]![100] ^= 1
        var restore = try HojaConfigurationRestore(targetArchive: archive(after),
                                                   currentArchive: archive(before))
        try restore.acceptPreflightReads(first: before, second: before)
        XCTAssertEqual(restore.changedBlocks, [.hover, .input])
        XCTAssertNil(restore.saveCommand)
        XCTAssertThrowsError(try restore.acceptStagedRead(block: .input,
                                                          bytes: after[.input]!))
        try restore.acceptStagedRead(block: .hover, bytes: after[.hover]!)
        XCTAssertEqual(restore.nextBlock, .input)
        XCTAssertNil(restore.saveCommand)
        try restore.acceptStagedRead(block: .input, bytes: after[.input]!)
        XCTAssertEqual(restore.phase, .awaitingSave)
        XCTAssertThrowsError(try restore.acceptStagedRead(block: .input,
                                                          bytes: after[.input]!))
    }
}
