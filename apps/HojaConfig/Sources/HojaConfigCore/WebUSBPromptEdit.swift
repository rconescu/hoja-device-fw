import Foundation

/// Manufacturer gamepad setting at offset 36. This controls the browser's
/// configuration prompt when USB connects; it does not disable USB access.
public struct HojaWebUSBPromptSnapshot: Sendable {
    private let source: HojaBoundConfigurationBackup
    public let enabled: Bool

    public init(archive: Data) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let gamepad = source.blocks[.gamepad], gamepad.count == 64,
              gamepad[0] == 0x14 else {
            throw HojaProtocolError.invalidState
        }
        self.source = source
        // Match HHL's Boolean read: old saves can carry a noncanonical
        // nonzero value. A new edit writes the standard 0 or 1.
        enabled = gamepad[36] != 0
    }

    public func targetArchive(enabled: Bool) throws -> Data {
        guard var gamepad = source.blocks[.gamepad] else {
            throw HojaProtocolError.invalidState
        }
        gamepad[36] = enabled ? 1 : 0
        var blocks = source.blocks
        blocks[.gamepad] = gamepad
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                blocks: blocks).encode()
    }
}
