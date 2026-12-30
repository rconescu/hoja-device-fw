import Foundation

public enum HojaUSBStartupProfilesError: Error, Equatable {
    case preflight
    case uncertain
}

/// Optional BA/2 extension. Older installed firmware can time out on BA/2 and
/// BA/1; absence is reported without enabling any write control.
public enum HojaUSBStartupProfilesWorkflow {
    private static func response(from transport: HojaUSBReadTransport,
                                 version: UInt8, operation: UInt8,
                                 timeout: TimeInterval) throws -> HojaStartupProfiles? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
            if packet.first == 254 || packet.first == 255 { continue }
            guard packet.first == HojaStartupProfiles.id else { continue }
            let logical: Data
            if packet.count == 64 {
                guard packet.dropFirst(7).allSatisfy({ $0 == 0 }) else {
                    throw HojaProtocolError.invalidLength
                }
                logical = Data(packet.prefix(7))
            } else {
                guard packet.count == 7 else { throw HojaProtocolError.invalidLength }
                logical = packet
            }
            let result = try HojaStartupProfiles.decode(logical, operation: operation)
            guard result.wireVersion == version else { continue }
            return result
        }
        return nil
    }

    private static func read(from transport: HojaUSBReadTransport,
                             version: UInt8, timeout: TimeInterval) throws -> HojaStartupProfiles? {
        try transport.sendReadRequest(Data([HojaStartupProfiles.id, version, 0]))
        return try response(from: transport, version: version,
                            operation: 0, timeout: timeout)
    }

    public static func capture(from transport: HojaUSBReadTransport,
                               timeout: TimeInterval = 1.5) throws -> HojaStartupProfiles? {
        for version: UInt8 in [2, 1] {
            guard let first = try read(from: transport, version: version, timeout: timeout) else {
                continue
            }
            guard let second = try read(from: transport, version: version, timeout: timeout),
                  second == first else { throw HojaProtocolError.invalidState }
            return first
        }
        return nil
    }

    /// A settings export and shortcut export must both match fresh reads. One
    /// compare-and-set request is sent. A lost acknowledgement is never retried.
    public static func perform(on transport: HojaUSBStartupProfilesTransport,
                               expectedFirmware: HojaFirmwarePair,
                               exportedSettings: Data,
                               exportedShortcut: Data,
                               desired: HojaStartupProfiles) throws -> HojaStartupProfiles {
        var edit: HojaStartupProfilesEdit
        do {
            let fresh = try HojaUSBReadWorkflow.capture(from: transport)
            guard fresh.firmware == expectedFirmware,
                  fresh.privateBackup == exportedSettings,
                  let current = try capture(from: transport),
                  current.wireVersion == desired.wireVersion else {
                throw HojaProtocolError.invalidState
            }
            let bound = try HojaBoundConfigurationBackup.decode(exportedSettings)
            guard try HojaStartupProfilesBackup.decode(exportedShortcut, bound: bound,
                                                       active: current.active,
                                                       wireVersion: current.wireVersion) == current else {
                throw HojaProtocolError.invalidState
            }
            edit = try HojaStartupProfilesEdit(current: current, desired: desired)
        } catch { throw HojaUSBStartupProfilesError.preflight }

        do {
            try transport.sendStartupProfilesEditRequest(edit.request)
            guard let ack = try response(from: transport,
                                         version: desired.wireVersion,
                                         operation: 1, timeout: 3),
                  let firstReadRequest = try edit.accept(Data([
                      HojaStartupProfiles.id, ack.wireVersion, 1, 0,
                      ack.enabled, ack.targets, ack.active
                  ])) else { throw HojaProtocolError.invalidState }
            for request in [firstReadRequest, firstReadRequest] {
                try transport.sendReadRequest(request)
                guard let readback = try response(from: transport,
                                                  version: desired.wireVersion,
                                                  operation: 0, timeout: 3) else {
                    throw HojaProtocolError.invalidState
                }
                _ = try edit.accept(Data([
                    HojaStartupProfiles.id, readback.wireVersion, 0, 0,
                    readback.enabled, readback.targets, readback.active
                ]))
            }
            guard let verified = edit.verified,
                  let after = try capture(from: transport), after == verified,
                  let settingsAfter = try? HojaUSBReadWorkflow.capture(from: transport),
                  settingsAfter.firmware == expectedFirmware,
                  settingsAfter.privateBackup == exportedSettings else {
                throw HojaProtocolError.invalidState
            }
            return verified
        } catch { throw HojaUSBStartupProfilesError.uncertain }
    }
}
