import Foundation

public enum HojaConfigBlock: UInt8, CaseIterable, Sendable {
    case gamepad = 0, hover, analog, rgb, trigger, imu, haptic, user, input

    public var byteCount: Int {
        switch self {
        case .gamepad: 64
        case .hover: 256
        case .analog: 1024
        case .rgb: 256
        case .trigger: 64
        case .imu: 32
        case .haptic: 8
        case .user: 64
        case .input: 2048
        }
    }

    public var readRequest: Data { Data([0x01, rawValue]) }
}

// Reassembles the existing HHL 32-byte configuration chunks without altering their format.
// The terminal packet is accepted only after every byte has arrived. A duplicate chunk must
// contain the same bytes; a conflicting duplicate invalidates the read.
public struct HojaBlockReader {
    public let block: HojaConfigBlock
    private var bytes: [UInt8]
    private var seen: [Bool]
    private var finished = false

    public init(block: HojaConfigBlock) {
        self.block = block
        bytes = Array(repeating: 0, count: block.byteCount)
        seen = Array(repeating: false, count: block.byteCount)
    }

    public mutating func accept(_ packet: Data) throws -> Data? {
        guard !finished else { throw HojaProtocolError.invalidState }
        guard packet.count >= 4, packet[0] == 0x01, packet[1] == block.rawValue else {
            throw HojaProtocolError.invalidLength
        }
        let length = Int(packet[2])
        let part = Int(packet[3])
        if part == 0xff {
            guard length == 0, packet.count == 4, seen.allSatisfy({ $0 }) else {
                throw HojaProtocolError.invalidLength
            }
            finished = true
            return Data(bytes)
        }
        let offset = part * 32
        guard length > 0, length <= 32, packet.count == length + 4,
              offset < bytes.count, length <= bytes.count - offset else {
            throw HojaProtocolError.invalidLength
        }
        for index in 0..<length {
            let target = offset + index
            let value = packet[4 + index]
            if seen[target] && bytes[target] != value { throw HojaProtocolError.invalidState }
            bytes[target] = value
            seen[target] = true
        }
        return nil
    }
}

public enum HojaBlockWriter {
    public static func packets(block: HojaConfigBlock, bytes: Data) throws -> [Data] {
        guard bytes.count == block.byteCount else { throw HojaProtocolError.invalidLength }
        var packets: [Data] = []
        for offset in stride(from: 0, to: bytes.count, by: 32) {
            let length = min(32, bytes.count - offset)
            let part = offset / 32
            guard part < 0xff else { throw HojaProtocolError.invalidLength }
            packets.append(Data([0x02, block.rawValue, UInt8(length), UInt8(part)]) +
                           bytes.subdata(in: offset..<(offset + length)))
        }
        packets.append(Data([0x02, block.rawValue, 0, 0xff])) // Firmware reinitializes this block.
        return packets
    }

    // Called only after every write packet has been acknowledged by the transport.
    public static let saveAll = Data([0x04, HojaConfigBlock.gamepad.rawValue, 0xff, 0xff])
}
