import Foundation

// Reads the opt-in B6 record snapshots through the same hard read-only USB
// transport as the manufacturer settings. A firmware without B6 times out.
public enum HojaUSBProfileSnapshotWorkflow {
    public static func capture(from transport: HojaUSBReadTransport,
                               expectedSettings: Data) throws -> Data {
        let before = try HojaUSBReadWorkflow.capture(from: transport).privateBackup
        guard before == expectedSettings else { throw HojaProtocolError.invalidState }
        let bound = try HojaBoundConfigurationBackup.decode(before)
        var transaction = try HojaProfileSnapshotTransaction(boundSettings: bound)
        var archive: Data?
        var requests = 0
        let overallDeadline = Date().addingTimeInterval(90)
        while let request = transaction.request,
              requests < 1200, Date() < overallDeadline {
            requests += 1
            try transport.sendReadRequest(request)
            let deadline = Date().addingTimeInterval(1.5)
            var matching: Data?
            while Date() < deadline && Date() < overallDeadline {
                guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
                if packet.first == 254 || packet.first == 255 { continue }
                guard packet.first == 0xB6 else { continue }
                guard packet.count >= 5, packet[1] == 1,
                      packet[2] == request[2], packet[3] == request[3] else {
                    throw HojaProtocolError.invalidState
                }
                let logicalCount: Int
                if request[3] == 0xFF {
                    logicalCount = 11
                } else {
                    guard packet.count >= 10 else { throw HojaProtocolError.invalidLength }
                    logicalCount = 10 + Int(packet[5])
                }
                guard packet.count >= logicalCount else { throw HojaProtocolError.invalidLength }
                if packet.count == 64 {
                    guard packet.dropFirst(logicalCount).allSatisfy({ $0 == 0 }) else {
                        throw HojaProtocolError.invalidLength
                    }
                    matching = Data(packet.prefix(logicalCount))
                } else {
                    guard packet.count == logicalCount else { throw HojaProtocolError.invalidLength }
                    matching = packet
                }
                break
            }
            guard let matching else { throw HojaProtocolError.invalidState }
            if let result = try transaction.accept(matching) { archive = result }
        }
        guard let archive, transaction.request == nil,
              try HojaUSBReadWorkflow.capture(from: transport).privateBackup == before else {
            throw HojaProtocolError.invalidState
        }
        return archive
    }
}
