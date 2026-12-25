import Foundation

// Existing HOJA WebUSB profile command. The four settings profiles are already
// maintained by the manufacturer firmware; this client reads their names and
// active index without introducing another profile store.
public enum HojaProfiles {
    public static let id: UInt8 = 0x07
    public static let count = 4

    public static func infoRequest(index: UInt8) throws -> Data {
        guard index < count else { throw HojaProtocolError.invalidLength }
        return Data([id, 0, index])
    }
}

public struct HojaProfileInfo: Equatable, Sendable {
    public let index: UInt8
    public let activeIndex: UInt8
    public let name: String

    public static func decode(_ packet: Data, requestedIndex: UInt8) throws -> Self {
        guard packet.count == 30, packet[0] == HojaProfiles.id,
              packet[1] == 0, packet[2] == 1,
              packet[3] == HojaProfiles.count, packet[4] < HojaProfiles.count,
              packet[5] == requestedIndex, requestedIndex < HojaProfiles.count else {
            throw HojaProtocolError.invalidLength
        }
        let nameBytes = packet[6..<30].prefix { $0 != 0 }
        let text = String(bytes: nameBytes, encoding: .utf8)
        let name: String
        if let text, !text.isEmpty,
           text.unicodeScalars.allSatisfy({ $0.value >= 32 && $0.value != 127 }) {
            name = text
        } else {
            name = "Profile \(requestedIndex + 1)"
        }
        return Self(index: requestedIndex, activeIndex: packet[4], name: name)
    }
}
