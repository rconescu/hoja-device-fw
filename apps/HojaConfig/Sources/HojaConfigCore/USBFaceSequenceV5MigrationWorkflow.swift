import Foundation

/// One guarded conversion of an existing V1-V4 record (or empty record slot)
/// to V5. The source's per-profile values are preserved exactly. This is not
/// exposed in the app until its owner-facing backup and recovery flow is ready.
public enum HojaUSBFaceSequenceV5MigrationWorkflow {
    public static func perform(on transport: HojaUSBFaceSequenceV5WriteTransport,
                               expectedFirmware: HojaFirmwarePair,
                               expectedSettings: Data,
                               exportedLegacyArchive: Data,
                               targetRecord: HojaV5MacroRecord) throws -> Data {
        var transaction: HojaFaceSequenceV5Transaction
        let bound: HojaBoundConfigurationBackup
        do {
            bound = try HojaBoundConfigurationBackup.decode(expectedSettings)
            guard bound.firmware == expectedFirmware else {
                throw HojaProtocolError.invalidState
            }
            let first = try readLegacyMetadata(from: transport)
            let actual = try HojaUSBFaceSequenceReadWorkflow.capture(
                from: transport, expectedSettings: expectedSettings)
            let second = try readLegacyMetadata(from: transport)
            let after = try HojaUSBReadWorkflow.capture(from: transport)
            guard first == second, actual == exportedLegacyArchive,
                  after.privateBackup == expectedSettings,
                  after.firmware == expectedFirmware else {
                throw HojaProtocolError.invalidState
            }
            transaction = try HojaFaceSequenceV5Transaction(
                legacyArchive: actual, legacyState: first,
                targetRecord: targetRecord, firmware: expectedFirmware,
                token: UInt32.random(in: 1...UInt32.max))
        } catch { throw HojaUSBFaceSequenceV5WriteError.preflight }
        return try HojaUSBFaceSequenceV5WriteWorkflow.execute(
            on: transport, expectedFirmware: expectedFirmware,
            expectedSettings: expectedSettings, expectedMAC: bound.deviceMAC,
            transaction: &transaction)
    }

    private static func readLegacyMetadata(from transport: HojaUSBReadTransport) throws
        -> HojaFaceSequenceV5LegacyState {
        try transport.sendReadRequest(Data([0xB5, 5, 2]))
        let deadline = Date().addingTimeInterval(1.5)
        while Date() < deadline {
            guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
            if packet.first == 254 || packet.first == 255 { continue }
            guard packet.first == 0xB5 else { continue }
            return try HojaFaceSequenceV5LegacyState(packet: packet)
        }
        throw HojaProtocolError.invalidState
    }
}
