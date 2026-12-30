import Foundation

public enum HojaUSBManageableMode: UInt8, CaseIterable, Sendable {
    case switchPro = 0
    case steam = 6

    public var title: String {
        switch self {
        case .switchPro: "Switch Pro"
        case .steam: "Steam / Mac"
        }
    }
}

public protocol HojaUSBModeSwitchTransport: HojaUSBReadTransport {
    func sendModeSwitchRequest(_ request: Data) throws
}

public enum HojaUSBModeSwitchError: Error, Equatable {
    case preflight
    case uncertain
}

/// Uses the manufacturer's volatile GAMEPAD_CMD_USB_MODE. The device sends a
/// confirmation before its USB stack changes identity. A missing confirmation
/// or lost USB connection leaves the outcome uncertain; callers must re-read
/// the device instead of automatically issuing a second request.
public enum HojaUSBModeSwitchWorkflow {
    public static func perform(on transport: HojaUSBModeSwitchTransport,
                               expected: HojaGamepadRuntimeStatus,
                               target: HojaUSBManageableMode) throws {
        guard expected.transport == 3, expected.mode != Int8(target.rawValue),
              HojaUSBManageableMode(rawValue: UInt8(bitPattern: expected.mode)) != nil else {
            throw HojaUSBModeSwitchError.preflight
        }
        let current: HojaGamepadRuntimeStatus
        do { current = try HojaUSBGamepadRuntimeWorkflow.read(from: transport) }
        catch { throw HojaUSBModeSwitchError.preflight }
        guard current.transport == 3, current.mode == expected.mode else {
            throw HojaUSBModeSwitchError.preflight
        }

        do { try transport.sendModeSwitchRequest(Data([4, 0, 5, target.rawValue])) }
        catch { throw HojaUSBModeSwitchError.uncertain }
        let deadline = Date().addingTimeInterval(3)
        do {
            while Date() < deadline {
                guard let packet = try transport.receivePacket(timeoutMs: 100) else { continue }
                guard packet.count >= 3, packet.prefix(3) == Data([4, 0, 5]) else { continue }
                guard packet.count == 64, packet[3] == 1,
                      packet.dropFirst(4).allSatisfy({ $0 == 0 }) else {
                    throw HojaUSBModeSwitchError.uncertain
                }
                return
            }
        } catch { throw HojaUSBModeSwitchError.uncertain }
        throw HojaUSBModeSwitchError.uncertain
    }
}
