import Foundation

// HHL rgbConfig_s v0x12: preserve the mode, palette, speed and reserved bytes.
// The optional GCU rule engine has its own separate configuration record.
public struct HojaBaseRGBSettings: Equatable, Sendable {
    public let brightness: UInt16
    public let idleGlow: Bool

    public init(brightness: UInt16, idleGlow: Bool) throws {
        guard brightness <= 4096 else { throw HojaProtocolError.invalidState }
        self.brightness = brightness
        self.idleGlow = idleGlow
    }
}

public struct HojaBaseRGBSnapshot: Sendable {
    private static let version: UInt8 = 0x12
    private static let brightnessOffset = 132
    private static let idleGlowOffset = 134

    private let source: HojaBoundConfigurationBackup
    public let settings: HojaBaseRGBSettings

    public init(archive: Data) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let rgb = source.blocks[.rgb], rgb.count == 256,
              rgb[0] == Self.version, rgb[Self.idleGlowOffset] <= 1 else {
            throw HojaProtocolError.invalidState
        }
        let brightness = UInt16(rgb[Self.brightnessOffset]) |
                         UInt16(rgb[Self.brightnessOffset + 1]) << 8
        self.source = source
        settings = try HojaBaseRGBSettings(brightness: brightness,
                                           idleGlow: rgb[Self.idleGlowOffset] == 1)
    }

    public func targetArchive(_ desired: HojaBaseRGBSettings) throws -> Data {
        guard desired.brightness <= 4096, var rgb = source.blocks[.rgb] else {
            throw HojaProtocolError.invalidState
        }
        if desired.brightness != settings.brightness {
            rgb[Self.brightnessOffset] = UInt8(truncatingIfNeeded: desired.brightness)
            rgb[Self.brightnessOffset + 1] = UInt8(truncatingIfNeeded: desired.brightness >> 8)
        }
        if desired.idleGlow != settings.idleGlow {
            rgb[Self.idleGlowOffset] = desired.idleGlow ? 1 : 0
        }
        var blocks = source.blocks
        blocks[.rgb] = rgb
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
