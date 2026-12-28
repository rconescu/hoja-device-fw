import Foundation

// HHL gamepadConfig_s v0x14. These codes are core_reportformat_t plus the
// existing Auto sentinel. Keep unsupported transport combinations out of the
// native editor; the official HHL application remains available for others.
public enum HojaDefaultMode: UInt8, CaseIterable, Identifiable, Sendable {
    case automatic = 0xFE
    case switchPro = 0
    case xinput = 1
    case slippi = 2
    case gameCube = 3
    case n64 = 4
    case snes = 5
    case steamInput = 6
    case wii = 7

    public var id: UInt8 { rawValue }

    public var title: String {
        switch self {
        case .automatic: "Auto"
        case .switchPro: "Switch Pro"
        case .xinput: "XInput"
        case .slippi: "Slippi"
        case .gameCube: "GameCube"
        case .n64: "N64"
        case .snes: "SNES"
        case .steamInput: "Steam Input"
        case .wii: "Wii"
        }
    }

    public static let wiredChoices: [Self] = [
        .automatic, .switchPro, .xinput, .slippi, .gameCube, .n64, .snes, .steamInput
    ]
    public static let wirelessChoices: [Self] = [
        .automatic, .switchPro, .steamInput, .wii
    ]
}

public struct HojaDefaultModeSettings: Equatable, Sendable {
    public let wired: HojaDefaultMode
    public let wireless: HojaDefaultMode

    public init(wired: HojaDefaultMode, wireless: HojaDefaultMode) throws {
        guard HojaDefaultMode.wiredChoices.contains(wired),
              HojaDefaultMode.wirelessChoices.contains(wireless) else {
            throw HojaProtocolError.invalidState
        }
        self.wired = wired
        self.wireless = wireless
    }
}

public struct HojaDefaultModeSnapshot: Sendable {
    private static let version: UInt8 = 0x14
    private static let wiredOffset = 1
    private static let wirelessOffset = 45
    private static let splitOffset = 46
    private static let splitVersion: UInt8 = 1

    private let source: HojaBoundConfigurationBackup
    public let settings: HojaDefaultModeSettings

    public init(archive: Data) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let gamepad = source.blocks[.gamepad], gamepad.count == 64,
              gamepad[Self.splitOffset] == Self.splitVersion,
              gamepad[0] == Self.version,
              let wired = HojaDefaultMode(rawValue: gamepad[Self.wiredOffset]),
              let wireless = HojaDefaultMode(rawValue: gamepad[Self.wirelessOffset]) else {
            throw HojaProtocolError.invalidState
        }
        self.source = source
        settings = try HojaDefaultModeSettings(wired: wired, wireless: wireless)
    }

    public func targetArchive(_ desired: HojaDefaultModeSettings) throws -> Data {
        // The public initializer is guarded, but repeat this check at the
        // archive boundary so no unsupported mode can be submitted.
        guard HojaDefaultMode.wiredChoices.contains(desired.wired),
              HojaDefaultMode.wirelessChoices.contains(desired.wireless),
              var gamepad = source.blocks[.gamepad] else {
            throw HojaProtocolError.invalidState
        }
        if desired.wired != settings.wired {
            gamepad[Self.wiredOffset] = desired.wired.rawValue
        }
        if desired.wireless != settings.wireless {
            gamepad[Self.wirelessOffset] = desired.wireless.rawValue
        }
        var blocks = source.blocks
        blocks[.gamepad] = gamepad
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
