import Foundation

/// Stages one complete B5/V5 record. A lost acknowledgement is uncertain;
/// callers must not repeat a write without a fresh durable snapshot.
public struct HojaFaceSequenceV5Transaction {
    public enum Phase: Equatable {
        case beginning, sendingPart, committing, firstRead, secondRead, complete
    }

    public private(set) var phase: Phase = .beginning
    public let target: Data
    private let token: UInt32
    private let oldLength: UInt16
    private let oldCRC: UInt32
    private let newCRC: UInt32
    private var part = 0
    private var reader: HojaFaceSequenceV5SnapshotReader?

    public init(currentArchive: Data, targetRecord: HojaV5MacroRecord,
                firmware: HojaFirmwarePair, token: UInt32) throws {
        let old = try HojaFaceSequenceV5Backup.decode(currentArchive)
        let oldRecord = try HojaV5MacroRecord.decode(old.record)
        let encoded = try targetRecord.encode()
        guard token != 0, old.firmware == firmware,
              targetRecord.legacy == oldRecord.legacy,
              old.record != encoded else {
            throw HojaProtocolError.invalidState
        }
        self.token = token
        target = encoded
        oldLength = UInt16(old.record.count)
        oldCRC = HojaProfileSnapshotReader.crc32(old.record)
        newCRC = HojaProfileSnapshotReader.crc32(encoded)
    }

    /// Explicit whole-record restore. Both archives must belong to the same
    /// controller and firmware pair. Ordinary editor writes use the initializer
    /// above, which cannot change the four legacy profile sequences.
    public init(currentArchive: Data, restoreArchive: Data,
                firmware: HojaFirmwarePair, token: UInt32) throws {
        let old = try HojaFaceSequenceV5Backup.decode(currentArchive)
        let restored = try HojaFaceSequenceV5Backup.decode(restoreArchive)
        let encoded = try HojaV5MacroRecord.decode(restored.record).encode()
        guard token != 0, old.firmware == firmware,
              restored.firmware == firmware,
              old.deviceMAC == restored.deviceMAC,
              old.record != encoded, restored.record == encoded else {
            throw HojaProtocolError.invalidState
        }
        self.token = token
        target = encoded
        oldLength = UInt16(old.record.count)
        oldCRC = HojaProfileSnapshotReader.crc32(old.record)
        newCRC = HojaProfileSnapshotReader.crc32(encoded)
    }

    /// First V5 commit from a V1-V4 record or an empty slot. The firmware's
    /// META command supplies the exact durable old CRC, while a fresh,
    /// double-read legacy backup supplies the values that must be preserved.
    public init(legacyArchive: Data, legacyState: HojaFaceSequenceV5LegacyState,
                targetRecord: HojaV5MacroRecord, firmware: HojaFirmwarePair,
                token: UInt32) throws {
        let saved = try HojaFaceSequenceBackup.decode(legacyArchive)
        let encoded = try targetRecord.encode()
        guard token != 0, saved.rp2040 == firmware.rp2040,
              saved.esp32 == firmware.esp32,
              targetRecord.legacy == saved.replies.map(\.value),
              !targetRecord.assignments.isEmpty else {
            throw HojaProtocolError.invalidState
        }
        self.token = token
        target = encoded
        oldLength = legacyState.length
        oldCRC = legacyState.crc
        newCRC = HojaProfileSnapshotReader.crc32(encoded)
    }

    public var request: Data? {
        let prefix = Data([0xB5, 5])
        switch phase {
        case .beginning:
            return prefix + Data([4]) + le32(token) + le16(oldLength) +
                le32(oldCRC) + le16(UInt16(target.count)) + le32(newCRC)
        case .sendingPart:
            let offset = part * 32
            let chunk = target[offset..<min(offset + 32, target.count)]
            return prefix + Data([5]) + le32(token) +
                Data([UInt8(part), UInt8(chunk.count)]) + chunk
        case .committing:
            return prefix + Data([6]) + le32(token)
        case .firstRead, .secondRead:
            return reader?.request
        case .complete:
            return nil
        }
    }

    public mutating func accept(_ packet: Data) throws {
        switch phase {
        case .beginning, .sendingPart, .committing:
            let op: UInt8 = phase == .beginning ? 4 : phase == .sendingPart ? 5 : 6
            let reply = try Self.logicalReply(packet)
            guard reply.prefix(3) == Data([0xB5, 5, op]),
                  reply[3] == 0, Self.u32(reply, at: 5) == token else {
                throw HojaProtocolError.invalidState
            }
            if phase == .beginning {
                guard reply[4] == 0 else { throw HojaProtocolError.invalidState }
                phase = .sendingPart
            } else if phase == .sendingPart {
                guard reply[4] == UInt8(part + 1) else {
                    throw HojaProtocolError.invalidState
                }
                part += 1
                if part * 32 >= target.count { phase = .committing }
            } else {
                guard reply[4] == 0 else { throw HojaProtocolError.invalidState }
                reader = HojaFaceSequenceV5SnapshotReader()
                phase = .firstRead
            }
        case .firstRead, .secondRead:
            guard var active = reader else { throw HojaProtocolError.invalidState }
            let complete = try active.accept(packet)
            reader = active
            if let complete {
                guard complete == target else { throw HojaProtocolError.invalidState }
                if phase == .firstRead {
                    reader = HojaFaceSequenceV5SnapshotReader()
                    phase = .secondRead
                } else {
                    reader = nil
                    phase = .complete
                }
            }
        case .complete:
            throw HojaProtocolError.invalidState
        }
    }

    private static func logicalReply(_ packet: Data) throws -> Data {
        guard packet.count == 9 ||
              (packet.count == 64 && packet.dropFirst(9).allSatisfy({ $0 == 0 })) else {
            throw HojaProtocolError.invalidLength
        }
        return Data(packet.prefix(9))
    }

    private func le16(_ value: UInt16) -> Data {
        Data([UInt8(truncatingIfNeeded: value), UInt8(truncatingIfNeeded: value >> 8)])
    }

    private func le32(_ value: UInt32) -> Data {
        Data((0..<4).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) })
    }

    private static func u32(_ bytes: Data, at offset: Int) -> UInt32 {
        (0..<4).reduce(0) { $0 | UInt32(bytes[offset + $1]) << ($1 * 8) }
    }
}
