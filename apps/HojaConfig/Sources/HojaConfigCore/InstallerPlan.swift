import Foundation

// Pair names are only UI choices. The bundled Python installer remains the
// authority for image, recovery-kit and compatibility verification.
public struct HojaInstallerPlan: Equatable, Sendable {
    public let source: String
    public let target: String
    public let reinstall: Bool

    public init(source: String, target: String, available: [String],
                reinstall: Bool = false) throws {
        guard available.contains(source), available.contains(target),
              Self.validName(source), Self.validName(target),
              !reinstall || source == target else {
            throw HojaProtocolError.invalidState
        }
        self.source = source
        self.target = target
        self.reinstall = reinstall
    }

    public var arguments: [String] {
        ["--from-pair", source, "--to-pair", target] + (reinstall ? ["--reinstall"] : [])
    }

    // An identical pair is a read-only check unless the owner explicitly
    // requests a two-processor reinstall plan. Execution remains separately gated.
    public var requestsFirmwareChange: Bool { source != target || reinstall }

    public static func availablePairs(in data: Data) throws -> [String] {
        guard data.count <= 256 * 1024,
              let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              manifest["hardware"] as? String == "GCU-R4K",
              let pairs = manifest["pairs"] as? [[String: Any]],
              !pairs.isEmpty, pairs.count <= 16 else {
            throw HojaProtocolError.invalidLength
        }
        let names = pairs.compactMap { $0["name"] as? String }
        guard names.count == pairs.count, Set(names).count == names.count,
              names.allSatisfy(validName) else {
            throw HojaProtocolError.invalidState
        }
        return names
    }

    // The owner package declares both versions for every named image pair.
    // Names alone are not proof that the connected controller has that pair.
    public static func versionedPairs(in data: Data) throws -> [String: HojaFirmwarePair] {
        let names = try availablePairs(in: data)
        guard let manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = manifest["pairs"] as? [[String: Any]] else {
            throw HojaProtocolError.invalidLength
        }
        var result: [String: HojaFirmwarePair] = [:]
        for (name, entry) in zip(names, entries) {
            guard let rp = entry["rp2040"] as? [String: Any],
                  let radio = entry["esp32"] as? [String: Any],
                  let rpVersion = rp["version"] as? Int,
                  rpVersion > 0, rpVersion <= Int(UInt32.max),
                  let radioString = radio["version"] as? String,
                  radioString.hasPrefix("0x"),
                  let radioVersion = UInt16(radioString.dropFirst(2), radix: 16),
                  radioVersion != 0 else {
                throw HojaProtocolError.invalidState
            }
            result[name] = HojaFirmwarePair(rp2040: UInt32(rpVersion),
                                            esp32: radioVersion)
        }
        return result
    }

    public static func sourceMatchesConnected(_ source: String,
                                              versions: [String: HojaFirmwarePair],
                                              connected: HojaFirmwarePair?) -> Bool {
        guard let connected else { return true } // Offline plan still needs owner confirmation.
        return versions[source] == connected
    }

    /// An attached controller must match an exact package pair before the
    /// app can name it as the source. Offline planning may start with the
    /// package's first pair, but a mismatch never silently falls back to it.
    public static func suggestedSource(_ names: [String],
                                       versions: [String: HojaFirmwarePair],
                                       connected: HojaFirmwarePair?) -> String? {
        guard let connected else { return names.first }
        return names.first { versions[$0] == connected }
    }

    private static func validName(_ name: String) -> Bool {
        guard let first = name.utf8.first, name.utf8.count <= 64,
              (first >= 65 && first <= 90) || (first >= 97 && first <= 122) ||
              (first >= 48 && first <= 57) else { return false }
        return name.utf8.allSatisfy {
            ($0 >= 65 && $0 <= 90) || ($0 >= 97 && $0 <= 122) ||
            ($0 >= 48 && $0 <= 57) || $0 == 45
        }
    }
}
