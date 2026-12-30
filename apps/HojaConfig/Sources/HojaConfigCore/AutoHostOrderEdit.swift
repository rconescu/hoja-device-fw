import Foundation

public enum HojaAutoHost: UInt8, CaseIterable, Identifiable, Sendable {
    case dongle = 0
    case switchConsole = 1
    case wii = 2
    case steam = 3

    public var id: UInt8 { rawValue }

    public var title: String {
        switch self {
        case .dongle: "Wireless adapter"
        case .switchConsole: "Saved Switch"
        case .wii: "Saved Wii"
        case .steam: "Saved computer"
        }
    }
}

public struct HojaAutoHostEntry: Equatable, Sendable {
    public let host: HojaAutoHost
    public let enabled: Bool

    public init(host: HojaAutoHost, enabled: Bool) {
        self.host = host
        self.enabled = enabled
    }
}

/// Auto-on-battery search order in gamepadConfig_s bytes 48–51.
/// This edits priority and skip flags, never host addresses or radio bonds.
public struct HojaAutoHostOrderSnapshot: Sendable {
    private let source: HojaBoundConfigurationBackup
    public let entries: [HojaAutoHostEntry]

    public init(archive: Data, capabilities: HojaDeviceCapabilities) throws {
        guard capabilities.autoHostOrder else { throw HojaProtocolError.invalidState }
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let gamepad = source.blocks[.gamepad], gamepad.count == 64,
              gamepad[0] == 0x14, gamepad[47] == 1 else {
            throw HojaProtocolError.invalidState
        }
        var entries: [HojaAutoHostEntry] = []
        for raw in gamepad[48..<52] {
            guard raw & 0x7C == 0,
                  let host = HojaAutoHost(rawValue: raw & 0x03),
                  !entries.contains(where: { $0.host == host }) else {
                throw HojaProtocolError.invalidState
            }
            entries.append(.init(host: host, enabled: raw & 0x80 == 0))
        }
        self.source = source
        self.entries = entries
    }

    public func targetArchive(entries: [HojaAutoHostEntry]) throws -> Data {
        guard entries.count == HojaAutoHost.allCases.count,
              Set(entries.map(\.host)) == Set(HojaAutoHost.allCases),
              entries.contains(where: \.enabled),
              var gamepad = source.blocks[.gamepad] else {
            throw HojaProtocolError.invalidState
        }
        for (index, entry) in entries.enumerated() {
            gamepad[48 + index] = entry.host.rawValue | (entry.enabled ? 0 : 0x80)
        }
        var blocks = source.blocks
        blocks[.gamepad] = gamepad
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                blocks: blocks).encode()
    }
}
