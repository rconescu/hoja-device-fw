import Foundation

/// The manufacturer gamepad block retains one address per legacy wireless
/// mode. An address is not proof that the separate key or radio bond exists.
public struct HojaLegacyHostStatus: Equatable, Sendable {
    public let switchAddressSaved: Bool
    public let steamAddressSaved: Bool
    public let wiiAddressSaved: Bool

    public init(archive: Data) throws {
        let snapshot = try HojaBoundConfigurationBackup.decode(archive)
        guard let gamepad = snapshot.blocks[.gamepad], gamepad.count == 64,
              gamepad[0] == 0x14 else { throw HojaProtocolError.invalidState }
        // Mirror the production FLOSS test for an uninitialized stored
        // identity. Never expose the address bytes in this value or the UI.
        func saved(_ offset: Int) -> Bool {
            let first = gamepad[offset]
            let second = gamepad[offset + 1]
            return !(first == 0 && second == 0) &&
                   !(first == 0xFF && second == 0xFF)
        }
        switchAddressSaved = saved(24)
        steamAddressSaved = saved(30)
        wiiAddressSaved = saved(39)
    }
}
