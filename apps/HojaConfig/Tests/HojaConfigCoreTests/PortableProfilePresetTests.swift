import CryptoKit
import Foundation
import XCTest
@testable import HojaConfigCore

final class PortableProfilePresetTests: XCTestCase {
    private let pair = HojaFirmwarePair(rp2040: 1798534803, esp32: 0xB005)

    private func hardware(extraInput: Bool = false,
                          withReserved: Bool = false) throws -> HojaUSBHardwareDetails {
        var input = Data(repeating: 0, count: 360)
        input[0] = 1
        if extraInput { input[10] = 1 }
        if withReserved { input[200] = 1; input[220] = 1 }
        var rgb = Data(repeating: 0, count: 258)
        rgb[0] = 6
        for (index, name) in ["L Stick", "A", "B", "X", "Y", "Power"].enumerated() {
            rgb.replaceSubrange((1 + 8 * index)..<(1 + 8 * index + name.utf8.count),
                                with: name.utf8)
        }
        return try HojaUSBHardwareDetails(
            input: input, haptic: Data([3]), imu: Data([15]),
            battery: Data(repeating: 0, count: 76),
            bluetooth: Data(repeating: 0, count: 63), rgb: rgb)
    }

    private func record(_ marker: UInt8) -> Data {
        var value = Data(repeating: marker, count: 3_027)
        // Deliberately private-looking calibration and mapping bytes.
        value.replaceSubrange(0..<24, with: Data(repeating: marker, count: 24))
        for offset in stride(from: 696, through: 704, by: 2) {
            value[offset] = 100
            value[offset + 1] = 0
        }
        value[700] = 0
        value[701] = 0
        for offset in [706, 708] {
            value[offset] = 88
            value[offset + 1] = 2
        }
        value[710] = 51
        value[711] = 51
        value[712] = 0
        for offset in 713..<719 { value[offset] = 100 }
        value[722] = 1
        value[723] = 0x12
        value[724] = 1
        value[725] = 0x2C
        value[726] = 1
        for index in 0..<6 {
            value[727 + index * 4] = UInt8(index + 1)
            value[730 + index * 4] = 0
        }
        value[855] = 0
        value[856] = 8
        value[857] = 1
        return value
    }

    private func mappingRecord(_ marker: UInt8) -> Data {
        var value = record(marker)
        let inputBase = 24 + 688 + 9 + 2 + 256
        value[inputBase] = 0x14
        value[inputBase + 1 + 9 * 36 * 5] = 1
        value[inputBase + 2 + 9 * 36 * 5] = 1
        for mode in 0..<9 {
            let slot = inputBase + 1 + mode * 180
            value.replaceSubrange(slot..<(slot + 5), with: [0, 0, 0, 0, 0xFF])
        }
        value[inputBase + 1 + 4] = 1 // Physical A emits logical B on Switch.
        return value
    }

    private func capabilities() throws -> HojaDeviceCapabilities {
        var data = Data(repeating: 0, count: HojaStaticBlock.device.byteCount)
        data.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        data[708] = 0x07
        return try HojaDeviceCapabilities(device: data)
    }

    func testPortablePresetPreservesIdentityCalibrationMappingsAndReservedBytes() throws {
        let sourceRecord = record(0xA5)
        let source = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: Data([1, 2, 3, 4, 5, 6]),
            records: [sourceRecord, sourceRecord, sourceRecord, sourceRecord]).encode()
        let portable = try HojaPortableProfilePreset.export(
            current: source, source: 2, hardware: hardware())
        XCTAssertEqual(portable.count, 4 + 1 + 4 + 4 + 2 + 32 + 57 + 32)
        XCTAssertFalse(portable.contains(Data([1, 2, 3, 4, 5, 6])))
        XCTAssertFalse(portable.contains(Data(repeating: 0xA5, count: 24)))
        var destinationRecord = record(0x5A)
        destinationRecord[697] = 0
        let destination = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: Data([6, 5, 4, 3, 2, 1]),
            records: [destinationRecord, destinationRecord,
                      destinationRecord, destinationRecord]).encode()
        let target = try HojaPortableProfilePreset.decode(portable).targetArchive(
            current: destination, destination: 1, hardware: hardware())
        let restored = try HojaPrivateProfilesBackup.decode(target)
        let before = try HojaPrivateProfilesBackup.decode(destination)
        XCTAssertEqual(restored.deviceMAC, before.deviceMAC)
        for index in [0, 2, 3] { XCTAssertEqual(restored.records[index], before.records[index]) }
        let result = restored.records[1]
        XCTAssertEqual(result[0..<696], destinationRecord[0..<696])
        XCTAssertEqual(result[696..<712], sourceRecord[696..<712])
        XCTAssertEqual(result[712..<723], sourceRecord[712..<723])
        XCTAssertEqual(result[723], destinationRecord[723])
        XCTAssertEqual(result[724..<751], sourceRecord[724..<751])
        XCTAssertEqual(result[751..<855], destinationRecord[751..<855])
        XCTAssertEqual(result[855..<858], sourceRecord[855..<858])
        XCTAssertEqual(result[858..<3_027], destinationRecord[858..<3_027])
    }

    func testPortablePresetRejectsChangedHardwareFirmwareAndCorruption() throws {
        let sourceRecord = record(0xA5)
        let source = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: Data([1, 2, 3, 4, 5, 6]),
            records: Array(repeating: sourceRecord, count: 4)).encode()
        let file = try HojaPortableProfilePreset.export(
            current: source, source: 0, hardware: hardware())
        XCTAssertThrowsError(try HojaPortableProfilePreset.decode(file).targetArchive(
            current: source, destination: 1, hardware: hardware(extraInput: true)))
        var corrupt = file
        corrupt[50] ^= 1
        XCTAssertThrowsError(try HojaPortableProfilePreset.decode(corrupt))
        let otherFirmware = try HojaPrivateProfilesBackup(
            firmware: .init(rp2040: pair.rp2040 + 1, esp32: pair.esp32),
            deviceMAC: Data([1, 2, 3, 4, 5, 6]),
            records: Array(repeating: sourceRecord, count: 4)).encode()
        XCTAssertThrowsError(try HojaPortableProfilePreset.decode(file).targetArchive(
            current: otherFirmware, destination: 1, hardware: hardware()))
    }

    func testRechecksEveryPortablePayloadByteWithValidFileDigest() throws {
        let sourceRecord = record(0xA5)
        let destinationRecord = record(0x5A)
        let source = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: Data([1, 2, 3, 4, 5, 6]),
            records: Array(repeating: sourceRecord, count: 4)).encode()
        let destination = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: Data([6, 5, 4, 3, 2, 1]),
            records: Array(repeating: destinationRecord, count: 4)).encode()
        let file = try HojaPortableProfilePreset.export(
            current: source, source: 0, hardware: hardware())
        // HJPP v1: 9-byte header, 6-byte firmware pair, 32-byte public
        // hardware signature, 57-byte allowlisted payload and a SHA-256 digest.
        let firstPayloadByte = 47
        let lastPayloadByte = firstPayloadByte + 57
        XCTAssertEqual(file.count, lastPayloadByte + 32)
        let allowed = Set(Array(696..<712) + Array(712..<723) +
                          Array(724..<751) + Array(855..<858))
        var accepted = 0
        var rejected = 0
        for offset in firstPayloadByte..<lastPayloadByte {
            for replacement in [UInt8(0), UInt8(0xFF)] where file[offset] != replacement {
                var mutated = Data(file.prefix(lastPayloadByte))
                mutated[offset] = replacement
                mutated.append(contentsOf: SHA256.hash(data: mutated))
                do {
                    let preset = try HojaPortableProfilePreset.decode(mutated)
                    let target = try preset.targetArchive(
                        current: destination, destination: 1, hardware: hardware())
                    let restored = try HojaPrivateProfilesBackup.decode(target)
                    XCTAssertEqual(restored.deviceMAC, Data([6, 5, 4, 3, 2, 1]))
                    for slot in [0, 2, 3] {
                        XCTAssertEqual(restored.records[slot], destinationRecord)
                    }
                    for index in destinationRecord.indices where !allowed.contains(index) {
                        XCTAssertEqual(restored.records[1][index], destinationRecord[index])
                    }
                    accepted += 1
                } catch {
                    rejected += 1
                }
            }
        }
        XCTAssertGreaterThan(accepted, 0)
        XCTAssertGreaterThan(rejected, 0)
    }

    func testPortableMappingsRequireExactHardwareAndPreserveReservedSlots() throws {
        let sourceRecord = mappingRecord(0xA5)
        var destinationRecord = mappingRecord(0x5A)
        let inputBase = 24 + 688 + 9 + 2 + 256
        destinationRecord[inputBase + 5] = 0
        let source = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: Data([1, 2, 3, 4, 5, 6]),
            records: Array(repeating: sourceRecord, count: 4)).encode()
        let destination = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: Data([6, 5, 4, 3, 2, 1]),
            records: Array(repeating: destinationRecord, count: 4)).encode()
        let preset = try HojaPortableProfilePreset.export(
            current: source, source: 0, hardware: hardware(withReserved: true),
            device: capabilities(), includeMappings: true)
        let decoded = try HojaPortableProfilePreset.decode(preset)
        XCTAssertTrue(decoded.includesMappings)
        XCTAssertEqual(preset.count, 9 + 6 + 32 + 57 + 3 + 1620 + 32)
        let mappingStart = 47 + 57 + 3
        for excludedCode in [1, 20, 22] {
            let offset = mappingStart + excludedCode * 5
            XCTAssertEqual(Data(preset[offset..<(offset + 5)]), Data(repeating: 0, count: 5))
        }
        let target = try decoded.targetArchive(current: destination, destination: 1,
                                               hardware: hardware(withReserved: true),
                                               device: capabilities())
        let restored = try HojaPrivateProfilesBackup.decode(target)
        XCTAssertEqual(restored.deviceMAC, Data([6, 5, 4, 3, 2, 1]))
        XCTAssertEqual(restored.records[1][inputBase + 5], 1)
        XCTAssertEqual(restored.records[1][inputBase + 1 + 5], destinationRecord[inputBase + 1 + 5])
        for reservedCode in [20, 22] {
            let index = inputBase + 1 + reservedCode * 5
            XCTAssertEqual(restored.records[1][index..<(index + 5)],
                           destinationRecord[index..<(index + 5)])
        }
        for index in [0, 2, 3] { XCTAssertEqual(restored.records[index], destinationRecord) }
        XCTAssertEqual(restored.records[1][0..<696], destinationRecord[0..<696])
        XCTAssertThrowsError(try decoded.targetArchive(current: destination,
            destination: 1, hardware: hardware(extraInput: true), device: capabilities()))

        var wrongCode = Data(preset.dropLast(32))
        wrongCode[47 + 57 + 3 + 4] = 127
        wrongCode.append(contentsOf: SHA256.hash(data: wrongCode))
        XCTAssertThrowsError(try HojaPortableProfilePreset.decode(wrongCode)
            .targetArchive(current: destination, destination: 1,
                           hardware: hardware(withReserved: true), device: capabilities()))
        var injectedReserved = Data(preset.dropLast(32))
        injectedReserved[mappingStart + 20 * 5] = 1
        injectedReserved.append(contentsOf: SHA256.hash(data: injectedReserved))
        XCTAssertThrowsError(try HojaPortableProfilePreset.decode(injectedReserved)
            .targetArchive(current: destination, destination: 1,
                           hardware: hardware(withReserved: true), device: capabilities()))
        var mismatchedRecord = destinationRecord
        mismatchedRecord[inputBase + 1 + 9 * 36 * 5] = 0
        let mismatched = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: Data([6, 5, 4, 3, 2, 1]),
            records: Array(repeating: mismatchedRecord, count: 4)).encode()
        XCTAssertThrowsError(try decoded.targetArchive(current: mismatched,
            destination: 1, hardware: hardware(withReserved: true), device: capabilities()))

        var badModeRecord = sourceRecord
        badModeRecord[inputBase + 1] = 3
        let badMode = try HojaPrivateProfilesBackup(
            firmware: pair, deviceMAC: Data([1, 2, 3, 4, 5, 6]),
            records: Array(repeating: badModeRecord, count: 4)).encode()
        XCTAssertThrowsError(try HojaPortableProfilePreset.export(
            current: badMode, source: 0, hardware: hardware(withReserved: true),
            device: capabilities(), includeMappings: true))
    }
}
