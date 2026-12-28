import Foundation

// HHL inputConfig_s v0x14: input_profile_switch starts at byte 1 and has
// 36 five-byte slots. The GCU board maps physical A/X/B/Y to the first four
// slots. Only their output_code byte is edited here; all mode, threshold,
// other profile and reserved bytes are kept exactly as backed up.
public enum HojaSwitchFaceOutput: UInt8, CaseIterable, Identifiable, Sendable {
    case a = 0, b, x, y

    public var id: UInt8 { rawValue }
    public var title: String {
        switch self {
        case .a: "A"
        case .b: "B"
        case .x: "X"
        case .y: "Y"
        }
    }
}

public struct HojaSwitchFaceAssignments: Equatable, Sendable {
    public let physicalA: HojaSwitchFaceOutput
    public let physicalX: HojaSwitchFaceOutput
    public let physicalB: HojaSwitchFaceOutput
    public let physicalY: HojaSwitchFaceOutput

    public init(physicalA: HojaSwitchFaceOutput, physicalX: HojaSwitchFaceOutput,
                physicalB: HojaSwitchFaceOutput, physicalY: HojaSwitchFaceOutput) {
        self.physicalA = physicalA
        self.physicalX = physicalX
        self.physicalB = physicalB
        self.physicalY = physicalY
    }

    fileprivate var ordered: [HojaSwitchFaceOutput] {
        [physicalA, physicalX, physicalB, physicalY]
    }
}

public struct HojaSwitchFaceRemapSnapshot: Sendable {
    private static let version: UInt8 = 0x14
    private static let outputOffsets = [5, 10, 15, 20]
    private let source: HojaBoundConfigurationBackup
    public let assignments: HojaSwitchFaceAssignments

    public init(archive: Data) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let input = source.blocks[.input], input.count == 2048,
              input[0] == Self.version else { throw HojaProtocolError.invalidState }
        let outputs = try Self.outputOffsets.map { offset in
            guard let output = HojaSwitchFaceOutput(rawValue: input[offset]) else {
                // The official HHL editor handles disabled or non-face mappings.
                throw HojaProtocolError.invalidState
            }
            return output
        }
        assignments = HojaSwitchFaceAssignments(
            physicalA: outputs[0], physicalX: outputs[1],
            physicalB: outputs[2], physicalY: outputs[3])
        self.source = source
    }

    public func targetArchive(_ desired: HojaSwitchFaceAssignments) throws -> Data {
        guard var input = source.blocks[.input] else { throw HojaProtocolError.invalidState }
        for (index, offset) in Self.outputOffsets.enumerated()
            where desired.ordered[index] != assignments.ordered[index] {
            input[offset] = desired.ordered[index].rawValue
        }
        var blocks = source.blocks
        blocks[.input] = input
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
