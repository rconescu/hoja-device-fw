import Foundation

/// Opt-in GID1 extension in the existing eleven reserved gamepad bytes.
/// Controls only the RGB idle transition. Battery and standby thresholds stay
/// in the firmware safety paths and are never edited by this archive.
public struct HojaLightingIdleSnapshot: Sendable {
    private static let range = 53..<64
    private let source: HojaBoundConfigurationBackup
    public let minutes: Int

    public init(archive: Data) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let gamepad = source.blocks[.gamepad], gamepad.count == 64,
              gamepad[0] == 0x14 else { throw HojaProtocolError.invalidState }
        let bytes = Data(gamepad[Self.range])
        guard bytes.prefix(4) == Data("GID1".utf8),
              bytes[8..<11].allSatisfy({ $0 == 0 }) else {
            throw HojaProtocolError.invalidState
        }
        let seconds = UInt16(bytes[4]) | UInt16(bytes[5]) << 8
        let inverse = UInt16(bytes[6]) | UInt16(bytes[7]) << 8
        guard (60...600).contains(seconds), seconds % 60 == 0,
              inverse == (seconds ^ 0xFFFF) else {
            throw HojaProtocolError.invalidState
        }
        minutes = Int(seconds / 60)
        self.source = source
    }

    public func targetArchive(minutes: Int) throws -> Data {
        guard (1...10).contains(minutes),
              var gamepad = source.blocks[.gamepad] else {
            throw HojaProtocolError.invalidState
        }
        var value = Data(repeating: 0, count: 11)
        let seconds = UInt16(minutes * 60)
        let inverse = seconds ^ 0xFFFF
        value.replaceSubrange(0..<4, with: Data("GID1".utf8))
        value[4] = UInt8(truncatingIfNeeded: seconds)
        value[5] = UInt8(truncatingIfNeeded: seconds >> 8)
        value[6] = UInt8(truncatingIfNeeded: inverse)
        value[7] = UInt8(truncatingIfNeeded: inverse >> 8)
        gamepad.replaceSubrange(Self.range, with: value)
        var blocks = source.blocks
        blocks[.gamepad] = gamepad
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                blocks: blocks).encode()
    }
}
