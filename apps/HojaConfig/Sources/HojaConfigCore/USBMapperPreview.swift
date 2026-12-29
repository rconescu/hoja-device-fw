import Foundation

/// The preview command changes only the volatile WebUSB report profile. The
/// opt-in END command is required before selecting a preview, so an older
/// controller never enters a mode that the Mac app cannot explicitly leave.
public protocol HojaUSBMapperPreviewTransport: HojaUSBReadTransport {
    func sendMapperPreviewRequest(_ request: Data) throws
}

public enum HojaUSBMapperPreviewError: Error, Equatable {
    case unsupported
    case startUnconfirmed
}

public enum HojaUSBMapperPreview {
    public static func begin(_ mode: HojaRemapMode,
                             using transport: HojaUSBMapperPreviewTransport) throws {
        do { try command(20, using: transport) }
        catch { throw HojaUSBMapperPreviewError.unsupported }
        // The confirmed END above is both a capability probe and cleanup of
        // any stale preview left by an interrupted earlier app session.
        let selected: UInt8
        switch mode {
        case .switchPro: selected = 8
        case .xinput: selected = 9
        case .snes: selected = 10
        case .n64: selected = 11
        case .gamecube: selected = 12
        case .steam: selected = 13
        case .wiiUpright: selected = 17
        case .wiiClassic: selected = 18
        case .wiiSideways: selected = 19
        }
        do { try command(selected, using: transport) }
        catch { throw HojaUSBMapperPreviewError.startUnconfirmed }
    }

    public static func end(using transport: HojaUSBMapperPreviewTransport) throws {
        try command(20, using: transport)
    }

    private static func command(_ action: UInt8,
                                using transport: HojaUSBMapperPreviewTransport) throws {
        try transport.sendMapperPreviewRequest(Data([4, 8, action, 0xff]))
        let reply = try HojaUSBCommandReply.read(
            from: transport, command: 4, block: 8,
            action: action, timeoutSeconds: 2)
        guard reply[3] == 1 else { throw HojaProtocolError.invalidState }
    }
}

public extension HojaRemapMode {
    /// Preview reports use output indices, unlike ordinary physical USB
    /// reports. Never reuse physical input names for these bits.
    func previewOutputNames(in report: HojaLiveInputReport?) -> [String] {
        guard let report, report.mode == .raw else { return [] }
        let names = Dictionary(uniqueKeysWithValues: outputChoices.map { ($0.code, $0.title) })
        return report.activeCodes.map { names[$0] ?? "Output \($0)" }
    }
}
