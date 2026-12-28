import Foundation
import XCTest
@testable import HojaConfigCore

final class HostControlTests: XCTestCase {
    func testSecureSelectionRequiresFreshIdenticalIdentityAndHosts() throws {
        let host = try HojaConsoleHostInfo.decode(Data([
            0xB1, 1, 0, 1, 0xFF, 0, 1, 2, 3, 4, 5, 6, 2, 2, 0, 0, 1
        ]), requestedIndex: 0)
        let changed = try HojaConsoleHostInfo.decode(Data([
            0xB1, 1, 0, 1, 0xFF, 0, 9, 2, 3, 4, 5, 6, 2, 2, 0, 0, 1
        ]), requestedIndex: 0)
        let pair = HojaFirmwarePair(rp2040: 17, esp32: 0xB005)
        let otherPair = HojaFirmwarePair(rp2040: 18, esp32: 0xB005)
        XCTAssertThrowsError(try HojaSecureHostSelection.prepare(selected: 0,
            reviewedFirmware: pair, liveFirmware: otherPair,
            reviewedHosts: [host], liveHosts: [host]))
        XCTAssertThrowsError(try HojaSecureHostSelection.prepare(selected: 0,
            reviewedFirmware: pair, liveFirmware: pair,
            reviewedHosts: [host], liveHosts: [changed]))
        XCTAssertThrowsError(try HojaSecureHostSelection.prepare(selected: 0,
            reviewedFirmware: pair, liveFirmware: pair,
            reviewedHosts: [host], liveHosts: []))
        let edit = try HojaSecureHostSelection.prepare(selected: 0,
            reviewedFirmware: pair, liveFirmware: pair,
            reviewedHosts: [host], liveHosts: [host])
        XCTAssertEqual(try edit.writeRequest(),
                       Data([0xB2, 1, 1, 0, 1, 2, 3, 4, 5, 6]))
    }

    func testStrictRequestAndAcknowledgement() throws {
        XCTAssertEqual(try HojaHostControl.select(.max), Data([0xB2, 1, 1, 0xFF]))
        XCTAssertEqual(try HojaHostControl.guardedSelect(index: 0,
                        address: Data([1, 2, 3, 4, 5, 6])),
                       Data([0xB2, 1, 1, 0, 1, 2, 3, 4, 5, 6]))
        XCTAssertEqual(try HojaHostControl.confirm(index: 0, consoleType: 2, wake: 2),
                       Data([0xB2, 1, 2, 0, 2, 2]))
        XCTAssertEqual(try HojaHostControl.profile(index: 3, profile: 1),
                       Data([0xB2, 1, 3, 3, 1]))
        let address = Data([1, 2, 3, 4, 5, 6])
        XCTAssertEqual(try HojaHostControl.clearConfirmation(index: 3, address: address),
                       Data([0xB2, 1, 4, 3, 1, 2, 3, 4, 5, 6]))
        XCTAssertEqual(try HojaHostControl.guardedConfirm(index: 0, consoleType: 2,
                                                           wake: 0, address: address),
                       Data([0xB2, 1, 2, 0, 2, 0, 1, 2, 3, 4, 5, 6]))
        XCTAssertThrowsError(try HojaHostControl.select(4))
        XCTAssertThrowsError(try HojaHostControl.select(0))
        XCTAssertThrowsError(try HojaHostControl.guardedSelect(index: 0, address: Data()))
        XCTAssertThrowsError(try HojaHostControl.confirm(index: 0, consoleType: 0, wake: 0))
        XCTAssertThrowsError(try HojaHostControl.confirm(index: 0, consoleType: 1, wake: 2))
        XCTAssertThrowsError(try HojaHostControl.profile(index: 4, profile: 0))
        XCTAssertThrowsError(try HojaHostControl.profile(index: 0, profile: 4))
        XCTAssertThrowsError(try HojaHostControl.clearConfirmation(index: 4, address: address))
        XCTAssertThrowsError(try HojaHostControl.clearConfirmation(index: 0, address: Data()))

        let ok = try HojaHostControlResult.decode(Data([0xB2, 1, 1, 0, 0xFF]),
                                                  operation: 1, index: .max)
        XCTAssertEqual(ok.status, 0)
        let conflict = try HojaHostControlResult.decode(Data([0xB2, 1, 2, 6, 0]),
                                                       operation: 2, index: 0)
        XCTAssertEqual(conflict.status, 6)
        XCTAssertThrowsError(try HojaHostControlResult.decode(Data([0xB2, 1, 2, 7, 0]),
                                                                operation: 2, index: 0))
        XCTAssertThrowsError(try HojaHostControlResult.decode(Data([0xB2, 1, 1, 0, 0]),
                                                                operation: 1, index: .max))
        XCTAssertThrowsError(try HojaHostControlResult.decode(Data([0xB2, 2, 1, 0, 0xFF]),
                                                                operation: 1, index: .max))
    }

    func testSelectionNeedsSavedHostAckHeadersAndMatchingRows() throws {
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
        XCTAssertEqual(try edit.writeRequest(), Data([0xB2, 1, 1, 0, 1, 2, 3, 4, 5, 6]))
        XCTAssertThrowsError(try edit.acceptAck(Data([0xB2, 1, 1, 3, 0])))
        XCTAssertEqual(try edit.acceptAck(Data([0xB2, 1, 1, 0, 0])),
                       HojaConsoleHosts.request())
        let header = Data([0xB1, 1, 0, 1, 0, 0xFF] + Array(repeating: 0, count: 11))
        let selectedHeader = Data([0xB1, 1, 0, 1, 0, 0xFF] + Array(repeating: 0, count: 11))
        let row = Data([0xB1, 1, 0, 1, 0, 0, 1, 2, 3, 4, 5, 6, 2, 2, 0, 0, 1])
        XCTAssertEqual(try edit.acceptHeader(header), HojaConsoleHosts.request(index: 0))
        XCTAssertEqual(try edit.acceptRow(row), HojaConsoleHosts.request())
        XCTAssertEqual(try edit.acceptHeader(selectedHeader), HojaConsoleHosts.request(index: 0))
        XCTAssertNil(try edit.acceptRow(row))
        XCTAssertEqual(edit.phase, .complete)
        XCTAssertThrowsError(try edit.acceptHeader(header))

        edit = try HojaHostSelectionEdit(selected: 0, current: .max, hosts: [host])
        _ = try edit.acceptAck(Data([0xB2, 1, 1, 0, 0]))
        let wrong = Data([0xB1, 1, 0, 1, 0xFF, 0xFF] + Array(repeating: 0, count: 11))
        XCTAssertThrowsError(try edit.acceptHeader(wrong))

        edit = try HojaHostSelectionEdit(selected: 0, current: .max, hosts: [host])
        _ = try edit.acceptAck(Data([0xB2, 1, 1, 0, 0]))
        _ = try edit.acceptHeader(header)
        let swappedRow = Data([0xB1, 1, 0, 1, 0, 0, 9, 2, 3, 4, 5, 6, 2, 2, 0, 0, 1])
        XCTAssertThrowsError(try edit.acceptRow(swappedRow))

        let manuallySelected = try HojaConsoleHostInfo.decode(row, requestedIndex: 0)
        edit = try HojaHostSelectionEdit(selected: .max, current: 0,
                                         hosts: [manuallySelected])
        XCTAssertEqual(try edit.writeRequest(), Data([0xB2, 1, 1, 0xFF]))
        _ = try edit.acceptAck(Data([0xB2, 1, 1, 0, 0xFF]))
        let automaticHeader = Data([0xB1, 1, 0, 1, 0xFF, 0xFF] + Array(repeating: 0, count: 11))
        XCTAssertEqual(try edit.acceptHeader(automaticHeader), HojaConsoleHosts.request())
        XCTAssertNil(try edit.acceptHeader(automaticHeader))
        XCTAssertEqual(edit.phase, .complete)
    }

    func testClassificationIsReversibleAndKeepsHostFields() throws {
        let original = try HojaConsoleHostInfo.decode(Data([
            0xB1, 1, 0, 1, 0xFF, 0, 1, 2, 3, 4, 5, 6, 2, 2, 3, 2, 1
        ]), requestedIndex: 0)
        XCTAssertThrowsError(try HojaHostClassificationEdit(index: 0, consoleType: 0,
            wake: 2, selected: .max, hosts: [original]))
        XCTAssertThrowsError(try HojaHostClassificationEdit(index: 0, consoleType: 1,
            wake: 0, selected: nil, hosts: [original]))
        var edit = try HojaHostClassificationEdit(index: 0, consoleType: 0,
            wake: 0, selected: .max, hosts: [original])
        XCTAssertEqual(try edit.writeRequest(), Data([0xB2, 1, 4, 0, 1, 2, 3, 4, 5, 6]))
        XCTAssertThrowsError(try edit.acceptAck(Data([0xB2, 1, 4, 3, 0])))
        XCTAssertEqual(try edit.acceptAck(Data([0xB2, 1, 4, 0, 0])),
                       HojaConsoleHosts.request(index: 0))
        let cleared = Data([0xB1, 1, 0, 1, 0xFF, 0, 1, 2, 3, 4, 5, 6, 0, 0, 3, 2, 0])
        XCTAssertEqual(try edit.acceptRow(cleared), HojaConsoleHosts.request(index: 0))
        XCTAssertNil(try edit.acceptRow(cleared))
        XCTAssertEqual(edit.phase, .complete)
        XCTAssertThrowsError(try edit.acceptRow(cleared))

        edit = try HojaHostClassificationEdit(index: 0, consoleType: 1,
            wake: 0, selected: .max, hosts: [original])
        XCTAssertEqual(try edit.writeRequest(), Data([0xB2, 1, 2, 0, 1, 0, 1, 2, 3, 4, 5, 6]))
        _ = try edit.acceptAck(Data([0xB2, 1, 2, 0, 0]))
        let confirmed = Data([0xB1, 1, 0, 1, 0xFF, 0, 1, 2, 3, 4, 5, 6, 1, 0, 3, 2, 1])
        XCTAssertEqual(try edit.acceptRow(confirmed), HojaConsoleHosts.request(index: 0))
        let changedAddress = Data([0xB1, 1, 0, 1, 0xFF, 0, 9, 2, 3, 4, 5, 6, 1, 0, 3, 2, 1])
        XCTAssertThrowsError(try edit.acceptRow(changedAddress))
        XCTAssertNil(try edit.acceptRow(confirmed))

        let usbVerified = try HojaConsoleHostInfo.decode(Data([
            0xB1, 1, 0, 1, 0xFF, 0, 1, 2, 3, 4, 5, 6, 2, 2, 3, 2, 2
        ]), requestedIndex: 0)
        XCTAssertThrowsError(try HojaHostClassificationEdit(index: 0, consoleType: 1,
            wake: 0, selected: .max, hosts: [usbVerified]))
        edit = try HojaHostClassificationEdit(index: 0, consoleType: 2,
            wake: 0, selected: .max, hosts: [usbVerified])
        _ = try edit.acceptAck(Data([0xB2, 1, 2, 0, 0]))
        let wakeDisabled = Data([0xB1, 1, 0, 1, 0xFF, 0, 1, 2, 3, 4, 5, 6, 2, 0, 3, 2, 2])
        XCTAssertEqual(try edit.acceptRow(wakeDisabled), HojaConsoleHosts.request(index: 0))
        XCTAssertNil(try edit.acceptRow(wakeDisabled))
        XCTAssertThrowsError(try HojaHostClassificationEdit(index: 0, consoleType: 2,
            wake: 2, selected: .max, hosts: [usbVerified]))
    }

    func testGuardedHostProfileAssociationNeedsAckAndTwoRows() throws {
        let original = try HojaConsoleHostInfo.decode(Data([
            0xB1, 1, 0, 1, 0xFF, 0, 1, 2, 3, 4, 5, 6, 2, 2, 0, 1, 2
        ]), requestedIndex: 0)
        XCTAssertThrowsError(try HojaHostProfileEdit(index: 0, profile: 0,
                                                       selected: .max, hosts: [original]))
        XCTAssertThrowsError(try HojaHostProfileEdit(index: 0, profile: 4,
                                                       selected: .max, hosts: [original]))
        var edit = try HojaHostProfileEdit(index: 0, profile: 2,
                                           selected: .max, hosts: [original])
        XCTAssertEqual(try edit.writeRequest(), Data([0xB2, 1, 3, 0, 2, 1, 2, 3, 4, 5, 6]))
        XCTAssertThrowsError(try edit.acceptAck(Data([0xB2, 1, 3, 5, 0])))
        XCTAssertEqual(try edit.acceptAck(Data([0xB2, 1, 3, 0, 0])),
                       HojaConsoleHosts.request(index: 0))
        let changed = Data([0xB1, 1, 0, 1, 0xFF, 0, 1, 2, 3, 4, 5, 6, 2, 2, 2, 1, 2])
        XCTAssertEqual(try edit.acceptRow(changed), HojaConsoleHosts.request(index: 0))
        XCTAssertNil(try edit.acceptRow(changed))
        XCTAssertEqual(edit.phase, .complete)

        edit = try HojaHostProfileEdit(index: 0, profile: 2,
                                       selected: .max, hosts: [original])
        _ = try edit.acceptAck(Data([0xB2, 1, 3, 0, 0]))
        let wrongAddress = Data([0xB1, 1, 0, 1, 0xFF, 0, 9, 2, 3, 4, 5, 6, 2, 2, 2, 1, 2])
        XCTAssertThrowsError(try edit.acceptRow(wrongAddress))
        let wrongType = Data([0xB1, 1, 0, 1, 0xFF, 0, 1, 2, 3, 4, 5, 6, 1, 0, 2, 1, 2])
        XCTAssertThrowsError(try edit.acceptRow(wrongType))
    }

    func testGuardedAutomaticPriorityKeepsOtherHostFields() throws {
        let original = try HojaConsoleHostInfo.decode(Data([
            0xB1, 1, 0, 1, 0xFF, 0, 1, 2, 3, 4, 5, 6, 2, 2, 1, 0, 2
        ]), requestedIndex: 0)
        XCTAssertThrowsError(try HojaHostControl.priority(index: 0, priority: 4,
                                                            address: Data([1, 2, 3, 4, 5, 6])))
        XCTAssertThrowsError(try HojaHostPriorityEdit(index: 0, priority: 0,
                                                       selected: .max, hosts: [original]))
        var edit = try HojaHostPriorityEdit(index: 0, priority: 2,
                                             selected: .max, hosts: [original])
        XCTAssertEqual(try edit.writeRequest(), Data([0xB2, 1, 5, 0, 2, 1, 2, 3, 4, 5, 6]))
        XCTAssertThrowsError(try edit.acceptAck(Data([0xB2, 1, 5, 5, 0])))
        XCTAssertEqual(try edit.acceptAck(Data([0xB2, 1, 5, 0, 0])),
                       HojaConsoleHosts.request(index: 0))
        let changed = Data([0xB1, 1, 0, 1, 0xFF, 0, 1, 2, 3, 4, 5, 6, 2, 2, 1, 2, 2])
        XCTAssertEqual(try edit.acceptRow(changed), HojaConsoleHosts.request(index: 0))
        XCTAssertNil(try edit.acceptRow(changed))
        XCTAssertEqual(edit.phase, .complete)
        XCTAssertThrowsError(try edit.acceptRow(changed))

        edit = try HojaHostPriorityEdit(index: 0, priority: 2,
                                        selected: .max, hosts: [original])
        _ = try edit.acceptAck(Data([0xB2, 1, 5, 0, 0]))
        let wrongAddress = Data([0xB1, 1, 0, 1, 0xFF, 0, 9, 2, 3, 4, 5, 6, 2, 2, 1, 2, 2])
        XCTAssertThrowsError(try edit.acceptRow(wrongAddress))
    }
}
