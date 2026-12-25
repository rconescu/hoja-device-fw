import Foundation
import XCTest
@testable import HojaConfigCore

final class HostControlTests: XCTestCase {
    func testStrictRequestAndAcknowledgement() throws {
        XCTAssertEqual(try HojaHostControl.select(.max), Data([0xB2, 1, 1, 0xFF]))
        XCTAssertEqual(try HojaHostControl.confirm(index: 0, consoleType: 2, wake: 2),
                       Data([0xB2, 1, 2, 0, 2, 2]))
        XCTAssertEqual(try HojaHostControl.profile(index: 3, profile: 1),
                       Data([0xB2, 1, 3, 3, 1]))
        XCTAssertThrowsError(try HojaHostControl.select(4))
        XCTAssertThrowsError(try HojaHostControl.confirm(index: 0, consoleType: 0, wake: 0))
        XCTAssertThrowsError(try HojaHostControl.confirm(index: 0, consoleType: 1, wake: 2))
        XCTAssertThrowsError(try HojaHostControl.profile(index: 4, profile: 0))
        XCTAssertThrowsError(try HojaHostControl.profile(index: 0, profile: 4))

        let ok = try HojaHostControlResult.decode(Data([0xB2, 1, 1, 0, 0xFF]),
                                                  operation: 1, index: .max)
        XCTAssertEqual(ok.status, 0)
        XCTAssertThrowsError(try HojaHostControlResult.decode(Data([0xB2, 1, 1, 0, 0]),
                                                                operation: 1, index: .max))
        XCTAssertThrowsError(try HojaHostControlResult.decode(Data([0xB2, 2, 1, 0, 0xFF]),
                                                                operation: 1, index: .max))
    }

    func testSelectionNeedsSavedHostAckAndTwoStableHeaders() throws {
        let host = try HojaConsoleHostInfo.decode(Data([
            0xB1, 1, 0, 1, 0xFF, 0, 1, 2, 3, 4, 5, 6, 2, 2, 0, 0, 1
        ]), requestedIndex: 0)
        XCTAssertThrowsError(try HojaHostSelectionEdit(selected: 0, current: nil,
                                                        hosts: [host]))
        XCTAssertThrowsError(try HojaHostSelectionEdit(selected: 0, current: 0,
                                                        hosts: [host]))
        XCTAssertThrowsError(try HojaHostSelectionEdit(selected: .max, current: 0,
                                                        hosts: [host]))
        var edit = try HojaHostSelectionEdit(selected: 0, current: .max,
                                             hosts: [host])
        XCTAssertEqual(try edit.writeRequest(), Data([0xB2, 1, 1, 0]))
        XCTAssertThrowsError(try edit.acceptAck(Data([0xB2, 1, 1, 3, 0])))
        XCTAssertEqual(try edit.acceptAck(Data([0xB2, 1, 1, 0, 0])),
                       HojaConsoleHosts.request())
        let header = Data([0xB1, 1, 0, 1, 0, 0xFF] + Array(repeating: 0, count: 11))
        XCTAssertEqual(try edit.acceptHeader(header), HojaConsoleHosts.request())
        XCTAssertNil(try edit.acceptHeader(header))
        XCTAssertEqual(edit.phase, .complete)
        XCTAssertThrowsError(try edit.acceptHeader(header))

        edit = try HojaHostSelectionEdit(selected: 0, current: .max, hosts: [host])
        _ = try edit.acceptAck(Data([0xB2, 1, 1, 0, 0]))
        let wrong = Data([0xB1, 1, 0, 1, 0xFF, 0xFF] + Array(repeating: 0, count: 11))
        XCTAssertThrowsError(try edit.acceptHeader(wrong))
    }
}
