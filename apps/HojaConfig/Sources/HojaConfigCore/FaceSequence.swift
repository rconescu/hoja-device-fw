import CryptoKit
import Foundation

// Optional GCU extension. Profile one is always ordinary input.
public enum HojaFaceSequence {
    public static let id: UInt8 = 0xB5
    public static let version: UInt8 = 1
    public static let extendedVersion: UInt8 = 2
    public static let singleTriggerVersion: UInt8 = 3
    public static let buttonTriggerVersion: UInt8 = 4
    public static let profileCount = 4
    public static let maximumSteps = 8

    public static func read(profile: UInt8, version: UInt8 = 1) throws -> Data {
        guard profile < profileCount, (1...4).contains(version) else {
            throw HojaProtocolError.invalidLength
        }
        return Data([id, version, 0, profile])
    }

    public static func set(profile: UInt8, value: HojaFaceSequenceValue) throws -> Data {
        guard profile < profileCount else { throw HojaProtocolError.invalidLength }
        return Data([id, value.wireVersion, 1, profile]) +
            (try value.encode(profile: profile))
    }
}

public struct HojaFaceSequenceStep: Equatable, Sendable {
    public let outputMask: UInt16
    public let durationMs: UInt16

    public var faceMask: UInt8 { UInt8(truncatingIfNeeded: outputMask) }

    public init(faceMask: UInt8, durationMs: UInt16) {
        self.outputMask = UInt16(faceMask)
        self.durationMs = durationMs
    }

    public init(outputMask: UInt16, durationMs: UInt16) {
        self.outputMask = outputMask
        self.durationMs = durationMs
    }
}

public struct HojaFaceSequenceValue: Equatable, Sendable {
    public let triggerMask: UInt8
    public let steps: [HojaFaceSequenceStep]
    public let extended: Bool
    public let singleTrigger: Bool
    /// V4 encodes an ordinary Switch input bit index in triggerMask.
    public let buttonTrigger: Bool
    public var wireVersion: UInt8 { buttonTrigger ? 4 : singleTrigger ? 3 : extended ? 2 : 1 }

    public init(triggerMask: UInt8, steps: [HojaFaceSequenceStep], extended: Bool = false,
                singleTrigger: Bool = false, buttonTrigger: Bool = false) {
        self.triggerMask = triggerMask
        self.steps = steps
        self.extended = extended
        self.singleTrigger = singleTrigger
        self.buttonTrigger = buttonTrigger
    }

    public func encode(profile: UInt8) throws -> Data {
        guard profile < HojaFaceSequence.profileCount,
              steps.count <= HojaFaceSequence.maximumSteps,
              (steps.isEmpty && triggerMask == 0 && !extended && !singleTrigger && !buttonTrigger) ||
              (profile != 0 && !steps.isEmpty &&
               (!singleTrigger || extended) && (!buttonTrigger || (extended && !singleTrigger)) &&
               (buttonTrigger ? triggerMask < 10 :
                triggerMask & 0xf0 == 0 &&
                triggerMask.nonzeroBitCount == (singleTrigger ? 1 : 2)) &&
               steps.allSatisfy({ step in
                                    (extended ? step.outputMask & 0xf000 == 0 &&
                                        step.outputMask & 0x30 != 0x30 &&
                                        step.outputMask & 0xc0 != 0xc0 :
                                        step.outputMask & 0xfff0 == 0) &&
                                    (20...500).contains(step.durationMs) }) &&
               steps.reduce(0, { $0 + Int($1.durationMs) }) <= 2000) else {
            throw HojaProtocolError.invalidLength
        }
        var bytes = Data([triggerMask, UInt8(steps.count),
                          buttonTrigger ? 4 : singleTrigger ? 3 : extended ? 2 : 0, 0])
        for step in steps {
            bytes.append(contentsOf: [UInt8(truncatingIfNeeded: step.outputMask),
                UInt8(truncatingIfNeeded: step.outputMask >> 8),
                UInt8(truncatingIfNeeded: step.durationMs),
                UInt8(truncatingIfNeeded: step.durationMs >> 8)])
        }
        bytes.append(Data(repeating: 0, count: 4 * (8 - steps.count)))
        return bytes
    }

    public static func decode(_ bytes: Data, profile: UInt8) throws -> Self {
        guard bytes.count == 36, [0, 2, 3, 4].contains(bytes[2]), bytes[3] == 0,
              bytes[1] <= 8 else { throw HojaProtocolError.invalidLength }
        var steps: [HojaFaceSequenceStep] = []
        for index in 0..<8 {
            let at = 4 + 4 * index
            let duration = UInt16(bytes[at + 2]) | UInt16(bytes[at + 3]) << 8
            let output = UInt16(bytes[at]) | UInt16(bytes[at + 1]) << 8
            if index < Int(bytes[1]) {
                steps.append(.init(outputMask: output, durationMs: duration))
            } else if output != 0 || duration != 0 {
                throw HojaProtocolError.invalidLength
            }
        }
        let value = Self(triggerMask: bytes[0], steps: steps,
                         extended: bytes[2] >= 2, singleTrigger: bytes[2] == 3,
                         buttonTrigger: bytes[2] == 4)
        guard try value.encode(profile: profile) == bytes else {
            throw HojaProtocolError.invalidLength
        }
        return value
    }
}

public struct HojaFaceSequenceReply: Equatable, Sendable {
    public let profile: UInt8
    public let value: HojaFaceSequenceValue
    public let protocolVersion: UInt8

    public init(profile: UInt8, value: HojaFaceSequenceValue,
                protocolVersion: UInt8 = 1) {
        self.profile = profile
        self.value = value
        self.protocolVersion = protocolVersion
    }

    public static func decode(_ packet: Data, profile: UInt8) throws -> Self {
        guard packet.count == 41, (1...4).contains(packet[1]),
              packet.prefix(1) == Data([0xB5]), packet[2] == 0,
              packet[3] == 0, packet[4] == profile else {
            throw HojaProtocolError.invalidLength
        }
        let value = try HojaFaceSequenceValue.decode(Data(packet[5..<41]), profile: profile)
        guard packet[1] >= value.wireVersion else { throw HojaProtocolError.invalidLength }
        return Self(profile: profile, value: value, protocolVersion: packet[1])
    }

    public func encode() throws -> Data {
        guard (1...4).contains(protocolVersion),
              protocolVersion >= value.wireVersion else {
            throw HojaProtocolError.invalidLength
        }
        return Data([0xB5, protocolVersion, 0, 0, profile]) +
            (try value.encode(profile: profile))
    }
}

// Matches the independent owner's .gcsq backup format exactly.
public enum HojaFaceSequenceBackup {
    private static let magic = Data([0x47, 0x43, 0x53, 0x51])

    public static func encode(rp2040: UInt32, esp32: UInt16,
                              replies: [HojaFaceSequenceReply]) throws -> Data {
        guard replies.count == 4 else { throw HojaProtocolError.invalidLength }
        let archiveVersion = replies.first?.protocolVersion ?? 1
        guard replies.allSatisfy({ $0.protocolVersion == archiveVersion }) else {
            throw HojaProtocolError.invalidState
        }
        var body = magic + Data([archiveVersion])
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
        guard data.count == 207, data.prefix(4) == magic,
              (1...4).contains(data[4]) else {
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
            let reply = try HojaFaceSequenceReply.decode(packet, profile: UInt8(index))
            guard reply.protocolVersion == data[4] else {
                throw HojaProtocolError.invalidState
            }
            replies.append(reply)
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
              saved.replies == current, current[Int(profile)].value != value,
              saved.replies.allSatisfy({ $0.protocolVersion >= value.wireVersion }) else {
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
              packet == Data([0xB5, expected.wireVersion, 1, 0, profile]) else {
            throw HojaProtocolError.invalidState
        }
        phase = .firstRead
        return try HojaFaceSequence.read(profile: profile,
                                         version: expected.wireVersion)
    }

    public mutating func acceptRead(_ packet: Data) throws -> Data? {
        let reply = try HojaFaceSequenceReply.decode(packet, profile: profile)
        guard reply.protocolVersion == expected.wireVersion else {
            throw HojaProtocolError.invalidState
        }
        let value = reply.value
        switch phase {
        case .firstRead:
            firstRead = value
            phase = .secondRead
            return try HojaFaceSequence.read(profile: profile,
                                             version: expected.wireVersion)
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
