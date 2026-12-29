import Foundation

/// Uses the manufacturer's per-mode default command, not a copied default
/// table. A backup must be exported first. An uncertain acknowledgement or
/// unexpected change stops without a retry or SAVE_ALL.
public enum HojaUSBMapperResetWorkflow {
    public static func reset(mode: HojaRemapMode, exportedCurrentArchive: Data,
                             hardware: HojaUSBHardwareDetails,
                             using transport: HojaUSBMapperResetTransport) throws
        -> HojaUSBReadSnapshot {
        let before = try HojaUSBReadWorkflow.capture(from: transport)
        guard before.privateBackup == exportedCurrentArchive,
              mode.isSupported(device: before.device, hardware: hardware) else {
            throw HojaProtocolError.invalidState
        }
        let boundBefore = try HojaBoundConfigurationBackup.decode(before.privateBackup)
        let original = boundBefore.blocks
        guard let originalInput = original[.input] else { throw HojaProtocolError.invalidState }
        let command = commandForMode(mode)
        let request = Data([4, HojaConfigBlock.input.rawValue, command, 0xff])
        try transport.sendMapperResetRequest(request)
        let reply = try HojaUSBCommandReply.read(
            from: transport, command: 4, block: HojaConfigBlock.input.rawValue,
            action: command, timeoutSeconds: 8)
        guard reply[3] == 1 else { throw HojaProtocolError.invalidState }

        let first = try HojaUSBReadWorkflow.readBlock(.input, from: transport)
        let second = try HojaUSBReadWorkflow.readBlock(.input, from: transport)
        guard first == second, first.count == originalInput.count else {
            throw HojaProtocolError.invalidState
        }
        let profileStart = 1 + mode.rawValue * 180
        let profileEnd = profileStart + 180
        for index in originalInput.indices where originalInput[index] != first[index] {
            guard (profileStart..<profileEnd).contains(index) ||
                    (mode.isWii && index == 1621) else {
                throw HojaProtocolError.invalidState
            }
        }
        if first == originalInput { return before }

        try transport.sendSettingsRequest(Data([4, 0, 0xff, 0xff]))
        let saveReply = try HojaUSBCommandReply.read(
            from: transport, command: 4, block: 0, action: 0xff,
            timeoutSeconds: 8)
        guard saveReply[3] == 1 else { throw HojaProtocolError.invalidState }
        let verified = try HojaUSBReadWorkflow.capture(from: transport)
        let boundFinal = try HojaBoundConfigurationBackup.decode(verified.privateBackup)
        guard boundFinal.firmware == boundBefore.firmware,
              boundFinal.deviceMAC == boundBefore.deviceMAC else {
            throw HojaProtocolError.invalidState
        }
        let final = boundFinal.blocks
        guard final[.input] == first else { throw HojaProtocolError.invalidState }
        for block in HojaConfigBlock.allCases where block != .input {
            guard final[block] == original[block] else { throw HojaProtocolError.invalidState }
        }
        return verified
    }

    private static func commandForMode(_ mode: HojaRemapMode) -> UInt8 {
        switch mode {
        case .switchPro: 2
        case .xinput: 3
        case .snes: 4
        case .n64: 5
        case .gamecube: 6
        case .steam: 7
        case .wiiUpright: 14
        case .wiiClassic: 15
        case .wiiSideways: 16
        }
    }
}

private extension HojaRemapMode {
    var isWii: Bool {
        self == .wiiUpright || self == .wiiClassic || self == .wiiSideways
    }
}
