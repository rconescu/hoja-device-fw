import Foundation

// Optional GCU command on the existing authenticated configuration transport.
// Optional owner controls preserve the Classic key in the versioned host record.
public enum HojaHostControl {
    public static let id: UInt8 = 0xB2
    public static let version: UInt8 = 1
    public static let automatic: UInt8 = 0xFF

    // The experimental authenticated service accepts only address-guarded
    // slot edits. Legacy USB commands retain their existing wire format.
    static func secureRequestAllowed(_ packet: Data) -> Bool {
        guard packet.count >= 4, packet[0] == id, packet[1] == version else { return false }
        let index = packet[3]
        switch packet[2] {
        case 1: return (index == automatic && packet.count == 4) ||
                       (index < 4 && packet.count == 10)
        case 2: return index < 4 && packet.count == 12 &&
                       (packet[4] == 1 || packet[4] == 2) &&
                       (packet[5] == 0 || packet[5] == packet[4])
        case 3: return index < 4 && packet.count == 11 && packet[4] < 4
        case 4: return index < 4 && packet.count == 10
        case 5: return index < 4 && packet.count == 11 && packet[4] < 4
        default: return false
        }
    }

    public static func select(_ index: UInt8) throws -> Data {
        guard index == automatic else { throw HojaProtocolError.invalidLength }
        return Data([id, version, 1, index])
    }

    public static func guardedSelect(index: UInt8, address: Data) throws -> Data {
        guard index < 4, address.count == 6 else { throw HojaProtocolError.invalidLength }
        return Data([id, version, 1, index]) + address
    }

    public static func confirm(index: UInt8, consoleType: UInt8, wake: UInt8) throws -> Data {
        guard index < 4, consoleType == 1 || consoleType == 2,
              wake == 0 || wake == consoleType else { throw HojaProtocolError.invalidLength }
        return Data([id, version, 2, index, consoleType, wake])
    }

    public static func guardedConfirm(index: UInt8, consoleType: UInt8, wake: UInt8,
                                      address: Data) throws -> Data {
        guard address.count == 6 else { throw HojaProtocolError.invalidLength }
        return try confirm(index: index, consoleType: consoleType, wake: wake) + address
    }

    public static func profile(index: UInt8, profile: UInt8) throws -> Data {
        guard index < 4, profile < 4 else { throw HojaProtocolError.invalidLength }
        return Data([id, version, 3, index, profile])
    }

    public static func guardedProfile(index: UInt8, profile: UInt8,
                                      address: Data) throws -> Data {
        guard address.count == 6 else { throw HojaProtocolError.invalidLength }
        return try self.profile(index: index, profile: profile) + address
    }

    public static func clearConfirmation(index: UInt8, address: Data) throws -> Data {
        guard index < 4, address.count == 6 else { throw HojaProtocolError.invalidLength }
        return Data([id, version, 4, index]) + address
    }

    public static func priority(index: UInt8, priority: UInt8, address: Data) throws -> Data {
        guard index < 4, priority < 4, address.count == 6 else {
            throw HojaProtocolError.invalidLength
        }
        return Data([id, version, 5, index, priority]) + address
    }
}

// Automatic selection always tries HHL's legacy host first. This changes the
// order of the other saved hosts on the next connection, with no pairing edit.
public struct HojaHostPriorityEdit {
    public enum Phase { case awaitingAck, firstRow, secondRow, complete }
    public private(set) var phase: Phase = .awaitingAck
    public let index: UInt8
    public let priority: UInt8
    private let original: HojaConsoleHostInfo

    public init(index: UInt8, priority: UInt8, selected: UInt8?,
                hosts: [HojaConsoleHostInfo]) throws {
        guard let selected, priority < 4, Int(index) < hosts.count, hosts.count <= 4,
              hosts.enumerated().allSatisfy({ $0.offset == $0.element.index &&
                  $0.element.available && $0.element.count == UInt8(hosts.count) &&
                  $0.element.selected == selected }),
              hosts[Int(index)].address?.count == 6,
              hosts[Int(index)].priority != priority else {
            throw HojaProtocolError.invalidState
        }
        self.index = index
        self.priority = priority
        original = hosts[Int(index)]
    }

    public func writeRequest() throws -> Data {
        guard phase == .awaitingAck, let address = original.address else {
            throw HojaProtocolError.invalidState
        }
        return try HojaHostControl.priority(index: index, priority: priority,
                                            address: address)
    }

    public mutating func acceptAck(_ packet: Data) throws -> Data {
        guard phase == .awaitingAck,
              try HojaHostControlResult.decode(packet, operation: 5, index: index).status == 0 else {
            throw HojaProtocolError.invalidState
        }
        phase = .firstRow
        return HojaConsoleHosts.request(index: index)
    }

    public mutating func acceptRow(_ packet: Data) throws -> Data? {
        let row = try HojaConsoleHostInfo.decode(packet, requestedIndex: index)
        guard row.available, row.address == original.address,
              row.count == original.count, row.selected == original.selected,
              row.index == original.index, row.consoleType == original.consoleType,
              row.wake == original.wake, row.profile == original.profile,
              row.confirmation == original.confirmation, row.priority == priority else {
            throw HojaProtocolError.invalidState
        }
        switch phase {
        case .firstRow:
            phase = .secondRow
            return HojaConsoleHosts.request(index: index)
        case .secondRow:
            phase = .complete
            return nil
        default:
            throw HojaProtocolError.invalidState
        }
    }
}

// Associates an existing HHL profile with one exact saved bond. This changes
// only future automatic host handoff; it does not switch the live profile.
public struct HojaHostProfileEdit {
    public enum Phase { case awaitingAck, firstRow, secondRow, complete }
    public private(set) var phase: Phase = .awaitingAck
    public let index: UInt8
    public let profile: UInt8
    private let original: HojaConsoleHostInfo

    public init(index: UInt8, profile: UInt8, selected: UInt8?,
                hosts: [HojaConsoleHostInfo]) throws {
        guard let selected, profile < HojaProfiles.count,
              Int(index) < hosts.count, hosts.count <= 4,
              hosts.enumerated().allSatisfy({ $0.offset == $0.element.index &&
                  $0.element.available && $0.element.count == UInt8(hosts.count) &&
                  $0.element.selected == selected }),
              hosts[Int(index)].address?.count == 6,
              hosts[Int(index)].profile != profile else {
            throw HojaProtocolError.invalidState
        }
        self.index = index
        self.profile = profile
        original = hosts[Int(index)]
    }

    public func writeRequest() throws -> Data {
        guard phase == .awaitingAck, let address = original.address else {
            throw HojaProtocolError.invalidState
        }
        return try HojaHostControl.guardedProfile(index: index, profile: profile,
                                                   address: address)
    }

    public mutating func acceptAck(_ packet: Data) throws -> Data {
        guard phase == .awaitingAck,
              try HojaHostControlResult.decode(packet, operation: 3, index: index).status == 0 else {
            throw HojaProtocolError.invalidState
        }
        phase = .firstRow
        return HojaConsoleHosts.request(index: index)
    }

    public mutating func acceptRow(_ packet: Data) throws -> Data? {
        let row = try HojaConsoleHostInfo.decode(packet, requestedIndex: index)
        guard row.available, row.address == original.address,
              row.count == original.count, row.selected == original.selected,
              row.index == original.index, row.consoleType == original.consoleType,
              row.wake == original.wake, row.priority == original.priority,
              row.confirmation == original.confirmation,
              row.profile == profile else {
            throw HojaProtocolError.invalidState
        }
        switch phase {
        case .firstRow:
            phase = .secondRow
            return HojaConsoleHosts.request(index: index)
        case .secondRow:
            phase = .complete
            return nil
        default:
            throw HojaProtocolError.invalidState
        }
    }
}

// A classification changes only console type, wake strategy and evidence.
// It refuses a stale host list, checks the same address and surrounding fields
// after the queued save, and can undo an owner classification without unpairing.
public struct HojaHostClassificationEdit {
    public enum Phase { case awaitingAck, firstRow, secondRow, complete }
    public private(set) var phase: Phase = .awaitingAck
    public let index: UInt8
    public let consoleType: UInt8
    public let wake: UInt8
    private let original: HojaConsoleHostInfo
    private let expectedConfirmation: UInt8

    public init(index: UInt8, consoleType: UInt8, wake: UInt8,
                selected: UInt8?, hosts: [HojaConsoleHostInfo]) throws {
        guard let selected, Int(index) < hosts.count, hosts.count <= 4,
              hosts.enumerated().allSatisfy({ $0.offset == $0.element.index &&
                  $0.element.available && $0.element.count == UInt8(hosts.count) &&
                  $0.element.selected == selected }),
              (consoleType == 0 && wake == 0) ||
              ((consoleType == 1 || consoleType == 2) &&
               (wake == 0 || wake == consoleType)),
              hosts[Int(index)].address?.count == 6 else {
            throw HojaProtocolError.invalidState
        }
        let old = hosts[Int(index)]
        // An owner edit cannot silently replace a conflicting USB/protocol
        // classification. Clear it explicitly before assigning a new type.
        if consoleType != 0, old.consoleType != 0, old.consoleType != consoleType,
           let confirmation = old.confirmation, confirmation > 1 {
            throw HojaProtocolError.invalidState
        }
        let expected: UInt8
        if consoleType == 0 {
            expected = 0
        } else if old.consoleType == consoleType, let confirmation = old.confirmation,
                  confirmation > 1 {
            expected = confirmation
        } else {
            expected = 1
        }
        guard old.consoleType != consoleType || old.wake != wake ||
              old.confirmation != expected else {
            throw HojaProtocolError.invalidState
        }
        self.index = index
        self.consoleType = consoleType
        self.wake = wake
        original = old
        expectedConfirmation = expected
    }

    public func writeRequest() throws -> Data {
        guard phase == .awaitingAck else { throw HojaProtocolError.invalidState }
        guard let address = original.address else { throw HojaProtocolError.invalidState }
        if consoleType == 0 { return try HojaHostControl.clearConfirmation(index: index, address: address) }
        return try HojaHostControl.guardedConfirm(index: index, consoleType: consoleType,
                                                  wake: wake, address: address)
    }

    public mutating func acceptAck(_ packet: Data) throws -> Data {
        guard phase == .awaitingAck,
              try HojaHostControlResult.decode(packet, operation: consoleType == 0 ? 4 : 2,
                                               index: index).status == 0 else {
            throw HojaProtocolError.invalidState
        }
        phase = .firstRow
        return HojaConsoleHosts.request(index: index)
    }

    public mutating func acceptRow(_ packet: Data) throws -> Data? {
        let row = try HojaConsoleHostInfo.decode(packet, requestedIndex: index)
        guard row.available, row.address == original.address,
              row.count == original.count, row.selected == original.selected,
              row.index == original.index, row.profile == original.profile,
              row.priority == original.priority, row.consoleType == consoleType,
              row.wake == wake, row.confirmation == expectedConfirmation else {
            throw HojaProtocolError.invalidState
        }
        switch phase {
        case .firstRow:
            phase = .secondRow
            return HojaConsoleHosts.request(index: index)
        case .secondRow:
            phase = .complete
            return nil
        default:
            throw HojaProtocolError.invalidState
        }
    }
}

public struct HojaHostControlResult: Equatable, Sendable {
    public let operation: UInt8
    public let status: UInt8
    public let index: UInt8

    public static func decode(_ packet: Data, operation: UInt8, index: UInt8) throws -> Self {
        guard packet.count == 5, packet[0] == HojaHostControl.id,
              packet[1] == HojaHostControl.version, packet[2] == operation,
              packet[3] <= 6, packet[4] == index else {
            throw HojaProtocolError.invalidLength
        }
        return Self(operation: operation, status: packet[3], index: index)
    }
}

// One manual/automatic selection transaction. It cannot change a pairing key,
// console identity, wake strategy or profile. Two header reads must confirm
// durable selection after the configuration task acknowledges its record save.
// A manual choice also verifies the selected slot's address on both passes.
public struct HojaHostSelectionEdit {
    public enum Phase: Equatable {
        case awaitingAck, firstHeader, firstRow, secondHeader, secondRow, complete
    }

    public private(set) var phase: Phase = .awaitingAck
    public let selected: UInt8
    public let count: UInt8
    private let selectedAddress: Data?

    public init(selected: UInt8, current: UInt8?, hosts: [HojaConsoleHostInfo]) throws {
        guard let current, !hosts.isEmpty, hosts.count <= 4,
              hosts.enumerated().allSatisfy({ $0.offset == $0.element.index &&
                  $0.element.available && $0.element.count == UInt8(hosts.count) &&
                  $0.element.selected == current }),
              selected == HojaHostControl.automatic || hosts.contains(where: { $0.index == selected }),
              selected != current else { throw HojaProtocolError.invalidState }
        self.selected = selected
        count = UInt8(hosts.count)
        selectedAddress = selected == HojaHostControl.automatic ? nil : hosts[Int(selected)].address
        if selected != HojaHostControl.automatic && selectedAddress?.count != 6 {
            throw HojaProtocolError.invalidState
        }
    }

    public func writeRequest() throws -> Data {
        guard phase == .awaitingAck else { throw HojaProtocolError.invalidState }
        if let selectedAddress {
            return try HojaHostControl.guardedSelect(index: selected, address: selectedAddress)
        }
        return try HojaHostControl.select(selected)
    }

    public mutating func acceptAck(_ packet: Data) throws -> Data {
        guard phase == .awaitingAck,
              try HojaHostControlResult.decode(packet, operation: 1,
                                               index: selected).status == 0 else {
            throw HojaProtocolError.invalidState
        }
        phase = .firstHeader
        return HojaConsoleHosts.request()
    }

    public mutating func acceptHeader(_ packet: Data) throws -> Data? {
        let header = try HojaConsoleHostInfo.decode(packet,
                                                    requestedIndex: HojaConsoleHosts.headerOnly)
        guard header.available, header.count == count, header.selected == selected else {
            throw HojaProtocolError.invalidState
        }
        switch phase {
        case .firstHeader:
            if selectedAddress != nil {
                phase = .firstRow
                return HojaConsoleHosts.request(index: selected)
            }
            phase = .secondHeader
            return HojaConsoleHosts.request()
        case .secondHeader:
            if selectedAddress != nil {
                phase = .secondRow
                return HojaConsoleHosts.request(index: selected)
            }
            phase = .complete
            return nil
        default:
            throw HojaProtocolError.invalidState
        }
    }

    public mutating func acceptRow(_ packet: Data) throws -> Data? {
        guard selectedAddress != nil,
              let row = try? HojaConsoleHostInfo.decode(packet, requestedIndex: selected),
              row.available, row.count == count, row.selected == selected,
              row.address == selectedAddress else {
            throw HojaProtocolError.invalidState
        }
        switch phase {
        case .firstRow:
            phase = .secondHeader
            return HojaConsoleHosts.request()
        case .secondRow:
            phase = .complete
            return nil
        default:
            throw HojaProtocolError.invalidState
        }
    }
}

// A new authenticated connection must see the same firmware and complete host
// snapshot that the owner reviewed before preparing a manual selection. The
// existing edit transaction then supplies the address guard and readbacks.
public enum HojaSecureHostSelection {
    public static func prepare(selected: UInt8,
                               reviewedFirmware: HojaFirmwarePair,
                               liveFirmware: HojaFirmwarePair,
                               reviewedHosts: [HojaConsoleHostInfo],
                               liveHosts: [HojaConsoleHostInfo]) throws -> HojaHostSelectionEdit {
        guard reviewedFirmware == liveFirmware, reviewedHosts == liveHosts,
              let current = liveHosts.first?.selected else {
            throw HojaProtocolError.invalidState
        }
        return try HojaHostSelectionEdit(selected: selected, current: current,
                                         hosts: liveHosts)
    }
}
