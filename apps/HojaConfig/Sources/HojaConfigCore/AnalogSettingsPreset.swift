import Foundation

/// App-local copy of a manufacturer's per-input analog behavior fields.
/// Output destinations are deliberately excluded so paste cannot silently
/// remap a different physical control.
public struct HojaAnalogSettingsPreset: Equatable, Sendable {
    public let mode: UInt8
    public let threshold: Int
    public let staticOutput: Int

    public init(mode: UInt8, threshold: Int, staticOutput: Int) throws {
        guard mode <= 2, (128...3968).contains(threshold),
              (0...4096).contains(staticOutput) else {
            throw HojaProtocolError.invalidLength
        }
        self.mode = mode
        self.threshold = threshold
        self.staticOutput = staticOutput
    }

    public func buttonBehavior() throws -> HojaAnalogButtonBehavior {
        guard let behavior = HojaAnalogButtonBehavior(rawValue: mode) else {
            throw HojaProtocolError.invalidState
        }
        return behavior
    }

    public func analogBehavior(minimumOutput: Int) throws -> HojaAnalogOutputBehavior {
        guard let behavior = HojaAnalogOutputBehavior(rawValue: mode),
              staticOutput >= minimumOutput else {
            throw HojaProtocolError.invalidState
        }
        return behavior
    }
}
