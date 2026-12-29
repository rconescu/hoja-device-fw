import Foundation

public enum HojaStickAxis: Int, CaseIterable, Identifiable, Sendable {
    case leftX, leftY, rightX, rightY
    public var id: Int { rawValue }
    public var title: String {
        switch self {
        case .leftX: "Left stick X"
        case .leftY: "Left stick Y"
        case .rightX: "C-stick X"
        case .rightY: "C-stick Y"
        }
    }
}

public struct HojaAnalogHardwareCapabilities: Equatable, Sendable {
    public let invertAllowed: Bool
    private let flags: UInt8

    public init(staticBlock: Data) throws {
        guard staticBlock.count == HojaStaticBlock.analog.byteCount else {
            throw HojaProtocolError.invalidLength
        }
        flags = staticBlock[0]
        invertAllowed = flags & 0x40 != 0
    }

    public func supports(_ axis: HojaStickAxis) -> Bool {
        invertAllowed && flags & (1 << axis.rawValue) != 0
    }
}

public struct HojaAxisInversionSnapshot: Sendable {
    private let source: HojaBoundConfigurationBackup
    private let capabilities: HojaAnalogHardwareCapabilities
    public let inverted: [Bool]

    public init(archive: Data, capabilities: HojaAnalogHardwareCapabilities) throws {
        guard capabilities.invertAllowed else { throw HojaProtocolError.invalidState }
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let analog = source.blocks[.analog], analog.count == 1024,
              analog[0] == 0x13 else { throw HojaProtocolError.invalidState }
        self.source = source
        self.capabilities = capabilities
        inverted = HojaStickAxis.allCases.map { analog[2 + $0.rawValue * 2] & 1 != 0 }
    }

    public func targetArchive(inverted desired: [Bool]) throws -> Data {
        guard desired.count == HojaStickAxis.allCases.count,
              var analog = source.blocks[.analog], analog[0] == 0x13 else {
            throw HojaProtocolError.invalidState
        }
        for axis in HojaStickAxis.allCases {
            let index = axis.rawValue
            if desired[index] != inverted[index] {
                guard capabilities.supports(axis) else { throw HojaProtocolError.invalidState }
                let offset = 2 + index * 2
                analog[offset] = (analog[offset] & 0xFE) | (desired[index] ? 1 : 0)
            }
        }
        var blocks = source.blocks
        blocks[.analog] = analog
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
