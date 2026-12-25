import CryptoKit
import Foundation

// Private HHL settings snapshot. The caller owns file placement and access
// controls; this value can contain calibration and pairing data. Never log it.
public enum HojaConfigurationBackup {
    private static let magic = Data([0x48, 0x4a, 0x42, 0x4b]) // HJBK
    private static let version: UInt8 = 1
    private static let digestLength = 32

    public static func encode(_ blocks: [HojaConfigBlock: Data]) throws -> Data {
        guard blocks.count == HojaConfigBlock.allCases.count else {
            throw HojaProtocolError.invalidLength
        }
        var body = magic + Data([version, UInt8(HojaConfigBlock.allCases.count)])
        for block in HojaConfigBlock.allCases {
            guard let value = blocks[block], value.count == block.byteCount else {
                throw HojaProtocolError.invalidLength
            }
            body.append(contentsOf: [block.rawValue, UInt8(value.count & 0xff),
                                     UInt8(value.count >> 8)])
            body.append(value)
        }
        body.append(contentsOf: SHA256.hash(data: body))
        return body
    }

    public static func decode(_ data: Data) throws -> [HojaConfigBlock: Data] {
        guard data.count >= 6 + digestLength,
              data.prefix(4) == magic,
              data[4] == version,
              data[5] == HojaConfigBlock.allCases.count else {
            throw HojaProtocolError.invalidLength
        }
        let body = data.dropLast(digestLength)
        guard Data(SHA256.hash(data: body)) == data.suffix(digestLength) else {
            throw HojaProtocolError.invalidState
        }
        var cursor = 6
        var result: [HojaConfigBlock: Data] = [:]
        for block in HojaConfigBlock.allCases {
            guard cursor + 3 <= body.count,
                  body[cursor] == block.rawValue else {
                throw HojaProtocolError.invalidLength
            }
            let length = Int(body[cursor + 1]) | (Int(body[cursor + 2]) << 8)
            cursor += 3
            guard length == block.byteCount, cursor + length <= body.count else {
                throw HojaProtocolError.invalidLength
            }
            result[block] = Data(body[cursor..<(cursor + length)])
            cursor += length
        }
        guard cursor == body.count else { throw HojaProtocolError.invalidLength }
        return result
    }
}
