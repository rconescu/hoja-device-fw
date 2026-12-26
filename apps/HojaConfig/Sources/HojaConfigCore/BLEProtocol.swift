import Foundation

public enum HojaBLE {
    // Existing authenticated HOJA service; no new gameplay advertisement.
    public static let service = UUID(uuidString: "b4c1f0a0-3e6d-4c5a-9f2e-6d1a7c8b9e10")!
    public static let appWrites = UUID(uuidString: "b4c1f0a0-3e6d-4c5a-9f2e-6d1a7c8b9e11")!
    public static let padNotifies = UUID(uuidString: "b4c1f0a0-3e6d-4c5a-9f2e-6d1a7c8b9e12")!
    public static let maxWebPacket = 64
    public static let tokenLength = 16
}

public enum HojaProtocolError: Error, Equatable {
    case emptyFrame
    case invalidLength
    case unsupportedFrame(UInt8)
    case invalidCode
    case invalidState
    case authenticationRequired
}

public struct HojaLinkInfo: Equatable, Sendable {
    public let intervalUnits: UInt16
    public let latency: UInt16
    public let mtu: UInt16
    public let transmitOctets: UInt16
    public let transmitPHY: UInt8
    public let receivePHY: UInt8
}

// The existing 0x06 request only reads the updater's current capability and
// battery snapshot. It does not start an update or stage firmware.
public struct HojaUpdateInfo: Equatable, Sendable {
    public let supported: Bool
    public let batteryEligible: Bool
    public let batteryPercent: UInt8?

    public static func decode(_ bytes: Data) throws -> Self {
        guard bytes.count == 32, bytes[0] == 1, bytes[1] & ~UInt8(0x03) == 0,
              bytes[3] == 0, bytes[2] <= 100 || bytes[2] == 0xFF else {
            throw HojaProtocolError.invalidLength
        }
        return Self(supported: bytes[1] & 1 != 0,
                    batteryEligible: bytes[1] & 2 != 0,
                    batteryPercent: bytes[2] == 0xFF ? nil : bytes[2])
    }
}

public enum HojaNotification: Equatable, Sendable {
    case authentication(allowed: Bool)
    case pairingCode(String)
    case pairingProgress(entered: UInt8, state: UInt8)
    case paired(token: Data)
    case webPacket(Data)
    case input(Data)
    case link(HojaLinkInfo)
    case updateInfo(Data)
    case updateState(status: UInt8, written: UInt32)

    public static func decode(_ frame: Data) throws -> Self {
        guard let type = frame.first else { throw HojaProtocolError.emptyFrame }
        let body = frame.dropFirst()
        switch type {
        case 0x81:
            guard body.count == 1, body[body.startIndex] <= 1 else { throw HojaProtocolError.invalidLength }
            return .authentication(allowed: body[body.startIndex] == 0)
        case 0x82:
            guard body.count == 6 else { throw HojaProtocolError.invalidLength }
            guard let code = String(data: Data(body), encoding: .ascii),
                  code.allSatisfy({ "ABXYUDLR".contains($0) }) else { throw HojaProtocolError.invalidCode }
            return .pairingCode(code)
        case 0x83:
            guard body.count == 2, body[body.startIndex] <= 6,
                  body[body.startIndex + 1] <= 2 else { throw HojaProtocolError.invalidLength }
            return .pairingProgress(entered: body[body.startIndex], state: body[body.startIndex + 1])
        case 0x84:
            guard body.count == HojaBLE.tokenLength else { throw HojaProtocolError.invalidLength }
            return .paired(token: Data(body))
        case 0x85:
            guard !body.isEmpty, body.count <= HojaBLE.maxWebPacket else { throw HojaProtocolError.invalidLength }
            return .webPacket(Data(body))
        case 0x86:
            guard body.count == HojaBLE.maxWebPacket else { throw HojaProtocolError.invalidLength }
            return .input(Data(body))
        case 0x87:
            guard body.count == 10 else { throw HojaProtocolError.invalidLength }
            let b = Array(body)
            func u16(_ at: Int) -> UInt16 { UInt16(b[at]) | UInt16(b[at + 1]) << 8 }
            return .link(HojaLinkInfo(intervalUnits: u16(0), latency: u16(2), mtu: u16(4),
                                      transmitOctets: u16(6), transmitPHY: b[8], receivePHY: b[9]))
        case 0x88:
            guard body.count == 32, body.first == 1 else { throw HojaProtocolError.invalidLength }
            return .updateInfo(Data(body))
        case 0x89:
            guard body.count == 5 else { throw HojaProtocolError.invalidLength }
            let b = Array(body)
            let written = UInt32(b[1]) | UInt32(b[2]) << 8 |
                          UInt32(b[3]) << 16 | UInt32(b[4]) << 24
            return .updateState(status: b[0], written: written)
        default:
            throw HojaProtocolError.unsupportedFrame(type)
        }
    }
}

public enum HojaWrite {
    public static func authenticate(token: Data) throws -> Data {
        guard token.count == HojaBLE.tokenLength else { throw HojaProtocolError.invalidLength }
        return Data([0x01]) + token
    }

    public static let requestPairing = Data([0x02])
    public static let close = Data([0x04])
    public static let keepAlive = Data([0x05])
    public static let requestUpdateInfo = Data([0x06])

    public static func webPacket(_ packet: Data) throws -> Data {
        guard !packet.isEmpty, packet.count <= HojaBLE.maxWebPacket else {
            throw HojaProtocolError.invalidLength
        }
        return Data([0x03]) + packet
    }
}

public enum HojaSessionEvent: Equatable, Sendable {
    case code(String)
    case codeProgress(UInt8, UInt8)
    case ready(newToken: Data?)
    case packet(Data)
    case input(Data)
    case link(HojaLinkInfo)
    case updateInfo(Data)
    case updateState(UInt8, UInt32)
    case authenticationRejected
    case pairingStopped
}

// One transport-neutral state machine for iPhone and macOS. The app stores a token in
// Keychain; the library neither persists nor logs it. BLE discovery is explicitly opened
// by the controller's Plus + Minus chord before a connection is attempted.
public struct HojaSession: Sendable {
    public enum State: Sendable { case disconnected, authenticating, pairing, ready }
    public private(set) var state: State = .disconnected

    public init() {}

    public mutating func begin(savedToken: Data?) throws -> Data {
        guard state == .disconnected else { throw HojaProtocolError.invalidState }
        if let savedToken {
            let frame = try HojaWrite.authenticate(token: savedToken)
            state = .authenticating
            return frame
        }
        state = .pairing
        return HojaWrite.requestPairing
    }

    public mutating func receive(_ frame: Data) throws -> HojaSessionEvent {
        let notification = try HojaNotification.decode(frame)
        switch notification {
        case .authentication(let allowed):
            guard state == .authenticating else { throw HojaProtocolError.invalidState }
            if allowed { state = .ready; return .ready(newToken: nil) }
            state = .disconnected
            return .authenticationRejected
        case .pairingCode(let code):
            guard state == .pairing else { throw HojaProtocolError.invalidState }
            return .code(code)
        case .pairingProgress(let entered, let progress):
            guard state == .pairing else { throw HojaProtocolError.invalidState }
            if progress == 2 {
                state = .disconnected
                return .pairingStopped
            }
            return .codeProgress(entered, progress)
        case .paired(let token):
            guard state == .pairing else { throw HojaProtocolError.invalidState }
            state = .ready
            return .ready(newToken: token)
        case .webPacket(let packet):
            guard state == .ready else { throw HojaProtocolError.authenticationRequired }
            return .packet(packet)
        case .input(let packet):
            guard state == .ready else { throw HojaProtocolError.authenticationRequired }
            return .input(packet)
        case .link(let info):
            guard state == .ready else { throw HojaProtocolError.authenticationRequired }
            return .link(info)
        case .updateInfo(let data):
            guard state == .ready else { throw HojaProtocolError.authenticationRequired }
            return .updateInfo(data)
        case .updateState(let status, let written):
            guard state == .ready else { throw HojaProtocolError.authenticationRequired }
            return .updateState(status, written)
        }
    }

    public mutating func disconnect() { state = .disconnected }
}
