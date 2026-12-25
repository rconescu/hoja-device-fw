import Foundation

// Optional GCU command on the existing authenticated configuration transport.
// The Apple client does not expose writes until private backup, explicit owner
// confirmation and readback are implemented.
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
