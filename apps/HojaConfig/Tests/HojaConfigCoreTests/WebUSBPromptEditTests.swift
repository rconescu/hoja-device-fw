import Foundation
import XCTest
@testable import HojaConfigCore

final class WebUSBPromptEditTests: XCTestCase {
    private func archive(value: UInt8, version: UInt8 = 0x14) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0xA5, count: $0.byteCount))
        })
        blocks[.gamepad]![0] = version
        blocks[.gamepad]![36] = value
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([1, 2, 3, 4, 5, 6]))
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534803, esp32: 0xB005),
            blocks: blocks).encode()
    }

    func testManufacturerFieldPreservesOtherSettingsAndRejectsUnknownLayout() throws {
        let before = try archive(value: 1)
        let editor = try HojaWebUSBPromptSnapshot(archive: before)
        XCTAssertTrue(editor.enabled)
        XCTAssertEqual(try editor.targetArchive(enabled: true), before)
        let target = try editor.targetArchive(enabled: false)
        let original = try HojaBoundConfigurationBackup.decode(before)
        let changed = try HojaBoundConfigurationBackup.decode(target)
        for block in HojaConfigBlock.allCases where block != .gamepad {
            XCTAssertEqual(original.blocks[block], changed.blocks[block])
        }
        var expected = original.blocks[.gamepad]!
        expected[36] = 0
        XCTAssertEqual(changed.blocks[.gamepad], expected)
        XCTAssertFalse(try HojaWebUSBPromptSnapshot(archive: target).enabled)
        XCTAssertTrue(try HojaWebUSBPromptSnapshot(archive: archive(value: 2)).enabled)
        XCTAssertThrowsError(try HojaWebUSBPromptSnapshot(
            archive: archive(value: 1, version: 0x13)))
    }
}
