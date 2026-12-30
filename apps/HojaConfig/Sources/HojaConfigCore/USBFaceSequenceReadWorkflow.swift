import Foundation

/// Reads the opt-in B5 record without sending a settings command. A firmware
/// without B5 times out; it must never be mistaken for an empty sequence.
public enum HojaUSBFaceSequenceReadWorkflow {
    public static func capture(from transport: HojaUSBReadTransport,
                               expectedSettings: Data) throws -> Data {
        let before = try HojaUSBReadWorkflow.capture(from: transport)
        guard before.privateBackup == expectedSettings else {
            throw HojaProtocolError.invalidState
        }
        let deadline = Date().addingTimeInterval(25)
        // Probe the disabled profile without writing. V3 supports a single
        // face trigger; older firmware returns a five-byte INVALID response.
        var version: UInt8 = 1
        for probeVersion: UInt8 in [3, 2] {
            try transport.sendReadRequest(HojaFaceSequence.read(profile: 0,
                                                                 version: probeVersion))
            let probeDeadline = Date().addingTimeInterval(1.5)
            var probed = false
            while Date() < probeDeadline && Date() < deadline {
                guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
                if packet.first == 254 || packet.first == 255 { continue }
                guard packet.first == HojaFaceSequence.id else { continue }
                guard packet.count >= 5, packet[1] == probeVersion, packet[2] == 0,
                      packet[4] == 0 else { throw HojaProtocolError.invalidState }
                if packet[3] == 0 {
                    let logical = packet.count == 64 ? Data(packet.prefix(41)) : packet
                    guard packet.count == 41 ||
                          (packet.count == 64 && packet.dropFirst(41).allSatisfy({ $0 == 0 })) else {
                        throw HojaProtocolError.invalidLength
                    }
                    _ = try HojaFaceSequenceReply.decode(logical, profile: 0)
                    version = probeVersion
                } else {
                    guard packet[3] == 1,
                          packet.count == 5 ||
                          (packet.count == 64 && packet.dropFirst(5).allSatisfy({ $0 == 0 })) else {
                        throw HojaProtocolError.invalidState
                    }
                }
                probed = true
                break
            }
            guard probed else { throw HojaProtocolError.invalidState }
            if version == probeVersion { break }
        }
        func pass() throws -> [HojaFaceSequenceReply] {
            var reader = HojaSecureFaceRead()
            while let profile = reader.nextProfile, Date() < deadline {
                try transport.sendReadRequest(HojaFaceSequence.read(profile: profile,
                                                                     version: version))
                let replyDeadline = Date().addingTimeInterval(1.5)
                var found = false
                while Date() < replyDeadline && Date() < deadline {
                    guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
                    if packet.first == 254 || packet.first == 255 { continue }
                    guard packet.first == HojaFaceSequence.id else { continue }
                    guard packet.count >= 5, packet[1] == version,
                          packet[2] == 0, packet[4] == profile else {
                        throw HojaProtocolError.invalidState
                    }
                    let logical: Data
                    if packet.count == 64 {
                        guard packet.dropFirst(41).allSatisfy({ $0 == 0 }) else {
                            throw HojaProtocolError.invalidLength
                        }
                        logical = Data(packet.prefix(41))
                    } else {
                        guard packet.count == 41 else { throw HojaProtocolError.invalidLength }
                        logical = packet
                    }
                    try reader.accept(logical)
                    found = true
                    break
                }
                guard found else { throw HojaProtocolError.invalidState }
            }
            guard reader.complete else { throw HojaProtocolError.invalidState }
            return reader.replies
        }
        let first = try pass()
        guard try pass() == first else { throw HojaProtocolError.invalidState }
        let after = try HojaUSBReadWorkflow.capture(from: transport)
        guard after.privateBackup == before.privateBackup else {
            throw HojaProtocolError.invalidState
        }
        return try HojaFaceSequenceBackup.encode(rp2040: before.firmware.rp2040,
                                                 esp32: before.firmware.esp32,
                                                 replies: first)
    }
}
