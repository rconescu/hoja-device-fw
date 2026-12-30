import Foundation
import XCTest
@testable import HojaConfigCore

final class AutoUSBComputerEditTests: XCTestCase {
    private func capabilities(advertised: Bool) throws -> HojaDeviceCapabilities {
        var device = Data(repeating: 0, count: HojaStaticBlock.device.byteCount)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        if advertised {
            device.replaceSubrange(713..<717, with: Data("AUC1".utf8))
        }
        return try HojaDeviceCapabilities(device: device)
    }

    private func archive(mode: UInt8 = 6, orderVersion: UInt8 = 1) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0xA5, count: $0.byteCount))
        })
        blocks[.gamepad]![0] = 0x14
        blocks[.gamepad]![47] = orderVersion
        blocks[.gamepad]![52] = mode
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534803, esp32: 0xB005),
            blocks: blocks).encode()
    }

    func testCapabilityAndVersionGateWithArchivePreservation() throws {
        let current = try archive()
        XCTAssertThrowsError(try HojaAutoUSBComputerSnapshot(
            archive: current, capabilities: capabilities(advertised: false)))
        XCTAssertThrowsError(try HojaAutoUSBComputerSnapshot(
            archive: archive(orderVersion: 0), capabilities: capabilities(advertised: true)))
        XCTAssertThrowsError(try HojaAutoUSBComputerSnapshot(
            archive: archive(mode: 7), capabilities: capabilities(advertised: true)))
        let snapshot = try HojaAutoUSBComputerSnapshot(
            archive: current, capabilities: capabilities(advertised: true))
        XCTAssertEqual(snapshot.mode, .steamInput)
        XCTAssertEqual(try snapshot.targetArchive(mode: .steamInput), current)
        XCTAssertThrowsError(try snapshot.targetArchive(mode: .wii))
        let target = try snapshot.targetArchive(mode: .xinput)
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        for block in HojaConfigBlock.allCases where block != .gamepad {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        var expected = before.blocks[.gamepad]!
        expected[52] = HojaDefaultMode.xinput.rawValue
        XCTAssertEqual(after.blocks[.gamepad], expected)
    }
}
