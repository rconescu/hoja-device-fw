// Only a uniquely named normal USB controller is eligible for an automatic
// read. Updater mode is a recovery hint and must never trigger a reboot.
struct HojaUSBAutoDiscovery {
    private(set) var last: HojaUSBModePresence = .absent

    mutating func observe(_ presence: HojaUSBModePresence) -> Bool {
        // A transient descriptor-read failure is not a detach event.
        guard presence != .inconclusive else { return false }
        let arrived = presence == .normal && last != .normal
        last = presence
        return arrived
    }
}
