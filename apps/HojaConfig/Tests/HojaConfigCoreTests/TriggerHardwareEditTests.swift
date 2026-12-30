import Foundation
import XCTest
@testable import HojaConfigCore

final class TriggerHardwareEditTests: XCTestCase {
    private func capabilities(_ flags: UInt8 = 0x07) throws -> HojaDeviceCapabilities {
        var device = Data(repeating: 0, count: HojaStaticBlock.device.byteCount)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        device[708] = flags
        return try HojaDeviceCapabilities(device: device)
    }

    private func archive(version: UInt8 = 1, left: UInt8 = 0x80,
                         right: UInt8 = 0x41) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0xA5, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        blocks[.hover]![146] = version
        blocks[.hover]![147] = left
        blocks[.hover]![148] = right
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534803, esp32: 0xB005), blocks: blocks).encode()
    }

    func testCapabilityGateAndInvalidLayout() throws {
        XCTAssertThrowsError(try HojaDeviceCapabilities(device: Data(repeating: 0, count: 802)))
        XCTAssertTrue(try capabilities().mechanicalTriggers)
        XCTAssertFalse(try capabilities(0x03).mechanicalTriggers)
        XCTAssertFalse(try capabilities().lightingIdle)
        var advertised = Data(repeating: 0, count: HojaStaticBlock.device.byteCount)
        advertised.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        advertised.replaceSubrange(709..<713, with: Data("GID1".utf8))
        XCTAssertTrue(try HojaDeviceCapabilities(device: advertised).lightingIdle)
        XCTAssertFalse(try HojaDeviceCapabilities(device: advertised).disconnectedShutdown)
        advertised.replaceSubrange(709..<713, with: Data("GID2".utf8))
        XCTAssertTrue(try HojaDeviceCapabilities(device: advertised).lightingIdle)
        XCTAssertTrue(try HojaDeviceCapabilities(device: advertised).disconnectedShutdown)
        XCTAssertFalse(try HojaDeviceCapabilities(device: advertised).autoUSBComputer)
        advertised.replaceSubrange(713..<717, with: Data("AUC1".utf8))
        XCTAssertTrue(try HojaDeviceCapabilities(device: advertised).autoUSBComputer)
        XCTAssertFalse(try HojaDeviceCapabilities(device: advertised).autoHostOrder)
        advertised.replaceSubrange(717..<721, with: Data("AOR1".utf8))
        XCTAssertTrue(try HojaDeviceCapabilities(device: advertised).autoHostOrder)
        XCTAssertFalse(try HojaDeviceCapabilities(device: advertised).faceMacrosOtherModes)
        advertised.replaceSubrange(725..<729, with: Data("GFM1".utf8))
        XCTAssertTrue(try HojaDeviceCapabilities(device: advertised).faceMacrosOtherModes)
        XCTAssertFalse(try HojaDeviceCapabilities(device: advertised).dpadMacrosOtherModes)
        advertised.replaceSubrange(725..<729, with: Data("GFM2".utf8))
        XCTAssertTrue(try HojaDeviceCapabilities(device: advertised).faceMacrosOtherModes)
        XCTAssertTrue(try HojaDeviceCapabilities(device: advertised).dpadMacrosOtherModes)
        XCTAssertThrowsError(try HojaFittedTriggerSnapshot(archive: archive(),
                                                            capabilities: capabilities(0x03)))
        XCTAssertThrowsError(try HojaFittedTriggerSnapshot(archive: archive(version: 0xFF),
                                                            capabilities: capabilities()))
        XCTAssertThrowsError(try HojaFittedTriggerSnapshot(archive: archive(left: 0x83),
                                                            capabilities: capabilities()))
    }

    func testPreservesDetectedAndReservedBitsThroughGuardedSave() throws {
        let current = try archive()
        let snapshot = try HojaFittedTriggerSnapshot(archive: current,
                                                     capabilities: capabilities())
        XCTAssertEqual(snapshot.left.choice, .automatic)
        XCTAssertTrue(snapshot.left.detectedMechanical)
        XCTAssertEqual(snapshot.right.choice, .analog)
        XCTAssertFalse(snapshot.right.detectedMechanical)
        XCTAssertEqual(try snapshot.targetArchive(left: .automatic, right: .analog), current)

        let target = try snapshot.targetArchive(left: .mechanical, right: .automatic)
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        for block in HojaConfigBlock.allCases where block != .hover {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        var expected = before.blocks[.hover]!
        expected[147] = 0x82
        expected[148] = 0x40
        XCTAssertEqual(after.blocks[.hover], expected)

        var restore = try HojaConfigurationRestore(targetArchive: target,
                                                   currentArchive: current)
        XCTAssertEqual(restore.changedBlocks, [.hover])
        try restore.acceptPreflightReads(first: before.blocks, second: before.blocks)
        XCTAssertEqual(restore.nextBlock, .hover)
        try restore.acceptStagedRead(block: .hover, bytes: expected)
        try restore.acceptSaveReply(Data([0x04, 0, 0xff, 1]))
        try restore.acceptFinalReads(first: after.blocks, second: after.blocks)
        XCTAssertEqual(restore.phase, .complete)
    }
}
