import Foundation

// Source-only B7 transaction. The firmware stages one inactive HHL profile in
// SRAM, compares the old record CRC and commits through the settings task.
// The client serializes one request and reply at a time; it never retries a
// lost COMMIT acknowledgement without re-reading the durable profile.
public struct HojaProfileRestoreTransaction {
    public enum Phase { case beginning, sendingPart, committing, firstRead, secondRead, complete }
    public private(set) var phase: Phase = .beginning
    public let profile: UInt8
    public let target: Data
    private let token: UInt32
    private let oldCRC: UInt32
    private let newCRC: UInt32
    private var part = 0
    private var reader: HojaProfileSnapshotReader?

    public init(targetArchive: Data, currentArchive: Data,
                exportedCurrentArchive: Data, firmware: HojaFirmwarePair,
                activeProfile: UInt8, profile: UInt8, token: UInt32) throws {
        let saved = try HojaPrivateProfilesBackup.decode(targetArchive)
        let current = try HojaPrivateProfilesBackup.decode(currentArchive)
        guard exportedCurrentArchive == currentArchive,
              saved.firmware == current.firmware, saved.deviceMAC == current.deviceMAC,
              current.firmware == firmware, token != 0,
              profile < HojaProfiles.count, activeProfile < HojaProfiles.count,
              profile != activeProfile,
              saved.records[Int(profile)].count == current.records[Int(profile)].count,
              saved.records[Int(profile)] != current.records[Int(profile)] else {
            throw HojaProtocolError.invalidState
        }
        self.profile = profile
        target = saved.records[Int(profile)]
        self.token = token
        oldCRC = HojaProfileSnapshotReader.crc32(current.records[Int(profile)])
        newCRC = HojaProfileSnapshotReader.crc32(target)
    }

    public var request: Data? {
        let header = Data([0xB7, 1])
        let fixed = Data([profile]) + littleEndian(token)
        switch phase {
        case .beginning:
            return header + Data([0]) + fixed + littleEndian(UInt16(target.count)) +
                littleEndian(oldCRC) + littleEndian(newCRC)
        case .sendingPart:
            let start = part * 32
            let bytes = target[start..<min(start + 32, target.count)]
            return header + Data([1]) + fixed + Data([UInt8(part), UInt8(bytes.count)]) + bytes
        case .committing:
            return header + Data([2]) + fixed
        case .firstRead, .secondRead:
            return reader?.request
        case .complete:
            return nil
        }
    }

    public mutating func accept(_ packet: Data) throws -> Bool {
        switch phase {
        case .beginning, .sendingPart, .committing:
            let op: UInt8 = phase == .beginning ? 0 : (phase == .sendingPart ? 1 : 2)
            guard packet.count == 10, packet.prefix(3) == Data([0xB7, 1, op]),
                  packet[3] == 0, packet[4] == profile,
                  readU32(packet, at: 6) == token else {
                throw HojaProtocolError.invalidState
            }
            if phase == .beginning {
                guard packet[5] == 0 else { throw HojaProtocolError.invalidState }
                phase = .sendingPart
            } else if phase == .sendingPart {
                guard packet[5] == UInt8(part + 1) else {
                    throw HojaProtocolError.invalidState
                }
                part += 1
                if part * 32 >= target.count { phase = .committing }
            } else {
                guard packet[5] == 0 else { throw HojaProtocolError.invalidState }
                reader = try HojaProfileSnapshotReader(profile: profile)
                phase = .firstRead
            }
            return false
        case .firstRead, .secondRead:
            guard var active = reader else { throw HojaProtocolError.invalidState }
            let record = try active.accept(packet)
            reader = active
            if let record {
                guard record == target else { throw HojaProtocolError.invalidState }
                if phase == .firstRead {
                    reader = try HojaProfileSnapshotReader(profile: profile)
                    phase = .secondRead
                } else {
                    reader = nil
                    phase = .complete
                    return true
                }
            }
            return false
        case .complete:
            throw HojaProtocolError.invalidState
        }
    }

    private func littleEndian(_ value: UInt16) -> Data {
        Data([UInt8(truncatingIfNeeded: value), UInt8(truncatingIfNeeded: value >> 8)])
    }

    private func littleEndian(_ value: UInt32) -> Data {
        Data((0..<4).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) })
    }

    private func readU32(_ data: Data, at offset: Int) -> UInt32 {
        (0..<4).reduce(0) { $0 | UInt32(data[offset + $1]) << ($1 * 8) }
    }
}
