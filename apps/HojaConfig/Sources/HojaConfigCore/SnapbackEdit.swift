import Foundation

public enum HojaSnapbackMode: UInt8, CaseIterable, Identifiable, Sendable {
    case lowPass = 0
    case automatic = 1
    case off = 2

    public var id: UInt8 { rawValue }
    public var title: String {
        switch self {
        case .lowPass: "Low-pass"
        case .automatic: "Auto rebound"
        case .off: "Off"
        }
    }
}

public struct HojaSnapbackSettings: Equatable, Sendable {
    public let left: HojaSnapbackMode
    public let right: HojaSnapbackMode
    public let leftCutoffTenthsHz: Int
    public let rightCutoffTenthsHz: Int

    public init(left: HojaSnapbackMode, right: HojaSnapbackMode,
                leftCutoffTenthsHz: Int, rightCutoffTenthsHz: Int) throws {
        guard (300...1500).contains(leftCutoffTenthsHz),
              (300...1500).contains(rightCutoffTenthsHz) else {
            throw HojaProtocolError.invalidState
        }
        self.left = left
        self.right = right
        self.leftCutoffTenthsHz = leftCutoffTenthsHz
        self.rightCutoffTenthsHz = rightCutoffTenthsHz
    }
}

public struct HojaSnapbackSnapshot: Sendable {
    private let source: HojaBoundConfigurationBackup
    private let rawTypes: [UInt8]
    public let settings: HojaSnapbackSettings

    public init(archive: Data) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let analog = source.blocks[.analog], analog.count == 1024,
              analog[0] == 0x13,
              analog[686] <= 3, analog[687] <= 3,
              let leftMode = HojaSnapbackMode(rawValue: analog[686] == 3 ? 1 : analog[686]),
              let rightMode = HojaSnapbackMode(rawValue: analog[687] == 3 ? 1 : analog[687]) else {
            throw HojaProtocolError.invalidState
        }
        func cutoff(_ offset: Int) -> Int {
            let raw = Int(analog[offset]) | Int(analog[offset + 1]) << 8
            return min(1500, max(300, raw))
        }
        // Firmware clamps out-of-range legacy values. Preserve the raw value
        // unless the owner changes this side's displayed cutoff.
        settings = try HojaSnapbackSettings(
            left: leftMode, right: rightMode,
            leftCutoffTenthsHz: cutoff(692), rightCutoffTenthsHz: cutoff(694))
        rawTypes = [analog[686], analog[687]]
        self.source = source
    }

    public func targetArchive(_ desired: HojaSnapbackSettings) throws -> Data {
        guard var analog = source.blocks[.analog], analog[0] == 0x13 else {
            throw HojaProtocolError.invalidState
        }
        let oldModes = [settings.left, settings.right]
        let newModes = [desired.left, desired.right]
        let oldCutoffs = [settings.leftCutoffTenthsHz, settings.rightCutoffTenthsHz]
        let newCutoffs = [desired.leftCutoffTenthsHz, desired.rightCutoffTenthsHz]
        for index in 0..<2 {
            if newModes[index] != oldModes[index] {
                analog[686 + index] = newModes[index].rawValue
            } else {
                analog[686 + index] = rawTypes[index]
            }
            if newCutoffs[index] != oldCutoffs[index] {
                let value = UInt16(newCutoffs[index])
                let offset = 692 + 2 * index
                analog[offset] = UInt8(truncatingIfNeeded: value)
                analog[offset + 1] = UInt8(truncatingIfNeeded: value >> 8)
            }
        }
        var blocks = source.blocks
        blocks[.analog] = analog
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
