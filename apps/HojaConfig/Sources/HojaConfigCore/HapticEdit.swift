import Foundation

public enum HojaHapticTest {
    // Existing manufacturer HAPTIC_CMD_TEST_STRENGTH, approximately one second.
    public static let request = Data([0x04, HojaConfigBlock.haptic.rawValue, 1, 0xff])

    public static func accept(_ reply: Data) throws {
        guard reply == Data([0x04, HojaConfigBlock.haptic.rawValue, 1, 1]) else {
            throw HojaProtocolError.invalidState
        }
    }
}

// HHL hapticConfig_s v0x11: version, strength, trigger rumble, reserved[5].
// Preserve unknown/reserved bytes and all other blocks verbatim.
public struct HojaHapticSettings: Equatable, Sendable {
    public let strength: UInt8
    public let triggerRumble: Bool

    public init(strength: UInt8, triggerRumble: Bool) {
        self.strength = strength
        self.triggerRumble = triggerRumble
    }
}

public struct HojaHapticSnapshot: Sendable {
    private let source: HojaBoundConfigurationBackup
    public let settings: HojaHapticSettings

    public init(archive: Data) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let haptic = source.blocks[.haptic], haptic.count == 8,
              haptic[0] == 0x11, haptic[2] <= 1 else {
            throw HojaProtocolError.invalidState
        }
        self.source = source
        settings = HojaHapticSettings(strength: haptic[1],
                                     triggerRumble: haptic[2] == 1)
    }

    public func targetArchive(_ desired: HojaHapticSettings) throws -> Data {
        guard var haptic = source.blocks[.haptic] else {
            throw HojaProtocolError.invalidState
        }
        if desired.strength != settings.strength { haptic[1] = desired.strength }
        if desired.triggerRumble != settings.triggerRumble {
            haptic[2] = desired.triggerRumble ? 1 : 0
        }
        var blocks = source.blocks
        blocks[.haptic] = haptic
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
