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
        XCTAssertTrue(empty.complete)
        XCTAssertNil(empty.nextIndex)
        XCTAssertThrowsError(try empty.acceptRule(rule))

        var one = HojaSecureRGBRead()
        try one.acceptHeader(Data([0xB4, 1, 0, 0, 1]))
        XCTAssertEqual(one.nextIndex, 0)
        XCTAssertThrowsError(try one.acceptHeader(Data([0xB4, 1, 0, 0, 1])))
        var wrong = rule
        wrong[4] = 1
        XCTAssertThrowsError(try one.acceptRule(wrong))
        XCTAssertEqual(one.nextIndex, 0)
        try one.acceptRule(rule)
        XCTAssertTrue(one.complete)
        XCTAssertEqual(one.rules.count, 1)
        XCTAssertThrowsError(try one.acceptRule(rule))
    }

    func testInvalidHeaderAndRuleDoNotCompleteSet() throws {
        var reader = HojaSecureRGBRead()
        XCTAssertThrowsError(try reader.acceptHeader(Data([0xB4, 1, 0, 0, 13])))
        XCTAssertNil(reader.count)
        try reader.acceptHeader(Data([0xB4, 1, 0, 0, 2]))
        var bad = rule
        bad[19] = 0
        XCTAssertThrowsError(try reader.acceptRule(bad))
        XCTAssertFalse(reader.complete)
        XCTAssertEqual(reader.nextIndex, 0)
    }
}
