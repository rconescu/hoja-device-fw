import Foundation

// Existing HOJA WebUSB profile command. The four settings profiles are already
// maintained by the manufacturer firmware; this client reads their names and
// active index without introducing another profile store.
public enum HojaProfiles {
    public static let id: UInt8 = 0x07
    public static let count = 4

    public static func infoRequest(index: UInt8) throws -> Data {
        guard index < count else { throw HojaProtocolError.invalidLength }
        return Data([id, 0, index])
    }

    public static func switchRequest(index: UInt8) throws -> Data {
        guard index < count else { throw HojaProtocolError.invalidLength }
        return Data([id, 1, index])
    }

    // INFO is one profile per packet. Never present a partial or mixed-epoch
    // snapshot as a coherent list if the active profile changes during reads.
    public static func validateSnapshot(_ profiles: [HojaProfileInfo]) throws {
        guard profiles.count == count, let first = profiles.first,
              first.activeIndex < count else { throw HojaProtocolError.invalidState }
        for (index, profile) in profiles.enumerated() {
            guard profile.index == UInt8(index), profile.activeIndex == first.activeIndex else {
                throw HojaProtocolError.invalidState
            }
        }
    }
}

// Manufacturer SWITCH persists the profile left, applies the target, and then
// replies. Read every INFO record twice before claiming the new active profile.
public struct HojaProfileSwitch {
    public enum Phase { case awaitingAck, firstRead, secondRead, complete }
    public private(set) var phase: Phase = .awaitingAck
    public let target: UInt8
    private var firstRead: [HojaProfileInfo]?

    public init(target: UInt8, current: [HojaProfileInfo]) throws {
        try HojaProfiles.validateSnapshot(current)
        guard target < HojaProfiles.count, target != current[0].activeIndex else {
            throw HojaProtocolError.invalidState
        }
        self.target = target
    }

    public var request: Data { Data([HojaProfiles.id, 1, target]) }

    public mutating func acceptAck(_ packet: Data) throws {
        guard phase == .awaitingAck, packet.count == 30,
              packet.prefix(6) == Data([HojaProfiles.id, 1, 1,
                                        UInt8(HojaProfiles.count), target, target]) else {
            throw HojaProtocolError.invalidState
        }
        phase = .firstRead
    }

    public mutating func acceptRead(_ profiles: [HojaProfileInfo]) throws {
        try HojaProfiles.validateSnapshot(profiles)
        guard profiles[0].activeIndex == target else { throw HojaProtocolError.invalidState }
        switch phase {
        case .firstRead:
            firstRead = profiles
            phase = .secondRead
        case .secondRead:
            guard profiles == firstRead else { throw HojaProtocolError.invalidState }
            phase = .complete
        default:
            throw HojaProtocolError.invalidState
        }
    }
}

public struct HojaProfileInfo: Equatable, Sendable {
    public let index: UInt8
    public let activeIndex: UInt8
    public let name: String

    public static func decode(_ packet: Data, requestedIndex: UInt8) throws -> Self {
        guard packet.count == 30, packet[0] == HojaProfiles.id,
              packet[1] == 0, packet[2] == 1,
              packet[3] == HojaProfiles.count, packet[4] < HojaProfiles.count,
              packet[5] == requestedIndex, requestedIndex < HojaProfiles.count else {
            throw HojaProtocolError.invalidLength
        }
        let nameBytes = packet[6..<30].prefix { $0 != 0 }
        let text = String(bytes: nameBytes, encoding: .utf8)
        let name: String
        if let text, !text.isEmpty,
           text.unicodeScalars.allSatisfy({ $0.value >= 32 && $0.value != 127 }) {
            name = text
        } else {
            name = "Profile \(requestedIndex + 1)"
        }
        return Self(index: requestedIndex, activeIndex: packet[4], name: name)
    }
}
