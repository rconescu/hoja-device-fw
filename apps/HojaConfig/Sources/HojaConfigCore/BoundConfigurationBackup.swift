import CryptoKit
import Foundation

// A restorable owner-private snapshot. The inner HJBK record retains the
// manufacturer block layout; this wrapper binds it to one GCU 1 and firmware
// pair. Legacy HJBK exports remain readable, but have no safe identity gate.
public struct HojaBoundConfigurationBackup: Equatable, Sendable {
    private static let magic = Data("HJB2".utf8)
    private static let version: UInt8 = 1
    private static let headerLength = 21
    private static let digestLength = 32
    public static let archiveLength = headerLength + 6 +
        HojaConfigBlock.allCases.reduce(0) { $0 + 3 + $1.byteCount } +
        digestLength * 2

    public let firmware: HojaFirmwarePair
    public let deviceMAC: Data
    public let blocks: [HojaConfigBlock: Data]

    public init(firmware: HojaFirmwarePair, blocks: [HojaConfigBlock: Data]) throws {
        guard firmware.rp2040 != 0, firmware.esp32 != 0 else {
            throw HojaProtocolError.invalidState
        }
        _ = try HojaConfigurationBackup.encode(blocks)
        let mac = try Self.mac(from: blocks)
        self.firmware = firmware
        deviceMAC = mac
        self.blocks = blocks
    }

    public static func capture(first: [HojaConfigBlock: Data],
                               second: [HojaConfigBlock: Data],
                               firmware: HojaFirmwarePair) throws -> Data {
        let firstBytes = try HojaConfigurationBackup.encode(first)
        guard try firstBytes == HojaConfigurationBackup.encode(second) else {
            throw HojaProtocolError.invalidState
        }
        return try Self(firmware: firmware, blocks: second).encode()
    }

    public func encode() throws -> Data {
        let inner = try HojaConfigurationBackup.encode(blocks)
        guard try Self.mac(from: blocks) == deviceMAC else {
            throw HojaProtocolError.invalidState
        }
        var body = Self.magic + Data([Self.version]) + Data("GCU1".utf8)
        for shift in stride(from: 0, through: 24, by: 8) {
            body.append(UInt8(truncatingIfNeeded: firmware.rp2040 >> shift))
        }
        body.append(UInt8(truncatingIfNeeded: firmware.esp32))
        body.append(UInt8(truncatingIfNeeded: firmware.esp32 >> 8))
        body.append(deviceMAC)
        body.append(inner)
        return body + Data(SHA256.hash(data: body))
    }

    public static func decode(_ data: Data) throws -> Self {
        guard data.count == archiveLength,
              data.prefix(4) == magic, data[4] == version,
              data[5..<9] == Data("GCU1".utf8) else {
            throw HojaProtocolError.invalidLength
        }
        let body = data.dropLast(digestLength)
        guard Data(SHA256.hash(data: body)) == data.suffix(digestLength) else {
            throw HojaProtocolError.invalidState
        }
        let rp = UInt32(data[9]) | UInt32(data[10]) << 8 |
                 UInt32(data[11]) << 16 | UInt32(data[12]) << 24
        let radio = UInt16(data[13]) | UInt16(data[14]) << 8
        guard rp != 0, radio != 0 else { throw HojaProtocolError.invalidState }
        let blocks = try HojaConfigurationBackup.decode(Data(body.dropFirst(headerLength)))
        let result = try Self(firmware: .init(rp2040: rp, esp32: radio), blocks: blocks)
        guard result.deviceMAC == data[15..<21] else {
            throw HojaProtocolError.invalidState
        }
        return result
    }

    private static func mac(from blocks: [HojaConfigBlock: Data]) throws -> Data {
        guard let gamepad = blocks[.gamepad], gamepad.count == 64 else {
            throw HojaProtocolError.invalidLength
        }
        let mac = Data(gamepad[2..<8]) // gamepadConfig_s.gamepad_mac_address
        guard mac != Data(repeating: 0, count: 6),
              mac != Data(repeating: 0xFF, count: 6) else {
            throw HojaProtocolError.invalidState
        }
        return mac
    }
}
