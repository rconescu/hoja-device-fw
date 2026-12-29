import CryptoKit
import Foundation

/// Local USB observations only. An entry does not prove that a past package
/// remains available, nor that an update succeeded. No settings or raw device
/// address are saved in preferences.
public struct HojaObservedFirmwareHistory {
    public struct Entry: Codable, Equatable, Sendable {
        public let deviceID: String
        public let rp2040: UInt32
        public let esp32: UInt16
        public let observedAt: Date

        public var pair: HojaFirmwarePair {
            HojaFirmwarePair(rp2040: rp2040, esp32: esp32)
        }
    }

    private let defaults: UserDefaults
    private let key = "gcu.observedFirmwarePairs.v1"
    private let limit = 12

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func entries(for privateBackup: Data) throws -> [Entry] {
        let identity = try Self.identity(for: privateBackup)
        return allEntries.filter { $0.deviceID == identity }
    }

    @discardableResult
    public func record(privateBackup: Data, at date: Date = Date()) throws -> [Entry] {
        let backup = try HojaBoundConfigurationBackup.decode(privateBackup)
        let identity = Self.hash(backup.deviceMAC)
        guard date.timeIntervalSince1970.isFinite, date.timeIntervalSince1970 >= 0 else {
            throw HojaProtocolError.invalidState
        }
        let entry = Entry(deviceID: identity, rp2040: backup.firmware.rp2040,
                          esp32: backup.firmware.esp32, observedAt: date)
        let prior = allEntries.filter {
            !($0.deviceID == identity && $0.pair == entry.pair)
        }
        let updated = Array(([entry] + prior).prefix(limit))
        defaults.set(try JSONEncoder().encode(updated), forKey: key)
        return updated.filter { $0.deviceID == identity }
    }

    private var allEntries: [Entry] {
        guard let bytes = defaults.data(forKey: key), bytes.count <= 8192,
              let entries = try? JSONDecoder().decode([Entry].self, from: bytes),
              entries.count <= limit,
              entries.allSatisfy({
                  $0.deviceID.count == 64 &&
                  $0.deviceID.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) &&
                  $0.rp2040 != 0 && $0.esp32 != 0 &&
                  $0.observedAt.timeIntervalSince1970.isFinite
              }) else { return [] }
        return entries
    }

    private static func identity(for archive: Data) throws -> String {
        hash(try HojaBoundConfigurationBackup.decode(archive).deviceMAC)
    }

    private static func hash(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
}
