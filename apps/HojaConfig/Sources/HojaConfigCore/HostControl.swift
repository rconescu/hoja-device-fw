import Foundation

// Optional GCU command on the existing authenticated configuration transport.
// A selection changes only the active host index; confirmation/profile writes
// remain unavailable in the native apps pending host-record recovery design.
public enum HojaHostControl {
    public static let id: UInt8 = 0xB2
    public static let version: UInt8 = 1
    public static let automatic: UInt8 = 0xFF

    public static func select(_ index: UInt8) throws -> Data {
        guard index < 4 || index == automatic else { throw HojaProtocolError.invalidLength }
        return Data([id, version, 1, index])
    }

    public static func confirm(index: UInt8, consoleType: UInt8, wake: UInt8) throws -> Data {
        guard index < 4, consoleType == 1 || consoleType == 2,
              wake == 0 || wake == consoleType else { throw HojaProtocolError.invalidLength }
        return Data([id, version, 2, index, consoleType, wake])
    }

    public static func profile(index: UInt8, profile: UInt8) throws -> Data {
        guard index < 4, profile < 4 else { throw HojaProtocolError.invalidLength }
        return Data([id, version, 3, index, profile])
    }
}

public struct HojaHostControlResult: Equatable, Sendable {
    public let operation: UInt8
    public let status: UInt8
    public let index: UInt8

    public static func decode(_ packet: Data, operation: UInt8, index: UInt8) throws -> Self {
        guard packet.count == 5, packet[0] == HojaHostControl.id,
              packet[1] == HojaHostControl.version, packet[2] == operation,
              packet[3] <= 4, packet[4] == index else {
            throw HojaProtocolError.invalidLength
        }
        return Self(operation: operation, status: packet[3], index: index)
    }
}

// One manual/automatic selection transaction. It cannot change a pairing key,
// console identity, wake strategy or profile. Two header reads must confirm
// durable selection after the configuration task acknowledges its record save.
public struct HojaHostSelectionEdit {
    public enum Phase: Equatable { case awaitingAck, firstHeader, secondHeader, complete }

    public private(set) var phase: Phase = .awaitingAck
    public let selected: UInt8
    public let count: UInt8

    public init(selected: UInt8, current: UInt8?, hosts: [HojaConsoleHostInfo]) throws {
        guard let current, !hosts.isEmpty, hosts.count <= 4,
              hosts.enumerated().allSatisfy({ $0.offset == $0.element.index &&
                  $0.element.available && $0.element.count == UInt8(hosts.count) &&
                  $0.element.selected == current }),
              selected == HojaHostControl.automatic || hosts.contains(where: { $0.index == selected }),
              selected != current else { throw HojaProtocolError.invalidState }
        self.selected = selected
        count = UInt8(hosts.count)
    }

    public func writeRequest() throws -> Data {
        guard phase == .awaitingAck else { throw HojaProtocolError.invalidState }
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
            phase = .secondHeader
            return HojaConsoleHosts.request()
        case .secondHeader:
            phase = .complete
            return nil
        default:
            throw HojaProtocolError.invalidState
        }
    }
}
