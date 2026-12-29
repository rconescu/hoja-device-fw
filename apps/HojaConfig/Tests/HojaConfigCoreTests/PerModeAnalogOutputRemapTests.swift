import Foundation
import XCTest
@testable import HojaConfigCore

final class PerModeAnalogOutputRemapTests: XCTestCase {
    private func fixture(version: UInt8 = 0x14, wii: Bool = true) throws ->
        (Data, HojaDeviceCapabilities, HojaUSBHardwareDetails) {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        blocks[.input]![0] = version
        for mode in HojaRemapMode.allCases {
            let offset = 1 + mode.rawValue * 180 + 11 * 5
            blocks[.input]![offset] = 2
            blocks[.input]![offset + 2] = 0
            blocks[.input]![offset + 3] = 8
            blocks[.input]![offset + 4] = 0xFF
        }
        let archive = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534803, esp32: 0xB005), blocks: blocks).encode()
        var device = Data(repeating: 0, count: 802)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        device[708] = 7
        var input = Data(repeating: 0, count: 360)
        input[110] = 2
        input[270] = 3
        var bluetooth = Data(repeating: 0, count: 63)
        bluetooth[55] = wii ? 1 : 0
        let hardware = try HojaUSBHardwareDetails(
            input: input, haptic: Data([1]), imu: Data([15]),
            battery: Data(repeating: 0, count: 76), bluetooth: bluetooth,
            rgb: Data(repeating: 0, count: 258))
        return (archive, try HojaDeviceCapabilities(device: device), hardware)
    }

    func testEverySupportedAnalogModeChangesOnlyFiveByteSlot() throws {
        let (archive, device, hardware) = try fixture()
        let before = try HojaBoundConfigurationBackup.decode(archive)
        for mode in HojaRemapMode.allCases where !mode.analogOutputChoices.isEmpty {
            let snapshot = try HojaPerModeAnalogOutputRemapSnapshot(
                archive: archive, device: device, hardware: hardware,
                mode: mode, physicalCode: 11)
            let code = try XCTUnwrap(snapshot.availableOutputs.first?.code)
            let target = try snapshot.targetArchive(output: code, behavior: .threshold,
                                                    threshold: 1024, staticOutput: 4096)
            let after = try HojaBoundConfigurationBackup.decode(target)
            for block in HojaConfigBlock.allCases where block != .input {
                XCTAssertEqual(after.blocks[block], before.blocks[block])
            }
            var expected = before.blocks[.input]!
            let offset = 1 + mode.rawValue * 180 + 11 * 5
            expected[offset] = 1
            expected[offset + 1] = 128
            expected[offset + 2] = 0
            expected[offset + 3] = 4
            expected[offset + 4] = UInt8(code)
            XCTAssertEqual(after.blocks[.input], expected, mode.title)
            let reopened = try HojaPerModeAnalogOutputRemapSnapshot(
                archive: target, device: device, hardware: hardware,
                mode: mode, physicalCode: 11)
            XCTAssertEqual(reopened.currentOutput, code)
            XCTAssertEqual(reopened.currentBehavior, .threshold)
            XCTAssertEqual(reopened.currentStaticOutput, 4096)
            XCTAssertEqual(reopened.currentThreshold, 1024)
        }
    }

    func testFullAnalogAndInvalidInputsFailClosed() throws {
        let (archive, device, hardware) = try fixture(wii: false)
        let snapshot = try HojaPerModeAnalogOutputRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .switchPro, physicalCode: 27)
        XCTAssertEqual(snapshot.physicalInput.type, 3)
        let target = try snapshot.targetArchive(output: 18, behavior: .passthrough,
                                                threshold: 2048, staticOutput: 0)
        let reopened = try HojaPerModeAnalogOutputRemapSnapshot(
            archive: target, device: device, hardware: hardware,
            mode: .switchPro, physicalCode: 27)
        XCTAssertEqual(reopened.currentBehavior, .passthrough)
        XCTAssertEqual(reopened.currentStaticOutput, 0)
        XCTAssertThrowsError(try snapshot.targetArchive(output: 14, behavior: .passthrough,
                                                        threshold: 2048, staticOutput: 4096))
        XCTAssertThrowsError(try snapshot.targetArchive(output: 18, behavior: .rapid,
                                                        threshold: 0, staticOutput: 4096))
        XCTAssertThrowsError(try snapshot.targetArchive(output: 18, behavior: .rapid,
                                                        threshold: 2048, staticOutput: 4097))
        let gamecube = try HojaPerModeAnalogOutputRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .gamecube, physicalCode: 11)
        XCTAssertThrowsError(try gamecube.targetArchive(
            output: 12, behavior: .threshold, threshold: 2048, staticOutput: 783))
        XCTAssertThrowsError(try HojaPerModeAnalogOutputRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .snes, physicalCode: 11))
        XCTAssertThrowsError(try HojaPerModeAnalogOutputRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .wiiClassic, physicalCode: 11))
        let (old, oldDevice, oldHardware) = try fixture(version: 0x13)
        XCTAssertThrowsError(try HojaPerModeAnalogOutputRemapSnapshot(
            archive: old, device: oldDevice, hardware: oldHardware,
            mode: .switchPro, physicalCode: 11))
    }

    func testWiiAnalogDestinationsMatchSelectedExtensionFamily() throws {
        let (archive, device, hardware) = try fixture()
        let classic = try HojaPerModeAnalogOutputRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .wiiClassic, physicalCode: 11)
        XCTAssertFalse(classic.availableOutputs.contains { $0.code == 13 })
        XCTAssertTrue(classic.availableOutputs.contains { $0.code == 25 })
        XCTAssertThrowsError(try classic.targetArchive(
            output: 13, behavior: .passthrough, threshold: 2048, staticOutput: 4096))
        XCTAssertTrue(HojaRemapMode.wiiClassic.availableAnalogOutputs(
            currentOutput: 13).contains { $0.code == 13 })
        let upright = try HojaPerModeAnalogOutputRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .wiiUpright, physicalCode: 11)
        XCTAssertTrue(upright.availableOutputs.contains { $0.code == 13 })
        XCTAssertFalse(upright.availableOutputs.contains { $0.code == 25 })
    }
}
