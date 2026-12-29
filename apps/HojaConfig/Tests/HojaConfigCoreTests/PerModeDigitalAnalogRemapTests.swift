import Foundation
import XCTest
@testable import HojaConfigCore

final class PerModeDigitalAnalogRemapTests: XCTestCase {
    private func fixture(version: UInt8 = 0x14, wii: Bool = true) throws ->
        (Data, HojaDeviceCapabilities, HojaUSBHardwareDetails) {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        blocks[.input]![0] = version
        for mode in HojaRemapMode.allCases {
            let offset = 1 + mode.rawValue * 180
            blocks[.input]![offset] = 0xF8 // 31 low static bits; mode zero
            blocks[.input]![offset + 1] = 0x7F
            blocks[.input]![offset + 2] = 0xAA
            blocks[.input]![offset + 3] = 0x55
            blocks[.input]![offset + 4] = 0 // A button output
        }
        let archive = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534803, esp32: 0xB005), blocks: blocks).encode()
        var device = Data(repeating: 0, count: 802)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        device[708] = 7
        var input = Data(repeating: 0, count: 360)
        input[0] = 1
        input[200] = 1 // HOME is reserved even if reported digital
        input[110] = 2 // analog source excluded
        var bluetooth = Data(repeating: 0, count: 63)
        bluetooth[55] = wii ? 1 : 0
        let hardware = try HojaUSBHardwareDetails(
            input: input, haptic: Data([1]), imu: Data([15]),
            battery: Data(repeating: 0, count: 76), bluetooth: bluetooth,
            rgb: Data(repeating: 0, count: 258))
        return (archive, try HojaDeviceCapabilities(device: device), hardware)
    }

    func testEachAnalogCapableModeChangesOnlyOutputAndStaticValue() throws {
        let (archive, device, hardware) = try fixture()
        let original = try HojaBoundConfigurationBackup.decode(archive)
        for mode in HojaRemapMode.allCases where !mode.analogOutputChoices.isEmpty {
            let snapshot = try HojaPerModeDigitalAnalogRemapSnapshot(
                archive: archive, device: device, hardware: hardware,
                mode: mode, physicalCode: 0)
            XCTAssertEqual(snapshot.currentStaticOutput, 4095)
            let output = try XCTUnwrap(snapshot.availableOutputs.first?.code)
            let target = try snapshot.targetArchive(output: output, staticOutput: 4096)
            let updated = try HojaBoundConfigurationBackup.decode(target)
            for block in HojaConfigBlock.allCases where block != .input {
                XCTAssertEqual(updated.blocks[block], original.blocks[block])
            }
            var expected = original.blocks[.input]!
            let offset = 1 + mode.rawValue * 180
            expected[offset] = 0
            expected[offset + 1] = 128
            expected[offset + 4] = UInt8(output)
            XCTAssertEqual(updated.blocks[.input], expected, mode.title)
            let reopened = try HojaPerModeDigitalAnalogRemapSnapshot(
                archive: target, device: device, hardware: hardware,
                mode: mode, physicalCode: 0)
            XCTAssertEqual(reopened.currentOutput, output)
            XCTAssertEqual(reopened.currentStaticOutput, 4096)
        }
    }

    func testHardwareVersionAndBoundsFailClosed() throws {
        let (archive, device, hardware) = try fixture(wii: false)
        let snapshot = try HojaPerModeDigitalAnalogRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .switchPro, physicalCode: 0)
        XCTAssertThrowsError(try snapshot.targetArchive(output: 14, staticOutput: 4096))
        XCTAssertThrowsError(try snapshot.targetArchive(output: 18, staticOutput: 4097))
        XCTAssertThrowsError(try HojaPerModeDigitalAnalogRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .switchPro, physicalCode: 11))
        XCTAssertThrowsError(try HojaPerModeDigitalAnalogRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .switchPro, physicalCode: 20))
        XCTAssertThrowsError(try HojaPerModeDigitalAnalogRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .wiiClassic, physicalCode: 0))
        XCTAssertThrowsError(try HojaPerModeDigitalAnalogRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .snes, physicalCode: 0))
        let gamecube = try HojaPerModeDigitalAnalogRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .gamecube, physicalCode: 0)
        XCTAssertThrowsError(try gamecube.targetArchive(output: 12, staticOutput: 783))
        let (old, oldDevice, oldHardware) = try fixture(version: 0x13)
        XCTAssertThrowsError(try HojaPerModeDigitalAnalogRemapSnapshot(
            archive: old, device: oldDevice, hardware: oldHardware,
            mode: .switchPro, physicalCode: 0))
    }
}
