import Foundation
import XCTest
@testable import HojaConfigCore

final class OutputReactiveRGBEditTests: XCTestCase {
    private func capabilities(_ available: Bool) throws -> HojaDeviceCapabilities {
        var device = Data(repeating: 0, count: HojaStaticBlock.device.byteCount)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        if available { device.replaceSubrange(721..<725, with: Data("GOR1".utf8)) }
        return try HojaDeviceCapabilities(device: device)
    }

    private func archive(_ extensionBytes: Data) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0xA5, count: $0.byteCount))
        })
        blocks[.gamepad]![0] = 0x14
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([1, 2, 3, 4, 5, 6]))
        blocks[.rgb]!.replaceSubrange(135..<144, with: extensionBytes)
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534806, esp32: 0xB005), blocks: blocks).encode()
    }

    func testCapabilityGateRoundTripAndPreservation() throws {
        let current = try archive(Data(repeating: 0, count: 9))
        XCTAssertThrowsError(try HojaOutputReactiveRGBSnapshot(
            archive: current, capabilities: capabilities(false)))
        let snapshot = try HojaOutputReactiveRGBSnapshot(
            archive: current, capabilities: capabilities(true))
        XCTAssertFalse(snapshot.enabled)
        let target = try snapshot.targetArchive(enabled: true, boostPercent: 12, releaseMs: 180)
        let decoded = try HojaOutputReactiveRGBSnapshot(
            archive: target, capabilities: capabilities(true))
        XCTAssertTrue(decoded.enabled)
        XCTAssertEqual(decoded.boostPercent, 12)
        XCTAssertEqual(decoded.releaseMs, 180)
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        for block in HojaConfigBlock.allCases where block != .rgb {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        for index in 0..<256 where !(135..<144).contains(index) {
            XCTAssertEqual(before.blocks[.rgb]![index], after.blocks[.rgb]![index])
        }
        XCTAssertThrowsError(try snapshot.targetArchive(enabled: true,
                                                         boostPercent: 26, releaseMs: 180))
    }

    func testForeignOrCorruptExtensionFailsClosed() throws {
        XCTAssertThrowsError(try HojaOutputReactiveRGBSnapshot(
            archive: archive(Data(repeating: 0xA5, count: 9)),
            capabilities: capabilities(true)))
        let zero = try archive(Data(repeating: 0, count: 9))
        let snapshot = try HojaOutputReactiveRGBSnapshot(
            archive: zero, capabilities: capabilities(true))
        let target = try snapshot.targetArchive(enabled: true, boostPercent: 15, releaseMs: 200)
        var blocks = try HojaBoundConfigurationBackup.decode(target).blocks
        blocks[.rgb]![143] ^= 1
        let bad = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534806, esp32: 0xB005), blocks: blocks).encode()
        XCTAssertThrowsError(try HojaOutputReactiveRGBSnapshot(
            archive: bad, capabilities: capabilities(true)))
    }

    func testGuardedSaveAndPowerCycleReadback() throws {
        let source = try archive(Data(repeating: 0, count: 9))
        let snapshot = try HojaOutputReactiveRGBSnapshot(
            archive: source, capabilities: capabilities(true))
        let target = try snapshot.targetArchive(enabled: true, boostPercent: 18, releaseMs: 220)
        let before = try HojaBoundConfigurationBackup.decode(source).blocks
        let after = try HojaBoundConfigurationBackup.decode(target).blocks
        var transaction = try HojaConfigurationRestore(targetArchive: target,
                                                       currentArchive: source)
        XCTAssertEqual(transaction.changedBlocks, [.rgb])
        try transaction.acceptPreflightReads(first: before, second: before)
        XCTAssertFalse(try transaction.writePacketsForNextBlock().isEmpty)
        try transaction.acceptStagedRead(block: .rgb, bytes: after[.rgb]!)
        XCTAssertEqual(transaction.phase, .awaitingSave)
        try transaction.acceptSaveReply(Data([4, 0, 0xff, 1]))
        try transaction.acceptFinalReads(first: after, second: after)
        XCTAssertEqual(transaction.phase, .complete)
        let rebooted = try HojaOutputReactiveRGBSnapshot(
            archive: archive(Data(after[.rgb]![135..<144])),
            capabilities: capabilities(true))
        XCTAssertTrue(rebooted.enabled)
        XCTAssertEqual(rebooted.boostPercent, 18)
        XCTAssertEqual(rebooted.releaseMs, 220)
    }
}
