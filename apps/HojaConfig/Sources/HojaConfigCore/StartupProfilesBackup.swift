import CryptoKit
import Foundation

// Owner-local shortcut backup. It contains no pairing keys or calibration but
// is bound to the same controller and firmware pair as the active HHL export.
public enum HojaStartupProfilesBackup {
    private static let magicPrefix = Data([0x47, 0x43, 0x53, 0x43]) // GCSC

    public static func encode(settings: HojaStartupProfiles,
                              bound: HojaBoundConfigurationBackup) -> Data {
        var body = magicPrefix + Data([settings.wireVersion])
        for shift in stride(from: 0, through: 24, by: 8) {
            body.append(UInt8(truncatingIfNeeded: bound.firmware.rp2040 >> shift))
        }
        body.append(UInt8(truncatingIfNeeded: bound.firmware.esp32))
        body.append(UInt8(truncatingIfNeeded: bound.firmware.esp32 >> 8))
        body.append(bound.deviceMAC)
        body.append(settings.enabled)
        body.append(settings.targets)
        return body + Data(SHA256.hash(data: body))
    }

    public static func decode(_ archive: Data,
                              bound: HojaBoundConfigurationBackup,
                              active: UInt8, wireVersion: UInt8 = 1) throws -> HojaStartupProfiles {
        guard archive.count == 51, archive.prefix(4) == magicPrefix,
              archive[4] == wireVersion,
              archive[5] == UInt8(truncatingIfNeeded: bound.firmware.rp2040),
              archive[6] == UInt8(truncatingIfNeeded: bound.firmware.rp2040 >> 8),
              archive[7] == UInt8(truncatingIfNeeded: bound.firmware.rp2040 >> 16),
              archive[8] == UInt8(truncatingIfNeeded: bound.firmware.rp2040 >> 24),
              archive[9] == UInt8(truncatingIfNeeded: bound.firmware.esp32),
              archive[10] == UInt8(truncatingIfNeeded: bound.firmware.esp32 >> 8),
              Data(archive[11..<17]) == bound.deviceMAC,
              Data(SHA256.hash(data: archive.prefix(19))) == archive.suffix(32) else {
            throw HojaProtocolError.invalidState
        }
        return try HojaStartupProfiles(enabled: archive[17], targets: archive[18],
                                       active: active, wireVersion: wireVersion)
    }
}
