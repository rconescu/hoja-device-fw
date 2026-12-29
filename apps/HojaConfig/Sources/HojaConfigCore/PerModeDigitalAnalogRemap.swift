import Foundation

/// A digital source can drive a fixed analog value in the manufacturer mapper.
/// Only the output code and 13-bit static output are edited; the digital slot
/// must retain output_mode zero and its threshold bytes remain untouched.
public struct HojaPerModeDigitalAnalogRemapSnapshot: Sendable {
    private let source: HojaBoundConfigurationBackup
    private let offset: Int
    public let mode: HojaRemapMode
    public let physicalInput: HojaPhysicalInput
    public let currentOutput: Int
    public let availableOutputs: [HojaRemapOutput]
    public let currentStaticOutput: Int

    public init(archive: Data, device: HojaDeviceCapabilities,
                hardware: HojaUSBHardwareDetails, mode: HojaRemapMode,
                physicalCode: Int) throws {
        guard mode.isSupported(device: device, hardware: hardware),
              !mode.analogOutputChoices.isEmpty,
              let physical = hardware.inputs.first(where: {
                  $0.code == physicalCode && $0.type == 1
              }), physicalCode != 20, physicalCode != 22 else {
            throw HojaProtocolError.invalidState
        }
        let source = try HojaBoundConfigurationBackup.decode(archive)
        let offset = 1 + mode.rawValue * 180 + physicalCode * 5
        guard let block = source.blocks[.input], block[0] == 0x14,
              offset + 4 < block.count, block[offset] & 7 == 0 else {
            throw HojaProtocolError.invalidState
        }
        self.source = source
        self.offset = offset
        self.mode = mode
        physicalInput = physical
        currentOutput = Int(Int8(bitPattern: block[offset + 4]))
        availableOutputs = mode.availableAnalogOutputs(currentOutput: currentOutput)
        currentStaticOutput = Int(block[offset] >> 3) | Int(block[offset + 1]) << 5
    }

    public func targetArchive(output: Int, staticOutput: Int) throws -> Data {
        let minimumOutput = mode == .gamecube && (output == 12 || output == 13)
            ? 784 : 0
        guard availableOutputs.contains(where: { $0.code == output }),
              (minimumOutput...4096).contains(staticOutput),
              var block = source.blocks[.input] else {
            throw HojaProtocolError.invalidState
        }
        block[offset] = UInt8((staticOutput & 31) << 3)
        block[offset + 1] = UInt8(staticOutput >> 5)
        block[offset + 4] = UInt8(bitPattern: Int8(output))
        var blocks = source.blocks
        blocks[.input] = block
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
