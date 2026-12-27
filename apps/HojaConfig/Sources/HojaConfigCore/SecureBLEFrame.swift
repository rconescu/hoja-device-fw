import Foundation

// Codec for the isolated GCU secure-service proposal. No live BLE path uses
// this until the firmware exposes an authenticated nonce characteristic.
public struct HojaSecureBLEFrame: Sendable {
    public enum Command: Sendable {
        case ping
        case webPacket(Data)
    }

    public enum Failure: Error, Equatable {
        case invalidNonce
        case invalidPacket
        case sequenceExhausted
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
        }
        var bytes = Data([1, operation]) + nonce
        for shift in stride(from: 0, to: 32, by: 8) {
            bytes.append(UInt8(truncatingIfNeeded: nextSequence >> shift))
        }
        bytes += payload
        nextSequence += 1
        return bytes
    }
}
