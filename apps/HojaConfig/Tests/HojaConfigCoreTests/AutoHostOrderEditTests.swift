import Foundation
import XCTest
@testable import HojaConfigCore

final class AutoHostOrderEditTests: XCTestCase {
    private func capabilities(_ advertised: Bool) throws -> HojaDeviceCapabilities {
        var device = Data(repeating: 0, count: HojaStaticBlock.device.byteCount)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        if advertised {
            device.replaceSubrange(717..<721, with: Data("AOR1".utf8))
        }
        return try HojaDeviceCapabilities(device: device)
    }

    private func archive(order: [UInt8] = [0, 1, 2, 3],
                         version: UInt8 = 1) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0xA5, count: $0.byteCount))
        })
        blocks[.gamepad]![0] = 0x14
        blocks[.gamepad]![47] = version
        blocks[.gamepad]!.replaceSubrange(48..<52, with: order)
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534803, esp32: 0xB005),
            blocks: blocks).encode()
    }

    func testReorderAndSkipPreservePairingAndRejectInvalidSettings() throws {
        XCTAssertThrowsError(try HojaAutoHostOrderSnapshot(
            archive: archive(), capabilities: capabilities(false)))
        XCTAssertThrowsError(try HojaAutoHostOrderSnapshot(
            archive: archive(version: 0), capabilities: capabilities(true)))
        XCTAssertThrowsError(try HojaAutoHostOrderSnapshot(
            archive: archive(order: [0x41, 1, 2, 3]), capabilities: capabilities(true)))
        XCTAssertThrowsError(try HojaAutoHostOrderSnapshot(
            archive: archive(order: [1, 1, 2, 3]), capabilities: capabilities(true)))
        let current = try archive()
        let snapshot = try HojaAutoHostOrderSnapshot(
            archive: current, capabilities: capabilities(true))
        XCTAssertEqual(try snapshot.targetArchive(entries: snapshot.entries), current)
        let changed: [HojaAutoHostEntry] = [
            .init(host: .switchConsole, enabled: true),
            .init(host: .wii, enabled: false),
            .init(host: .dongle, enabled: true),
            .init(host: .steam, enabled: true)
        ]
        let target = try snapshot.targetArchive(entries: changed)
        let before = try HojaBoundConfigurationBackup.decode(current)
        let after = try HojaBoundConfigurationBackup.decode(target)
        for block in HojaConfigBlock.allCases where block != .gamepad {
            XCTAssertEqual(before.blocks[block], after.blocks[block])
        }
        var expected = before.blocks[.gamepad]!
        expected.replaceSubrange(48..<52, with: Data([1, 0x82, 0, 3]))
        XCTAssertEqual(after.blocks[.gamepad], expected)
        XCTAssertThrowsError(try snapshot.targetArchive(entries: [
            .init(host: .switchConsole, enabled: false),
            .init(host: .wii, enabled: false),
            .init(host: .dongle, enabled: false),
            .init(host: .steam, enabled: false)
        ]))
    }
}
