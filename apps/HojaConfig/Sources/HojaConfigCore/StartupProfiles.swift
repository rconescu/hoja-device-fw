import Foundation

// Optional GCU-R4K BA/1 protocol. Direction order is Up, Right, Down, Left.
// The firmware stores this in three formerly reserved global-record bytes;
// the manufacturer profile record and its fixed four slots are unchanged.
public struct HojaStartupProfiles: Equatable, Sendable {
    public static let id: UInt8 = 0xBA
    public let enabled: UInt8
    public let targets: UInt8
    public let active: UInt8

    public init(enabled: UInt8, targets: UInt8, active: UInt8) throws {
        guard enabled & 0xF0 == 0, active < 4 else { throw HojaProtocolError.invalidState }
        self.enabled = enabled
        self.targets = targets
        self.active = active
    }

    public func target(for direction: Int) -> Int? {
        guard (0..<4).contains(direction), enabled & (1 << direction) != 0 else { return nil }
        return Int((targets >> (direction * 2)) & 3)
    }

    public func replacing(direction: Int, target: Int?) throws -> Self {
        guard (0..<4).contains(direction), target == nil || (0..<4).contains(target!) else {
            throw HojaProtocolError.invalidState
        }
        let bit = UInt8(1 << direction)
        var mask = enabled & ~bit
        var packed = targets & ~(UInt8(3) << (direction * 2))
        if let target {
            mask |= bit
            packed |= UInt8(target) << (direction * 2)
        }
        return try Self(enabled: mask, targets: packed, active: active)
    }

    public static let read = Data([id, 1, 0])

    public static func decode(_ packet: Data, operation: UInt8) throws -> Self {
        guard packet.count == 7, packet[0] == id, packet[1] == 1,
              packet[2] == operation, packet[3] == 0 else {
            throw HojaProtocolError.invalidState
        }
        return try Self(enabled: packet[4], targets: packet[5], active: packet[6])
    }
}

// No ACK or one read proves persistence. A lost ACK is an unknown outcome and
// the caller must discard this transaction and start with a fresh read.
public struct HojaStartupProfilesEdit {
    public enum Phase { case awaitingAck, firstRead, secondRead, complete }
    public private(set) var phase: Phase = .awaitingAck
    public let expected: HojaStartupProfiles
    private let current: HojaStartupProfiles
    private var first: HojaStartupProfiles?
    public var verified: HojaStartupProfiles? { phase == .complete ? first : nil }

    public init(current: HojaStartupProfiles, desired: HojaStartupProfiles) throws {
        guard current.active == desired.active, current != desired else {
            throw HojaProtocolError.invalidState
        }
        expected = desired
        self.current = current
    }

    public var request: Data {
        Data([HojaStartupProfiles.id, 1, 1, current.enabled, current.targets,
              expected.enabled, expected.targets])
    }

    public mutating func accept(_ packet: Data) throws -> Data? {
        switch phase {
        case .awaitingAck:
            let accepted = try HojaStartupProfiles.decode(packet, operation: 1)
            guard accepted.enabled == expected.enabled,
                  accepted.targets == expected.targets else { throw HojaProtocolError.invalidState }
            phase = .firstRead
            return HojaStartupProfiles.read
        case .firstRead:
            let value = try HojaStartupProfiles.decode(packet, operation: 0)
            guard value.enabled == expected.enabled,
                  value.targets == expected.targets else { throw HojaProtocolError.invalidState }
            first = value
            phase = .secondRead
            return HojaStartupProfiles.read
        case .secondRead:
            let value = try HojaStartupProfiles.decode(packet, operation: 0)
            guard value == first else { throw HojaProtocolError.invalidState }
            phase = .complete
            return nil
        case .complete:
            throw HojaProtocolError.invalidState
        }
    }
}
