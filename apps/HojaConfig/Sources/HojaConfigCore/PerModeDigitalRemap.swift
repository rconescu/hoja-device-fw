import Foundation

// inputConfig_s v0x14 has nine 36-slot profiles, 180 bytes apiece. The output
// code lists below match input_shared_types.h and mapper.c. This conservative
// editor changes one digital-to-digital/D-pad mapping only. It leaves analog
// modes, power, HOME, static output and threshold parameters untouched.
public enum HojaRemapMode: Int, CaseIterable, Identifiable, Sendable {
    case switchPro, xinput, snes, n64, gamecube, steam
    case wiiUpright, wiiClassic, wiiSideways

    public var id: Int { rawValue }
    public var title: String {
        switch self {
        case .switchPro: "Switch"
        case .xinput: "XInput"
        case .snes: "SNES"
        case .n64: "N64"
        case .gamecube: "GameCube"
        case .steam: "Steam"
        case .wiiUpright: "Wii Upright"
        case .wiiClassic: "Wii Classic"
        case .wiiSideways: "Wii Sideways"
        }
    }

    public func isSupported(device: HojaDeviceCapabilities,
                            hardware: HojaUSBHardwareDetails) -> Bool {
        switch self {
        case .snes: device.snes
        case .n64: device.joybus
        case .wiiUpright, .wiiClassic, .wiiSideways: hardware.wii
        default: true
        }
    }

    // Codes beyond the standard lists need separate firmware feature checks.
    private var outputTable: String {
        switch self {
        case .switchPro:
            "0:A 1:B 2:X 3:Y 4:Up 5:Down 6:Left 7:Right 8:L 9:R 10:ZL 11:ZR 12:Plus 13:Minus 14:HOME 15:Capture 16:LS 17:RS 26:Flick-Up 27:Flick-Down 28:Flick-Left 29:Flick-Right"
        case .xinput:
            "0:A 1:B 2:X 3:Y 4:Up 5:Down 6:Left 7:Right 8:LB 9:RB 10:Start 11:Back 12:Guide 13:LS 14:RS"
        case .snes:
            "0:A 1:B 2:X 3:Y 4:Up 5:Down 6:Left 7:Right 8:L 9:R 10:Start 11:Select"
        case .n64:
            "0:A 1:B 2:C-Up 3:C-Down 4:C-Left 5:C-Right 6:Up 7:Down 8:Left 9:Right 10:L 11:R 12:Z 13:Start"
        case .gamecube:
            "0:A 1:B 2:X 3:Y 4:Up 5:Down 6:Left 7:Right 8:Start 9:Z 10:L 11:R 22:Switch2-ZL 23:Switch2-Minus 24:Switch2-HOME 25:Switch2-Capture 26:Switch2-C 27:Switch2-LS 28:Switch2-RS"
        case .steam:
            "0:South 1:East 2:West 3:North 4:Up 5:Down 6:Left 7:Right 8:LB 9:RB 10:LT 12:RT 14:LP1 15:RP1 16:LP2 17:RP2 18:Start 19:Select 20:Guide 21:Share 22:Misc3 23:Misc4 24:TP1 25:TP2 26:LS 31:RS 36:Misc5 37:Misc6"
        case .wiiUpright, .wiiClassic, .wiiSideways:
            "0:A 1:B 2:One 3:Two 4:Up 5:Down 6:Left 7:Right 8:Plus 9:Minus 10:HOME 11:C 12:Z 17:CC-A 18:CC-B 19:CC-X 20:CC-Y 21:CC-Up 22:CC-Down 23:CC-Left 24:CC-Right 27:CC-ZL 28:CC-ZR 29:CC-Plus 30:CC-Minus 31:CC-HOME 44:Pointer-Center 45:Extension-Toggle 46:Remote-Flick-Up 47:Remote-Flick-Down 48:Remote-Flick-Left 49:Remote-Flick-Right 50:Nunchuk-Flick-Up 51:Nunchuk-Flick-Down 52:Nunchuk-Flick-Left 53:Nunchuk-Flick-Right"
        }
    }

    public var outputChoices: [HojaRemapOutput] {
        outputTable.split(separator: " ").compactMap { item in
            let parts = item.split(separator: ":", maxSplits: 1)
            guard parts.count == 2, let code = Int(parts[0]) else { return nil }
            return HojaRemapOutput(code: code, title: String(parts[1]))
        }
    }

    // Match HHL's published capability checks. A stored code can remain in a
    // backup after a firmware downgrade, but the editor must not offer a new
    // unsupported output or silently claim the old code will work.
    public func availableOutputs(blocks: [HojaConfigBlock: Data],
                                 hardware: HojaUSBHardwareDetails,
                                 currentOutput: Int) -> [HojaRemapOutput] {
        outputChoices.filter { output in
            // HHL only offers fitted SInput outputs and the Wii extension
            // family used by the selected mode. Keep a legacy stored code
            // visible so changing another setting never hides its value.
            if output.code != currentOutput {
                if self == .steam && !hardware.inputs.contains(where: {
                    $0.code == output.code && $0.type != 0
                }) { return false }
                if self == .wiiClassic && Self.wiiNunchukCodes.contains(output.code) {
                    return false
                }
                if (self == .wiiUpright || self == .wiiSideways)
                    && Self.wiiClassicCodes.contains(output.code) { return false }
            }
            if self == .switchPro && (26...29).contains(output.code) {
                return (blocks[.imu]?.first ?? 0) >= 0x13
            }
            if self == .gamecube && (22...28).contains(output.code) {
                guard let input = blocks[.input], input.count > 1622 else { return false }
                return input[1622] == 1
            }
            return true
        }
    }

    private static let wiiNunchukCodes = Set([11, 12, 50, 51, 52, 53])
    private static let wiiClassicCodes = Set(Array(17...24) + Array(27...31))
}

public struct HojaRemapOutput: Identifiable, Equatable, Sendable {
    public let code: Int
    public let title: String
    public var id: Int { code }
}

public struct HojaPerModeDigitalRemapSnapshot: Sendable {
    private let source: HojaBoundConfigurationBackup
    private let outputOffset: Int
    public let mode: HojaRemapMode
    public let physicalInput: HojaPhysicalInput
    public let currentOutput: Int
    public let availableOutputs: [HojaRemapOutput]

    public init(archive: Data, device: HojaDeviceCapabilities,
                hardware: HojaUSBHardwareDetails, mode: HojaRemapMode,
                physicalCode: Int) throws {
        guard mode.isSupported(device: device, hardware: hardware),
              let physical = hardware.inputs.first(where: {
                  $0.code == physicalCode && $0.type == 1
              }),
              physicalCode != 20, physicalCode != 22 else {
            throw HojaProtocolError.invalidState
        }
        let source = try HojaBoundConfigurationBackup.decode(archive)
        let outputOffset = 1 + mode.rawValue * 180 + physicalCode * 5 + 4
        guard let block = source.blocks[.input], block[0] == 0x14,
              block[outputOffset - 4] & 7 == 0 else {
            throw HojaProtocolError.invalidState
        }
        let current = Int(Int8(bitPattern: block[outputOffset]))
        self.source = source
        self.mode = mode
        physicalInput = physical
        currentOutput = current
        availableOutputs = mode.availableOutputs(blocks: source.blocks,
                                                  hardware: hardware,
                                                  currentOutput: current)
        self.outputOffset = outputOffset
    }

    public func targetArchive(output: Int) throws -> Data {
        guard output == -1 || availableOutputs.contains(where: { $0.code == output }),
              var block = source.blocks[.input] else {
            throw HojaProtocolError.invalidState
        }
        block[outputOffset] = UInt8(bitPattern: Int8(output))
        var blocks = source.blocks
        blocks[.input] = block
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
