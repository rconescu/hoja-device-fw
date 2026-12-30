import GCUUSBBridge

// Descriptor presence is a recovery hint, not evidence that a flash write was
// interrupted or that a bootloader can restore a nonbooting application.
enum HojaUSBModePresence: Equatable {
    case normal
    case updater
    case absent
    case ambiguous
    case inconclusive

    static func classify(scanResult: Int32, normal: Int32, updater: Int32) -> Self {
        guard scanResult == 0, normal >= 0, updater >= 0 else { return .inconclusive }
        if normal > 1 || updater > 1 || (normal > 0 && updater > 0) { return .ambiguous }
        if updater == 1 { return .updater }
        if normal == 1 { return .normal }
        return .absent
    }

    static func scan() -> Self {
        var normal: Int32 = 0
        var updater: Int32 = 0
        let result = gcu_usb_scan_modes(&normal, &updater)
        return classify(scanResult: result, normal: normal, updater: updater)
    }

    var guidance: String {
        switch self {
        case .normal:
            "Leviathan is in normal USB mode (device name GCU 1). Read both firmware versions and export current private settings before any installation."
        case .updater:
            "Leviathan's GCU 1 Update interface is present. It may be intentional update mode or an interrupted RP2040 application write; the USB name alone cannot tell. Keep the cable and original USB port in place. Preserve the private backup and any resume receipt; use Leviathan Recovery for a reviewed resume. This app will not write or reboot it."
        case .absent:
            "No Leviathan-compatible GCU 1 or GCU 1 Update USB interface was found. This does not rule out ROM BOOTSEL, radio serial mode, a disconnected cable, or a nonbooting application."
        case .ambiguous:
            "More than one matching GCU USB mode was found. Disconnect other controllers before relying on this check."
        case .inconclusive:
            "USB device names could not be read reliably. Do not infer that update or recovery mode is absent."
        }
    }
}
