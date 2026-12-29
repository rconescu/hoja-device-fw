import CryptoKit
import Foundation

// Opt-in GCU 0xB6 command. It exposes saved HHL profile records without
// switching the active profile or reading the global pairing record.
public struct HojaProfileSnapshotReader {
    public let profile: UInt8
    private var length: Int?
    private var checksum: UInt32 = 0
    private var nextPart = 0
    private var bytes = Data()
    private var complete = false

    public init(profile: UInt8) throws {
        guard profile < HojaProfiles.count else { throw HojaProtocolError.invalidLength }
        self.profile = profile
    }

    public var request: Data? {
        guard !complete else { return nil }
        return Data([0xB6, 1, profile, length == nil ? 0xFF : UInt8(nextPart)])
    }

    public mutating func accept(_ packet: Data) throws -> Data? {
        guard !complete, packet.count >= 5,
              packet.prefix(3) == Data([0xB6, 1, profile]),
              packet[4] == 0 else { throw HojaProtocolError.invalidState }
        if length == nil {
            guard packet.count == 11, packet[3] == 0xFF else {
                throw HojaProtocolError.invalidLength
            }
            let receivedLength = Int(packet[5]) | Int(packet[6]) << 8
            guard receivedLength > 24, receivedLength <= 4096,
                  (receivedLength + 31) / 32 <= 255 else {
                throw HojaProtocolError.invalidLength
            }
            length = receivedLength
            checksum = Self.u32(packet, at: 7)
            return nil
        }
        guard let length, nextPart < 255,
              packet.count >= 10, packet[3] == UInt8(nextPart),
              Self.u32(packet, at: 6) == checksum else {
            throw HojaProtocolError.invalidState
        }
        let count = min(32, length - bytes.count)
        guard count > 0, packet[5] == count, packet.count == 10 + count else {
            throw HojaProtocolError.invalidLength
        }
        bytes.append(packet[10...])
        nextPart += 1
        if bytes.count != length { return nil }
        guard Self.crc32(bytes) == checksum else { throw HojaProtocolError.invalidState }
        complete = true
        return bytes
    }

    private static func u32(_ data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset]) | UInt32(data[offset + 1]) << 8 |
        UInt32(data[offset + 2]) << 16 | UInt32(data[offset + 3]) << 24
    }

    static func crc32(_ data: Data) -> UInt32 {
        var value: UInt32 = 0xFFFFFFFF
        for byte in data {
            value ^= UInt32(byte)
            for _ in 0..<8 {
                value = (value >> 1) ^ (value & 1 == 0 ? 0 : 0xEDB88320)
            }
        }
        return ~value
    }
}

// Owner-private archive of all four durable profile records. The checksum
// detects corruption; this is neither encryption nor a firmware recovery kit.
public struct HojaPrivateProfilesBackup: Equatable, Sendable {
    public let firmware: HojaFirmwarePair
    public let deviceMAC: Data
    public let records: [Data]

    public init(firmware: HojaFirmwarePair, deviceMAC: Data, records: [Data]) throws {
        guard firmware.rp2040 != 0, firmware.esp32 != 0,
              deviceMAC.count == 6,
              deviceMAC != Data(repeating: 0, count: 6),
              deviceMAC != Data(repeating: 0xFF, count: 6),
              records.count == HojaProfiles.count,
              let length = records.first?.count, length > 24, length <= 4096,
              records.allSatisfy({ $0.count == length }) else {
            throw HojaProtocolError.invalidLength
        }
        self.firmware = firmware
        self.deviceMAC = deviceMAC
        self.records = records
    }

    public static func capture(first: [Data], second: [Data],
                               boundSettings: HojaBoundConfigurationBackup) throws -> Data {
        guard first == second else { throw HojaProtocolError.invalidState }
        return try Self(firmware: boundSettings.firmware,
                        deviceMAC: boundSettings.deviceMAC, records: second).encode()
    }

    public func encode() throws -> Data {
        var body = Data("HJPF".utf8) + Data([1]) + Data("GCU1".utf8)
        for shift in stride(from: 0, through: 24, by: 8) {
            body.append(UInt8(truncatingIfNeeded: firmware.rp2040 >> shift))
        }
        body.append(contentsOf: [UInt8(truncatingIfNeeded: firmware.esp32),
                                 UInt8(truncatingIfNeeded: firmware.esp32 >> 8)])
        body.append(deviceMAC)
        for record in records {
            body.append(contentsOf: [UInt8(truncatingIfNeeded: record.count),
                                     UInt8(truncatingIfNeeded: record.count >> 8)])
            body.append(record)
        }
        return body + Data(SHA256.hash(data: body))
    }

    public static func decode(_ data: Data) throws -> Self {
        guard data.count >= 21 + 4 * 2 + 32,
              data.prefix(4) == Data("HJPF".utf8), data[4] == 1,
              data[5..<9] == Data("GCU1".utf8),
              Data(SHA256.hash(data: data.dropLast(32))) == data.suffix(32) else {
            throw HojaProtocolError.invalidLength
        }
        let rp = UInt32(data[9]) | UInt32(data[10]) << 8 |
                 UInt32(data[11]) << 16 | UInt32(data[12]) << 24
        let radio = UInt16(data[13]) | UInt16(data[14]) << 8
        let bodyEnd = data.count - 32
        var cursor = 21
        var records: [Data] = []
        for _ in 0..<HojaProfiles.count {
            guard cursor + 2 <= bodyEnd else { throw HojaProtocolError.invalidLength }
            let length = Int(data[cursor]) | Int(data[cursor + 1]) << 8
            cursor += 2
            guard length > 24, length <= 4096, cursor + length <= bodyEnd else {
                throw HojaProtocolError.invalidLength
            }
            records.append(Data(data[cursor..<(cursor + length)]))
            cursor += length
        }
        guard cursor == bodyEnd else { throw HojaProtocolError.invalidLength }
        return try Self(firmware: .init(rp2040: rp, esp32: radio),
                        deviceMAC: Data(data[15..<21]), records: records)
    }

    // Compare two independently verified exports from the same controller and
    // firmware pair. This never stages writes to the profile record store.
    public static func changedProfiles(imported: Data, current: Data) throws -> [UInt8] {
        let saved = try decode(imported)
        let live = try decode(current)
        guard saved.firmware == live.firmware,
              saved.deviceMAC == live.deviceMAC else {
            throw HojaProtocolError.invalidState
        }
        return (0..<HojaProfiles.count).compactMap { index in
            saved.records[index] == live.records[index] ? nil : UInt8(index)
        }
    }

    // Prepare one selected record for the existing guarded inactive-profile
    // restore. Cross-slot copies retain the destination name; restoring a
    // record to its original slot restores its archived name as before.
    // Only same-controller, same-firmware archives are accepted here.
    public static func importTarget(imported: Data, current: Data,
                                    source: UInt8, destination: UInt8) throws -> Data {
        let saved = try decode(imported)
        let live = try decode(current)
        guard source < HojaProfiles.count, destination < HojaProfiles.count,
              saved.firmware == live.firmware,
              saved.deviceMAC == live.deviceMAC else {
            throw HojaProtocolError.invalidState
        }
        var target = saved.records[Int(source)]
        if source != destination {
            target.replaceSubrange(0..<24, with: live.records[Int(destination)].prefix(24))
        }
        guard target != live.records[Int(destination)] else {
            throw HojaProtocolError.invalidState
        }
        var records = live.records
        records[Int(destination)] = target
        return try Self(firmware: live.firmware, deviceMAC: live.deviceMAC,
                        records: records).encode()
    }

    // A saved-profile export can be older than the INFO list even when the
    // device and firmware still match. Refuse a guarded rename if any visible
    // record name has diverged; the owner must export a fresh private backup.
    public func matchesProfileNames(_ profiles: [HojaProfileInfo]) throws -> Bool {
        try HojaProfiles.validateSnapshot(profiles)
        for (index, profile) in profiles.enumerated() {
            let packet = Data([HojaProfiles.id, 0, 1, UInt8(HojaProfiles.count),
                               profile.activeIndex, UInt8(index)]) + records[index].prefix(24)
            let saved = try HojaProfileInfo.decode(packet, requestedIndex: UInt8(index))
            if saved.name != profile.name { return false }
        }
        return true
    }
}

// Owns the eight-record, two-pass read. The second pass is compared as it
// arrives, so the client never publishes a mixture of old and new profiles.
public struct HojaProfileSnapshotTransaction {
    private let boundSettings: HojaBoundConfigurationBackup
    private var reader: HojaProfileSnapshotReader
    private var first: [Data] = []
    private var pass = 0
    private var index = 0
    private var complete = false

    public init(boundSettings: HojaBoundConfigurationBackup) throws {
        self.boundSettings = boundSettings
        reader = try HojaProfileSnapshotReader(profile: 0)
    }

    public var request: Data? { complete ? nil : reader.request }
    public var progress: String { "Reading saved profiles (pass \(pass + 1) of 2)" }

    public mutating func accept(_ packet: Data) throws -> Data? {
        guard !complete else { throw HojaProtocolError.invalidState }
        guard let record = try reader.accept(packet) else { return nil }
        if pass == 0 {
            first.append(record)
        } else {
            guard first[index] == record else { throw HojaProtocolError.invalidState }
        }
        if index + 1 == HojaProfiles.count {
            if pass == 0 {
                pass = 1
                index = 0
            } else {
                complete = true
                return try HojaPrivateProfilesBackup(
                    firmware: boundSettings.firmware,
                    deviceMAC: boundSettings.deviceMAC, records: first).encode()
            }
        } else {
            index += 1
        }
        reader = try HojaProfileSnapshotReader(profile: UInt8(index))
        return nil
    }
}
