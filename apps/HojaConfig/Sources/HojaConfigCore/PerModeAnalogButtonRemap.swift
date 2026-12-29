import Foundation

/// The manufacturer inputConfig_s slot format uses a three-bit output mode,
/// a 13-bit static output, a 16-bit threshold/delta and an i8 output code.
/// This editor exposes analog input → button/D-pad only. The output catalog
/// is the existing per-mode digital catalog; analog-to-analog needs a
/// separate output-type-aware editor.
public enum HojaAnalogButtonBehavior: UInt8, CaseIterable, Identifiable, Sendable {
    case rapid = 0, threshold = 1
    public var id: UInt8 { rawValue }
    public var title: String { self == .rapid ? "Rapid trigger" : "Threshold" }
}

public struct HojaPerModeAnalogButtonRemapSnapshot: Sendable {
    private let source: HojaBoundConfigurationBackup
    private let slotOffset: Int
    public let mode: HojaRemapMode
    public let physicalInput: HojaPhysicalInput
    public let currentOutput: Int
    public let availableOutputs: [HojaRemapOutput]
    public let currentBehavior: HojaAnalogButtonBehavior?
    public let currentThreshold: Int
    public let currentStaticOutput: Int

    public init(archive: Data, device: HojaDeviceCapabilities,
                hardware: HojaUSBHardwareDetails, mode: HojaRemapMode,
                physicalCode: Int) throws {
        guard mode.isSupported(device: device, hardware: hardware),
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
        self.mode = mode
        physicalInput = physical
        slotOffset = offset
        currentOutput = Int(Int8(bitPattern: block[offset + 4]))
        availableOutputs = mode.availableOutputs(blocks: source.blocks,
                                                  hardware: hardware,
                                                  currentOutput: currentOutput)
        currentBehavior = HojaAnalogButtonBehavior(rawValue: block[offset] & 7)
        currentThreshold = Int(block[offset + 2]) | Int(block[offset + 3]) << 8
        currentStaticOutput = Int(block[offset] >> 3) | Int(block[offset + 1]) << 5
    }

    public func targetArchive(output: Int, behavior: HojaAnalogButtonBehavior,
                              threshold: Int) throws -> Data {
        guard (128...3968).contains(threshold),
              output == -1 || availableOutputs.contains(where: { $0.code == output }),
              var block = source.blocks[.input] else {
            throw HojaProtocolError.invalidState
        }
        block[slotOffset] = (block[slotOffset] & 0xF8) | behavior.rawValue
        block[slotOffset + 2] = UInt8(truncatingIfNeeded: threshold)
        block[slotOffset + 3] = UInt8(truncatingIfNeeded: threshold >> 8)
        block[slotOffset + 4] = UInt8(bitPattern: Int8(output))
        var blocks = source.blocks
        blocks[.input] = block
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
