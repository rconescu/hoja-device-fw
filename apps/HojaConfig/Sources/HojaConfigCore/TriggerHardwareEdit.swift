import Foundation

// The manufacturer reports fitted-trigger support in the GCU 1 static block.
// The L/R analog travel and click are separate from the digital ZL/ZR shoulders.
public struct HojaDeviceCapabilities: Equatable, Sendable {
    public let mechanicalTriggers: Bool
    public let joybus: Bool
    public let snes: Bool
    public let lightingIdle: Bool
    public let disconnectedShutdown: Bool
    public let autoUSBComputer: Bool
    public let autoHostOrder: Bool
    public let outputReactiveRGB: Bool
    public let faceMacrosOtherModes: Bool
    public let dpadMacrosOtherModes: Bool

    public init(device: Data) throws {
        guard device.count == HojaStaticBlock.device.byteCount,
              device.prefix(5) == Data("GCU 1".utf8) else {
            throw HojaProtocolError.invalidLength
        }
        let flags = device[708]
        snes = flags & 0x01 != 0
        joybus = flags & 0x02 != 0
        mechanicalTriggers = flags & 0x04 != 0
        let idleMarker = device.subdata(in: 709..<713)
        lightingIdle = idleMarker == Data("GID1".utf8) || idleMarker == Data("GID2".utf8)
        disconnectedShutdown = idleMarker == Data("GID2".utf8)
        autoUSBComputer = device.subdata(in: 713..<717) == Data("AUC1".utf8)
        autoHostOrder = device.subdata(in: 717..<721) == Data("AOR1".utf8)
        outputReactiveRGB = device.subdata(in: 721..<725) == Data("GOR1".utf8)
        let macroMarker = device.subdata(in: 725..<729)
        faceMacrosOtherModes = macroMarker == Data("GFM1".utf8) ||
                               macroMarker == Data("GFM2".utf8)
        dpadMacrosOtherModes = macroMarker == Data("GFM2".utf8)
    }
}

public enum HojaFittedTriggerChoice: UInt8, CaseIterable, Identifiable, Sendable {
    case automatic = 0
    case analog = 1
    case mechanical = 2

    public var id: UInt8 { rawValue }
    public var title: String {
        switch self {
        case .automatic: "Auto detect"
        case .analog: "Analog travel"
        case .mechanical: "Mechanical click"
        }
    }
}

public struct HojaFittedTriggerState: Equatable, Sendable {
    public let choice: HojaFittedTriggerChoice
    public let detectedMechanical: Bool
}

public struct HojaFittedTriggerSnapshot: Sendable {
    private static let versionOffset = 146
    private static let choiceOffsets = [147, 148]
    private let source: HojaBoundConfigurationBackup
    public let left: HojaFittedTriggerState
    public let right: HojaFittedTriggerState

    public init(archive: Data, capabilities: HojaDeviceCapabilities) throws {
        guard capabilities.mechanicalTriggers else { throw HojaProtocolError.invalidState }
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let hover = source.blocks[.hover],
              hover.count == HojaConfigBlock.hover.byteCount,
              hover[Self.versionOffset] == 1,
              let leftChoice = HojaFittedTriggerChoice(rawValue: hover[147] & 0x03),
              let rightChoice = HojaFittedTriggerChoice(rawValue: hover[148] & 0x03) else {
            throw HojaProtocolError.invalidState
        }
        self.source = source
        left = HojaFittedTriggerState(choice: leftChoice,
                                      detectedMechanical: hover[147] & 0x80 != 0)
        right = HojaFittedTriggerState(choice: rightChoice,
                                       detectedMechanical: hover[148] & 0x80 != 0)
    }

    public func targetArchive(left: HojaFittedTriggerChoice,
                              right: HojaFittedTriggerChoice) throws -> Data {
        guard var hover = source.blocks[.hover],
              hover[Self.versionOffset] == 1 else {
            throw HojaProtocolError.invalidState
        }
        for (offset, choice) in zip(Self.choiceOffsets, [left, right]) {
            // Preserve the firmware-owned detected bit and all reserved bits.
            hover[offset] = (hover[offset] & 0xFC) | choice.rawValue
        }
        var blocks = source.blocks
        blocks[.hover] = hover
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
