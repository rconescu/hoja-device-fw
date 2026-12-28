import Foundation

// HHL inputConfig_s v0x14: the Switch profile starts at byte 1, with one
// five-byte slot per physical input code. Edit only the output_code byte.
// Trigger and HOME input slots are deliberately outside this editor.
public enum HojaSwitchDigitalInput: Int, CaseIterable, Identifiable, Sendable {
    case up = 4, down = 5, left = 6, right = 7
    case leftShoulder = 8, rightShoulder = 9
    case plus = 18, minus = 19

    public var id: Int { rawValue }
    public var title: String {
        switch self {
        case .up: "D-pad Up"
        case .down: "D-pad Down"
        case .left: "D-pad Left"
        case .right: "D-pad Right"
        case .leftShoulder: "L shoulder"
        case .rightShoulder: "R shoulder"
        case .plus: "Start"
        case .minus: "Select"
        }
    }

    fileprivate var outputOffset: Int { 1 + rawValue * 5 + 4 }
}

public enum HojaSwitchDigitalOutput: UInt8, CaseIterable, Identifiable, Sendable {
    case a = 0, b, x, y, up, down, left, right, l, r, zl, zr
    case plus, minus, home, capture, leftStick, rightStick
    case disabled = 255

    public var id: UInt8 { rawValue }
    public var title: String {
        switch self {
        case .a: "A"
        case .b: "B"
        case .x: "X"
        case .y: "Y"
        case .up: "D-pad Up"
        case .down: "D-pad Down"
        case .left: "D-pad Left"
        case .right: "D-pad Right"
        case .l: "L"
        case .r: "R"
        case .zl: "ZL"
        case .zr: "ZR"
        case .plus: "+"
        case .minus: "−"
        case .home: "HOME"
        case .capture: "Capture"
        case .leftStick: "Left stick click"
        case .rightStick: "Right stick click"
        case .disabled: "Disabled"
        }
    }
}

public struct HojaSwitchDigitalRemapSnapshot: Sendable {
    private let source: HojaBoundConfigurationBackup
    public let input: HojaSwitchDigitalInput
    public let output: HojaSwitchDigitalOutput

    public init(archive: Data, input: HojaSwitchDigitalInput) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let block = source.blocks[.input], block.count == 2048,
              block[0] == 0x14,
              let output = HojaSwitchDigitalOutput(rawValue: block[input.outputOffset]) else {
            throw HojaProtocolError.invalidState
        }
        self.source = source
        self.input = input
        self.output = output
    }

    public func targetArchive(_ desired: HojaSwitchDigitalOutput) throws -> Data {
        guard var block = source.blocks[.input] else { throw HojaProtocolError.invalidState }
        if desired != output { block[input.outputOffset] = desired.rawValue }
        var blocks = source.blocks
        blocks[.input] = block
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
