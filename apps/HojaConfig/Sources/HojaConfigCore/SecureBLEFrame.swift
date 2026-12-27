import Foundation

public enum HojaSecureBLE {
    public static let service = UUID(uuidString: "b4c1f0a0-3e6d-4c5a-9f2e-6d1a7c8b9e20")!
    public static let nonce = UUID(uuidString: "b4c1f0a0-3e6d-4c5a-9f2e-6d1a7c8b9e21")!
    public static let command = UUID(uuidString: "b4c1f0a0-3e6d-4c5a-9f2e-6d1a7c8b9e22")!
    public static let result = UUID(uuidString: "b4c1f0a0-3e6d-4c5a-9f2e-6d1a7c8b9e23")!
}

// Codec for the isolated GCU secure-service proposal. No live BLE path uses
// this until the firmware exposes an authenticated nonce characteristic.
public struct HojaSecureBLEFrame: Sendable {
    public enum Command: Sendable {
        case ping
        case webPacket(Data)
        case acknowledge(UInt32)
    }

    public enum Failure: Error, Equatable {
        case invalidNonce
        case invalidPacket
        case sequenceExhausted
        case invalidReply
        case invalidAcknowledgement
    }

    private var nonce: Data
    private var nextSequence: UInt32 = 1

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
        case .webPacket(let packet):
            guard !packet.isEmpty, packet.count <= 64 else { throw Failure.invalidPacket }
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

    public static func verifyPingReply(_ reply: Data, matches request: Data) throws {
        guard request.count == 14, request[0] == 1, request[1] == 1,
              reply == request else { throw Failure.invalidReply }
    }
}
