import Foundation

/// GCU V1 opt-in USB 0xB9 response: a requested post-brightness LED-driver
/// frame. It does not measure light emitted by the physical controller.
public struct HojaLEDFrame: Equatable, Sendable {
    public static let request = Data([0xB9, 1, 0])
    public static let payloadLength = 42
    public let sequence: UInt16
    public let physicalColors: [UInt32]

    public init?(_ packet: Data) {
        guard packet.count >= Self.payloadLength,
              packet.count <= 64,
              packet[0] == 0xB9, packet[1] == 1,
              packet[2] == 1, packet[3] == 12,
              packet.dropFirst(Self.payloadLength).allSatisfy({ $0 == 0 }) else { return nil }
        sequence = UInt16(packet[4]) | UInt16(packet[5]) << 8
        physicalColors = (0..<12).map { index in
            let offset = 6 + index * 3
            return UInt32(packet[offset]) << 16 |
                   UInt32(packet[offset + 1]) << 8 |
                   UInt32(packet[offset + 2])
        }
    }

    public func color(for group: GCULEDGroup) -> UInt32 {
        let indices = group.physicalIndices
        let red = indices.reduce(0) { $0 + Int((physicalColors[$1] >> 16) & 0xff) } / indices.count
        let green = indices.reduce(0) { $0 + Int((physicalColors[$1] >> 8) & 0xff) } / indices.count
        let blue = indices.reduce(0) { $0 + Int(physicalColors[$1] & 0xff) } / indices.count
        return UInt32(red << 16 | green << 8 | blue)
    }
}
