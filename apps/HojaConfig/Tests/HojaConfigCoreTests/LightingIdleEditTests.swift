import Foundation
import XCTest
@testable import HojaConfigCore

final class LightingIdleEditTests: XCTestCase {
    private func archive(_ extensionBytes: Data) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0xA5, count: $0.byteCount))
        })
        blocks[.gamepad]![0] = 0x14
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([1, 2, 3, 4, 5, 6]))
        blocks[.gamepad]!.replaceSubrange(53..<64, with: extensionBytes)
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534804, esp32: 0xB005),
            blocks: blocks).encode()
    }

    func testOptInLightingTimerPreservesEveryOtherByte() throws {
        let marker = Data("GID1".utf8) + Data([44, 1, 211, 254, 0, 0, 0])
        let original = try archive(marker)
        let snapshot = try HojaLightingIdleSnapshot(archive: original)
        XCTAssertEqual(snapshot.minutes, 5)
        let target = try snapshot.targetArchive(minutes: 2)
        XCTAssertEqual(try HojaLightingIdleSnapshot(archive: target).minutes, 2)
        let old = try HojaBoundConfigurationBackup.decode(original)
        let new = try HojaBoundConfigurationBackup.decode(target)
        XCTAssertEqual(old.deviceMAC, new.deviceMAC)
        for block in HojaConfigBlock.allCases where block != .gamepad {
            XCTAssertEqual(old.blocks[block], new.blocks[block])
        }
        for index in 0..<53 {
            XCTAssertEqual(old.blocks[.gamepad]![index], new.blocks[.gamepad]![index])
        }
    }

    func testOldFirmwareAndForeignReservedBytesDoNotExposeEditor() throws {
        XCTAssertThrowsError(try HojaLightingIdleSnapshot(
            archive: archive(Data(repeating: 0, count: 11))))
        XCTAssertThrowsError(try HojaLightingIdleSnapshot(
            archive: archive(Data(repeating: 0xA5, count: 11))))
        let marker = Data("GID1".utf8) + Data([44, 1, 211, 254, 0, 0, 0])
        let snapshot = try HojaLightingIdleSnapshot(archive: archive(marker))
        XCTAssertThrowsError(try snapshot.targetArchive(minutes: 0))
        XCTAssertThrowsError(try snapshot.targetArchive(minutes: 11))
    }

    func testDisconnectedPolicyUpgradesWithoutChangingOtherSettings() throws {
        let marker = Data("GID1".utf8) + Data([44, 1, 211, 254, 0, 0, 0])
        let original = try archive(marker)
        let old = try HojaLightingIdleSnapshot(archive: original)
        XCTAssertNil(old.disconnectedShutdownMinutes)
        let target = try old.targetArchive(minutes: 3, disconnectedShutdownMinutes: 10)
        let next = try HojaLightingIdleSnapshot(archive: target)
        XCTAssertEqual(next.minutes, 3)
        XCTAssertEqual(next.disconnectedShutdownMinutes, 10)
        let originalBlocks = try HojaBoundConfigurationBackup.decode(original).blocks
        let targetBlocks = try HojaBoundConfigurationBackup.decode(target).blocks
        for block in HojaConfigBlock.allCases where block != .gamepad {
            XCTAssertEqual(originalBlocks[block], targetBlocks[block])
        }
        let later = try next.targetArchive(minutes: 4)
        XCTAssertEqual(try HojaLightingIdleSnapshot(archive: later).disconnectedShutdownMinutes, 10)
        XCTAssertThrowsError(try next.targetArchive(minutes: 3, disconnectedShutdownMinutes: 6))
        let decoded = try HojaBoundConfigurationBackup.decode(target)
        var corruptedBlocks = decoded.blocks
        var gamepad = corruptedBlocks[.gamepad]!
        gamepad[62] ^= 1 // Invalid complement cannot activate a ship policy.
        corruptedBlocks[.gamepad] = gamepad
        let corrupt = try HojaBoundConfigurationBackup(firmware: decoded.firmware,
                                                        blocks: corruptedBlocks).encode()
        XCTAssertThrowsError(try HojaLightingIdleSnapshot(archive: corrupt))
    }
}
