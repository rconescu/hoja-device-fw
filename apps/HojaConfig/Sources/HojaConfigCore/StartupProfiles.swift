import Foundation

// Optional GCU-R4K BA/1-2 protocol. Direction order is Up, Right, Down, Left.
// The firmware stores this in three formerly reserved global-record bytes;
// the manufacturer profile record and its fixed four slots are unchanged.
// Bits 4-6 optionally select a profile with Capture held alone at startup;
// bit 7 remains invalid. Older C7 firmware does not advertise this extension.
public struct HojaStartupProfiles: Equatable, Sendable {
    public static let id: UInt8 = 0xBA
    public let wireVersion: UInt8
    public let enabled: UInt8
    public let targets: UInt8
    public let active: UInt8

    public init(enabled: UInt8, targets: UInt8, active: UInt8,
                wireVersion: UInt8 = 1) throws {
        guard (wireVersion == 1 || wireVersion == 2),
              (wireVersion == 2 ? enabled & 0x80 == 0 : enabled & 0xF0 == 0),
              (enabled & 0x10 != 0 || enabled & 0x60 == 0),
              active < 4 else { throw HojaProtocolError.invalidState }
        self.wireVersion = wireVersion
        self.enabled = enabled
        self.targets = targets
        self.active = active
    }

    public func target(for direction: Int) -> Int? {
        guard (0..<4).contains(direction), enabled & (1 << direction) != 0 else { return nil }
        return Int((targets >> (direction * 2)) & 3)
    }

    public var captureOnlyTarget: Int? {
        enabled & 0x10 == 0 ? nil : Int((enabled >> 5) & 3)
    }

    public func replacingCaptureOnly(target: Int?) throws -> Self {
        guard wireVersion == 2, target == nil || (0..<4).contains(target!) else {
            throw HojaProtocolError.invalidState
        }
        let mask = (enabled & 0x0F) | (target == nil ? 0 : UInt8(0x10 | (target! << 5)))
        return try Self(enabled: mask, targets: targets, active: active,
                        wireVersion: wireVersion)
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
        return try Self(enabled: mask, targets: packed, active: active,
                        wireVersion: wireVersion)
    }

    public static let read = Data([id, 1, 0])
    public static let readCapture = Data([id, 2, 0])

    public static func decode(_ packet: Data, operation: UInt8) throws -> Self {
        guard packet.count == 7, packet[0] == id,
              (packet[1] == 1 || packet[1] == 2),
              packet[2] == operation, packet[3] == 0 else {
            throw HojaProtocolError.invalidState
        }
        return try Self(enabled: packet[4], targets: packet[5], active: packet[6],
                        wireVersion: packet[1])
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
        guard current.active == desired.active,
              current.wireVersion == desired.wireVersion,
              current != desired else {
            throw HojaProtocolError.invalidState
        }
        expected = desired
        self.current = current
    }

    public var request: Data {
        Data([HojaStartupProfiles.id, current.wireVersion, 1,
              current.enabled, current.targets,
              expected.enabled, expected.targets])
    }

    public mutating func accept(_ packet: Data) throws -> Data? {
        switch phase {
        case .awaitingAck:
            let accepted = try HojaStartupProfiles.decode(packet, operation: 1)
            guard accepted.wireVersion == expected.wireVersion,
                  accepted.enabled == expected.enabled,
                  accepted.targets == expected.targets,
                  accepted.active == current.active else { throw HojaProtocolError.invalidState }
            phase = .firstRead
            return Data([HojaStartupProfiles.id, current.wireVersion, 0])
        case .firstRead:
            let value = try HojaStartupProfiles.decode(packet, operation: 0)
            guard value.wireVersion == expected.wireVersion,
                  value.enabled == expected.enabled,
                  value.targets == expected.targets,
                  value.active == current.active else { throw HojaProtocolError.invalidState }
            first = value
            phase = .secondRead
            return Data([HojaStartupProfiles.id, current.wireVersion, 0])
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
