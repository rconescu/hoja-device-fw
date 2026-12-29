import Foundation
import XCTest
@testable import HojaConfigCore

final class AxisInversionEditTests: XCTestCase {
    private func archive() throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0xA5, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        blocks[.analog]![0] = 0x13
        blocks[.analog]![2] = 0x24
        blocks[.analog]![3] = 0x99
        blocks[.analog]![4] = 0x81
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534803, esp32: 0xB005), blocks: blocks).encode()
    }

    func testCapabilityGateAndCenterBitPreservation() throws {
        XCTAssertThrowsError(try HojaAnalogHardwareCapabilities(staticBlock: Data()))
        let caps = try HojaAnalogHardwareCapabilities(staticBlock: Data([0x43]))
        XCTAssertTrue(caps.invertAllowed)
        XCTAssertTrue(caps.supports(.leftX))
        XCTAssertTrue(caps.supports(.leftY))
        XCTAssertFalse(caps.supports(.rightX))
        let current = try archive()
        let snapshot = try HojaAxisInversionSnapshot(archive: current, capabilities: caps)
        XCTAssertEqual(snapshot.inverted, [false, true, true, true])
        XCTAssertEqual(try snapshot.targetArchive(inverted: snapshot.inverted), current)
        let target = try snapshot.targetArchive(inverted: [true, false, true, true])
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        var expected = before.blocks[.analog]!
        expected[2] = 0x25
        expected[4] = 0x80
        XCTAssertEqual(after.blocks[.analog], expected)
        XCTAssertThrowsError(try snapshot.targetArchive(inverted: [false, true, false, true]))
        XCTAssertThrowsError(try HojaAxisInversionSnapshot(archive: current,
            capabilities: HojaAnalogHardwareCapabilities(staticBlock: Data([0x03]))))

        var restore = try HojaConfigurationRestore(targetArchive: target,
                                                   currentArchive: current)
        try restore.acceptPreflightReads(first: before.blocks, second: before.blocks)
        try restore.acceptStagedRead(block: .analog, bytes: expected)
        try restore.acceptSaveReply(Data([4, 0, 255, 1]))
        try restore.acceptFinalReads(first: after.blocks, second: after.blocks)
        XCTAssertEqual(restore.phase, .complete)
    }
}
