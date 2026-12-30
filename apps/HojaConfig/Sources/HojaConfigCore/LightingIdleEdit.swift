import Foundation

/// Versioned extension in the existing eleven reserved gamepad bytes.
/// GID1 controls RGB idle; GID2 can additionally request a disconnected,
/// battery-only ship timeout. Critical battery and powered standby stay fixed.
public struct HojaLightingIdleSnapshot: Sendable {
    private static let range = 53..<64
    private let source: HojaBoundConfigurationBackup
    public let minutes: Int
    public let disconnectedShutdownMinutes: Int?

    public init(archive: Data) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let gamepad = source.blocks[.gamepad], gamepad.count == 64,
              gamepad[0] == 0x14 else { throw HojaProtocolError.invalidState }
        let bytes = Data(gamepad[Self.range])
        let isV2 = bytes.prefix(4) == Data("GID2".utf8)
        guard isV2 || bytes.prefix(4) == Data("GID1".utf8),
              bytes[10] == 0,
              (isV2 || bytes[8] == 0 && bytes[9] == 0) else {
            throw HojaProtocolError.invalidState
        }
        let seconds = UInt16(bytes[4]) | UInt16(bytes[5]) << 8
        let inverse = UInt16(bytes[6]) | UInt16(bytes[7]) << 8
        guard (60...600).contains(seconds), seconds % 60 == 0,
              inverse == (seconds ^ 0xFFFF) else {
            throw HojaProtocolError.invalidState
        }
        minutes = Int(seconds / 60)
        if isV2 {
            guard bytes[9] == (bytes[8] ^ 0xFF),
                  [0, 5, 10, 20, 30].contains(Int(bytes[8])) else {
                throw HojaProtocolError.invalidState
            }
            disconnectedShutdownMinutes = Int(bytes[8])
        } else {
            disconnectedShutdownMinutes = nil
        }
        self.source = source
    }

    public func targetArchive(minutes: Int) throws -> Data {
        try targetArchive(minutes: minutes,
                          disconnectedShutdownMinutes: disconnectedShutdownMinutes)
    }

    public func targetArchive(minutes: Int, disconnectedShutdownMinutes: Int?) throws -> Data {
        guard (1...10).contains(minutes),
              disconnectedShutdownMinutes.map({ [0, 5, 10, 20, 30].contains($0) }) ?? true,
              var gamepad = source.blocks[.gamepad] else {
            throw HojaProtocolError.invalidState
        }
        var value = Data(repeating: 0, count: 11)
        let seconds = UInt16(minutes * 60)
        let inverse = seconds ^ 0xFFFF
        value.replaceSubrange(0..<4, with: Data(disconnectedShutdownMinutes == nil
            ? "GID1".utf8 : "GID2".utf8))
        value[4] = UInt8(truncatingIfNeeded: seconds)
        value[5] = UInt8(truncatingIfNeeded: seconds >> 8)
        value[6] = UInt8(truncatingIfNeeded: inverse)
        value[7] = UInt8(truncatingIfNeeded: inverse >> 8)
        if let disconnectedShutdownMinutes {
            value[8] = UInt8(disconnectedShutdownMinutes)
            value[9] = value[8] ^ 0xFF
        }
        gamepad.replaceSubrange(Self.range, with: value)
        var blocks = source.blocks
        blocks[.gamepad] = gamepad
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                blocks: blocks).encode()
    }
}
