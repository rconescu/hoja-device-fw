import Foundation

/// Owner-local appearance choices. Color samples are screen approximations, not
/// manufacturer pigment specifications and never change controller settings.
public enum GCUHousing: String, CaseIterable, Identifiable, Sendable {
    case emeraldBlue, fireRed, spiceOrange, indigo, boneWhite
    case symphonicGreen, charcoalBlack, custom

    public var id: Self { self }
    public var isOfficial: Bool { self != .custom }
    public var title: String {
        switch self {
        case .emeraldBlue: "Emerald Blue"
        case .fireRed: "Fire Red"
        case .spiceOrange: "Spice Orange"
        case .indigo: "Indigo"
        case .boneWhite: "Bone White"
        case .symphonicGreen: "Symphonic Green"
        case .charcoalBlack: "Charcoal Black"
        case .custom: "Custom appearance"
        }
    }
    public var approximateHex: UInt32 {
        switch self {
        case .emeraldBlue: 0x079FA5
        case .fireRed: 0xAD343A
        case .spiceOrange: 0xCF7134
        case .indigo: 0x514F88
        case .boneWhite: 0xD9D3C5
        case .symphonicGreen: 0x62947E
        case .charcoalBlack: 0x393E48
        case .custom: 0x667386
        }
    }
}

/// Physical grouping from GCU-R4K main.c. There is no C-stick, D-pad, or
/// trigger LED group; the Power LED is also the notification LED.
public enum GCULEDGroup: Int, CaseIterable, Identifiable, Sendable {
    case leftStick, a, b, x, y, power
    public var id: Int { rawValue }
    public var title: String {
        switch self {
        case .leftStick: "Left-stick ring"
        case .a: "A"
        case .b: "B"
        case .x: "X"
        case .y: "Y"
        case .power: "Power indicator"
        }
    }
    public var physicalIndices: [Int] {
        switch self {
        case .leftStick: [0, 1, 2, 3]
        case .a: [7]
        case .b: [5]
        case .x: [8]
        case .y: [6]
        case .power: [4]
        }
    }
    public var defaultHex: UInt32 {
        switch self {
        case .leftStick, .power: 0xB4B4B4
        case .a: 0x06FE23
        case .b: 0xF26050
        case .x: 0x0E86E1
        case .y: 0xE1FF00
        }
    }
}

public enum GCUVisualControl: String, CaseIterable, Identifiable, Sendable {
    case leftStick, cStick, dPadUp, dPadDown, dPadLeft, dPadRight
    case a, b, x, y, plus, minus
    case home, capture, power, zl, zr, leftTrigger, rightTrigger

    public var id: Self { self }
    public var title: String {
        switch self {
        case .leftStick: "Left stick"
        case .cStick: "C-stick"
        case .dPadUp: "D-pad Up"
        case .dPadDown: "D-pad Down"
        case .dPadLeft: "D-pad Left"
        case .dPadRight: "D-pad Right"
        case .a: "A"
        case .b: "B"
        case .x: "X"
        case .y: "Y"
        case .plus: "Plus"
        case .minus: "Minus"
        case .home: "Home"
        case .capture: "Capture"
        case .power: "Power"
        case .zl: "ZL"
        case .zr: "ZR"
        case .leftTrigger: "Left trigger"
        case .rightTrigger: "Right trigger"
        }
    }
    public var ledGroup: GCULEDGroup? {
        switch self {
        case .leftStick: .leftStick
        case .a: .a
        case .b: .b
        case .x: .x
        case .y: .y
        case .power: .power
        default: nil
        }
    }
    public var canAutomate: Bool { [.a, .b, .x, .y].contains(self) }
    public var isFaceButton: Bool { [.a, .b, .x, .y].contains(self) }
    public var digitalInput: HojaSwitchDigitalInput? {
        switch self {
        case .dPadUp: .up
        case .dPadDown: .down
        case .dPadLeft: .left
        case .dPadRight: .right
        case .zl: .leftShoulder
        case .zr: .rightShoulder
        case .plus: .plus
        case .minus: .minus
        default: nil
        }
    }
    public var canMapInApp: Bool { isFaceButton || digitalInput != nil }
    /// GCU-R4K physical input slot. Stick selection targets the positive axis;
    /// trigger selection targets analog travel. HOME and Power are protected.
    public var gcuConfigurationInputCode: Int? {
        switch self {
        case .a: 0
        case .x: 1
        case .b: 2
        case .y: 3
        case .dPadUp: 4
        case .dPadDown: 5
        case .dPadLeft: 6
        case .dPadRight: 7
        case .zl: 8
        case .zr: 9
        case .leftTrigger: 11
        case .rightTrigger: 13
        case .plus: 18
        case .minus: 19
        case .capture: 21
        case .leftStick: 27
        case .cStick: 32
        case .home, .power: nil
        }
    }
    public var isAnalog: Bool {
        [.leftStick, .cStick, .leftTrigger, .rightTrigger].contains(self)
    }

    /// Analog travel from the manufacturer's raw USB report. This is separate
    /// from the mechanical trigger click and from configured RGB lighting.
    public func triggerTravelFraction(in report: HojaLiveInputReport?) -> Double? {
        guard let report, report.mode == .raw,
              report.triggerTravel.count == 2 else { return nil }
        switch self {
        case .leftTrigger: return Double(report.triggerTravel[0]) / 127
        case .rightTrigger: return Double(report.triggerTravel[1]) / 127
        default: return nil
        }
    }

    /// Manufacturer raw input names, kept separate from configured RGB colors.
    public func isPressed(in report: HojaLiveInputReport?) -> Bool {
        guard let report, report.mode == .raw else { return false }
        let name: String
        switch self {
        case .a: name = "South"
        case .b: name = "West" // GCU board wiring, not face-button geometry.
        case .x: name = "East"
        case .y: name = "North"
        case .dPadUp: name = "Up"
        case .dPadDown: name = "Down"
        case .dPadLeft: name = "Left"
        case .dPadRight: name = "Right"
        case .zl: name = "ZL"
        case .zr: name = "ZR"
        case .leftTrigger: name = "L click"
        case .rightTrigger: name = "R click"
        case .leftStick: name = "Left stick click"
        case .cStick: name = "C-stick click"
        case .plus: name = "Start"
        case .minus: name = "Select"
        case .home: name = "HOME"
        case .capture: name = "Share"
        case .power: name = "Misc 3"
        }
        return report.pressedInputs.contains(name)
    }
}

public enum GCUAppearanceColor {
    public static func parse(_ text: String) -> UInt32? {
        let value = text.hasPrefix("#") ? String(text.dropFirst()) : text
        guard value.count == 6, value.allSatisfy({ $0.isHexDigit }) else { return nil }
        return UInt32(value, radix: 16)
    }
    public static func hex(_ value: UInt32) -> String {
        String(format: "%06X", value & 0xFFFFFF)
    }
}

/// The controller uses a 12-bit brightness scalar and 300...5000 ms speed.
/// This is a visual estimate of its fade, not a measured LED output curve.
public enum GCULightingPreview {
    /// Matches rgb_rules_pick_snapshot: the first highest-priority rule wins.
    /// These are simulated context bits, never a claim about the live console.
    public static func colors(base: [UInt32], rules: [HojaRGBRule],
                              profile: Int, context: UInt32) -> [UInt32] {
        guard base.count == GCULEDGroup.allCases.count, (0..<4).contains(profile) else {
            return base
        }
        return GCULEDGroup.allCases.map { group in
            var best: HojaRGBRule?
            for rule in rules where rule.isValid &&
                rule.profileMask & (1 << profile) != 0 &&
                (rule.group == 0xFF || Int(rule.group) == group.rawValue) &&
                context & rule.whenAll == rule.whenAll && context & rule.whenNone == 0 {
                if let current = best {
                    if rule.priority > current.priority { best = rule }
                } else {
                    best = rule
                }
            }
            return best?.rgb ?? base[group.rawValue]
        }
    }

    public static func intensity(brightness: Int, speedMs: Int,
                                 breathing: Bool, elapsedSeconds: Double) -> Double {
        let level = Double(min(max(brightness, 0), 4096)) / 4096
        guard breathing else { return level }
        let period = Double(min(max(speedMs, 300), 5000)) / 1000
        let phase = elapsedSeconds / period * 2 * Double.pi
        return level * (0.18 + 0.82 * (1 - cos(phase)) / 2)
    }
}
