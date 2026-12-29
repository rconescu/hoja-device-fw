import Foundation

// webusb.c emits this exact 64-byte report every 8 ms while a configuration
// transport owns the stream. Samples are diagnostic, not gameplay telemetry.
public struct HojaLiveInputReport: Equatable, Sendable {
    public enum Mode: UInt8, CaseIterable, Identifiable, Sendable {
        case joysticks = 254
        case raw = 255

        public var id: UInt8 { rawValue }
        public var title: String { self == .raw ? "Buttons and triggers" : "Sticks before and after deadzone" }
        public var request: Data { Data([0x05, 0, rawValue]) }
    }

    public let mode: Mode
    public let charging: Bool
    public let chargeComplete: Bool
    public let batteryPercent: UInt8?
    public let acceleration: [Int16]
    public let gyro: [Int16]
    public let pressedInputs: [String]
    public let activeCodes: [Int]
    public let triggerTravel: [UInt8]
    public let focusedValue: UInt16?
    public let focusedPressed: Bool?
    public let sticksBeforeDeadzone: [UInt16]
    public let sticksAfterDeadzone: [UInt16]

    private static let names = [
        "South", "East", "West", "North", "Up", "Down", "Left", "Right",
        "ZL", "ZR", "L click", "L travel", "R click", "R travel",
        "Left paddle 1", "Right paddle 1", "Left paddle 2", "Right paddle 2",
        "Start", "Select", "HOME", "Share", "Misc 3", "Misc 4",
        "Touch 1", "Touch 2", "Left stick click", "Left stick right",
        "Left stick left", "Left stick up", "Left stick down", "C-stick click",
        "C-stick right", "C-stick left", "C-stick up", "C-stick down"
    ]

    public init(_ data: Data) throws {
        guard data.count == 64, let mode = Mode(rawValue: data[0]),
              data[1] & 0xFC == 0, data[2] <= 100 || data[2] == 0xFF else {
            throw HojaProtocolError.invalidLength
        }
        self.mode = mode
        charging = data[1] & 1 != 0
        chargeComplete = data[1] & 2 != 0
        batteryPercent = data[2] == 0xFF ? nil : data[2]
        func signedLE(_ at: Int) -> Int16 {
            Int16(bitPattern: UInt16(data[at]) | UInt16(data[at + 1]) << 8)
        }
        func unsignedBE(_ at: Int) -> UInt16 {
            UInt16(data[at]) << 8 | UInt16(data[at + 1])
        }
        acceleration = [3, 5, 7].map(signedLE)
        gyro = [9, 11, 13].map(signedLE)
        if mode == .raw {
            let focused = UInt16(data[15] & 0x7F) << 8 | UInt16(data[16])
            focusedValue = focused <= 4095 ? focused : nil
            focusedPressed = focused <= 4095 ? data[15] & 0x80 != 0 : nil
            activeCodes = Self.names.indices.filter { data[17 + $0] & 0x80 != 0 }
            pressedInputs = activeCodes.map { Self.names[$0] }
            triggerTravel = [data[17 + 11] & 0x7F, data[17 + 13] & 0x7F]
            sticksBeforeDeadzone = []
            sticksAfterDeadzone = []
        } else {
            focusedValue = nil
            focusedPressed = nil
            pressedInputs = []
            activeCodes = []
            triggerTravel = []
            sticksBeforeDeadzone = [15, 17, 19, 21].map(unsignedBE)
            sticksAfterDeadzone = [23, 25, 27, 29].map(unsignedBE)
            guard sticksBeforeDeadzone.allSatisfy({ $0 <= 4095 }),
                  sticksAfterDeadzone.allSatisfy({ $0 <= 4095 }) else {
                throw HojaProtocolError.invalidState
            }
        }
    }
}
