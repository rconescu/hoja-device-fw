import Foundation
import XCTest
@testable import HojaConfigCore

final class RGBRulesTests: XCTestCase {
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
        let expected = "474352420156222d6b05b001010000000000000030201000ff050100433f23dfe6e4660f464e6085baba35cde9df1764d3fb72135a929f276c6ca734"
        XCTAssertEqual(backup.map { String(format: "%02x", $0) }.joined(), expected)
        let decoded = try HojaRGBBackup.decode(backup)
        XCTAssertEqual(decoded.rp2040, 1798120022)
        XCTAssertEqual(decoded.esp32, 0xB005)
        XCTAssertEqual(decoded.rules, [rule])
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
                                              rp2040: 1798120023, esp32: 0xB005))
        XCTAssertThrowsError(try HojaRGBEdit(appending: rule, current: [rule], backup: backup,
                                              rp2040: 1798120022, esp32: 0xB005))
        var edit = try HojaRGBEdit(appending: rule, current: [], backup: backup,
                                   rp2040: 1798120022, esp32: 0xB005)
        XCTAssertEqual(try edit.writeRequest(), try HojaRGBRules.put(index: 0, rule: rule))
        XCTAssertThrowsError(try edit.acceptAck(Data([0xB4, 1, 2, 3, 0])))
        try edit.acceptAck(Data([0xB4, 1, 2, 0, 0]))
        XCTAssertThrowsError(try edit.acceptReadback(first: [rule], second: []))
        try edit.acceptReadback(first: [rule], second: [rule])
        XCTAssertEqual(edit.phase, .complete)
        XCTAssertThrowsError(try edit.acceptReadback(first: [rule], second: [rule]))
    }
}
