import Foundation

public enum HojaUSBHapticTestWorkflow {
    public static func run(using transport: HojaUSBHapticTestTransport) throws {
        try transport.sendHapticTestRequest(HojaHapticTest.request)
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            guard let packet = try transport.receivePacket(timeoutMs: 250) else { continue }
            if packet.first == 254 || packet.first == 255 { continue }
            guard packet.count >= 2, packet[0] == 4,
                  packet[1] == HojaConfigBlock.haptic.rawValue else { continue }
            let reply: Data
            if packet.count == 64 {
                guard packet.dropFirst(4).allSatisfy({ $0 == 0 }) else {
                    throw HojaProtocolError.invalidLength
                }
                reply = Data(packet.prefix(4))
            } else {
                reply = packet
            }
            try HojaHapticTest.accept(reply)
            return
        }
        throw HojaProtocolError.invalidState
    }
}
