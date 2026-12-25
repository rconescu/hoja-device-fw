import Foundation

public enum HojaRGBRules {
    public static let id: UInt8 = 0xB4
    public static let version: UInt8 = 1
    public static let maximum = 12
    public static func headerRequest() -> Data { Data([id, version, 0]) }
    public static func ruleRequest(_ index: UInt8) throws -> Data {
        guard index < maximum else { throw HojaProtocolError.invalidLength }
        return Data([id, version, 1, index])
    }
}

public struct HojaRGBRule: Equatable, Sendable {
    public let whenAll: UInt32
    public let whenNone: UInt32
    public let rgb: UInt32
    public let group: UInt8
    public let priority: UInt8
    public let profileMask: UInt8

    public init(whenAll: UInt32, whenNone: UInt32, rgb: UInt32,
                group: UInt8, priority: UInt8, profileMask: UInt8) {
        self.whenAll = whenAll
        self.whenNone = whenNone
        self.rgb = rgb
        self.group = group
        self.priority = priority
        self.profileMask = profileMask
    }

    public var isValid: Bool {
        let allowed: UInt32 = (1 << 11) - 1
        return (whenAll | whenNone) & ~allowed == 0 && whenAll & whenNone == 0 &&
            rgb <= 0xffffff && (group == 0xff || group < 32) &&
            profileMask != 0 && profileMask & 0xf0 == 0
    }
}

public struct HojaRGBRuleHeader: Equatable, Sendable {
    public let count: UInt8

    public static func decode(_ packet: Data) throws -> Self {
        guard packet.count == 5, packet[0] == HojaRGBRules.id,
              packet[1] == HojaRGBRules.version, packet[2] == 0,
              packet[3] == 0, packet[4] <= HojaRGBRules.maximum else {
            throw HojaProtocolError.invalidLength
        }
        return Self(count: packet[4])
    }
}

public struct HojaRGBRuleReply: Equatable, Sendable {
    public let index: UInt8
    public let rule: HojaRGBRule

    public static func decode(_ packet: Data, index: UInt8) throws -> Self {
        guard packet.count == 21, packet[0] == HojaRGBRules.id,
              packet[1] == HojaRGBRules.version, packet[2] == 1,
              packet[3] == 0, packet[4] == index else {
            throw HojaProtocolError.invalidLength
        }
        func word(_ at: Int) -> UInt32 {
            UInt32(packet[at]) | UInt32(packet[at + 1]) << 8 |
                UInt32(packet[at + 2]) << 16 | UInt32(packet[at + 3]) << 24
        }
        guard packet[20] == 0 else { throw HojaProtocolError.invalidLength }
        let rule = HojaRGBRule(whenAll: word(5), whenNone: word(9),
                               rgb: word(13), group: packet[17],
                               priority: packet[18], profileMask: packet[19])
        guard rule.isValid else { throw HojaProtocolError.invalidLength }
        return Self(index: index, rule: rule)
    }
}
