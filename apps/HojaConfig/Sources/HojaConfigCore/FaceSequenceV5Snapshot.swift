import CryptoKit
import Foundation

/// Read-only snapshot of the optional mode-specific macro record. The
/// firmware validates assignments before exposing this record; this reader
/// independently checks framing, bounds and the whole-record checksum.
public struct HojaFaceSequenceV5SnapshotReader {
    private static let prefix = Data([0xB5, 5])
    private static let headerBytes = 156
    private static let entryBytes = 108
    private static let maximumEntries = 8
    private var length: Int?
    private var checksum: UInt32?
    private var nextPart = 0
    private var bytes = Data()

    public init() {}

    public var request: Data? {
        if let length, bytes.count == length { return nil }
        return Self.prefix + Data(length == nil ? [2] : [3, UInt8(nextPart)])
    }

    public mutating func accept(_ packet: Data) throws -> Data? {
        guard packet.count >= 4, packet.prefix(2) == Self.prefix else {
            throw HojaProtocolError.invalidState
        }
        if length == nil {
            guard packet[2] == 2, packet[3] == 0 else {
                throw HojaProtocolError.invalidState
            }
            let logical = try Self.unpad(packet, length: 10)
            let count = Int(logical[4]) | Int(logical[5]) << 8
            guard count >= Self.headerBytes,
                  count <= Self.headerBytes + Self.maximumEntries * Self.entryBytes,
                  (count - Self.headerBytes) % Self.entryBytes == 0 else {
                throw HojaProtocolError.invalidLength
            }
            length = count
            checksum = Self.u32(logical, at: 6)
            return nil
        }
        guard let length, let checksum, packet[2] == 3, packet[3] == 0,
              nextPart < 32, packet.count >= 10,
              Int(packet[4]) == nextPart, Self.u32(packet, at: 6) == checksum else {
            throw HojaProtocolError.invalidState
        }
        let count = min(32, length - bytes.count)
        guard count > 0, Int(packet[5]) == count else {
            throw HojaProtocolError.invalidLength
        }
        let logical = try Self.unpad(packet, length: 10 + count)
        bytes.append(logical[10...])
        nextPart += 1
        if bytes.count < length { return nil }
        guard Self.validRecord(bytes), HojaProfileSnapshotReader.crc32(bytes) == checksum else {
            throw HojaProtocolError.invalidState
        }
        return bytes
    }

    public static func validRecord(_ bytes: Data) -> Bool {
        guard bytes.count >= headerBytes,
              bytes.count <= headerBytes + maximumEntries * entryBytes,
              bytes.prefix(6) == Data([0x46, 0x45, 0x53, 0x51, 5, 0]),
              bytes[6] == 0, bytes[7] == 0,
              bytes[153] == 0, bytes[154] == 0, bytes[155] == 0,
              Int(bytes[152]) <= maximumEntries,
              bytes.count == headerBytes + Int(bytes[152]) * entryBytes else {
            return false
        }
        return true
    }

    private static func unpad(_ bytes: Data, length: Int) throws -> Data {
        guard bytes.count == length ||
              (bytes.count == 64 && length <= 64 &&
               bytes.dropFirst(length).allSatisfy({ $0 == 0 })) else {
            throw HojaProtocolError.invalidLength
        }
        return Data(bytes.prefix(length))
    }

    private static func u32(_ bytes: Data, at index: Int) -> UInt32 {
        UInt32(bytes[index]) | UInt32(bytes[index + 1]) << 8 |
            UInt32(bytes[index + 2]) << 16 | UInt32(bytes[index + 3]) << 24
    }
}

/// Metadata for an older valid record, or an empty record slot, reported by
/// the V5 firmware. The CRC comes from the actual durable bytes rather than
/// trying to infer a historical record version from per-profile readbacks.
public struct HojaFaceSequenceV5LegacyState: Equatable, Sendable {
    public let length: UInt16
    public let crc: UInt32

    public init(packet: Data) throws {
        guard packet.count == 10 ||
              (packet.count == 64 && packet.dropFirst(10).allSatisfy({ $0 == 0 })) else {
            throw HojaProtocolError.invalidLength
        }
        let bytes = Data(packet.prefix(10))
        guard bytes.prefix(3) == Data([0xB5, 5, 2]) else {
            throw HojaProtocolError.invalidState
        }
        let count = UInt16(bytes[4]) | UInt16(bytes[5]) << 8
        let checksum = (0..<4).reduce(UInt32(0)) {
            $0 | UInt32(bytes[6 + $1]) << ($1 * 8)
        }
        guard (bytes[3] == 1 && count == 152) ||
              (bytes[3] == 2 && count == 0 && checksum == 0) else {
            throw HojaProtocolError.invalidState
        }
        length = count
        crc = checksum
    }
}

/// Owner-private, checksum-protected backup. This is deliberately distinct
/// from the legacy .gcsq archive; neither format implies restore support.
public struct HojaFaceSequenceV5Backup: Equatable, Sendable {
    public let firmware: HojaFirmwarePair
    public let deviceMAC: Data
    public let record: Data

    public init(firmware: HojaFirmwarePair, deviceMAC: Data, record: Data) throws {
        guard firmware.rp2040 != 0, firmware.esp32 != 0,
              deviceMAC.count == 6,
              deviceMAC != Data(repeating: 0, count: 6),
              deviceMAC != Data(repeating: 0xFF, count: 6),
              HojaFaceSequenceV5SnapshotReader.validRecord(record) else {
            throw HojaProtocolError.invalidLength
        }
        self.firmware = firmware
        self.deviceMAC = deviceMAC
        self.record = record
    }

    public func encode() -> Data {
        var body = Data("H5SQ".utf8) + Data([1]) + Data("GCU1".utf8)
        for shift in stride(from: 0, through: 24, by: 8) {
            body.append(UInt8(truncatingIfNeeded: firmware.rp2040 >> shift))
        }
        body.append(UInt8(truncatingIfNeeded: firmware.esp32))
        body.append(UInt8(truncatingIfNeeded: firmware.esp32 >> 8))
        body.append(deviceMAC)
        body.append(UInt8(truncatingIfNeeded: record.count))
        body.append(UInt8(truncatingIfNeeded: record.count >> 8))
        let crc = HojaProfileSnapshotReader.crc32(record)
        for shift in stride(from: 0, through: 24, by: 8) {
            body.append(UInt8(truncatingIfNeeded: crc >> shift))
        }
        body.append(record)
        return body + Data(SHA256.hash(data: body))
    }

    public static func decode(_ archive: Data) throws -> Self {
        let header = 27
        guard archive.count >= header + 156 + 32,
              archive.prefix(9) == Data("H5SQ\u{01}GCU1".utf8) else {
            throw HojaProtocolError.invalidLength
        }
        let length = Int(archive[21]) | Int(archive[22]) << 8
        guard archive.count == header + length + 32,
              Data(SHA256.hash(data: archive.dropLast(32))) == archive.suffix(32) else {
            throw HojaProtocolError.invalidState
        }
        let record = Data(archive[header..<(header + length)])
        let crc = UInt32(archive[23]) | UInt32(archive[24]) << 8 |
            UInt32(archive[25]) << 16 | UInt32(archive[26]) << 24
        guard HojaProfileSnapshotReader.crc32(record) == crc else {
            throw HojaProtocolError.invalidState
        }
        let rp = UInt32(archive[9]) | UInt32(archive[10]) << 8 |
            UInt32(archive[11]) << 16 | UInt32(archive[12]) << 24
        let radio = UInt16(archive[13]) | UInt16(archive[14]) << 8
        return try Self(firmware: .init(rp2040: rp, esp32: radio),
                        deviceMAC: Data(archive[15..<21]), record: record)
    }
}
