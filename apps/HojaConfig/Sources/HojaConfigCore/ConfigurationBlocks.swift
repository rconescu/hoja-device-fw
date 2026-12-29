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

// Shared HHL chunk assembler for configuration and read-only static blocks.
// The terminal packet is accepted only after every byte has arrived. A duplicate
// chunk must contain identical bytes; a conflicting duplicate fails closed.
private struct HojaChunkAssembler {
    let command: UInt8
    let block: UInt8
    private var bytes: [UInt8]
    private var seen: [Bool]
    private var finished = false

    init(command: UInt8, block: UInt8, byteCount: Int) {
        self.command = command
        self.block = block
        bytes = Array(repeating: 0, count: byteCount)
        seen = Array(repeating: false, count: byteCount)
    }

    mutating func accept(_ packet: Data) throws -> Data? {
        guard !finished else { throw HojaProtocolError.invalidState }
        guard packet.count >= 4, packet[0] == command, packet[1] == block else {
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

public struct HojaBlockReader {
    public let block: HojaConfigBlock
    private var assembler: HojaChunkAssembler

    public init(block: HojaConfigBlock) {
        self.block = block
        assembler = HojaChunkAssembler(command: 0x01, block: block.rawValue,
                                       byteCount: block.byteCount)
    }

    public mutating func accept(_ packet: Data) throws -> Data? {
        try assembler.accept(packet)
    }
}

public enum HojaStaticBlock: UInt8, Sendable {
    case device = 0, input = 1, analog = 2, haptic = 3, imu = 4
    case battery = 5, bluetooth = 6, rgb = 7

    public var byteCount: Int {
        switch self {
        case .device: 802
        case .input: 360
        case .analog: 1
        case .haptic, .imu: 1
        case .battery: 76
        case .bluetooth: 63
        case .rgb: 258
        }
    }
    public var readRequest: Data { Data([0x03, rawValue]) }
}

public struct HojaStaticBlockReader {
    public let block: HojaStaticBlock
    private var assembler: HojaChunkAssembler

    public init(block: HojaStaticBlock) {
        self.block = block
        assembler = HojaChunkAssembler(command: 0x03, block: block.rawValue,
                                       byteCount: block.byteCount)
    }

    public mutating func accept(_ packet: Data) throws -> Data? {
        try assembler.accept(packet)
    }
}

public struct HojaFirmwarePair: Equatable, Sendable {
    public let rp2040: UInt32
    public let esp32: UInt16

    public init(rp2040: UInt32, esp32: UInt16) {
        self.rp2040 = rp2040
        self.esp32 = esp32
    }

    public static func decode(device: Data, bluetooth: Data) throws -> Self {
        guard device.count == 802, bluetooth.count == 63,
              device.prefix(5) == Data("GCU 1".utf8),
              bluetooth.prefix(5) == Data("ESP32".utf8) else {
            throw HojaProtocolError.invalidLength
        }
        let rp = UInt32(device[704]) | UInt32(device[705]) << 8 |
                 UInt32(device[706]) << 16 | UInt32(device[707]) << 24
        let radio = UInt16(bluetooth[25]) | UInt16(bluetooth[26]) << 8
        guard rp != 0, radio != 0 else { throw HojaProtocolError.invalidState }
        return Self(rp2040: rp, esp32: radio)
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
