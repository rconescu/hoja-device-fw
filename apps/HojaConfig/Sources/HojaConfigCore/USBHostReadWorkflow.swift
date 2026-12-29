import Foundation

// The same two-pass host reader used by the authenticated configuration
// service, carried over the USB read-only gate. Address bytes stay in memory
// for validation; callers must not include them in public diagnostic exports.
public enum HojaUSBHostReadWorkflow {
    public static func capture(from transport: HojaUSBReadTransport) throws -> [HojaConsoleHostInfo] {
        var reader = HojaSecureHostRead()
        let deadline = Date().addingTimeInterval(10)
        var requests = 0
        while let index = reader.nextIndex, requests < 10, Date() < deadline {
            requests += 1
            try transport.sendReadRequest(HojaConsoleHosts.request(index: index))
            let replyDeadline = Date().addingTimeInterval(1.5)
            var found = false
            while Date() < replyDeadline && Date() < deadline {
                guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
                if packet.first == 254 || packet.first == 255 { continue }
                guard packet.first == HojaConsoleHosts.id else { continue }
                guard packet.count >= 17, packet[1] == 1, packet[5] == index else {
                    throw HojaProtocolError.invalidState
                }
                let logical: Data
                if packet.count == 64 {
                    guard packet.dropFirst(17).allSatisfy({ $0 == 0 }) else {
                        throw HojaProtocolError.invalidLength
                    }
                    logical = Data(packet.prefix(17))
                } else {
                    guard packet.count == 17 else { throw HojaProtocolError.invalidLength }
                    logical = packet
                }
                try reader.accept(logical)
                found = true
                break
            }
            guard found else { throw HojaProtocolError.invalidState }
        }
        guard let hosts = reader.verified else { throw HojaProtocolError.invalidState }
        return hosts
    }
}
