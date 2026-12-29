import Foundation

public protocol HojaUSBFaceSequenceWriteTransport: HojaUSBReadTransport {
    func sendFaceSequenceRequest(_ request: Data) throws
}

public enum HojaUSBFaceSequenceWriteError: Error, Equatable {
    case preflight
    case uncertain
}

/// One guarded B5 write. An uncertain send or acknowledgement is never retried
/// automatically. A fresh USB/settings/sequence read is required afterward.
public enum HojaUSBFaceSequenceWriteWorkflow {
    public static func perform(on transport: HojaUSBFaceSequenceWriteTransport,
                               expectedFirmware: HojaFirmwarePair,
                               expectedSettings: Data,
                               exportedFaceArchive: Data,
                               profile: UInt8,
                               value: HojaFaceSequenceValue) throws -> Data {
        let current: Data
        var edit: HojaFaceSequenceEdit
        do {
            current = try HojaUSBFaceSequenceReadWorkflow.capture(
                from: transport, expectedSettings: expectedSettings)
            guard current == exportedFaceArchive else { throw HojaProtocolError.invalidState }
            let saved = try HojaFaceSequenceBackup.decode(current)
            guard saved.rp2040 == expectedFirmware.rp2040,
                  saved.esp32 == expectedFirmware.esp32 else {
                throw HojaProtocolError.invalidState
            }
            edit = try HojaFaceSequenceEdit(
                profile: profile, value: value, current: saved.replies,
                backup: current, rp2040: saved.rp2040, esp32: saved.esp32)
        } catch { throw HojaUSBFaceSequenceWriteError.preflight }

        do {
            try transport.sendFaceSequenceRequest(edit.writeRequest())
            let deadline = Date().addingTimeInterval(3)
            var acknowledgement: Data?
            while Date() < deadline {
                guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
                if packet.first == 254 || packet.first == 255 { continue }
                guard packet.first == HojaFaceSequence.id else { continue }
                if packet.count == 64 {
                    guard packet.dropFirst(5).allSatisfy({ $0 == 0 }) else {
                        throw HojaProtocolError.invalidLength
                    }
                    acknowledgement = Data(packet.prefix(5))
                } else {
                    guard packet.count == 5 else { throw HojaProtocolError.invalidLength }
                    acknowledgement = packet
                }
                break
            }
            guard let acknowledgement else { throw HojaProtocolError.invalidState }
            _ = try edit.acceptAck(acknowledgement)
            let after = try HojaUSBFaceSequenceReadWorkflow.capture(
                from: transport, expectedSettings: expectedSettings)
            let old = try HojaFaceSequenceBackup.decode(current)
            let new = try HojaFaceSequenceBackup.decode(after)
            guard new.rp2040 == old.rp2040, new.esp32 == old.esp32,
                  new.replies[Int(profile)].value == value,
                  zip(old.replies, new.replies).allSatisfy({ before, later in
                      before.profile == later.profile &&
                      (before.profile == profile || before.value == later.value)
                  }) else { throw HojaProtocolError.invalidState }
            return after
        } catch { throw HojaUSBFaceSequenceWriteError.uncertain }
    }
}
