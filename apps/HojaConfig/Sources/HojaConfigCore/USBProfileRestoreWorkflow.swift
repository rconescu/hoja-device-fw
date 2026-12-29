import Foundation

public protocol HojaUSBProfileRestoreTransport: HojaUSBReadTransport {
    func sendProfileRestoreRequest(_ request: Data) throws
}

public enum HojaUSBProfileRestoreError: Error, Equatable {
    case preflight
    case uncertain
}

// One inactive-slot restore on optional firmware. No automatic retry occurs
// after BEGIN, because a lost COMMIT acknowledgement may hide a durable save.
public enum HojaUSBProfileRestoreWorkflow {
    public static func perform(on transport: HojaUSBProfileRestoreTransport,
                               expectedSettings: Data,
                               exportedCurrentProfiles: Data,
                               targetArchive: Data,
                               profile: UInt8,
                               expectedInfo: HojaUSBProfileInfo) throws -> Data {
        guard profile < HojaProfiles.count,
              profile != expectedInfo.active, expectedInfo.names.count == 4 else {
            throw HojaUSBProfileRestoreError.preflight
        }
        let before: Data
        do {
            let settings = try HojaUSBReadWorkflow.capture(from: transport).privateBackup
            guard settings == expectedSettings else { throw HojaProtocolError.invalidState }
            before = try HojaUSBProfileSnapshotWorkflow.capture(
                from: transport, expectedSettings: settings)
            guard before == exportedCurrentProfiles,
                  try HojaUSBProfileInfoWorkflow.capture(from: transport) == expectedInfo else {
                throw HojaProtocolError.invalidState
            }
        } catch { throw HojaUSBProfileRestoreError.preflight }
        var transaction: HojaProfileRestoreTransaction
        do {
            let bound = try HojaBoundConfigurationBackup.decode(expectedSettings)
            transaction = try HojaProfileRestoreTransaction(
                targetArchive: targetArchive, currentArchive: before,
                exportedCurrentArchive: exportedCurrentProfiles,
                firmware: bound.firmware, activeProfile: UInt8(expectedInfo.active),
                profile: profile, token: UInt32.random(in: 1...UInt32.max))
        } catch { throw HojaUSBProfileRestoreError.preflight }

        let deadline = Date().addingTimeInterval(90)
        var requests = 0
        do {
            while let request = transaction.request,
                  requests < 400, Date() < deadline {
                requests += 1
                if request[0] == 0xB7 {
                    try transport.sendProfileRestoreRequest(request)
                } else {
                    try transport.sendReadRequest(request)
                }
                let reply = try receive(request, from: transport,
                                        deadline: min(deadline, Date().addingTimeInterval(
                                            request[0] == 0xB7 && request[2] == 2 ? 6 : 2)))
                _ = try transaction.accept(reply)
            }
            guard transaction.phase == .complete else {
                throw HojaProtocolError.invalidState
            }
            let after = try HojaUSBProfileSnapshotWorkflow.capture(
                from: transport, expectedSettings: expectedSettings)
            let current = try HojaPrivateProfilesBackup.decode(before)
            let target = try HojaPrivateProfilesBackup.decode(targetArchive)
            let verified = try HojaPrivateProfilesBackup.decode(after)
            guard verified.firmware == current.firmware,
                  verified.deviceMAC == current.deviceMAC,
                  try HojaUSBProfileInfoWorkflow.capture(from: transport) == expectedInfo,
                  verified.records.enumerated().allSatisfy({ index, record in
                      record == (index == Int(profile) ?
                                 target.records[index] : current.records[index])
                  }) else { throw HojaProtocolError.invalidState }
            return after
        } catch { throw HojaUSBProfileRestoreError.uncertain }
    }

    private static func receive(_ request: Data,
                                from transport: HojaUSBReadTransport,
                                deadline: Date) throws -> Data {
        while Date() < deadline {
            guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
            if packet.first == 254 || packet.first == 255 { continue }
            guard packet.first == request.first else { continue }
            if request[0] == 0xB6 {
                return try HojaUSBProfileSnapshotWorkflow.logicalPacket(packet, for: request)
            }
            guard request.count >= 8, packet.count >= 10,
                  packet[0] == 0xB7, packet[1] == 1,
                  packet[2] == request[2], packet[4] == request[3],
                  packet[6..<10] == request[4..<8] else {
                throw HojaProtocolError.invalidState
            }
            if packet.count == 64 {
                guard packet.dropFirst(10).allSatisfy({ $0 == 0 }) else {
                    throw HojaProtocolError.invalidLength
                }
                return Data(packet.prefix(10))
            }
            guard packet.count == 10 else { throw HojaProtocolError.invalidLength }
            return packet
        }
        throw HojaProtocolError.invalidState
    }
}
