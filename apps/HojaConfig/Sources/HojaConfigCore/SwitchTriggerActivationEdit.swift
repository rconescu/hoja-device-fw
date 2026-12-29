import Foundation

// Switch profile slots 11/13 are the GCU's analog L/R trigger travel.
// mapper.c defines 0=rapid, 1=threshold; the older shared-type comment is
// misleading. Preserve the output code, static output and all other slots.
public enum HojaTriggerActivationMode: UInt8, CaseIterable, Identifiable, Sendable {
    case rapid = 0
    case threshold = 1

    public var id: UInt8 { rawValue }
    public var title: String { self == .rapid ? "Rapid trigger" : "Fixed threshold" }
}

public struct HojaTriggerActivation: Equatable, Sendable {
    public let mode: HojaTriggerActivationMode
    public let parameter: Int // 0...4095; threshold or release delta

    public init(mode: HojaTriggerActivationMode, parameter: Int) throws {
        guard (0...4095).contains(parameter) else { throw HojaProtocolError.invalidState }
        self.mode = mode
        self.parameter = parameter
    }
}

public struct HojaSwitchTriggerActivationSnapshot: Sendable {
    private static let offsets = [1 + 11 * 5, 1 + 13 * 5]
    private let source: HojaBoundConfigurationBackup
    public let left: HojaTriggerActivation
    public let right: HojaTriggerActivation

    public init(archive: Data, hardware: HojaUSBHardwareDetails,
                fitted: HojaFittedTriggerSnapshot) throws {
        guard [11, 13].allSatisfy({ code in
            hardware.inputs.contains(where: { $0.code == code && $0.type == 2 })
        }),
        fitted.left.choice != .mechanical, fitted.right.choice != .mechanical,
        !fitted.left.detectedMechanical, !fitted.right.detectedMechanical else {
            throw HojaProtocolError.invalidState
        }
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let input = source.blocks[.input], input[0] == 0x14 else {
            throw HojaProtocolError.invalidState
        }
        func setting(_ offset: Int) throws -> HojaTriggerActivation {
            let first = UInt16(input[offset]) | UInt16(input[offset + 1]) << 8
            guard let mode = HojaTriggerActivationMode(rawValue: UInt8(first & 7)),
                  // Switch output 0...15 is a digital or D-pad action.
                  input[offset + 4] <= 15 else { throw HojaProtocolError.invalidState }
            let parameter = Int(input[offset + 2]) | Int(input[offset + 3]) << 8
            return try HojaTriggerActivation(mode: mode, parameter: parameter)
        }
        left = try setting(Self.offsets[0])
        right = try setting(Self.offsets[1])
        self.source = source
    }

    public func targetArchive(left newLeft: HojaTriggerActivation,
                              right newRight: HojaTriggerActivation) throws -> Data {
        guard var input = source.blocks[.input] else { throw HojaProtocolError.invalidState }
        for (offset, pair) in zip(Self.offsets, zip([left, right], [newLeft, newRight])) {
            let (old, new) = pair
            if new.mode != old.mode {
                input[offset] = (input[offset] & 0xF8) | new.mode.rawValue
            }
            if new.parameter != old.parameter {
                input[offset + 2] = UInt8(truncatingIfNeeded: new.parameter)
                input[offset + 3] = UInt8(truncatingIfNeeded: new.parameter >> 8)
            }
        }
        var blocks = source.blocks
        blocks[.input] = input
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
