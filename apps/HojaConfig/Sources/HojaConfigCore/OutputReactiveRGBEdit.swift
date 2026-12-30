import Foundation

/// GOR1 uses nine bytes of the existing manufacturer RGB block's reserved
/// area. It never touches the six physical colors or the Power/status LED.
public struct HojaOutputReactiveRGBSnapshot: Sendable {
    private static let range = 135..<144
    private let source: HojaBoundConfigurationBackup
    public let enabled: Bool
    public let boostPercent: Int
    public let releaseMs: Int

    public init(archive: Data, capabilities: HojaDeviceCapabilities) throws {
        guard capabilities.outputReactiveRGB else { throw HojaProtocolError.invalidState }
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let rgb = source.blocks[.rgb], rgb.count == 256 else {
            throw HojaProtocolError.invalidState
        }
        let bytes = Data(rgb[Self.range])
        if bytes.allSatisfy({ $0 == 0 }) || bytes.allSatisfy({ $0 == 0xff }) {
            enabled = false
            boostPercent = 12
            releaseMs = 180
        } else {
            guard bytes.prefix(4) == Data("GOR1".utf8), bytes[4] <= 1,
                  (5...25).contains(bytes[5]) else {
                throw HojaProtocolError.invalidState
            }
            let duration = Int(bytes[6]) | Int(bytes[7]) << 8
            var check: UInt8 = 0xA5
            for value in bytes.prefix(8) { check ^= value }
            guard (50...500).contains(duration), bytes[8] == check else {
                throw HojaProtocolError.invalidState
            }
            enabled = bytes[4] == 1
            boostPercent = Int(bytes[5])
            releaseMs = duration
        }
        self.source = source
    }

    public func targetArchive(enabled: Bool, boostPercent: Int, releaseMs: Int) throws -> Data {
        guard (5...25).contains(boostPercent), (50...500).contains(releaseMs),
              var rgb = source.blocks[.rgb] else {
            throw HojaProtocolError.invalidState
        }
        var value = Data("GOR1".utf8) + Data([
            enabled ? 1 : 0, UInt8(boostPercent),
            UInt8(truncatingIfNeeded: releaseMs), UInt8(truncatingIfNeeded: releaseMs >> 8), 0
        ])
        value[8] = value.prefix(8).reduce(UInt8(0xA5), ^)
        rgb.replaceSubrange(Self.range, with: value)
        var blocks = source.blocks
        blocks[.rgb] = rgb
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                blocks: blocks).encode()
    }
}
