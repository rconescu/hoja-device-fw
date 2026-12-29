import Foundation
import XCTest
@testable import HojaConfigCore

final class PerModeAnalogButtonRemapTests: XCTestCase {
    func testButtonPickerExcludesProductionAnalogOutputCodes() {
        // Matches the pinned mapper.c _<mode>_output_types tables. A future
        // firmware output-table change must be reviewed before extending this editor.
        let analog: [HojaRemapMode: Set<Int>] = [
            .switchPro: Set(18...25), .xinput: Set(15...24),
            .snes: [], .n64: Set(14...17),
            .gamecube: Set(12...21),
            .steam: Set([11, 13] + Array(27...30) + Array(32...35)),
            .wiiUpright: Set(Array(13...16) + [25, 26] + Array(32...43)),
            .wiiClassic: Set(Array(13...16) + [25, 26] + Array(32...43)),
            .wiiSideways: Set(Array(13...16) + [25, 26] + Array(32...43)),
        ]
        for mode in HojaRemapMode.allCases {
            let invalid = mode.outputChoices.filter { (analog[mode] ?? []).contains($0.code) }
            XCTAssertTrue(invalid.isEmpty, "\(mode.title): \(invalid)")
        }
    }

    private func fixture(version: UInt8 = 0x14, wii: Bool = true,
                         flickVersion: UInt8 = 0x14,
                         gamecubeNS2Marker: UInt8 = 1) throws ->
        (Data, HojaDeviceCapabilities, HojaUSBHardwareDetails) {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        blocks[.input]![0] = version
        blocks[.input]![1622] = gamecubeNS2Marker
        blocks[.imu]![0] = flickVersion
        for mode in HojaRemapMode.allCases {
            let offset = 1 + mode.rawValue * 180 + 11 * 5
            blocks[.input]![offset] = 0xA2 // passthrough plus reserved high bits
            blocks[.input]![offset + 1] = 0x35 // preserved static output
            blocks[.input]![offset + 2] = 0
            blocks[.input]![offset + 3] = 8
            blocks[.input]![offset + 4] = 0xFF // no current button output
        }
        let archive = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534803, esp32: 0xB005), blocks: blocks).encode()
        var device = Data(repeating: 0, count: 802)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        device[708] = 7
        var input = Data(repeating: 0, count: 360)
        input[0] = 1 // fitted A is a valid Steam destination
        input[110] = 2 // physical L analog travel
        input[270] = 3 // physical stick direction
        input[200] = 2 // HOME remains reserved even if misreported
        var bluetooth = Data(repeating: 0, count: 63)
        bluetooth[55] = wii ? 1 : 0
        let hardware = try HojaUSBHardwareDetails(
            input: input, haptic: Data([1]), imu: Data([15]),
            battery: Data(repeating: 0, count: 76), bluetooth: bluetooth,
            rgb: Data(repeating: 0, count: 258))
        return (archive, try HojaDeviceCapabilities(device: device), hardware)
    }

    func testEachModeChangesOnlyAnalogSlotModeThresholdAndCode() throws {
        let (archive, device, hardware) = try fixture()
        let original = try HojaBoundConfigurationBackup.decode(archive)
        for mode in HojaRemapMode.allCases {
            let edit = try HojaPerModeAnalogButtonRemapSnapshot(
                archive: archive, device: device, hardware: hardware,
                mode: mode, physicalCode: 11)
            XCTAssertEqual(edit.currentOutput, -1)
            XCTAssertNil(edit.currentBehavior)
            XCTAssertEqual(edit.currentThreshold, 2048)
            let target = try edit.targetArchive(output: 0, behavior: .threshold,
                                                threshold: 1024)
            let updated = try HojaBoundConfigurationBackup.decode(target)
            for block in HojaConfigBlock.allCases where block != .input {
                XCTAssertEqual(updated.blocks[block], original.blocks[block])
            }
            var expected = original.blocks[.input]!
            let offset = 1 + mode.rawValue * 180 + 11 * 5
            expected[offset] = 0xA1
            expected[offset + 2] = 0
            expected[offset + 3] = 4
            expected[offset + 4] = 0
            XCTAssertEqual(updated.blocks[.input], expected)
            let reopened = try HojaPerModeAnalogButtonRemapSnapshot(
                archive: target, device: device, hardware: hardware,
                mode: mode, physicalCode: 11)
            XCTAssertEqual(try reopened.targetArchive(output: 0, behavior: .threshold,
                                                       threshold: 1024), target)
        }
        let stick = try HojaPerModeAnalogButtonRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .switchPro, physicalCode: 27)
        XCTAssertEqual(stick.physicalInput.type, 3)
    }

    func testInvalidHardwareVersionOutputAndUnsafeThresholdFailClosed() throws {
        let (archive, device, hardware) = try fixture(wii: false)
        XCTAssertThrowsError(try HojaPerModeAnalogButtonRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .wiiClassic, physicalCode: 11))
        XCTAssertThrowsError(try HojaPerModeAnalogButtonRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .switchPro, physicalCode: 20))
        let edit = try HojaPerModeAnalogButtonRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .switchPro, physicalCode: 11)
        XCTAssertThrowsError(try edit.targetArchive(output: 99, behavior: .rapid,
                                                     threshold: 2048))
        XCTAssertThrowsError(try edit.targetArchive(output: 0, behavior: .rapid,
                                                     threshold: 0))
        let (old, oldDevice, oldHardware) = try fixture(version: 0x13)
        XCTAssertThrowsError(try HojaPerModeAnalogButtonRemapSnapshot(
            archive: old, device: oldDevice, hardware: oldHardware,
            mode: .switchPro, physicalCode: 11))
    }

    func testOptionalOutputsAreGatedForAnalogSourceToo() throws {
        let (modern, device, hardware) = try fixture()
        let gcModern = try HojaPerModeAnalogButtonRemapSnapshot(
            archive: modern, device: device, hardware: hardware,
            mode: .gamecube, physicalCode: 11)
        XCTAssertNoThrow(try gcModern.targetArchive(output: 24, behavior: .threshold,
                                                    threshold: 2048))
        let (old, oldDevice, oldHardware) = try fixture(
            flickVersion: 0x12, gamecubeNS2Marker: 0)
        let gcOld = try HojaPerModeAnalogButtonRemapSnapshot(
            archive: old, device: oldDevice, hardware: oldHardware,
            mode: .gamecube, physicalCode: 11)
        XCTAssertThrowsError(try gcOld.targetArchive(output: 24, behavior: .threshold,
                                                    threshold: 2048))
        let switchOld = try HojaPerModeAnalogButtonRemapSnapshot(
            archive: old, device: oldDevice, hardware: oldHardware,
            mode: .switchPro, physicalCode: 11)
        XCTAssertThrowsError(try switchOld.targetArchive(output: 26, behavior: .threshold,
                                                        threshold: 2048))
    }
}
