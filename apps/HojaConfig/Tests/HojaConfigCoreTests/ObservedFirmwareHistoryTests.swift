import Foundation
import XCTest
@testable import HojaConfigCore

final class ObservedFirmwareHistoryTests: XCTestCase {
    private func backup(rp: UInt32, mac: [UInt8] = [1, 2, 3, 4, 5, 6]) throws -> Data {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: 0, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: mac)
        return try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: rp, esp32: 0xB005), blocks: blocks).encode()
    }

    func testHistoryIsPerControllerAndDeduplicatesPairs() throws {
        let suite = "gcu-history-test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let history = HojaObservedFirmwareHistory(defaults: defaults)
        let first = try backup(rp: 1)
        let second = try backup(rp: 2)
        let other = try backup(rp: 3, mac: [6, 5, 4, 3, 2, 1])
        try history.record(privateBackup: first, at: Date(timeIntervalSince1970: 100))
        try history.record(privateBackup: second, at: Date(timeIntervalSince1970: 200))
        try history.record(privateBackup: first, at: Date(timeIntervalSince1970: 300))
        try history.record(privateBackup: other, at: Date(timeIntervalSince1970: 400))
        XCTAssertEqual(try history.entries(for: first).map(\.rp2040), [1, 2])
        XCTAssertEqual(try history.entries(for: other).map(\.rp2040), [3])
        let stored = try XCTUnwrap(defaults.data(forKey: "gcu.observedFirmwarePairs.v1"))
        XCTAssertNil(stored.range(of: Data([1, 2, 3, 4, 5, 6])))
    }

    func testCorruptArchiveAndPreferencesCannotBecomeHistory() throws {
        let suite = "gcu-history-test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let history = HojaObservedFirmwareHistory(defaults: defaults)
        var corrupt = try backup(rp: 1)
        corrupt[40] ^= 1
        XCTAssertThrowsError(try history.record(privateBackup: corrupt))
        defaults.set(Data("invalid".utf8), forKey: "gcu.observedFirmwarePairs.v1")
        XCTAssertTrue(try history.entries(for: backup(rp: 1)).isEmpty)
    }
}
