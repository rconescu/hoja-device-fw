import Foundation
import XCTest
@testable import HojaConfigCore

final class RGBRulesTests: XCTestCase {
    func testThresholdEditRequiresMatchingBackupAckAndTwoReads() throws {
        let rule = HojaRGBRule(whenAll: 1, whenNone: 0, rgb: 0x102030,
                               group: 0xff, priority: 5, profileMask: 1)
        let backup = try HojaRGBBackup.encode(rp2040: 1798120025, esp32: 0xB005,
                                              rules: [rule], threshold: 20)
        XCTAssertThrowsError(try HojaRGBThresholdEdit(percent: 35, current: 25,
                              rules: [rule], backup: backup, rp2040: 1798120025,
                              esp32: 0xB005))
        XCTAssertThrowsError(try HojaRGBThresholdEdit(percent: 35, current: 20,
                              rules: [], backup: backup, rp2040: 1798120025,
                              esp32: 0xB005))
        var edit = try HojaRGBThresholdEdit(percent: 35, current: 20,
                    rules: [rule], backup: backup, rp2040: 1798120025, esp32: 0xB005)
        XCTAssertEqual(try edit.writeRequest(), Data([0xB4, 1, 6, 35]))
        XCTAssertThrowsError(try edit.acceptAck(Data([0xB4, 1, 6, 3, 35])))
        try edit.acceptAck(Data([0xB4, 1, 6, 0, 35]))
        XCTAssertThrowsError(try edit.acceptReadback(first: [rule], second: [rule],
                                                       firstThreshold: 35, secondThreshold: 20))
        try edit.acceptReadback(first: [rule], second: [rule],
                                firstThreshold: 35, secondThreshold: 35)
        XCTAssertEqual(edit.phase, .complete)
        XCTAssertThrowsError(try edit.acceptReadback(first: [rule], second: [rule],
                                                       firstThreshold: 35, secondThreshold: 35))
    }

    func testStrictRuleReads() throws {
        XCTAssertEqual(HojaRGBRules.headerRequest(), Data([0xB4, 1, 0]))
        XCTAssertEqual(try HojaRGBRules.ruleRequest(11), Data([0xB4, 1, 1, 11]))
        XCTAssertThrowsError(try HojaRGBRules.ruleRequest(12))
        XCTAssertEqual(try HojaRGBRuleHeader.decode(Data([0xB4, 1, 0, 0, 12])).count, 12)
        XCTAssertThrowsError(try HojaRGBRuleHeader.decode(Data([0xB4, 1, 0, 0, 13])))
        let packet = Data([0xB4, 1, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0,
                           0x30, 0x20, 0x10, 0, 0xff, 5, 1, 0])
        let decoded = try HojaRGBRuleReply.decode(packet, index: 0)
        XCTAssertEqual(decoded.rule.whenAll, 1)
        XCTAssertEqual(decoded.rule.rgb, 0x102030)
        XCTAssertEqual(decoded.rule.priority, 5)
        XCTAssertThrowsError(try HojaRGBRuleReply.decode(packet, index: 1))
        var invalid = packet
        invalid[19] = 0
        XCTAssertThrowsError(try HojaRGBRuleReply.decode(invalid, index: 0))
        invalid = packet
        invalid[5] = 0xff
        invalid[6] = 0xff
        XCTAssertThrowsError(try HojaRGBRuleReply.decode(invalid, index: 0))
        invalid = packet
        invalid[20] = 1
        XCTAssertThrowsError(try HojaRGBRuleReply.decode(invalid, index: 0))
    }

    func testGuardedWriteCodecAndSharedBackupFormat() throws {
        let rule = HojaRGBRule(whenAll: 1, whenNone: 0, rgb: 0x102030,
                               group: 0xff, priority: 5, profileMask: 1)
        XCTAssertEqual(try HojaRGBRules.put(index: 0, rule: rule).count, 20)
        XCTAssertEqual(try HojaRGBRules.delete(index: 0), Data([0xB4, 1, 3, 0]))
        XCTAssertEqual(HojaRGBRules.clear(), Data([0xB4, 1, 4]))
        XCTAssertEqual(HojaRGBRules.thresholdRequest(), Data([0xB4, 1, 5]))
        XCTAssertEqual(try HojaRGBRules.setThreshold(35), Data([0xB4, 1, 6, 35]))
        XCTAssertEqual(try HojaRGBRules.thresholdReply(Data([0xB4, 1, 5, 0, 35])), 35)
        XCTAssertThrowsError(try HojaRGBRules.setThreshold(4))
        XCTAssertThrowsError(try HojaRGBRules.thresholdReply(Data([0xB4, 1, 5, 0, 51])))
        XCTAssertThrowsError(try HojaRGBRules.put(index: 12, rule: rule))
        XCTAssertThrowsError(try HojaRGBRules.put(index: 0, rule:
            HojaRGBRule(whenAll: 0x8000, whenNone: 0, rgb: 0,
                        group: 0, priority: 0, profileMask: 1)))
        XCTAssertEqual(try HojaRGBCommandResult.decode(Data([0xB4, 1, 2, 0, 0]),
                                                        operation: 2, index: 0).index, 0)
        XCTAssertThrowsError(try HojaRGBCommandResult.decode(Data([0xB4, 1, 2, 3, 0]),
                                                             operation: 2, index: 0))

        let backup = try HojaRGBBackup.encode(rp2040: 1798120022, esp32: 0xB005,
                                              rules: [rule])
        // Fixture from the independent Python owner-local RGB helper.
        let expected = "474352420256222d6b05b00114010000000000000030201000ff050100e8a51f8a4725a54bcca841884464cb13f77bda5b336fe943b27ff68afc80db91"
        XCTAssertEqual(backup.map { String(format: "%02x", $0) }.joined(), expected)
        let decoded = try HojaRGBBackup.decode(backup)
        XCTAssertEqual(decoded.rp2040, 1798120022)
        XCTAssertEqual(decoded.esp32, 0xB005)
        XCTAssertEqual(decoded.rules, [rule])
        XCTAssertEqual(decoded.threshold, 20)
        let higher = try HojaRGBBackup.encode(rp2040: 1798120022, esp32: 0xB005,
                                               rules: [rule], threshold: 35)
        XCTAssertEqual(try HojaRGBBackup.decode(higher).threshold, 35)
        XCTAssertThrowsError(try HojaRGBBackup.encode(rp2040: 1798120022,
                                                      esp32: 0xB005, rules: [rule],
                                                      threshold: 51))
        let legacyHex = "474352420156222d6b05b001010000000000000030201000ff050100433f23dfe6e4660f464e6085baba35cde9df1764d3fb72135a929f276c6ca734"
        let legacy = Data(stride(from: 0, to: legacyHex.count, by: 2).map {
            let start = legacyHex.index(legacyHex.startIndex, offsetBy: $0)
            let end = legacyHex.index(start, offsetBy: 2)
            return UInt8(legacyHex[start..<end], radix: 16)!
        })
        XCTAssertEqual(try HojaRGBBackup.decode(legacy).threshold, 20)
        var damaged = backup
        damaged[15] ^= 1
        XCTAssertThrowsError(try HojaRGBBackup.decode(damaged))
        XCTAssertThrowsError(try HojaRGBBackup.decode(backup.dropLast()))
    }

    func testAppendNeedsExactBackupAckAndTwoFullReads() throws {
        let rule = HojaRGBRule(whenAll: 1, whenNone: 0, rgb: 0x102030,
                               group: 0xff, priority: 0, profileMask: 2)
        let backup = try HojaRGBBackup.encode(rp2040: 1798120022, esp32: 0xB005,
                                              rules: [])
        XCTAssertThrowsError(try HojaRGBEdit(appending: rule, current: [], backup: backup,
                                              rp2040: 1798120022, esp32: 0xB005,
                                              threshold: 35))
        XCTAssertThrowsError(try HojaRGBEdit(appending: rule, current: [], backup: backup,
                                              rp2040: 1798120023, esp32: 0xB005))
        XCTAssertThrowsError(try HojaRGBEdit(appending: rule, current: [rule], backup: backup,
                                              rp2040: 1798120022, esp32: 0xB005))
        var edit = try HojaRGBEdit(appending: rule, current: [], backup: backup,
                                   rp2040: 1798120022, esp32: 0xB005)
        XCTAssertEqual(try edit.writeRequest(), try HojaRGBRules.put(index: 0, rule: rule))
        XCTAssertThrowsError(try edit.acceptAck(Data([0xB4, 1, 2, 3, 0])))
        try edit.acceptAck(Data([0xB4, 1, 2, 0, 0]))
        XCTAssertThrowsError(try edit.acceptReadback(first: [rule], second: []))
        XCTAssertThrowsError(try edit.acceptReadback(first: [rule], second: [rule],
                                                     firstThreshold: 35, secondThreshold: 35))
        try edit.acceptReadback(first: [rule], second: [rule])
        XCTAssertEqual(edit.phase, .complete)
        XCTAssertThrowsError(try edit.acceptReadback(first: [rule], second: [rule]))
    }

    func testReplaceAndDeleteNeedExactBackupAndCompleteReadback() throws {
        let first = HojaRGBRule(whenAll: 1, whenNone: 0, rgb: 0x102030,
                                group: 0xff, priority: 3, profileMask: 1)
        let second = HojaRGBRule(whenAll: 4, whenNone: 1, rgb: 0x405060,
                                 group: 2, priority: 7, profileMask: 2)
        let changed = HojaRGBRule(whenAll: first.whenAll, whenNone: first.whenNone,
                                  rgb: 0xabcdef, group: first.group,
                                  priority: first.priority, profileMask: first.profileMask)
        let backup = try HojaRGBBackup.encode(rp2040: 1798120022, esp32: 0xB005,
                                              rules: [first, second])
        XCTAssertThrowsError(try HojaRGBEdit(replacing: 2, with: changed,
                                              current: [first, second], backup: backup,
                                              rp2040: 1798120022, esp32: 0xB005))
        XCTAssertThrowsError(try HojaRGBEdit(deleting: 0, current: [first], backup: backup,
                                              rp2040: 1798120022, esp32: 0xB005))
        var replace = try HojaRGBEdit(replacing: 0, with: changed,
                                      current: [first, second], backup: backup,
                                      rp2040: 1798120022, esp32: 0xB005)
        XCTAssertEqual(try replace.writeRequest(), try HojaRGBRules.put(index: 0, rule: changed))
        try replace.acceptAck(Data([0xB4, 1, 2, 0, 0]))
        XCTAssertThrowsError(try replace.acceptReadback(first: [changed, second],
                                                        second: [first, second]))
        try replace.acceptReadback(first: [changed, second], second: [changed, second])
        XCTAssertEqual(replace.phase, .complete)

        var remove = try HojaRGBEdit(deleting: 0, current: [first, second], backup: backup,
                                     rp2040: 1798120022, esp32: 0xB005)
        XCTAssertEqual(try remove.writeRequest(), try HojaRGBRules.delete(index: 0))
        XCTAssertThrowsError(try remove.acceptAck(Data([0xB4, 1, 2, 0, 0])))
        try remove.acceptAck(Data([0xB4, 1, 3, 0, 0]))
        try remove.acceptReadback(first: [second], second: [second])
        XCTAssertEqual(remove.phase, .complete)

        let lastBackup = try HojaRGBBackup.encode(rp2040: 1798120022, esp32: 0xB005,
                                                  rules: [first])
        var removeLast = try HojaRGBEdit(deleting: 0, current: [first], backup: lastBackup,
                                         rp2040: 1798120022, esp32: 0xB005)
        try removeLast.acceptAck(Data([0xB4, 1, 3, 0, 0]))
        try removeLast.acceptReadback(first: [], second: [])
        XCTAssertEqual(removeLast.expected, [])
    }
}
