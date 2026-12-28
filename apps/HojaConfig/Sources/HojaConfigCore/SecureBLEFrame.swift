import Foundation

public enum HojaSecureBLE {
    public static let service = UUID(uuidString: "b4c1f0a0-3e6d-4c5a-9f2e-6d1a7c8b9e20")!
    public static let nonce = UUID(uuidString: "b4c1f0a0-3e6d-4c5a-9f2e-6d1a7c8b9e21")!
    public static let command = UUID(uuidString: "b4c1f0a0-3e6d-4c5a-9f2e-6d1a7c8b9e22")!
    public static let result = UUID(uuidString: "b4c1f0a0-3e6d-4c5a-9f2e-6d1a7c8b9e23")!
}

public struct HojaSecureBLEStatus: Equatable, Sendable {
    public let batteryPresent: Bool
    public let externalPower: Bool
    public let charging: Bool
    public let chargingDone: Bool
    public let gaugePresent: Bool
    public let displayPercent: UInt8?
    public let rawPercent: UInt8?
}

public struct HojaSecureConfigChunk: Equatable, Sendable {
    public let block: UInt8
    public let part: UInt8
    public let totalLength: Int
    public let checksum: UInt32
    public let bytes: Data
}

// Codec for the isolated GCU secure-service proposal. The debug Apple probe
// uses it; installed firmware does not expose the authenticated service.
public struct HojaSecureBLEFrame: Sendable {
    public enum Command: Sendable {
        case ping
        case status
        case identity
        case configChunk(block: UInt8, part: UInt8)
        case webPacket(Data)
        case acknowledge(UInt32)
    }

    public enum Failure: Error, Equatable {
        case invalidNonce
        case invalidPacket
        case sequenceExhausted
        case invalidReply
        case invalidAcknowledgement
        case invalidStatus
        case invalidIdentity
        case invalidConfigChunk
        case webPacketFailed(UInt8)
    }

    private var nonce: Data
    private var nextSequence: UInt32 = 1

    private static func savedProfileRequestAllowed(_ packet: Data) -> Bool {
        if packet.count == 4 && packet[0] == 0xB6 {
            return packet[1] == 1 && packet[2] < HojaProfiles.count
        }
        guard packet.count >= 8, packet[0] == 0xB7,
              packet[1] == 1, packet[3] < HojaProfiles.count,
              packet[4...7].contains(where: { $0 != 0 }) else { return false }
        switch packet[2] {
        case 0: return packet.count == 18
        case 1: return packet.count >= 11 && packet.count <= 42 &&
                       packet[9] >= 1 && packet[9] <= 32 &&
                       packet.count == 10 + Int(packet[9])
        case 2, 3: return packet.count == 8
        default: return false
        }
    }

    // The caller must read this value from a level-4 authenticated GATT link.
    // This codec cannot authenticate the transport itself.
    public init(authenticatedNonce: Data) throws {
        guard authenticatedNonce.count == 8,
              authenticatedNonce.contains(where: { $0 != 0 }) else {
            throw Failure.invalidNonce
        }
        nonce = authenticatedNonce
    }

    public mutating func encode(_ command: Command) throws -> Data {
        guard nextSequence != UInt32.max else { throw Failure.sequenceExhausted }
        let operation: UInt8
        let payload: Data
        switch command {
        case .ping:
            operation = 1
            payload = Data()
        case .status:
            operation = 4
            payload = Data()
        case .identity:
            operation = 6
            payload = Data()
        case .configChunk(let block, let part):
            operation = 5
            payload = Data([block, part])
        case .webPacket(let packet):
            guard packet.count >= 3, packet.count <= 64,
                  ([UInt8(0xb3), 0xb4, 0xb5].contains(packet[0]) ||
                   (packet == Data([HojaProfiles.id, 0, 0])) ||
                   (packet.count == 3 && packet[0] == HojaConsoleHosts.id &&
                    packet[1] == HojaConsoleHosts.version) ||
                   HojaHostControl.secureRequestAllowed(packet) ||
                   Self.savedProfileRequestAllowed(packet)) else {
                throw Failure.invalidPacket
            }
            operation = 2
            payload = packet
        case .acknowledge(let responseSequence):
            guard responseSequence > 0, responseSequence < nextSequence else {
                throw Failure.invalidAcknowledgement
            }
            operation = 3
            payload = Data((0..<4).map { UInt8(truncatingIfNeeded: responseSequence >> ($0 * 8)) })
        }
        var bytes = Data([1, operation]) + nonce
        for shift in stride(from: 0, to: 32, by: 8) {
            bytes.append(UInt8(truncatingIfNeeded: nextSequence >> shift))
        }
        bytes += payload
        nextSequence += 1
        return bytes
    }

    // Acknowledge the exact request whose result was just verified. This
    // avoids assuming a fixed command order and rejects another session's
    // request even when its sequence number happens to match.
    public mutating func acknowledge(_ request: Data) throws -> Data {
        guard request.count >= 14, request.count <= 78,
              request[0] == 1, request[2..<10] == nonce else {
            throw Failure.invalidAcknowledgement
        }
        switch request[1] {
        case 1, 4, 6: guard request.count == 14 else { throw Failure.invalidAcknowledgement }
        case 5: guard request.count == 16 else { throw Failure.invalidAcknowledgement }
        case 2: guard request.count >= 17 else { throw Failure.invalidAcknowledgement }
        default: throw Failure.invalidAcknowledgement
        }
        let sequence = UInt32(request[10]) | UInt32(request[11]) << 8 |
                       UInt32(request[12]) << 16 | UInt32(request[13]) << 24
        guard sequence == nextSequence - 1 else { throw Failure.invalidAcknowledgement }
        return try encode(.acknowledge(sequence))
    }

    public static func verifyPingReply(_ reply: Data, matches request: Data) throws {
        guard request.count == 14, request[0] == 1, request[1] == 1,
              reply == request else { throw Failure.invalidReply }
    }

    public static func parseStatusReply(_ reply: Data, matches request: Data) throws -> HojaSecureBLEStatus {
        guard request.count == 14, request[0] == 1, request[1] == 4,
              reply.count == 17, reply.prefix(14) == request,
              reply[14] & 0xe0 == 0,
              reply[15] <= 100 || reply[15] == 0xff,
              reply[16] <= 100 || reply[16] == 0xff else { throw Failure.invalidStatus }
        let flags = reply[14]
        return HojaSecureBLEStatus(batteryPresent: flags & 1 != 0,
                                   externalPower: flags & 2 != 0,
                                   charging: flags & 4 != 0,
                                   chargingDone: flags & 8 != 0,
                                   gaugePresent: flags & 16 != 0,
                                   displayPercent: reply[15] == 0xff ? nil : reply[15],
                                   rawPercent: reply[16] == 0xff ? nil : reply[16])
    }

    public static func parseIdentityReply(_ reply: Data, matches request: Data) throws -> HojaFirmwarePair {
        guard request.count == 14, request[0] == 1, request[1] == 6,
              reply.count == 20, reply.prefix(14) == request else {
            throw Failure.invalidIdentity
        }
        let rp = UInt32(reply[14]) | UInt32(reply[15]) << 8 |
                 UInt32(reply[16]) << 16 | UInt32(reply[17]) << 24
        let esp = UInt16(reply[18]) | UInt16(reply[19]) << 8
        guard rp != 0, esp != 0 else { throw Failure.invalidIdentity }
        return .init(rp2040: rp, esp32: esp)
    }

    public static func parseConfigChunk(_ reply: Data, matches request: Data) throws -> HojaSecureConfigChunk {
        guard request.count == 16, request[0] == 1, request[1] == 5,
              reply.count >= 24, reply.count <= 56,
              reply.prefix(16) == request,
              reply[16] == 0 else { throw Failure.invalidConfigChunk }
        let length = Int(reply[17]) | Int(reply[18]) << 8
        let part = Int(request[15])
        let offset = part * 32
        let count = Int(reply[23])
        guard length > 0, length <= 4096,
              part <= (length + 31) / 32,
              count == max(0, min(32, length - offset)),
              reply.count == 24 + count else { throw Failure.invalidConfigChunk }
        let checksum = UInt32(reply[19]) | UInt32(reply[20]) << 8 |
                       UInt32(reply[21]) << 16 | UInt32(reply[22]) << 24
        return HojaSecureConfigChunk(block: request[14], part: request[15],
                                     totalLength: length, checksum: checksum,
                                     bytes: Data(reply.dropFirst(24)))
    }

    // The production settings handler's one reply is carried after a status
    // and length. No reply is exposed until the settings task completes.
    public static func parseWebPacketReply(_ reply: Data, matches request: Data) throws -> Data {
        guard request.count >= 17, request.count <= 78,
              request[0] == 1, request[1] == 2,
              reply.count >= 16, reply.count <= 80,
              reply.prefix(14) == request.prefix(14) else {
            throw Failure.invalidReply
        }
        let status = reply[14]
        let length = Int(reply[15])
        if status != 0 {
            guard (status == 1 || status == 2), length == 0,
                  reply.count == 16 else { throw Failure.invalidReply }
            throw Failure.webPacketFailed(status)
        }
        guard length > 0, length <= 64, reply.count == 16 + length,
              reply[16] == request[14] else { throw Failure.invalidReply }
        return Data(reply.dropFirst(16))
    }
}
