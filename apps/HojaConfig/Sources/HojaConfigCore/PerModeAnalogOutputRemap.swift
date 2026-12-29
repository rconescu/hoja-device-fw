import Foundation

/// Analog destinations from the pinned mapper.c output-type tables. These are
/// deliberately separate from button destinations: the firmware interprets
/// output_mode and static_output differently for analog outputs.
public extension HojaRemapMode {
    var analogOutputChoices: [HojaRemapOutput] {
        let table: String
        switch self {
        case .switchPro:
            table = "18:LX-Right 19:LX-Left 20:LY-Up 21:LY-Down 22:RX-Right 23:RX-Left 24:RY-Up 25:RY-Down"
        case .xinput:
            table = "15:LT-Analog 16:RT-Analog 17:LX-Right 18:LX-Left 19:LY-Up 20:LY-Down 21:RX-Right 22:RX-Left 23:RY-Up 24:RY-Down"
        case .snes:
            table = ""
        case .n64:
            table = "14:LX-Right 15:LX-Left 16:LY-Up 17:LY-Down"
        case .gamecube:
            table = "12:L-Analog 13:R-Analog 14:LX-Right 15:LX-Left 16:LY-Up 17:LY-Down 18:RX-Right 19:RX-Left 20:RY-Up 21:RY-Down"
        case .steam:
            table = "11:LT-Analog 13:RT-Analog 27:LX-Right 28:LX-Left 29:LY-Up 30:LY-Down 32:RX-Right 33:RX-Left 34:RY-Up 35:RY-Down"
        case .wiiUpright, .wiiClassic, .wiiSideways:
            table = "13:Nunchuk-X-Right 14:Nunchuk-X-Left 15:Nunchuk-Y-Up 16:Nunchuk-Y-Down 25:Classic-L-Analog 26:Classic-R-Analog 32:Classic-LX-Right 33:Classic-LX-Left 34:Classic-LY-Up 35:Classic-LY-Down 36:Classic-RX-Right 37:Classic-RX-Left 38:Classic-RY-Up 39:Classic-RY-Down 40:Pointer-Right 41:Pointer-Left 42:Pointer-Up 43:Pointer-Down"
        }
        return table.split(separator: " ").compactMap { item in
            let parts = item.split(separator: ":", maxSplits: 1)
            guard parts.count == 2, let code = Int(parts[0]) else { return nil }
            return HojaRemapOutput(code: code, title: String(parts[1]))
        }
    }


    func availableAnalogOutputs(currentOutput: Int) -> [HojaRemapOutput] {
        analogOutputChoices.filter { output in
            if output.code == currentOutput { return true }
            if self == .wiiClassic && (13...16).contains(output.code) { return false }
            if (self == .wiiUpright || self == .wiiSideways)
                && (output.code == 25 || output.code == 26 ||
                    (32...39).contains(output.code)) { return false }
            return true
        }
    }
}

public enum HojaAnalogOutputBehavior: UInt8, CaseIterable, Identifiable, Sendable {
    case rapid = 0, threshold = 1, passthrough = 2
    public var id: UInt8 { rawValue }
    public var title: String {
        switch self {
        case .rapid: "Rapid trigger"
        case .threshold: "Threshold"
        case .passthrough: "Full analog"
        }
    }
}

public struct HojaPerModeAnalogOutputRemapSnapshot: Sendable {
    private let source: HojaBoundConfigurationBackup
    private let offset: Int
    public let mode: HojaRemapMode
    public let physicalInput: HojaPhysicalInput
    public let currentOutput: Int
    public let availableOutputs: [HojaRemapOutput]
    public let currentBehavior: HojaAnalogOutputBehavior?
    public let currentThreshold: Int
    public let currentStaticOutput: Int

    public init(archive: Data, device: HojaDeviceCapabilities,
                hardware: HojaUSBHardwareDetails, mode: HojaRemapMode,
                physicalCode: Int) throws {
        guard mode.isSupported(device: device, hardware: hardware),
              !mode.analogOutputChoices.isEmpty,
              let physical = hardware.inputs.first(where: {
                  $0.code == physicalCode && ($0.type == 2 || $0.type == 3)
              }), physicalCode != 20, physicalCode != 22 else {
            throw HojaProtocolError.invalidState
        }
        let source = try HojaBoundConfigurationBackup.decode(archive)
        let offset = 1 + mode.rawValue * 180 + physicalCode * 5
        guard let block = source.blocks[.input], block[0] == 0x14,
              offset + 4 < block.count else { throw HojaProtocolError.invalidState }
        self.source = source
        self.offset = offset
        self.mode = mode
        physicalInput = physical
        currentOutput = Int(Int8(bitPattern: block[offset + 4]))
        availableOutputs = mode.availableAnalogOutputs(currentOutput: currentOutput)
        currentBehavior = HojaAnalogOutputBehavior(rawValue: block[offset] & 7)
        currentThreshold = Int(block[offset + 2]) | Int(block[offset + 3]) << 8
        currentStaticOutput = Int(block[offset] >> 3) | Int(block[offset + 1]) << 5
    }

    public func targetArchive(output: Int, behavior: HojaAnalogOutputBehavior,
                              threshold: Int, staticOutput: Int) throws -> Data {
        let minimumOutput = mode == .gamecube && (output == 12 || output == 13)
            && behavior != .passthrough ? 784 : 0
        guard availableOutputs.contains(where: { $0.code == output }),
              (128...3968).contains(threshold),
              (minimumOutput...4096).contains(staticOutput),
              var block = source.blocks[.input] else {
            throw HojaProtocolError.invalidState
        }
        block[offset] = UInt8((staticOutput & 31) << 3) | behavior.rawValue
        block[offset + 1] = UInt8(staticOutput >> 5)
        block[offset + 2] = UInt8(truncatingIfNeeded: threshold)
        block[offset + 3] = UInt8(truncatingIfNeeded: threshold >> 8)
        block[offset + 4] = UInt8(bitPattern: Int8(output))
        var blocks = source.blocks
        blocks[.input] = block
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
