import Foundation

// Bounded reader used only after each secure WebUSB response has passed its
// nonce/sequence check. It accepts ordered rules and retains no partial set as
// a successful result.
public struct HojaSecureRGBRead: Equatable, Sendable {
    public enum Failure: Error, Equatable {
        case unexpectedReply
    }

    public private(set) var count: UInt8?
    public private(set) var rules: [HojaRGBRuleReply] = []
    public private(set) var threshold: UInt8?

    public init() {}

    public mutating func acceptHeader(_ packet: Data) throws {
        guard count == nil else { throw Failure.unexpectedReply }
        count = try HojaRGBRuleHeader.decode(packet).count
    }

    public var nextIndex: UInt8? {
        guard let count, rules.count < Int(count) else { return nil }
        return UInt8(rules.count)
    }

    public var rulesComplete: Bool { count.map { rules.count == Int($0) } ?? false }

    public var complete: Bool { rulesComplete && threshold != nil }

    public mutating func acceptRule(_ packet: Data) throws {
        guard let index = nextIndex else { throw Failure.unexpectedReply }
        rules.append(try HojaRGBRuleReply.decode(packet, index: index))
    }

    public mutating func acceptThreshold(_ packet: Data) throws {
        guard rulesComplete, threshold == nil else { throw Failure.unexpectedReply }
        threshold = try HojaRGBRules.thresholdReply(packet)
    }
}
