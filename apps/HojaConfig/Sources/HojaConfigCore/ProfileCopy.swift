import Foundation

// Guarded use of the manufacturer's existing COPY command. Only two inactive
// records are supported: copying from the active slot would use unsaved live
// settings, while copying into it would change running controller settings.
// Both cases need a separate, physically qualified workflow.
public struct HojaProfileCopy {
    public enum Phase {
        case sourcePreflight, targetPreflight, sourceSecond, targetSecond
        case awaitingAck, targetRead, targetSecondRead, complete
    }

    public private(set) var phase: Phase = .sourcePreflight
    public let source: UInt8
    public let target: UInt8
    private let active: UInt8
    private let sourceRecord: Data
    private let targetRecord: Data
    private let expected: Data
    private var reader: HojaProfileSnapshotReader

    public init(source: UInt8, target: UInt8, profiles: [HojaProfileInfo],
                saved: HojaPrivateProfilesBackup) throws {
        try HojaProfiles.validateSnapshot(profiles)
        let active = profiles[0].activeIndex
        guard source < HojaProfiles.count, target < HojaProfiles.count,
              source != target, source != active, target != active,
              try saved.matchesProfileNames(profiles) else {
            throw HojaProtocolError.invalidState
        }
        let sourceRecord = saved.records[Int(source)]
        let targetRecord = saved.records[Int(target)]
        let expected = Data(targetRecord.prefix(24)) + sourceRecord.dropFirst(24)
        guard expected != targetRecord else { throw HojaProtocolError.invalidState }
        self.source = source
        self.target = target
        self.active = active
        self.sourceRecord = sourceRecord
        self.targetRecord = targetRecord
        self.expected = expected
        reader = try HojaProfileSnapshotReader(profile: source)
    }

    public var request: Data? {
        switch phase {
        case .awaitingAck:
            return Data([HojaProfiles.id, 3, target, source])
        case .complete:
            return nil
        default:
            return reader.request
        }
    }

    // Returns true only after the durable destination record matched twice.
    public mutating func accept(_ packet: Data) throws -> Bool {
        if phase == .awaitingAck {
            guard packet.count == 30,
                  packet.prefix(6) == Data([HojaProfiles.id, 3, 1,
                                            UInt8(HojaProfiles.count), active, target]),
                  packet[6..<30] == targetRecord.prefix(24) else {
                throw HojaProtocolError.invalidState
            }
            phase = .targetRead
            reader = try HojaProfileSnapshotReader(profile: target)
            return false
        }
        guard phase != .complete else { throw HojaProtocolError.invalidState }
        guard let record = try reader.accept(packet) else { return false }
        switch phase {
        case .sourcePreflight, .sourceSecond:
            guard record == sourceRecord else { throw HojaProtocolError.invalidState }
        case .targetPreflight, .targetSecond:
            guard record == targetRecord else { throw HojaProtocolError.invalidState }
        case .targetRead, .targetSecondRead:
            guard record == expected else { throw HojaProtocolError.invalidState }
        default:
            throw HojaProtocolError.invalidState
        }
        switch phase {
        case .sourcePreflight:
            phase = .targetPreflight
            reader = try HojaProfileSnapshotReader(profile: target)
        case .targetPreflight:
            phase = .sourceSecond
            reader = try HojaProfileSnapshotReader(profile: source)
        case .sourceSecond:
            phase = .targetSecond
            reader = try HojaProfileSnapshotReader(profile: target)
        case .targetSecond:
            phase = .awaitingAck
        case .targetRead:
            phase = .targetSecondRead
            reader = try HojaProfileSnapshotReader(profile: target)
        case .targetSecondRead:
            phase = .complete
            return true
        default:
            throw HojaProtocolError.invalidState
        }
        return false
    }
}
