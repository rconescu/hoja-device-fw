import Foundation

public enum HojaLegacyHost: UInt8, CaseIterable, Sendable {
    case switchPro = 0, steam = 6, wii = 7, dongle = 255

    public var title: String {
        switch self {
        case .switchPro: "Switch"
        case .steam: "Steam"
        case .wii: "Wii"
        case .dongle: "Dongle"
        }
    }

    fileprivate var addressOffset: Int? {
        switch self {
        case .switchPro: 24
        case .steam: 30
        case .wii: 39
        case .dongle: nil
        }
    }
}

public protocol HojaUSBForgetHostTransport: HojaUSBReadTransport {
    func sendForgetHostRequest(_ request: Data) throws
}

public enum HojaUSBForgetHostError: Error, Equatable {
    case preflight
    case uncertain
}

/// One explicit manufacturer FORGET_HOST command. It cannot restore a radio
/// bond. A lost ACK or changed readback is uncertain and is never retried.
public enum HojaUSBForgetHostWorkflow {
    public static func perform(host: HojaLegacyHost,
                               exportedCurrentArchive: Data,
                               on transport: HojaUSBForgetHostTransport) throws -> HojaUSBReadSnapshot {
        let before: HojaUSBReadSnapshot
        do {
            before = try HojaUSBReadWorkflow.capture(from: transport)
            let hardware = try HojaUSBHardwareWorkflow.capture(from: transport)
            let status = try HojaLegacyHostStatus(archive: before.privateBackup)
            let saved: Bool
            switch host {
            case .switchPro: saved = status.switchAddressSaved
            case .steam: saved = status.steamAddressSaved
            case .wii: saved = status.wiiAddressSaved && hardware.wii
            case .dongle: saved = hardware.dongle && hardware.dongleAddressSaved
            }
            guard before.privateBackup == exportedCurrentArchive,
                  hardware.hostForget, saved else {
                throw HojaProtocolError.invalidState
            }
        } catch { throw HojaUSBForgetHostError.preflight }

        do {
            try transport.sendForgetHostRequest(Data([4, 0, 9, host.rawValue]))
            let deadline = Date().addingTimeInterval(5)
            var acknowledged = false
            while Date() < deadline {
                guard let packet = try transport.receivePacket(timeoutMs: 250) else { continue }
                if packet.first == 254 || packet.first == 255 { continue }
                guard packet.count >= 2, packet[0] == 4, packet[1] == 0 else { continue }
                let reply: Data
                if packet.count == 64 {
                    guard packet.dropFirst(4).allSatisfy({ $0 == 0 }) else {
                        throw HojaProtocolError.invalidLength
                    }
                    reply = Data(packet.prefix(4))
                } else { reply = packet }
                guard reply == Data([4, 0, 9, 1]) else {
                    throw HojaProtocolError.invalidState
                }
                acknowledged = true
                break
            }
            guard acknowledged else { throw HojaProtocolError.invalidState }
            let after = try HojaUSBReadWorkflow.capture(from: transport)
            let old = try HojaBoundConfigurationBackup.decode(before.privateBackup)
            let new = try HojaBoundConfigurationBackup.decode(after.privateBackup)
            guard after.firmware == before.firmware,
                  new.deviceMAC == old.deviceMAC else {
                throw HojaProtocolError.invalidState
            }
            if let offset = host.addressOffset {
                guard let oldGamepad = old.blocks[.gamepad],
                      let newGamepad = new.blocks[.gamepad] else {
                    throw HojaProtocolError.invalidState
                }
                var expected = oldGamepad
                expected.replaceSubrange(offset..<(offset + 6),
                                         with: Data(repeating: 0, count: 6))
                guard newGamepad == expected,
                      HojaConfigBlock.allCases.filter({ $0 != .gamepad }).allSatisfy({
                          old.blocks[$0] == new.blocks[$0]
                      }) else { throw HojaProtocolError.invalidState }
            } else {
                let afterHardware = try HojaUSBHardwareWorkflow.capture(from: transport)
                guard !afterHardware.dongleAddressSaved,
                      after.privateBackup == before.privateBackup else {
                    throw HojaProtocolError.invalidState
                }
            }
            return after
        } catch { throw HojaUSBForgetHostError.uncertain }
    }
}
