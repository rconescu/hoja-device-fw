import Foundation
import XCTest
@testable import HojaConfigCore

final class SecureRGBReadTests: XCTestCase {
    private let rule = Data([0xB4, 1, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0,
                             0x30, 0x20, 0x10, 0, 0xff, 5, 1, 0])

    func testEmptyAndOrderedRuleSet() throws {
        var empty = HojaSecureRGBRead()
        XCTAssertFalse(empty.complete)
        try empty.acceptHeader(Data([0xB4, 1, 0, 0, 0]))
        XCTAssertTrue(empty.rulesComplete)
        XCTAssertFalse(empty.complete)
        XCTAssertNil(empty.nextIndex)
        XCTAssertThrowsError(try empty.acceptRule(rule))
        try empty.acceptThreshold(Data([0xB4, 1, 5, 0, 20]))
        XCTAssertTrue(empty.complete)
        XCTAssertThrowsError(try empty.acceptThreshold(Data([0xB4, 1, 5, 0, 20])))

        var one = HojaSecureRGBRead()
        try one.acceptHeader(Data([0xB4, 1, 0, 0, 1]))
        XCTAssertEqual(one.nextIndex, 0)
        XCTAssertThrowsError(try one.acceptHeader(Data([0xB4, 1, 0, 0, 1])))
        var wrong = rule
        wrong[4] = 1
        XCTAssertThrowsError(try one.acceptRule(wrong))
        XCTAssertEqual(one.nextIndex, 0)
        try one.acceptRule(rule)
        XCTAssertTrue(one.rulesComplete)
        XCTAssertFalse(one.complete)
        XCTAssertEqual(one.rules.count, 1)
        XCTAssertThrowsError(try one.acceptRule(rule))
        XCTAssertThrowsError(try one.acceptThreshold(Data([0xB4, 1, 5, 0, 4])))
        try one.acceptThreshold(Data([0xB4, 1, 5, 0, 35]))
        XCTAssertEqual(one.threshold, 35)
        XCTAssertTrue(one.complete)
        var repeated = HojaSecureRGBRead()
        try repeated.acceptHeader(Data([0xB4, 1, 0, 0, 1]))
        try repeated.acceptRule(rule)
        try repeated.acceptThreshold(Data([0xB4, 1, 5, 0, 35]))
        XCTAssertEqual(repeated, one)
        var changed = HojaSecureRGBRead()
        try changed.acceptHeader(Data([0xB4, 1, 0, 0, 1]))
        try changed.acceptRule(rule)
        try changed.acceptThreshold(Data([0xB4, 1, 5, 0, 20]))
        XCTAssertNotEqual(changed, one)
    }

    func testInvalidHeaderAndRuleDoNotCompleteSet() throws {
        var reader = HojaSecureRGBRead()
        XCTAssertThrowsError(try reader.acceptHeader(Data([0xB4, 1, 0, 0, 13])))
        XCTAssertNil(reader.count)
        try reader.acceptHeader(Data([0xB4, 1, 0, 0, 2]))
        XCTAssertThrowsError(try reader.acceptThreshold(Data([0xB4, 1, 5, 0, 20])))
        var bad = rule
        bad[19] = 0
        XCTAssertThrowsError(try reader.acceptRule(bad))
        XCTAssertFalse(reader.complete)
        XCTAssertEqual(reader.nextIndex, 0)
    }
}
