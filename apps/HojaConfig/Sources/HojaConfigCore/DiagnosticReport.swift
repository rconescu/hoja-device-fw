import Foundation

// Owner-shareable diagnostic summary. Never include a Bluetooth address,
// pairing token, host record, calibration block, or live button history.
public struct HojaDiagnosticReport: Encodable, Sendable {
    public let schema = 1
    public let capturedUTC: String
    public let rp2040: UInt32
    public let esp32: UInt16
    public let mechanicalTriggers: Bool
    public let joybus: Bool
    public let snes: Bool
    public let axisInversionAllowed: Bool
    public let batteryPercent: UInt8?
    public let charging: Bool?
    public let chargeComplete: Bool?
    public let configurationIntervalUnits: UInt16?
    public let configurationMTU: UInt16?
    public let configurationReportsPerSecond: Double?

    public init(captured: Date, firmware: HojaFirmwarePair,
                hardware: HojaDeviceCapabilities,
                analog: HojaAnalogHardwareCapabilities?,
                input: HojaLiveInputReport?,
                link: HojaLinkInfo?, reportsPerSecond: Double?) throws {
        if let reportsPerSecond {
            guard reportsPerSecond.isFinite,
                  (0...1000).contains(reportsPerSecond) else {
                throw HojaProtocolError.invalidState
            }
        }
        capturedUTC = ISO8601DateFormatter().string(from: captured)
        rp2040 = firmware.rp2040
        esp32 = firmware.esp32
        mechanicalTriggers = hardware.mechanicalTriggers
        joybus = hardware.joybus
        snes = hardware.snes
        axisInversionAllowed = analog?.invertAllowed ?? false
        batteryPercent = input?.batteryPercent
        charging = input?.charging
        chargeComplete = input?.chargeComplete
        configurationIntervalUnits = link?.intervalUnits
        configurationMTU = link?.mtu
        configurationReportsPerSecond = reportsPerSecond
    }

    public func encode() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }
}
