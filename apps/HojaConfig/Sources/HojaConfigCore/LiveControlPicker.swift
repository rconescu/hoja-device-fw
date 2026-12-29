import Foundation

/// Selects one fitted control from the manufacturer's raw USB input stream.
/// A neutral sample is required before a press so a button held while entering
/// USB mode cannot be mistaken for a new selection. System Power/HOME inputs
/// remain visible in the tester but are not selectable for remapping.
public struct HojaLiveControlPicker: Sendable {
    private var armed = false

    public init() {}

    public mutating func observe(_ report: HojaLiveInputReport) -> GCUVisualControl? {
        guard report.mode == .raw else { return nil }
        var pressed = GCUVisualControl.allCases.filter {
            $0.gcuConfigurationInputCode != nil && $0.isPressed(in: report)
        }
        // Travel alone may be the only signal for an analog trigger; ignore
        // the lower half of its range to avoid selecting from idle noise.
        if report.triggerTravel.count == 2 {
            if report.triggerTravel[0] > 64 && !pressed.contains(.leftTrigger) {
                pressed.append(.leftTrigger)
            }
            if report.triggerTravel[1] > 64 && !pressed.contains(.rightTrigger) {
                pressed.append(.rightTrigger)
            }
        }
        if pressed.isEmpty {
            armed = true
            return nil
        }
        guard armed, pressed.count == 1 else {
            armed = false
            return nil
        }
        armed = false
        return pressed[0]
    }
}
