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
}
