import Foundation

public struct HojaUSBProfileInfo: Equatable, Sendable {
    public let active: Int
    public let names: [String]
}

// The manufacturer PROFILE INFO operation is read-only. It returns four names
// when the firmware has initialized its profile records and zero otherwise.
public enum HojaUSBProfileInfoWorkflow {
    public static func capture(from transport: HojaUSBReadTransport) throws -> HojaUSBProfileInfo? {
        let first = try pass(from: transport)
        guard let first else { return nil }
        guard let second = try pass(from: transport), first == second else {
            throw HojaProtocolError.invalidState
        }
        return first
    }

    private static func pass(from transport: HojaUSBReadTransport) throws -> HojaUSBProfileInfo? {
        var names: [String] = []
        var active: Int?
        for index in 0..<4 {
            try transport.sendReadRequest(Data([0x07, 0, UInt8(index)]))
            let deadline = Date().addingTimeInterval(1.5)
            var matching: Data?
            while Date() < deadline {
                guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
                if packet.count >= 30 && packet[0] == 0x07 && packet[1] == 0 &&
                    packet[5] == index {
                    matching = packet
                    break
                }
            }
            guard let packet = matching else { throw HojaProtocolError.invalidState }
            if index == 0 && packet[3] == 0 { return nil }
            guard packet[2] == 1, packet[3] == 4, packet[4] < 4,
                  packet[30...].allSatisfy({ $0 == 0 }),
                  active == nil || active == Int(packet[4]) else {
                throw HojaProtocolError.invalidState
            }
            active = Int(packet[4])
            let bytes = Data(packet[6..<30].prefix { $0 != 0 })
            guard let name = String(data: bytes, encoding: .utf8) else {
                throw HojaProtocolError.invalidState
            }
            names.append(name)
        }
        guard let active else { throw HojaProtocolError.invalidState }
        return HojaUSBProfileInfo(active: active, names: names)
    }
}
