import Foundation
import XCTest
@testable import HojaConfigCore

final class SwitchTriggerActivationEditTests: XCTestCase {
    private func fixture(analogRight: Bool = true, mechanicalLeft: Bool = false,
                         outputLeft: UInt8 = 10) throws -> (Data, HojaUSBHardwareDetails,
                                                             HojaFittedTriggerSnapshot) {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        blocks[.hover]![146] = 1
        blocks[.hover]![147] = mechanicalLeft ? 2 : 1
        blocks[.hover]![148] = 1
        blocks[.input]![0] = 0x14
        blocks[.input]![56] = 0x90
        blocks[.input]![57] = 0xAB
        blocks[.input]![58] = 0x20
        blocks[.input]![59] = 0x03
        blocks[.input]![60] = outputLeft
        blocks[.input]![66] = 0x91
        blocks[.input]![67] = 0xCD
        blocks[.input]![68] = 0x40
        blocks[.input]![69] = 0x05
        blocks[.input]![70] = 11
        let archive = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534803, esp32: 0xB005), blocks: blocks).encode()
        var device = Data(repeating: 0, count: HojaStaticBlock.device.byteCount)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        device[708] = 4
        let fitted = try HojaFittedTriggerSnapshot(
            archive: archive, capabilities: HojaDeviceCapabilities(device: device))
        var input = Data(repeating: 0, count: 360)
        input[110] = 2
        input[130] = analogRight ? 2 : 1
        let hardware = try HojaUSBHardwareDetails(
            input: input, haptic: Data([1]), imu: Data([15]),
            battery: Data(repeating: 0, count: 76),
            bluetooth: Data(repeating: 0, count: 63),
            rgb: Data(repeating: 0, count: 258))
        return (archive, hardware, fitted)
    }

    func testExactSwitchSlotEditAndRestoreTransaction() throws {
        let (archive, hardware, fitted) = try fixture()
        let snapshot = try HojaSwitchTriggerActivationSnapshot(
            archive: archive, hardware: hardware, fitted: fitted)
        XCTAssertEqual(snapshot.left.mode, .rapid)
        XCTAssertEqual(snapshot.left.parameter, 0x320)
        XCTAssertEqual(snapshot.right.mode, .threshold)
        XCTAssertEqual(snapshot.right.parameter, 0x540)
        XCTAssertEqual(try snapshot.targetArchive(left: snapshot.left, right: snapshot.right), archive)

        let target = try snapshot.targetArchive(
            left: HojaTriggerActivation(mode: .threshold, parameter: 4095),
            right: HojaTriggerActivation(mode: .rapid, parameter: 0))
        let before = try HojaBoundConfigurationBackup.decode(archive)
        let after = try HojaBoundConfigurationBackup.decode(target)
        for block in HojaConfigBlock.allCases where block != .input {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        var expected = before.blocks[.input]!
        expected[56] = 0x91
        expected[58] = 0xFF
        expected[59] = 0x0F
        expected[66] = 0x90
        expected[68] = 0
        expected[69] = 0
        XCTAssertEqual(after.blocks[.input], expected)

        var restore = try HojaConfigurationRestore(targetArchive: target,
                                                   currentArchive: archive)
        XCTAssertEqual(restore.changedBlocks, [.input])
        try restore.acceptPreflightReads(first: before.blocks, second: before.blocks)
        try restore.acceptStagedRead(block: .input, bytes: expected)
        try restore.acceptSaveReply(Data([0x04, 0, 0xFF, 1]))
        try restore.acceptFinalReads(first: after.blocks, second: after.blocks)
        XCTAssertEqual(restore.phase, .complete)
    }

    func testHardwareAndMappingGuards() throws {
        let (archive, hardware, fitted) = try fixture(analogRight: false)
        XCTAssertThrowsError(try HojaSwitchTriggerActivationSnapshot(
            archive: archive, hardware: hardware, fitted: fitted))
        let (mechanicalArchive, mechanicalHardware, mechanicalFitted) =
            try fixture(mechanicalLeft: true)
        XCTAssertThrowsError(try HojaSwitchTriggerActivationSnapshot(
            archive: mechanicalArchive, hardware: mechanicalHardware, fitted: mechanicalFitted))
        let (otherArchive, otherHardware, otherFitted) = try fixture(outputLeft: 20)
        XCTAssertThrowsError(try HojaSwitchTriggerActivationSnapshot(
            archive: otherArchive, hardware: otherHardware, fitted: otherFitted))
        XCTAssertThrowsError(try HojaTriggerActivation(mode: .rapid, parameter: 4096))
    }
}
