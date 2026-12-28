import Foundation

// HHL rgbConfig_s v0x12: preserve the palette and reserved bytes.
// The optional GCU rule engine has its own separate configuration record.
public enum HojaBaseRGBMode: UInt8, CaseIterable, Identifiable, Sendable {
    case authentic = 0
    case staticColors = 1
    case rainbow = 2
    case react = 3
    case fairy = 4
    case idle = 6 // 5 is reserved and has no production animation handler

    public var id: UInt8 { rawValue }
    public var title: String {
        switch self {
        case .authentic: "Authentic"
        case .staticColors: "Static colors"
        case .rainbow: "Rainbow"
        case .react: "React"
        case .fairy: "Fairy"
        case .idle: "Idle"
        }
    }
}

public struct HojaBaseRGBSettings: Equatable, Sendable {
    public let mode: HojaBaseRGBMode
    public let speedMs: UInt16
    public let brightness: UInt16
    public let idleGlow: Bool

    public init(mode: HojaBaseRGBMode, speedMs: UInt16,
                brightness: UInt16, idleGlow: Bool) throws {
        guard (300...5000).contains(speedMs), brightness <= 4096 else {
            throw HojaProtocolError.invalidState
        }
        self.mode = mode
        self.speedMs = speedMs
        self.brightness = brightness
        self.idleGlow = idleGlow
    }
}

public struct HojaBaseRGBSnapshot: Sendable {
    private static let version: UInt8 = 0x12
    private static let modeOffset = 1
    private static let speedOffset = 2
    private static let brightnessOffset = 132
    private static let idleGlowOffset = 134

    private let source: HojaBoundConfigurationBackup
    public let settings: HojaBaseRGBSettings

    public init(archive: Data) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let rgb = source.blocks[.rgb], rgb.count == 256,
              rgb[0] == Self.version, rgb[Self.idleGlowOffset] <= 1,
              let mode = HojaBaseRGBMode(rawValue: rgb[Self.modeOffset]) else {
            throw HojaProtocolError.invalidState
        }
        let speed = UInt16(rgb[Self.speedOffset]) |
                    UInt16(rgb[Self.speedOffset + 1]) << 8
        let brightness = UInt16(rgb[Self.brightnessOffset]) |
                         UInt16(rgb[Self.brightnessOffset + 1]) << 8
        self.source = source
        settings = try HojaBaseRGBSettings(mode: mode, speedMs: speed,
                                           brightness: brightness,
                                           idleGlow: rgb[Self.idleGlowOffset] == 1)
    }

    public func targetArchive(_ desired: HojaBaseRGBSettings) throws -> Data {
        guard (300...5000).contains(desired.speedMs), desired.brightness <= 4096,
              var rgb = source.blocks[.rgb] else {
            throw HojaProtocolError.invalidState
        }
        if desired.mode != settings.mode {
            rgb[Self.modeOffset] = desired.mode.rawValue
        }
        if desired.speedMs != settings.speedMs {
            rgb[Self.speedOffset] = UInt8(truncatingIfNeeded: desired.speedMs)
            rgb[Self.speedOffset + 1] = UInt8(truncatingIfNeeded: desired.speedMs >> 8)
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
