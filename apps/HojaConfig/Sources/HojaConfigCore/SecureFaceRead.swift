import Foundation

// Collects one ordered pass of the four optional face-sequence profiles after
// the secure frame codec has authenticated each response.
public struct HojaSecureFaceRead: Equatable, Sendable {
    public enum Failure: Error, Equatable { case unexpectedReply }

    public private(set) var replies: [HojaFaceSequenceReply] = []

    public init() {}

    public var nextProfile: UInt8? {
        replies.count < HojaFaceSequence.profileCount ? UInt8(replies.count) : nil
    }

    public var complete: Bool { replies.count == HojaFaceSequence.profileCount }

    public mutating func accept(_ packet: Data) throws {
        guard let profile = nextProfile else { throw Failure.unexpectedReply }
        replies.append(try HojaFaceSequenceReply.decode(packet, profile: profile))
    }
}
