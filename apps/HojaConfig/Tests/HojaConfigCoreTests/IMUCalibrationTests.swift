import Foundation
import XCTest
@testable import HojaConfigCore

final class IMUCalibrationTests: XCTestCase {
    private func original() throws -> (Data, [HojaConfigBlock: Data]) {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([1, 2, 3, 4, 5, 6]))
        var imu = blocks[.imu]!
        imu[0] = 0x14
        imu.replaceSubrange(14..<20, with: Data(repeating: 100, count: 6))
        blocks[.imu] = imu
        let archive = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005), blocks: blocks).encode()
        return (archive, blocks)
    }

    func testSuccessfulManufacturerCommandAndDurableReadback() throws {
        let (archive, before) = try original()
        var transaction = try HojaIMUCalibration(currentArchive: archive)
        XCTAssertNil(transaction.calibrationCommand)
        try transaction.acceptPreflight(first: before, second: before)
        XCTAssertEqual(transaction.calibrationCommand, Data([4, 5, 1, 0xff]))
        try transaction.acceptCalibrationReply(Data([4, 5, 1, 1]))
        var imu = before[.imu]!
        imu[1] = 12
        imu[2] = 0xf9
        imu[7] = 13
        try transaction.acceptIMURead(imu)
        XCTAssertNil(transaction.saveCommand)
        try transaction.acceptIMURead(imu)
        XCTAssertEqual(transaction.saveCommand, HojaBlockWriter.saveAll)
        try transaction.acceptSaveReply(Data([4, 0, 0xff, 1]))
        var after = before
        after[.imu] = imu
        try transaction.acceptFinalReads(first: after, second: after)
        XCTAssertEqual(transaction.phase, .complete)
    }

    func testRejectsStalePreflightAndFailedCalibration() throws {
        let (archive, before) = try original()
        var unsupported = before
        unsupported[.imu]![0] = 0x13
        let unsupportedArchive = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798360006, esp32: 0xB005),
            blocks: unsupported).encode()
        XCTAssertThrowsError(try HojaIMUCalibration(currentArchive: unsupportedArchive))
        var transaction = try HojaIMUCalibration(currentArchive: archive)
        var changed = before
        changed[.imu]![14] = 101
        XCTAssertThrowsError(try transaction.acceptPreflight(first: changed, second: changed))
        try transaction.acceptPreflight(first: before, second: before)
        XCTAssertThrowsError(try transaction.acceptCalibrationReply(Data([4, 5, 1, 0])))
        XCTAssertThrowsError(try transaction.acceptCalibrationReply(Data([4, 0, 0xff, 1])))
    }

    func testRejectsUnexpectedIMUChangeAndMismatchedReadbacks() throws {
        let (archive, before) = try original()
        var transaction = try HojaIMUCalibration(currentArchive: archive)
        try transaction.acceptPreflight(first: before, second: before)
        try transaction.acceptCalibrationReply(Data([4, 5, 1, 1]))
        var invalid = before[.imu]!
        invalid[14] = 111 // sensitivity cannot be changed by calibration
        XCTAssertThrowsError(try transaction.acceptIMURead(invalid))
        var imu = before[.imu]!
        imu[1] = 12
        try transaction.acceptIMURead(imu)
        imu[1] = 13
        XCTAssertThrowsError(try transaction.acceptIMURead(imu))
    }

    func testSaveMustBeAcknowledgedAndVerified() throws {
        let (archive, before) = try original()
        var transaction = try HojaIMUCalibration(currentArchive: archive)
        try transaction.acceptPreflight(first: before, second: before)
        try transaction.acceptCalibrationReply(Data([4, 5, 1, 1]))
        let imu = before[.imu]!
        try transaction.acceptIMURead(imu)
        try transaction.acceptIMURead(imu)
        XCTAssertThrowsError(try transaction.acceptSaveReply(Data([4, 0, 0xff, 0])))
        try transaction.acceptSaveReply(Data([4, 0, 0xff, 1]))
        var wrong = before
        wrong[.rgb]![1] = 1
        XCTAssertThrowsError(try transaction.acceptFinalReads(first: wrong, second: wrong))
        XCTAssertThrowsError(try transaction.acceptFinalReads(first: before, second: wrong))
        try transaction.acceptFinalReads(first: before, second: before)
    }
}
