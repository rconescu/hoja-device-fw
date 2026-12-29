import Foundation

/// Verifies the controller and every manufacturer settings block after a
/// guided firmware installation. This is an observation, not a recovery or
/// proof that an installation completed if the controller cannot enumerate.
public struct HojaPostInstallVerification: Sendable {
    public enum Result: Equatable, Sendable {
        case verified
        case firmwareMismatch(observed: HojaFirmwarePair)
        case differentController
        case settingsChanged([HojaConfigBlock])
    }

    public let target: HojaFirmwarePair
    private let before: HojaBoundConfigurationBackup

    public init(sourceBackup: Data, target: HojaFirmwarePair) throws {
        before = try HojaBoundConfigurationBackup.decode(sourceBackup)
        guard target.rp2040 != 0, target.esp32 != 0 else {
            throw HojaProtocolError.invalidState
        }
        self.target = target
    }

    public func verify(postInstallBackup: Data) throws -> Result {
        let after = try HojaBoundConfigurationBackup.decode(postInstallBackup)
        guard after.deviceMAC == before.deviceMAC else { return .differentController }
        guard after.firmware == target else {
            return .firmwareMismatch(observed: after.firmware)
        }
        let changed = HojaConfigBlock.allCases.filter {
            before.blocks[$0] != after.blocks[$0]
        }
        return changed.isEmpty ? .verified : .settingsChanged(changed)
    }
}
