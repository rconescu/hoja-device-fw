import Foundation

/// Volatile diagnostic-build trace. No peer address, key or configuration
/// bytes are present. A battery ship-mode shutdown clears the RP2040 RAM ring.
public struct HojaGripTrace: Equatable, Sendable {
    public struct Event: Equatable, Sendable {
        public let timeMicroseconds: UInt32
        public let kind: UInt8
        public let detail: UInt8
        public let aux: UInt16

        public var label: String {
            if kind == 10 {
                let stages = ["", "Mode ineligible", "Power snapshot unavailable",
                    "Classic bond absent", "Native bond mismatch", "PMIC source invalid",
                    "Host choice excludes wake", "Battery radio release lost power",
                    "Battery sample or reserve invalid", "Wake radio release lost power",
                    "Bridge or radio start failed", "HCI identity unconfirmed",
                    "Advertising parameters failed", "Advertising data failed",
                    "Advertising enable failed", "Advertising enabled"]
                return Int(detail) < stages.count ? stages[Int(detail)] : "Unknown wake stage"
            }
            return ["", "Boot", "HID control", "HID disconnect", "GAP disconnect",
                    "Connect failed", "Shutdown", "Reconnect grace began",
                    "Reconnect grace ended", "HID channel closed"][Int(kind)]
        }
    }

    public let nextSequence: UInt32
    public let events: [Event]

    public func redactedJSON() throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "schema": 1,
            "kind": "volatile-gcu-grip-trace",
            "next_sequence": nextSequence,
            "events": events.map { event in
                ["time_us": event.timeMicroseconds, "event": event.label,
                 "detail": event.detail, "aux": event.aux] as [String: Any]
            },
        ], options: [.prettyPrinted, .sortedKeys])
    }

    public static func request(page: UInt8) throws -> Data {
        guard page <= 2 else { throw HojaProtocolError.invalidLength }
        return Data([0xB8, page])
    }

    public static func decode(_ packets: [Data]) throws -> Self {
        guard packets.count == 3 else { throw HojaProtocolError.invalidLength }
        var sequence: UInt32?
        var events: [Event] = []
        for (page, packet) in packets.enumerated() {
            guard packet.count == 64, packet[0] == 0xB8, packet[1] == 1,
                  packet[2] == UInt8(page), packet[3] <= 7 else {
                throw HojaProtocolError.invalidLength
            }
            let count = Int(packet[3])
            guard packet[(8 + count * 8)..<64].allSatisfy({ $0 == 0 }) else {
                throw HojaProtocolError.invalidState
            }
            let next = readU32(packet, at: 4)
            if let sequence, sequence != next { throw HojaProtocolError.invalidState }
            sequence = next
            for index in 0..<count {
                let at = 8 + index * 8
                let kind = packet[at + 4]
                guard (1...10).contains(kind) else { throw HojaProtocolError.invalidState }
                events.append(Event(timeMicroseconds: readU32(packet, at: at),
                                    kind: kind, detail: packet[at + 5],
                                    aux: UInt16(packet[at + 6]) | UInt16(packet[at + 7]) << 8))
            }
        }
        guard let nextSequence = sequence,
              events.count == min(Int(nextSequence), 16) else {
            throw HojaProtocolError.invalidState
        }
        return Self(nextSequence: nextSequence, events: events)
    }

    private static func readU32(_ bytes: Data, at offset: Int) -> UInt32 {
        UInt32(bytes[offset]) | UInt32(bytes[offset + 1]) << 8 |
        UInt32(bytes[offset + 2]) << 16 | UInt32(bytes[offset + 3]) << 24
    }
}

public enum HojaGripTraceWorkflow {
    public static func capture(from transport: HojaUSBReadTransport) throws -> HojaGripTrace {
        for _ in 0..<3 {
            var pages: [Data] = []
            for page: UInt8 in 0...2 {
                try transport.sendReadRequest(HojaGripTrace.request(page: page))
                let deadline = Date().addingTimeInterval(2)
                var found: Data?
                while Date() < deadline {
                    guard let packet = try transport.receivePacket(timeoutMs: 100) else { continue }
                    if packet.count == 64, packet.prefix(3) == Data([0xB8, 1, page]) {
                        found = packet
                        break
                    }
                }
                guard let found else { throw HojaProtocolError.invalidState }
                pages.append(found)
            }
            if let trace = try? HojaGripTrace.decode(pages) { return trace }
        }
        throw HojaProtocolError.invalidState
    }
}
