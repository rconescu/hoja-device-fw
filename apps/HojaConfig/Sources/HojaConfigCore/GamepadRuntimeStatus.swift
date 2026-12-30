import Foundation

/// Manufacturer GAMEPAD_CMD_STATUS. Rate counts reports sent by the current
/// operating mode between queries; it is not latency or radio delivery timing.
public struct HojaGamepadRuntimeStatus: Equatable, Sendable {
    public static let request = Data([4, 0, 8, 0xFF])
    public let transport: Int8
    public let mode: Int8
    public let inputsHeld: Bool
    public let tournamentLock: Bool
    public let reportsPerSecond: UInt16

    public var transportName: String {
        switch transport {
        case 0: "NES bus"
        case 1: "N64 bus"
        case 2: "GameCube bus"
        case 3: "USB"
        case 4: "Bluetooth"
        case 5: "Dongle"
        default: "Other (\(transport))"
        }
    }

    public var modeName: String {
        switch mode {
        case 0: "Switch"
        case 1: "XInput"
        case 2: "Slippi"
        case 3: "GameCube"
        case 4: "N64"
        case 5: "SNES"
        case 6: "Steam"
        case 7: "Wii"
        default: "Other (\(mode))"
        }
    }

    public init(_ packet: Data) throws {
        let logical: Data
        if packet.count == 64 {
            guard packet.dropFirst(10).allSatisfy({ $0 == 0 }) else {
                throw HojaProtocolError.invalidLength
            }
            logical = Data(packet.prefix(10))
        } else { logical = packet }
        guard logical.count == 10, logical.prefix(4) == Data([4, 0, 8, 1]),
              logical[6] <= 1, logical[7] <= 1 else {
            throw HojaProtocolError.invalidState
        }
        transport = Int8(bitPattern: logical[4])
        mode = Int8(bitPattern: logical[5])
        inputsHeld = logical[6] != 0
        tournamentLock = logical[7] != 0
        reportsPerSecond = UInt16(logical[8]) | UInt16(logical[9]) << 8
    }
}

public enum HojaUSBGamepadRuntimeWorkflow {
    public static func read(from transport: HojaUSBReadTransport) throws -> HojaGamepadRuntimeStatus {
        try transport.sendReadRequest(HojaGamepadRuntimeStatus.request)
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            guard let packet = try transport.receivePacket(timeoutMs: 250) else { continue }
            if packet.first == 254 || packet.first == 255 { continue }
            guard packet.count >= 3, packet.prefix(3) == Data([4, 0, 8]) else { continue }
            return try HojaGamepadRuntimeStatus(packet)
        }
        throw HojaProtocolError.invalidState
    }
}
