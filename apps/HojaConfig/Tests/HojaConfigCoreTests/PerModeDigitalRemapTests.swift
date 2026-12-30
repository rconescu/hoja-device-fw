import Foundation
import XCTest
@testable import HojaConfigCore

final class PerModeDigitalRemapTests: XCTestCase {
    private func fixture(flags: UInt8 = 7, wii: Bool = true,
                         version: UInt8 = 0x14, flickVersion: UInt8 = 0x14,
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
            blocks[.input]![1 + mode.rawValue * 180 + 4] = 0
        }
        let archive = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534803, esp32: 0xB005), blocks: blocks).encode()
        var device = Data(repeating: 0, count: 802)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        device[708] = flags
        var input = Data(repeating: 0, count: 360)
        input[0] = 1
        input[10] = 1
        input[200] = 1 // HOME is intentionally not editable.
        var bluetooth = Data(repeating: 0, count: 63)
        bluetooth[55] = wii ? 1 : 0
        let hardware = try HojaUSBHardwareDetails(
            input: input, haptic: Data([1]), imu: Data([15]),
            battery: Data(repeating: 0, count: 76), bluetooth: bluetooth,
            rgb: Data(repeating: 0, count: 258))
        return (archive, try HojaDeviceCapabilities(device: device), hardware)
    }

    func testAllSupportedProfilesChangeOnlySelectedOutputByte() throws {
        let (archive, device, hardware) = try fixture()
        let original = try HojaBoundConfigurationBackup.decode(archive)
        for mode in HojaRemapMode.allCases {
            XCTAssertTrue(mode.isSupported(device: device, hardware: hardware))
            let snapshot = try HojaPerModeDigitalRemapSnapshot(
                archive: archive, device: device, hardware: hardware,
                mode: mode, physicalCode: 0)
            XCTAssertEqual(snapshot.currentOutput, 0)
            XCTAssertEqual(try snapshot.targetArchive(output: 0), archive)
            let desired = try XCTUnwrap(snapshot.availableOutputs.last).code
            let target = try snapshot.targetArchive(output: desired)
            let updated = try HojaBoundConfigurationBackup.decode(target)
            for block in HojaConfigBlock.allCases where block != .input {
                XCTAssertEqual(updated.blocks[block], original.blocks[block])
            }
            var expected = original.blocks[.input]!
            expected[1 + mode.rawValue * 180 + 4] = UInt8(desired)
            XCTAssertEqual(updated.blocks[.input], expected)
        }
    }

    func testUnsupportedHardwareVersionAndReservedInputsFailClosed() throws {
        let (archive, device, hardware) = try fixture(flags: 4, wii: false)
        XCTAssertFalse(HojaRemapMode.snes.isSupported(device: device, hardware: hardware))
        XCTAssertFalse(HojaRemapMode.n64.isSupported(device: device, hardware: hardware))
        XCTAssertFalse(HojaRemapMode.wiiClassic.isSupported(device: device, hardware: hardware))
        XCTAssertThrowsError(try HojaPerModeDigitalRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .wiiClassic, physicalCode: 0))
        XCTAssertThrowsError(try HojaPerModeDigitalRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .switchPro, physicalCode: 20))
        let snapshot = try HojaPerModeDigitalRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .switchPro, physicalCode: 0)
        XCTAssertThrowsError(try snapshot.targetArchive(output: 100))
        let (old, oldDevice, oldHardware) = try fixture(version: 0x13)
        XCTAssertThrowsError(try HojaPerModeDigitalRemapSnapshot(
            archive: old, device: oldDevice, hardware: oldHardware,
            mode: .switchPro, physicalCode: 0))
    }

    func testOptionalSwitchAndGameCubeOutputsFollowFirmwareMarkers() throws {
        let (modern, device, hardware) = try fixture()
        let switchModern = try HojaPerModeDigitalRemapSnapshot(
            archive: modern, device: device, hardware: hardware,
            mode: .switchPro, physicalCode: 0)
        XCTAssertTrue(switchModern.availableOutputs.contains { $0.code == 26 })
        let gcModern = try HojaPerModeDigitalRemapSnapshot(
            archive: modern, device: device, hardware: hardware,
            mode: .gamecube, physicalCode: 0)
        XCTAssertEqual(gcModern.availableOutputs.last?.code, 28)
        XCTAssertNoThrow(try gcModern.targetArchive(output: 24))

        let (old, oldDevice, oldHardware) = try fixture(
            flickVersion: 0x12, gamecubeNS2Marker: 0)
        let switchOld = try HojaPerModeDigitalRemapSnapshot(
            archive: old, device: oldDevice, hardware: oldHardware,
            mode: .switchPro, physicalCode: 0)
        XCTAssertFalse(switchOld.availableOutputs.contains { $0.code == 26 })
        XCTAssertThrowsError(try switchOld.targetArchive(output: 26))
        let gcOld = try HojaPerModeDigitalRemapSnapshot(
            archive: old, device: oldDevice, hardware: oldHardware,
            mode: .gamecube, physicalCode: 0)
        XCTAssertFalse(gcOld.availableOutputs.contains { $0.code == 24 })
        XCTAssertThrowsError(try gcOld.targetArchive(output: 24))
        XCTAssertNoThrow(try gcOld.targetArchive(output: 0))
    }

    func testFittedSteamAndWiiFamilyOutputChoices() throws {
        let (archive, device, hardware) = try fixture()
        let steam = try HojaPerModeDigitalRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .steam, physicalCode: 0)
        XCTAssertEqual(steam.availableOutputs.map(\.code), [0, 1, 20])
        XCTAssertThrowsError(try steam.targetArchive(output: 37))
        let classic = try HojaPerModeDigitalRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .wiiClassic, physicalCode: 0)
        XCTAssertFalse(classic.availableOutputs.contains { $0.code == 11 })
        XCTAssertTrue(classic.availableOutputs.contains { $0.code == 17 })
        XCTAssertThrowsError(try classic.targetArchive(output: 50))
        let retained = HojaRemapMode.wiiClassic.availableOutputs(
            blocks: try HojaBoundConfigurationBackup.decode(archive).blocks,
            hardware: hardware, currentOutput: 50)
        XCTAssertTrue(retained.contains { $0.code == 50 })
        let upright = try HojaPerModeDigitalRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .wiiUpright, physicalCode: 0)
        XCTAssertTrue(upright.availableOutputs.contains { $0.code == 11 })
        XCTAssertFalse(upright.availableOutputs.contains { $0.code == 17 })
        XCTAssertThrowsError(try upright.targetArchive(output: 17))
    }

    func testAnalogDestinationCanReturnToDigitalWithoutChangingStaticOutput() throws {
        let (archive, device, hardware) = try fixture()
        let original = try HojaPerModeDigitalAnalogRemapSnapshot(
            archive: archive, device: device, hardware: hardware,
            mode: .switchPro, physicalCode: 0)
        let analog = try original.targetArchive(output: 18, staticOutput: 3000)
        let snapshot = try HojaPerModeDigitalRemapSnapshot(
            archive: analog, device: device, hardware: hardware,
            mode: .switchPro, physicalCode: 0)
        XCTAssertEqual(snapshot.currentOutput, 18)
        let restored = try snapshot.targetArchive(output: 0)
        var expected = try HojaBoundConfigurationBackup.decode(analog).blocks[.input]!
        expected[5] = 0
        XCTAssertEqual(try HojaBoundConfigurationBackup.decode(restored).blocks[.input],
                       expected)
    }

    func testCatalogHasUniqueInRangeCodesForEveryMode() {
        let maxCodes = [30, 25, 12, 18, 29, 38, 54, 54, 54]
        for mode in HojaRemapMode.allCases {
            let codes = mode.outputChoices.map(\.code)
            let analogCodes = mode.analogOutputChoices.map(\.code)
            XCTAssertFalse(codes.isEmpty)
            XCTAssertEqual(Set(codes).count, codes.count)
            XCTAssertEqual(Set(analogCodes).count, analogCodes.count)
            XCTAssertTrue(codes.allSatisfy { (0..<maxCodes[mode.rawValue]).contains($0) })
            XCTAssertTrue(Set(codes).isDisjoint(with: analogCodes),
                          "A destination cannot be both digital and analog in \(mode.title)")
            XCTAssertEqual(Set(codes).union(analogCodes), Set(0..<maxCodes[mode.rawValue]),
                           "Every supported firmware output code needs exactly one Mac editor route in \(mode.title)")
        }
        XCTAssertEqual(HojaRemapMode.wiiClassic.outputChoices.first(where: {
            $0.title == "Pointer-Center"
        })?.code, 44)
        XCTAssertEqual(HojaRemapMode.wiiClassic.outputChoices.first(where: {
            $0.title == "Extension-Toggle"
        })?.code, 45)
        XCTAssertEqual(HojaRemapMode.switchPro.outputChoices.first(where: {
            $0.title == "Flick-Up"
        })?.code, 26)
    }
}
