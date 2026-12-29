import Foundation

/// Manufacturer gamepadConfig_s fields used for the controller colors drawn by
/// a Switch. These do not change the physical shell or its RGB LEDs.
public struct HojaSwitchAppearanceSnapshot: Sendable {
    private static let offsets = [8, 12, 16, 20]
    private let source: HojaBoundConfigurationBackup
    public let colors: [UInt32]

    public init(archive: Data) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let gamepad = source.blocks[.gamepad], gamepad.count == 64,
              gamepad[0] == 0x14 else { throw HojaProtocolError.invalidState }
        let colors = Self.offsets.map { offset in
            UInt32(gamepad[offset]) | UInt32(gamepad[offset + 1]) << 8 |
            UInt32(gamepad[offset + 2]) << 16 | UInt32(gamepad[offset + 3]) << 24
        }
        guard colors.allSatisfy({ $0 <= 0xFFFFFF }) else {
            throw HojaProtocolError.invalidState
        }
        self.source = source
        self.colors = colors
    }

    public func targetArchive(colors: [UInt32]) throws -> Data {
        guard colors.count == Self.offsets.count,
              colors.allSatisfy({ $0 <= 0xFFFFFF }),
              var gamepad = source.blocks[.gamepad] else {
            throw HojaProtocolError.invalidState
        }
        for (index, value) in colors.enumerated() where value != self.colors[index] {
            let offset = Self.offsets[index]
            for byte in 0..<4 {
                gamepad[offset + byte] = UInt8(truncatingIfNeeded: value >> (byte * 8))
            }
        }
        var blocks = source.blocks
        blocks[.gamepad] = gamepad
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
