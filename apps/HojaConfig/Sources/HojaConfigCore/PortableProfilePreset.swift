import CryptoKit
import Foundation

/// A deliberately limited cross-controller preset. The private HJPF archive is
/// still the only whole-profile backup. HJPP contains no MAC, pairing record,
/// stick calibration, input mapping, name, or opaque reserved record bytes.
public struct HojaPortableProfilePreset: Sendable {
    private static let header = Data("HJPP".utf8) + Data([1]) + Data("GCU1".utf8)
    private static let recordLength = 3_027
    private static let analogTuning = 24 + 672 ..< 24 + 688
    private static let motion = 712 ..< 721
    private static let haptic = 721 ..< 723
    private static let rgbBase = 723
    private static let payloadLength = 16 + 9 + 2 + 30

    public let firmware: HojaFirmwarePair
    public let hardwareSignature: Data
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

    public static func export(current: Data, source: UInt8,
                              hardware: HojaUSBHardwareDetails) throws -> Data {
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
        let preset = Self(firmware: archive.firmware,
                          hardwareSignature: try signature(for: hardware), payload: payload)
        try preset.validate()
        return preset.encode()
    }

    public static func decode(_ data: Data) throws -> Self {
        guard data.count == header.count + 4 + 2 + 32 + payloadLength + 32,
              data.prefix(header.count) == header,
              Data(SHA256.hash(data: data.dropLast(32))) == data.suffix(32) else {
            throw HojaProtocolError.invalidLength
        }
        let at = header.count
        let firmware = HojaFirmwarePair(
            rp2040: UInt32(data[at]) | UInt32(data[at + 1]) << 8 |
                    UInt32(data[at + 2]) << 16 | UInt32(data[at + 3]) << 24,
            esp32: UInt16(data[at + 4]) | UInt16(data[at + 5]) << 8)
        let preset = Self(firmware: firmware,
                          hardwareSignature: Data(data[(at + 6)..<(at + 38)]),
                          payload: Data(data[(at + 38)..<(data.count - 32)]))
        try preset.validate()
        return preset
    }

    public func targetArchive(current: Data, destination: UInt8,
                              hardware: HojaUSBHardwareDetails) throws -> Data {
        let archive = try HojaPrivateProfilesBackup.decode(current)
        guard destination < HojaProfiles.count,
              archive.firmware == firmware,
              try Self.signature(for: hardware) == hardwareSignature,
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
        var body = Self.header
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
              hardwareSignature.count == 32, payload.count == Self.payloadLength else {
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
    }
}
