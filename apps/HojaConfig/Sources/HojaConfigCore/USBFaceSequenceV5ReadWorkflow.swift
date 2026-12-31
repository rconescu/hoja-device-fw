import Foundation

/// A V5 record is exported only after two matching record snapshots and
/// unchanged device-bound manufacturer settings. No command here writes flash.
public enum HojaUSBFaceSequenceV5ReadWorkflow {
    public static func capture(from transport: HojaUSBReadTransport,
                               expectedSettings: Data) throws -> Data {
        let bound = try HojaBoundConfigurationBackup.decode(expectedSettings)
        let before = try HojaUSBReadWorkflow.capture(from: transport)
        guard before.privateBackup == expectedSettings,
              before.firmware == bound.firmware else {
            throw HojaProtocolError.invalidState
        }
        let first = try readRecord(from: transport)
        let second = try readRecord(from: transport)
        guard first == second else { throw HojaProtocolError.invalidState }
        let after = try HojaUSBReadWorkflow.capture(from: transport)
        guard after.privateBackup == expectedSettings,
              after.firmware == bound.firmware else {
            throw HojaProtocolError.invalidState
        }
        return try HojaFaceSequenceV5Backup(firmware: bound.firmware,
                                             deviceMAC: bound.deviceMAC,
                                             record: first).encode()
    }

    private static func readRecord(from transport: HojaUSBReadTransport) throws -> Data {
        var reader = HojaFaceSequenceV5SnapshotReader()
        let totalDeadline = Date().addingTimeInterval(25)
        while let request = reader.request, Date() < totalDeadline {
            try transport.sendReadRequest(request)
            let replyDeadline = Date().addingTimeInterval(1.5)
            var received = false
            while Date() < replyDeadline && Date() < totalDeadline {
                guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
                if packet.first == 254 || packet.first == 255 { continue }
                guard packet.first == 0xB5 else { continue }
                if let complete = try reader.accept(packet) { return complete }
                received = true
                break
            }
            guard received else { throw HojaProtocolError.invalidState }
        }
        throw HojaProtocolError.invalidState
    }
}
