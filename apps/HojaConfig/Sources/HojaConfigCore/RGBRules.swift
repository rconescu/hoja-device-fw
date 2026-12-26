import CryptoKit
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
    public static func put(index: UInt8, rule: HojaRGBRule) throws -> Data {
        guard index < maximum else { throw HojaProtocolError.invalidLength }
        return Data([id, version, 2, index]) + (try rule.wireData())
    }
    public static func delete(index: UInt8) throws -> Data {
        guard index < maximum else { throw HojaProtocolError.invalidLength }
        return Data([id, version, 3, index])
    }
    public static func clear() -> Data { Data([id, version, 4]) }
    public static func thresholdRequest() -> Data { Data([id, version, 5]) }
    public static func setThreshold(_ percent: UInt8) throws -> Data {
        guard (5...50).contains(percent) else { throw HojaProtocolError.invalidLength }
        return Data([id, version, 6, percent])
    }
    public static func thresholdReply(_ packet: Data) throws -> UInt8 {
        guard packet.count == 5, packet.prefix(4) == Data([id, version, 5, 0]),
              (5...50).contains(packet[4]) else { throw HojaProtocolError.invalidLength }
        return packet[4]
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

    public func wireData() throws -> Data {
        guard isValid else { throw HojaProtocolError.invalidLength }
        var bytes = Data()
        for field in [whenAll, whenNone, rgb] {
            for shift in stride(from: 0, through: 24, by: 8) {
                bytes.append(UInt8(truncatingIfNeeded: field >> shift))
            }
        }
        bytes.append(contentsOf: [group, priority, profileMask, 0])
        return bytes
    }

    public static func fromWire(_ bytes: Data) throws -> Self {
        guard bytes.count == 16, bytes[15] == 0 else { throw HojaProtocolError.invalidLength }
        func word(_ at: Int) -> UInt32 {
            UInt32(bytes[at]) | UInt32(bytes[at + 1]) << 8 |
                UInt32(bytes[at + 2]) << 16 | UInt32(bytes[at + 3]) << 24
        }
        let rule = Self(whenAll: word(0), whenNone: word(4), rgb: word(8),
                        group: bytes[12], priority: bytes[13], profileMask: bytes[14])
        guard rule.isValid else { throw HojaProtocolError.invalidLength }
        return rule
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
        return Self(index: index, rule: try HojaRGBRule.fromWire(Data(packet[5..<21])))
    }
}

public struct HojaRGBCommandResult: Equatable, Sendable {
    public let operation: UInt8
    public let index: UInt8

    public static func decode(_ packet: Data, operation: UInt8, index: UInt8) throws -> Self {
        guard (2...4).contains(operation), packet == Data([HojaRGBRules.id,
              HojaRGBRules.version, operation, 0, index]) else {
            throw HojaProtocolError.invalidState
        }
        return Self(operation: operation, index: index)
    }
}

// Exact .gcrb format shared with the owner-local Mac recovery helper. The
// caller must obtain both firmware versions from the same authenticated device
// session before offering export or restore.
public enum HojaRGBBackup {
    private static let magic = Data([0x47, 0x43, 0x52, 0x42, 2])
    private static let legacyMagic = Data([0x47, 0x43, 0x52, 0x42, 1])

    public static func encode(rp2040: UInt32, esp32: UInt16, rules: [HojaRGBRule],
                              threshold: UInt8 = 20) throws -> Data {
        guard rules.count <= HojaRGBRules.maximum, (5...50).contains(threshold) else {
            throw HojaProtocolError.invalidLength
        }
        var body = magic
        for shift in stride(from: 0, through: 24, by: 8) {
            body.append(UInt8(truncatingIfNeeded: rp2040 >> shift))
        }
        body.append(UInt8(truncatingIfNeeded: esp32))
        body.append(UInt8(truncatingIfNeeded: esp32 >> 8))
        body.append(UInt8(rules.count))
        body.append(threshold)
        for rule in rules { body.append(try rule.wireData()) }
        return body + Data(SHA256.hash(data: body))
    }

    public static func decode(_ data: Data) throws -> (rp2040: UInt32, esp32: UInt16, rules: [HojaRGBRule], threshold: UInt8) {
        let legacy = data.prefix(5) == legacyMagic
        guard data.count >= (legacy ? 44 : 45), (legacy || data.prefix(5) == magic),
              Int(data[11]) <= HojaRGBRules.maximum,
              data.count == (legacy ? 44 : 45) + Int(data[11]) * 16 else {
            throw HojaProtocolError.invalidLength
        }
        let body = data.dropLast(32)
        guard Data(SHA256.hash(data: body)) == data.suffix(32) else {
            throw HojaProtocolError.invalidState
        }
        let rp = UInt32(data[5]) | UInt32(data[6]) << 8 |
                 UInt32(data[7]) << 16 | UInt32(data[8]) << 24
        let radio = UInt16(data[9]) | UInt16(data[10]) << 8
        let threshold: UInt8 = legacy ? 20 : data[12]
        guard (5...50).contains(threshold) else { throw HojaProtocolError.invalidLength }
        var rules: [HojaRGBRule] = []
        for index in 0..<Int(data[11]) {
            let start = (legacy ? 12 : 13) + index * 16
            rules.append(try HojaRGBRule.fromWire(Data(data[start..<(start + 16)])))
        }
        return (rp, radio, rules, threshold)
    }
}

// A single guarded rule edit. The app must have exported this exact twice-read
// rule set first; it then checks the ACK and repeats the full read.
public struct HojaRGBEdit {
    public enum Phase: Equatable { case awaitingAck, awaitingReadback, complete }

    public private(set) var phase: Phase = .awaitingAck
    public let index: UInt8
    public let expected: [HojaRGBRule]
    public let operation: UInt8
    public let threshold: UInt8

    private static func checkBackup(_ backup: Data, current: [HojaRGBRule],
                                    rp2040: UInt32, esp32: UInt16,
                                    threshold: UInt8) throws {
        let saved = try HojaRGBBackup.decode(backup)
        guard saved.rp2040 == rp2040, saved.esp32 == esp32,
              saved.rules == current, saved.threshold == threshold else {
            throw HojaProtocolError.invalidState
        }
    }

    public init(appending rule: HojaRGBRule, current: [HojaRGBRule], backup: Data,
                rp2040: UInt32, esp32: UInt16, threshold: UInt8 = 20) throws {
        try Self.checkBackup(backup, current: current, rp2040: rp2040,
                             esp32: esp32, threshold: threshold)
        guard current.count < HojaRGBRules.maximum,
              rule.isValid else { throw HojaProtocolError.invalidState }
        index = UInt8(current.count)
        expected = current + [rule]
        operation = 2
        self.threshold = threshold
    }

    public init(replacing index: UInt8, with rule: HojaRGBRule,
                current: [HojaRGBRule], backup: Data,
                rp2040: UInt32, esp32: UInt16, threshold: UInt8 = 20) throws {
        try Self.checkBackup(backup, current: current, rp2040: rp2040,
                             esp32: esp32, threshold: threshold)
        guard Int(index) < current.count, rule.isValid else {
            throw HojaProtocolError.invalidState
        }
        self.index = index
        var changed = current
        changed[Int(index)] = rule
        expected = changed
        operation = 2
        self.threshold = threshold
    }

    public init(deleting index: UInt8, current: [HojaRGBRule], backup: Data,
                rp2040: UInt32, esp32: UInt16, threshold: UInt8 = 20) throws {
        try Self.checkBackup(backup, current: current, rp2040: rp2040,
                             esp32: esp32, threshold: threshold)
        guard Int(index) < current.count else { throw HojaProtocolError.invalidState }
        self.index = index
        var changed = current
        changed.remove(at: Int(index))
        expected = changed
        operation = 3
        self.threshold = threshold
    }

    public func writeRequest() throws -> Data {
        guard phase == .awaitingAck else { throw HojaProtocolError.invalidState }
        return operation == 2 ?
            try HojaRGBRules.put(index: index, rule: expected[Int(index)]) :
            try HojaRGBRules.delete(index: index)
    }

    public mutating func acceptAck(_ packet: Data) throws {
        guard phase == .awaitingAck else { throw HojaProtocolError.invalidState }
        _ = try HojaRGBCommandResult.decode(packet, operation: operation, index: index)
        phase = .awaitingReadback
    }

    public mutating func acceptReadback(first: [HojaRGBRule],
                                        second: [HojaRGBRule],
                                        firstThreshold: UInt8 = 20,
                                        secondThreshold: UInt8 = 20) throws {
        guard phase == .awaitingReadback, first == second, second == expected,
              firstThreshold == threshold, secondThreshold == threshold else {
            throw HojaProtocolError.invalidState
        }
        phase = .complete
    }
}

public struct HojaRGBThresholdEdit {
    public enum Phase: Equatable { case awaitingAck, awaitingReadback, complete }

    public private(set) var phase: Phase = .awaitingAck
    public let expected: UInt8
    public let rules: [HojaRGBRule]

    public init(percent: UInt8, current: UInt8, rules: [HojaRGBRule],
                backup: Data, rp2040: UInt32, esp32: UInt16) throws {
        let saved = try HojaRGBBackup.decode(backup)
        guard (5...50).contains(percent), percent != current,
              saved.rp2040 == rp2040, saved.esp32 == esp32,
              saved.threshold == current, saved.rules == rules else {
            throw HojaProtocolError.invalidState
        }
        expected = percent
        self.rules = rules
    }

    public func writeRequest() throws -> Data {
        guard phase == .awaitingAck else { throw HojaProtocolError.invalidState }
        return try HojaRGBRules.setThreshold(expected)
    }

    public mutating func acceptAck(_ packet: Data) throws {
        guard phase == .awaitingAck,
              packet == Data([HojaRGBRules.id, HojaRGBRules.version, 6, 0, expected]) else {
            throw HojaProtocolError.invalidState
        }
        phase = .awaitingReadback
    }

    public mutating func acceptReadback(first: [HojaRGBRule], second: [HojaRGBRule],
                                        firstThreshold: UInt8,
                                        secondThreshold: UInt8) throws {
        guard phase == .awaitingReadback, first == rules, second == rules,
              firstThreshold == expected, secondThreshold == expected else {
            throw HojaProtocolError.invalidState
        }
        phase = .complete
    }
}
