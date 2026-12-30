import Foundation

/// The optional GCU Auto-on-USB preference. Values are the four formats that
/// the GCU-R4K build actually supports for an attached computer. This field
/// does not affect a console connected by Bluetooth.
public struct HojaAutoUSBComputerSnapshot: Sendable {
    public static let choices: [HojaDefaultMode] = [
        .steamInput, .xinput, .slippi, .switchPro
    ]
    private let source: HojaBoundConfigurationBackup
    public let mode: HojaDefaultMode

    public init(archive: Data, capabilities: HojaDeviceCapabilities) throws {
        guard capabilities.autoUSBComputer else {
            throw HojaProtocolError.invalidState
        }
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let gamepad = source.blocks[.gamepad], gamepad.count == 64,
              gamepad[0] == 0x14, gamepad[47] == 1,
              let mode = HojaDefaultMode(rawValue: gamepad[52]),
              Self.choices.contains(mode) else {
            throw HojaProtocolError.invalidState
        }
        self.source = source
        self.mode = mode
    }

    public func targetArchive(mode: HojaDefaultMode) throws -> Data {
        guard Self.choices.contains(mode),
              var gamepad = source.blocks[.gamepad] else {
            throw HojaProtocolError.invalidState
        }
        gamepad[52] = mode.rawValue
        var blocks = source.blocks
        blocks[.gamepad] = gamepad
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                blocks: blocks).encode()
    }
}
