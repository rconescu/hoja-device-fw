import CryptoKit
import Foundation

/// A cross-controller preset. The private HJPF archive remains the only
/// whole-profile backup. HJPP never contains MAC, pairing, stick calibration,
/// profile names or opaque reserved bytes. V2 may carry fitted input mappings
/// when both devices have the same public hardware and firmware capabilities.
public struct HojaPortableProfilePreset: Sendable {
    private static func header(_ version: UInt8) -> Data {
        Data("HJPP".utf8) + Data([version]) + Data("GCU1".utf8)
    }
    private static let recordLength = 3_027
    private static let analogTuning = 24 + 672 ..< 24 + 688
    private static let motion = 712 ..< 721
    private static let haptic = 721 ..< 723
    private static let rgbBase = 723
    private static let payloadLength = 16 + 9 + 2 + 30
    private static let inputBase = 24 + 688 + 9 + 2 + 256
    private static let mappingLength = 9 * 36 * 5
    private static let mappingMetadataLength = 3

    public let firmware: HojaFirmwarePair
    public let hardwareSignature: Data
    public let includesMappings: Bool
    private let payload: Data

    /// Bind to the public fitted-input and output inventory, not a controller
    /// address or its battery/radio serial data.
    public static func signature(for hardware: HojaUSBHardwareDetails) throws -> Data {
        guard hardware.hasGCU1PaletteOrder else { throw HojaProtocolError.invalidState }
        var bytes = Data("GCU1-hardware-v1".utf8)
        bytes.append(contentsOf: [hardware.hapticHD ? 1 : 0,
                                  hardware.hapticSD ? 1 : 0,
                                  hardware.gyro ? 1 : 0,
                                  hardware.accelerometer ? 1 : 0])
        for input in hardware.inputs.sorted(by: { $0.code < $1.code }) {
            bytes.append(contentsOf: [UInt8(input.code), input.type,
                                      UInt8(bitPattern: input.rgbGroup)])
        }
        return Data(SHA256.hash(data: bytes))
    }

    private static func mappingSignature(for hardware: HojaUSBHardwareDetails,
                                         device: HojaDeviceCapabilities) throws -> Data {
        var bytes = try signature(for: hardware)
        bytes.append(contentsOf: [hardware.wii ? 1 : 0,
                                  device.snes ? 1 : 0,
                                  device.joybus ? 1 : 0,
                                  device.mechanicalTriggers ? 1 : 0])
        return Data(SHA256.hash(data: bytes))
    }

    public static func export(current: Data, source: UInt8,
                              hardware: HojaUSBHardwareDetails,
                              device: HojaDeviceCapabilities? = nil,
                              includeMappings: Bool = false) throws -> Data {
        let archive = try HojaPrivateProfilesBackup.decode(current)
        guard source < HojaProfiles.count,
              archive.records[Int(source)].count == recordLength else {
            throw HojaProtocolError.invalidState
        }
        let record = archive.records[Int(source)]
        var payload = Data()
        for range in [analogTuning, motion, haptic] {
            payload.append(record[range])
        }
        guard record[rgbBase] == 0x12 else { throw HojaProtocolError.invalidState }
        payload.append(record[(rgbBase + 1)..<(rgbBase + 4)])
        payload.append(record[(rgbBase + 4)..<(rgbBase + 28)])
        payload.append(record[(rgbBase + 132)..<(rgbBase + 135)])
        let signature: Data
        if includeMappings {
            guard let device else { throw HojaProtocolError.invalidState }
            let input = Array(record[Self.inputBase..<(Self.inputBase + 2048)])
            guard input.first == 0x14 else { throw HojaProtocolError.invalidState }
            payload.append(contentsOf: [input[0], input[1 + Self.mappingLength],
                                        input[2 + Self.mappingLength]])
            let mapping = Data(Array(input[1..<(1 + Self.mappingLength)]))
            try validateMappings(mapping, hardware: hardware, device: device)
            var portableMapping = Data(repeating: 0, count: Self.mappingLength)
            for mode in HojaRemapMode.allCases where mode.isSupported(device: device, hardware: hardware) {
                for fitted in hardware.inputs where fitted.code < 36 && fitted.code != 20 && fitted.code != 22 {
                    let offset = mode.rawValue * 180 + fitted.code * 5
                    portableMapping.replaceSubrange(offset..<(offset + 5),
                                                    with: mapping[offset..<(offset + 5)])
                }
            }
            payload.append(portableMapping)
            signature = try mappingSignature(for: hardware, device: device)
        } else {
            signature = try Self.signature(for: hardware)
        }
        let preset = Self(firmware: archive.firmware,
                          hardwareSignature: signature,
                          includesMappings: includeMappings, payload: payload)
        try preset.validate()
        return preset.encode()
    }

    public static func decode(_ data: Data) throws -> Self {
        guard data.count >= 9 + 4 + 2 + 32 + payloadLength + 32,
              data.prefix(4) == Data("HJPP".utf8),
              data[4] == 1 || data[4] == 2 else {
            throw HojaProtocolError.invalidLength
        }
        let includesMappings = data[4] == 2
        guard data.count == 9 + 4 + 2 + 32 + payloadLength +
                            (includesMappings ? mappingMetadataLength + mappingLength : 0) + 32,
              data.prefix(9) == header(data[4]),
              Data(SHA256.hash(data: data.dropLast(32))) == data.suffix(32) else {
            throw HojaProtocolError.invalidLength
        }
        let at = 9
        let firmware = HojaFirmwarePair(
            rp2040: UInt32(data[at]) | UInt32(data[at + 1]) << 8 |
                    UInt32(data[at + 2]) << 16 | UInt32(data[at + 3]) << 24,
            esp32: UInt16(data[at + 4]) | UInt16(data[at + 5]) << 8)
        let preset = Self(firmware: firmware,
                          hardwareSignature: Data(data[(at + 6)..<(at + 38)]),
                          includesMappings: includesMappings,
                          payload: Data(data[(at + 38)..<(data.count - 32)]))
        try preset.validate()
        return preset
    }

    public func targetArchive(current: Data, destination: UInt8,
                              hardware: HojaUSBHardwareDetails,
                              device: HojaDeviceCapabilities? = nil) throws -> Data {
        let archive = try HojaPrivateProfilesBackup.decode(current)
        let expectedSignature: Data
        if includesMappings {
            guard let device else { throw HojaProtocolError.invalidState }
            expectedSignature = try Self.mappingSignature(for: hardware, device: device)
        } else {
            expectedSignature = try Self.signature(for: hardware)
        }
        guard destination < HojaProfiles.count,
              archive.firmware == firmware,
              expectedSignature == hardwareSignature,
              archive.records.allSatisfy({ $0.count == Self.recordLength }),
              archive.records[Int(destination)][Self.rgbBase] == 0x12 else {
            throw HojaProtocolError.invalidState
        }
        var record = archive.records[Int(destination)]
        var cursor = 0
        for range in [Self.analogTuning, Self.motion, Self.haptic] {
            record.replaceSubrange(range, with: payload[cursor..<(cursor + range.count)])
            cursor += range.count
        }
        record.replaceSubrange((Self.rgbBase + 1)..<(Self.rgbBase + 4),
                               with: payload[cursor..<(cursor + 3)])
        cursor += 3
        record.replaceSubrange((Self.rgbBase + 4)..<(Self.rgbBase + 28),
                               with: payload[cursor..<(cursor + 24)])
        cursor += 24
        record.replaceSubrange((Self.rgbBase + 132)..<(Self.rgbBase + 135),
                               with: payload[cursor..<(cursor + 3)])
        if includesMappings {
            guard let device else { throw HojaProtocolError.invalidState }
            cursor = Self.payloadLength + Self.mappingMetadataLength
            let metadata = payload[Self.payloadLength..<(Self.payloadLength + 3)]
            let currentInput = Array(record[Self.inputBase..<(Self.inputBase + 2048)])
            guard currentInput[0] == metadata[metadata.startIndex],
                  currentInput[1 + Self.mappingLength] == metadata[metadata.startIndex + 1],
                  currentInput[2 + Self.mappingLength] == metadata[metadata.startIndex + 2] else {
                throw HojaProtocolError.invalidState
            }
            let mapping = Data(Array(payload[cursor..<(cursor + Self.mappingLength)]))
            try Self.validateMappings(mapping, hardware: hardware, device: device,
                                      requireCanonical: true)
            for mode in HojaRemapMode.allCases where mode.isSupported(device: device, hardware: hardware) {
                for input in hardware.inputs where input.code < 36 && input.code != 20 && input.code != 22 {
                    let source = mode.rawValue * 180 + input.code * 5
                    let target = Self.inputBase + 1 + source
                    record.replaceSubrange(target..<(target + 5), with: mapping[source..<(source + 5)])
                }
            }
        }
        guard record != archive.records[Int(destination)] else {
            throw HojaProtocolError.invalidState
        }
        var records = archive.records
        records[Int(destination)] = record
        return try HojaPrivateProfilesBackup(firmware: firmware,
                                             deviceMAC: archive.deviceMAC,
                                             records: records).encode()
    }

    private func encode() -> Data {
        var body = Self.header(includesMappings ? 2 : 1)
        for shift in stride(from: 0, through: 24, by: 8) {
            body.append(UInt8(truncatingIfNeeded: firmware.rp2040 >> shift))
        }
        body.append(UInt8(truncatingIfNeeded: firmware.esp32))
        body.append(UInt8(truncatingIfNeeded: firmware.esp32 >> 8))
        body.append(hardwareSignature)
        body.append(payload)
        return body + Data(SHA256.hash(data: body))
    }

    private func validate() throws {
        guard firmware.rp2040 != 0, firmware.esp32 != 0,
              hardwareSignature.count == 32,
              payload.count == Self.payloadLength +
                  (includesMappings ? Self.mappingMetadataLength + Self.mappingLength : 0) else {
            throw HojaProtocolError.invalidLength
        }
        // Keep the portable surface restricted to values the current UI can
        // represent. Unrecognized versions or modes require a private archive.
        let motionAt = 16
        let hapticAt = motionAt + 9
        let rgbAt = hapticAt + 2
        let speed = UInt16(payload[rgbAt + 1]) | UInt16(payload[rgbAt + 2]) << 8
        let brightness = UInt16(payload[rgbAt + 27]) |
                         UInt16(payload[rgbAt + 28]) << 8
        func word(_ offset: Int) -> Int {
            Int(payload[offset]) | Int(payload[offset + 1]) << 8
        }
        let analog = [word(0), word(2), word(6), word(8)]
        let cutoff = [word(10), word(12)]
        guard payload[motionAt] <= 1,
              payload[(motionAt + 1)..<(motionAt + 7)].allSatisfy({ (50...200).contains($0) }),
              payload[hapticAt + 1] <= 1,
              analog.allSatisfy({ $0 <= 983 }),
              analog[0] + analog[2] < 2048, analog[1] + analog[3] < 2048,
              payload[4] <= 3, payload[5] <= 3,
              cutoff.allSatisfy({ (300...1500).contains($0) }),
              [payload[14], payload[15]].allSatisfy({
                  $0 == 0 || $0 == 0xFF || (1...251).contains($0)
              }),
              HojaBaseRGBMode(rawValue: payload[rgbAt]) != nil,
              (300...5000).contains(speed), brightness <= 4096,
              payload[rgbAt + 29] <= 1,
              (0..<6).allSatisfy({ payload[rgbAt + 3 + $0 * 4 + 3] == 0 }) else {
            throw HojaProtocolError.invalidState
        }
        if includesMappings && payload[Self.payloadLength] != 0x14 {
            throw HojaProtocolError.invalidState
        }
    }

    private static func validateMappings(_ bytes: Data, hardware: HojaUSBHardwareDetails,
                                         device: HojaDeviceCapabilities,
                                         requireCanonical: Bool = false) throws {
        guard bytes.count == mappingLength else { throw HojaProtocolError.invalidLength }
        for mode in HojaRemapMode.allCases {
            let supported = mode.isSupported(device: device, hardware: hardware)
            let validCodes = Set((mode.outputChoices + mode.analogOutputChoices).map(\.code))
            for codeIndex in 0..<36 {
                let offset = mode.rawValue * 180 + codeIndex * 5
                guard supported, codeIndex != 20, codeIndex != 22,
                      hardware.inputs.contains(where: { $0.code == codeIndex }) else {
                    if requireCanonical && bytes[offset..<(offset + 5)].contains(where: { $0 != 0 }) {
                        throw HojaProtocolError.invalidState
                    }
                    continue
                }
                let code = Int(Int8(bitPattern: bytes[offset + 4]))
                let staticValue = Int(bytes[offset] >> 3) | Int(bytes[offset + 1]) << 5
                let threshold = Int(bytes[offset + 2]) | Int(bytes[offset + 3]) << 8
                guard (code == -1 || validCodes.contains(code)),
                      bytes[offset] & 7 <= 2, staticValue <= 4096,
                      threshold <= 4096 else {
                    throw HojaProtocolError.invalidState
                }
            }
        }
    }
}
