import Foundation

// Admission gate for optional writes over the separate authenticated service.
// The old .gctb archive contains settings and a firmware pair, but no device
// identity. A fresh two-pass .hjb2 read must match an exported private archive
// before an edit can be addressed to this controller.
public enum HojaSecureOptionalEdit {
    public static func turbo(profile: UInt8, setting: HojaTurboSetting,
                             exportedSettings: Data, liveSettings: Data,
                             exportedTurbo: Data, liveTurbo: HojaTurboSnapshot,
                             firmware: HojaFirmwarePair) throws -> HojaTurboEdit {
        let saved = try HojaBoundConfigurationBackup.decode(exportedSettings)
        let current = try HojaBoundConfigurationBackup.decode(liveSettings)
        guard exportedSettings == liveSettings, saved == current,
              current.firmware == firmware else {
            throw HojaProtocolError.invalidState
        }
        return try HojaTurboEdit(profile: profile, setting: setting,
                                 current: liveTurbo.settings, backup: exportedTurbo,
                                 rp2040: firmware.rp2040, esp32: firmware.esp32)
    }
}
