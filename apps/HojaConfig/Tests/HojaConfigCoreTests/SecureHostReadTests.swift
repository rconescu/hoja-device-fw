import Foundation
import XCTest
@testable import HojaConfigCore

final class SecureHostReadTests: XCTestCase {
    private func header(_ count: UInt8, selected: UInt8 = 0xff) -> Data {
        Data([0xb1, 1, 0, count, selected, 0xff] + Array(repeating: 0, count: 11))
    }

    private func row(_ index: UInt8, count: UInt8 = 2,
                     address: UInt8 = 1, selected: UInt8 = 0) -> Data {
        Data([0xb1, 1, 0, count, selected, index, address, 2, 3, 4, 5, 6,
              2, 2, 0, 1, 1])
    }

    func testPublishesOnlyAfterTwoMatchingCompletePasses() throws {
        var reader = HojaSecureHostRead()
        XCTAssertEqual(reader.nextIndex, 0xff)
        let packets = [header(2, selected: 0), row(0), row(1, address: 9)]
        for packet in packets {
            try reader.accept(packet)
            XCTAssertNil(reader.verified)
        }
        XCTAssertEqual(reader.nextIndex, 0xff)
        for packet in packets { try reader.accept(packet) }
        XCTAssertNil(reader.nextIndex)
        XCTAssertEqual(reader.verified?.count, 2)
        XCTAssertEqual(reader.verified?[1].address?.first, 9)
        XCTAssertThrowsError(try reader.accept(header(2, selected: 0)))
    }

    func testEmptyListAlsoRequiresTwoHeaders() throws {
        var reader = HojaSecureHostRead()
        try reader.accept(header(0))
        XCTAssertNil(reader.verified)
        try reader.accept(header(0))
        XCTAssertEqual(reader.verified, [])
    }

    func testChangedRowsHeaderAndUnavailableStoreFailClosed() throws {
        var reader = HojaSecureHostRead()
        try reader.accept(header(2, selected: 0))
        XCTAssertThrowsError(try reader.accept(row(1))) // Wrong order.
        reader = HojaSecureHostRead()
        try reader.accept(header(2, selected: 0))
        XCTAssertThrowsError(try reader.accept(row(0, selected: 1)))
        reader = HojaSecureHostRead()
        try reader.accept(header(2, selected: 0))
        try reader.accept(row(0))
        try reader.accept(row(1, address: 9))
        try reader.accept(header(2, selected: 0))
        try reader.accept(row(0))
        XCTAssertThrowsError(try reader.accept(row(1, address: 10)))
        XCTAssertNil(reader.verified)
        reader = HojaSecureHostRead()
        try reader.accept(header(0))
        XCTAssertThrowsError(try reader.accept(header(1, selected: 0)))
        XCTAssertNil(reader.verified)
        reader = HojaSecureHostRead()
        XCTAssertThrowsError(try reader.accept(Data([0xb1, 1, 1, 0, 0, 0xff] +
                                                   Array(repeating: 0, count: 11))))
    }

    func testFourHostBoundaryCompletesOnlyAfterLastRow() throws {
        var reader = HojaSecureHostRead()
        for pass in 0..<2 {
            try reader.accept(header(4, selected: 0))
            for index: UInt8 in 0..<4 {
                XCTAssertEqual(reader.nextIndex, index)
                try reader.accept(row(index, count: 4, address: index + 1))
            }
            if pass == 0 { XCTAssertNil(reader.verified) }
        }
        XCTAssertEqual(reader.verified?.count, 4)
        XCTAssertNil(reader.nextIndex)
    }
}
