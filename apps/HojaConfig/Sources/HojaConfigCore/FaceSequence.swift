import CryptoKit
import Foundation

// Optional GCU extension. Profile one is always ordinary input.
public enum HojaFaceSequence {
    public static let id: UInt8 = 0xB5
    public static let version: UInt8 = 1
    public static let profileCount = 4
    public static let maximumSteps = 8

    public static func read(profile: UInt8) throws -> Data {
        guard profile < profileCount else { throw HojaProtocolError.invalidLength }
        return Data([id, version, 0, profile])
    }

    public static func set(profile: UInt8, value: HojaFaceSequenceValue) throws -> Data {
        guard profile < profileCount else { throw HojaProtocolError.invalidLength }
        return Data([id, version, 1, profile]) + (try value.encode(profile: profile))
    }
}

public struct HojaFaceSequenceStep: Equatable, Sendable {
    public let faceMask: UInt8
    public let durationMs: UInt16

    public init(faceMask: UInt8, durationMs: UInt16) {
        self.faceMask = faceMask
        self.durationMs = durationMs
    }
}

public struct HojaFaceSequenceValue: Equatable, Sendable {
    public let triggerMask: UInt8
    public let steps: [HojaFaceSequenceStep]

    public init(triggerMask: UInt8, steps: [HojaFaceSequenceStep]) {
        self.triggerMask = triggerMask
        self.steps = steps
    }

    public func encode(profile: UInt8) throws -> Data {
        guard profile < HojaFaceSequence.profileCount,
              steps.count <= HojaFaceSequence.maximumSteps,
              (steps.isEmpty && triggerMask == 0) ||
              (profile != 0 && !steps.isEmpty && triggerMask & 0xf0 == 0 &&
               triggerMask.nonzeroBitCount == 2 &&
               steps.allSatisfy({ $0.faceMask & 0xf0 == 0 &&
                                    (20...500).contains($0.durationMs) }) &&
               steps.reduce(0, { $0 + Int($1.durationMs) }) <= 2000) else {
            throw HojaProtocolError.invalidLength
        }
        var bytes = Data([triggerMask, UInt8(steps.count), 0, 0])
        for step in steps {
            bytes.append(contentsOf: [step.faceMask, 0,
                UInt8(truncatingIfNeeded: step.durationMs),
                UInt8(truncatingIfNeeded: step.durationMs >> 8)])
        }
        bytes.append(Data(repeating: 0, count: 4 * (8 - steps.count)))
        return bytes
    }

    public static func decode(_ bytes: Data, profile: UInt8) throws -> Self {
        guard bytes.count == 36, bytes[2] == 0, bytes[3] == 0,
              bytes[1] <= 8 else { throw HojaProtocolError.invalidLength }
        var steps: [HojaFaceSequenceStep] = []
        for index in 0..<8 {
            let at = 4 + 4 * index
            guard bytes[at + 1] == 0 else { throw HojaProtocolError.invalidLength }
            let duration = UInt16(bytes[at + 2]) | UInt16(bytes[at + 3]) << 8
            if index < Int(bytes[1]) {
                steps.append(.init(faceMask: bytes[at], durationMs: duration))
            } else if bytes[at] != 0 || duration != 0 {
                throw HojaProtocolError.invalidLength
            }
        }
        let value = Self(triggerMask: bytes[0], steps: steps)
        guard try value.encode(profile: profile) == bytes else {
            throw HojaProtocolError.invalidLength
        }
        return value
    }
}

public struct HojaFaceSequenceReply: Equatable, Sendable {
    public let profile: UInt8
    public let value: HojaFaceSequenceValue

    public init(profile: UInt8, value: HojaFaceSequenceValue) {
        self.profile = profile
        self.value = value
    }

    public static func decode(_ packet: Data, profile: UInt8) throws -> Self {
        guard packet.count == 41, packet.prefix(5) == Data([0xB5, 1, 0, 0, profile]) else {
            throw HojaProtocolError.invalidLength
        }
        return Self(profile: profile,
                    value: try .decode(Data(packet[5..<41]), profile: profile))
    }

    public func encode() throws -> Data {
        Data([0xB5, 1, 0, 0, profile]) + (try value.encode(profile: profile))
    }
}

// Matches the independent owner's .gcsq backup format exactly.
public enum HojaFaceSequenceBackup {
    private static let magic = Data([0x47, 0x43, 0x53, 0x51, 1])

    public static func encode(rp2040: UInt32, esp32: UInt16,
                              replies: [HojaFaceSequenceReply]) throws -> Data {
        guard replies.count == 4 else { throw HojaProtocolError.invalidLength }
        var body = magic
        for shift in stride(from: 0, through: 24, by: 8) {
            body.append(UInt8(truncatingIfNeeded: rp2040 >> shift))
        }
        body.append(UInt8(truncatingIfNeeded: esp32))
        body.append(UInt8(truncatingIfNeeded: esp32 >> 8))
        for profile in 0..<4 {
            guard replies[profile].profile == UInt8(profile) else {
                throw HojaProtocolError.invalidLength
            }
            body.append(try replies[profile].encode())
        }
        return body + Data(SHA256.hash(data: body))
    }

    public static func decode(_ data: Data) throws -> (rp2040: UInt32, esp32: UInt16,
                                                      replies: [HojaFaceSequenceReply]) {
        guard data.count == 207, data.prefix(5) == magic else {
            throw HojaProtocolError.invalidLength
        }
        let body = data.dropLast(32)
        guard Data(SHA256.hash(data: body)) == data.suffix(32) else {
            throw HojaProtocolError.invalidState
        }
        let rp = UInt32(data[5]) | UInt32(data[6]) << 8 |
                 UInt32(data[7]) << 16 | UInt32(data[8]) << 24
        let radio = UInt16(data[9]) | UInt16(data[10]) << 8
        var replies: [HojaFaceSequenceReply] = []
        for index in 0..<4 {
            let start = 11 + 41 * index
            let packet = Data(data[start..<(start + 41)])
            replies.append(try HojaFaceSequenceReply.decode(packet, profile: UInt8(index)))
        }
        return (rp, radio, replies)
    }
}

public struct HojaFaceSequenceEdit {
    public enum Phase { case awaitingAck, firstRead, secondRead, complete }
    public private(set) var phase: Phase = .awaitingAck
    public let profile: UInt8
    public let expected: HojaFaceSequenceValue
    private var firstRead: HojaFaceSequenceValue?

    public init(profile: UInt8, value: HojaFaceSequenceValue,
                current: [HojaFaceSequenceReply], backup: Data,
                rp2040: UInt32, esp32: UInt16) throws {
        let saved = try HojaFaceSequenceBackup.decode(backup)
        guard profile < 4, current.count == 4,
              saved.rp2040 == rp2040, saved.esp32 == esp32,
              saved.replies == current, current[Int(profile)].value != value else {
            throw HojaProtocolError.invalidState
        }
        _ = try value.encode(profile: profile)
        self.profile = profile
        expected = value
    }

    public func writeRequest() throws -> Data {
        guard phase == .awaitingAck else { throw HojaProtocolError.invalidState }
        return try HojaFaceSequence.set(profile: profile, value: expected)
    }

    public mutating func acceptAck(_ packet: Data) throws -> Data {
        guard phase == .awaitingAck,
              packet == Data([0xB5, 1, 1, 0, profile]) else {
            throw HojaProtocolError.invalidState
        }
        phase = .firstRead
        return try HojaFaceSequence.read(profile: profile)
    }

    public mutating func acceptRead(_ packet: Data) throws -> Data? {
        let value = try HojaFaceSequenceReply.decode(packet, profile: profile).value
        switch phase {
        case .firstRead:
            firstRead = value
            phase = .secondRead
            return try HojaFaceSequence.read(profile: profile)
        case .secondRead:
            guard value == firstRead, value == expected else {
                throw HojaProtocolError.invalidState
            }
            firstRead = nil
            phase = .complete
            return nil
        default:
            throw HojaProtocolError.invalidState
        }
    }
}
