import Foundation

// Optional GCU extension carried by the HOJA WebUSB packet protocol. The
// manufacturer BLE route uses a reusable token; the separate opt-in secure
// route requires an encrypted, authenticated session. Configuration block IDs
// and sizes remain unchanged. Replies never include the Classic link key.
public enum HojaConsoleHosts {
    public static let id: UInt8 = 0xB1
    public static let version: UInt8 = 1
    public static let headerOnly: UInt8 = 0xFF
    public static let captureStatus: UInt8 = 0xFE

    public static func request(index: UInt8 = headerOnly) -> Data {
        Data([id, version, index])
    }
}

public enum HojaHostCaptureStatus: UInt8, Sendable {
    case idle = 0, queued, saved, failed, hhlSaveFailed, storageUnavailable

    public static func decode(_ packet: Data) throws -> Self {
        guard packet.count == 17, packet[0] == HojaConsoleHosts.id,
              packet[1] == HojaConsoleHosts.version, packet[2] == 0,
              packet[3] == 0, packet[4] == 0,
              packet[5] == HojaConsoleHosts.captureStatus,
              packet[7..<17].allSatisfy({ $0 == 0 }),
              let status = Self(rawValue: packet[6]) else {
            throw HojaProtocolError.invalidLength
        }
        return status
    }
}

public struct HojaConsoleHostInfo: Equatable, Sendable {
    public let available: Bool
    public let count: UInt8
    public let selected: UInt8
    public let index: UInt8
    public let address: Data?
    public let consoleType: UInt8?
    public let wake: UInt8?
    public let profile: UInt8?
    public let priority: UInt8?
    public let confirmation: UInt8?

    public static func decode(_ packet: Data, requestedIndex: UInt8) throws -> Self {
        guard packet.count == 17, packet[0] == HojaConsoleHosts.id,
              packet[1] == HojaConsoleHosts.version, packet[2] <= 1,
              packet[3] <= 4, packet[5] == requestedIndex else {
            throw HojaProtocolError.invalidLength
        }

        if packet[2] == 1 {
            guard requestedIndex == HojaConsoleHosts.headerOnly,
                  packet[3] == 0, packet[4] == 0,
                  packet[6..<17].allSatisfy({ $0 == 0 }) else {
                throw HojaProtocolError.invalidLength
            }
            return Self(available: false, count: 0, selected: 0, index: requestedIndex,
                        address: nil, consoleType: nil, wake: nil, profile: nil,
                        priority: nil, confirmation: nil)
        }
        guard packet[4] == HojaConsoleHosts.headerOnly || packet[4] < packet[3] else {
            throw HojaProtocolError.invalidLength
        }

        if requestedIndex == HojaConsoleHosts.headerOnly {
            guard packet[6..<17].allSatisfy({ $0 == 0 }) else {
                throw HojaProtocolError.invalidLength
            }
            return Self(available: true, count: packet[3], selected: packet[4], index: requestedIndex,
                        address: nil, consoleType: nil, wake: nil, profile: nil,
                        priority: nil, confirmation: nil)
        }

        guard requestedIndex < packet[3], packet[12] <= 2, packet[13] <= 2,
              packet[14] < 4, packet[15] < 4, packet[16] <= 3,
              (packet[12] == 0) == (packet[16] == 0),
              (packet[13] == 0 || packet[13] == packet[12]) else {
            throw HojaProtocolError.invalidLength
        }
        return Self(available: true, count: packet[3], selected: packet[4], index: requestedIndex,
                    address: packet.subdata(in: 6..<12), consoleType: packet[12],
                    wake: packet[13], profile: packet[14], priority: packet[15],
                    confirmation: packet[16])
    }
}
