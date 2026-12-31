import Foundation

public protocol HojaUSBFaceSequenceV5WriteTransport: HojaUSBReadTransport {
    func sendFaceSequenceV5Request(_ request: Data) throws
}

public enum HojaUSBFaceSequenceV5WriteError: Error, Equatable {
    case preflight
    case uncertain
}

/// Never retries a staged mutation after a lost reply. The caller provides
/// the last exported private archive and must explicitly approve the edit.
public enum HojaUSBFaceSequenceV5WriteWorkflow {
    public static func perform(on transport: HojaUSBFaceSequenceV5WriteTransport,
                               expectedFirmware: HojaFirmwarePair,
                               expectedSettings: Data,
                               exportedV5Archive: Data,
                               targetRecord: HojaV5MacroRecord) throws -> Data {
        let before: Data
        var transaction: HojaFaceSequenceV5Transaction
        do {
            before = try HojaUSBFaceSequenceV5ReadWorkflow.capture(
                from: transport, expectedSettings: expectedSettings)
            guard before == exportedV5Archive else { throw HojaProtocolError.invalidState }
            transaction = try HojaFaceSequenceV5Transaction(
                currentArchive: before, targetRecord: targetRecord,
                firmware: expectedFirmware, token: UInt32.random(in: 1...UInt32.max))
        } catch { throw HojaUSBFaceSequenceV5WriteError.preflight }

        return try execute(on: transport, expectedFirmware: expectedFirmware,
                           expectedSettings: expectedSettings,
                           expectedMAC: try HojaFaceSequenceV5Backup.decode(before).deviceMAC,
                           transaction: &transaction)
    }

    static func execute(on transport: HojaUSBFaceSequenceV5WriteTransport,
                        expectedFirmware: HojaFirmwarePair,
                        expectedSettings: Data, expectedMAC: Data,
                        transaction: inout HojaFaceSequenceV5Transaction) throws -> Data {
        do {
            // At the 1,020-byte maximum: BEGIN + 32 PARTs + COMMIT +
            // two (META + 32 CHUNKs) readbacks = 100 requests.
            let deadline = Date().addingTimeInterval(120)
            var requests = 0
            while let request = transaction.request,
                  requests < 104, Date() < deadline {
                requests += 1
                if request[2] >= 4 {
                    try transport.sendFaceSequenceV5Request(request)
                } else {
                    try transport.sendReadRequest(request)
                }
                let reply = try receive(for: request, from: transport,
                    deadline: min(deadline, Date().addingTimeInterval(
                        request[2] == 6 ? 8 : 2)))
                try transaction.accept(reply)
            }
            guard transaction.phase == .complete else {
                throw HojaProtocolError.invalidState
            }
            let after = try HojaUSBFaceSequenceV5ReadWorkflow.capture(
                from: transport, expectedSettings: expectedSettings)
            let verified = try HojaFaceSequenceV5Backup.decode(after)
            guard verified.firmware == expectedFirmware,
                  verified.deviceMAC == expectedMAC,
                  verified.record == transaction.target else {
                throw HojaProtocolError.invalidState
            }
            return after
        } catch { throw HojaUSBFaceSequenceV5WriteError.uncertain }
    }

    private static func receive(for request: Data,
                                from transport: HojaUSBReadTransport,
                                deadline: Date) throws -> Data {
        while Date() < deadline {
            guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
            if packet.first == 254 || packet.first == 255 { continue }
            guard packet.first == 0xB5 else { continue }
            guard packet.count >= 4, packet[1] == 5,
                  packet[2] == request[2] else {
                throw HojaProtocolError.invalidState
            }
            return packet
        }
        throw HojaProtocolError.invalidState
    }
}

/// Restores a previously exported whole record, including legacy sequences.
/// The normal editor cannot use this path because it has no imported archive.
public enum HojaUSBFaceSequenceV5RestoreWorkflow {
    public static func perform(on transport: HojaUSBFaceSequenceV5WriteTransport,
                               expectedFirmware: HojaFirmwarePair,
                               expectedSettings: Data,
                               exportedV5Archive: Data,
                               importedV5Archive: Data,
                               allowedModes: Set<HojaV5Mode>) throws -> Data {
        let current: HojaFaceSequenceV5Backup
        var transaction: HojaFaceSequenceV5Transaction
        do {
            let before = try HojaUSBFaceSequenceV5ReadWorkflow.capture(
                from: transport, expectedSettings: expectedSettings)
            guard before == exportedV5Archive else { throw HojaProtocolError.invalidState }
            _ = try HojaFaceSequenceV5Restore.target(
                importedArchive: importedV5Archive, currentArchive: before,
                allowedModes: allowedModes)
            current = try HojaFaceSequenceV5Backup.decode(before)
            transaction = try HojaFaceSequenceV5Transaction(
                currentArchive: before, restoreArchive: importedV5Archive,
                firmware: expectedFirmware, token: UInt32.random(in: 1...UInt32.max))
        } catch { throw HojaUSBFaceSequenceV5WriteError.preflight }
        return try HojaUSBFaceSequenceV5WriteWorkflow.execute(
            on: transport, expectedFirmware: expectedFirmware,
            expectedSettings: expectedSettings, expectedMAC: current.deviceMAC,
            transaction: &transaction)
    }
}
