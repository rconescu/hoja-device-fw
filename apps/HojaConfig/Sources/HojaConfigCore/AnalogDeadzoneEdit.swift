import Foundation

// The HHL analog block v0x13 uses stick-radius units (2048 = full travel).
// These four offsets match analogConfig_s and the pinned official HHL layout.
// Editing one displayed percentage must preserve the exact raw bytes of the
// other fields, including sub-percent values and private calibration data.
public struct HojaDeadzonePercentages: Equatable, Sendable {
    public let leftCenter: Int
    public let rightCenter: Int
    public let leftEdge: Int
    public let rightEdge: Int

    public init(leftCenter: Int, rightCenter: Int, leftEdge: Int, rightEdge: Int) throws {
        let values = [leftCenter, rightCenter, leftEdge, rightEdge]
        guard values.allSatisfy({ (0...48).contains($0) }),
              leftCenter + leftEdge < 100,
              rightCenter + rightEdge < 100 else {
            throw HojaProtocolError.invalidState
        }
        self.leftCenter = leftCenter
        self.rightCenter = rightCenter
        self.leftEdge = leftEdge
        self.rightEdge = rightEdge
    }

    fileprivate var ordered: [Int] { [leftCenter, rightCenter, leftEdge, rightEdge] }
}

public struct HojaAnalogDeadzoneSnapshot: Sendable {
    private static let offsets = [682, 684, 688, 690]
    private static let analogVersion: UInt8 = 0x13
    private static let radius = 2048
    private static let maximumRaw = 983 // Rounded 48% of the stick radius.

    private let source: HojaBoundConfigurationBackup
    private let raw: [UInt16]
    public let percentages: HojaDeadzonePercentages

    public init(archive: Data) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let analog = source.blocks[.analog], analog.count == 1024,
              analog[0] == Self.analogVersion else {
            throw HojaProtocolError.invalidState
        }
        let raw = Self.offsets.map { offset in
            UInt16(analog[offset]) | UInt16(analog[offset + 1]) << 8
        }
        guard raw.allSatisfy({ $0 <= Self.maximumRaw }),
              Int(raw[0]) + Int(raw[2]) < Self.radius,
              Int(raw[1]) + Int(raw[3]) < Self.radius else {
            throw HojaProtocolError.invalidState
        }
        self.source = source
        self.raw = raw
        percentages = try HojaDeadzonePercentages(
            leftCenter: Self.percent(raw[0]), rightCenter: Self.percent(raw[1]),
            leftEdge: Self.percent(raw[2]), rightEdge: Self.percent(raw[3]))
    }

    public func targetArchive(_ desired: HojaDeadzonePercentages) throws -> Data {
        guard var analog = source.blocks[.analog] else { throw HojaProtocolError.invalidState }
        for (index, offset) in Self.offsets.enumerated() {
            if desired.ordered[index] != percentages.ordered[index] {
                let value = UInt16((desired.ordered[index] * Self.radius + 50) / 100)
                analog[offset] = UInt8(truncatingIfNeeded: value)
                analog[offset + 1] = UInt8(truncatingIfNeeded: value >> 8)
            }
        }
        var blocks = source.blocks
        blocks[.analog] = analog
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }

    private static func percent(_ value: UInt16) -> Int {
        (Int(value) * 100 + radius / 2) / radius
    }
}

// The manufacturer's curve is an offset-encoded exponent: 1...251 represents
// 0.50...3.00. Unset flash values are displayed as linear, but left intact
// until the owner explicitly changes that stick's curve.
public struct HojaAnalogCurves: Equatable, Sendable {
    public let leftHundredths: Int
    public let rightHundredths: Int

    public init(leftHundredths: Int, rightHundredths: Int) throws {
        guard (50...300).contains(leftHundredths),
              (50...300).contains(rightHundredths) else {
            throw HojaProtocolError.invalidState
        }
        self.leftHundredths = leftHundredths
        self.rightHundredths = rightHundredths
    }
}

public struct HojaAnalogCurveSnapshot: Sendable {
    private static let offsets = [696, 697]
    private let source: HojaBoundConfigurationBackup
    public let curves: HojaAnalogCurves

    public init(archive: Data) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let analog = source.blocks[.analog], analog.count == 1024,
              analog[0] == 0x13 else {
            throw HojaProtocolError.invalidState
        }
        func displayed(_ value: UInt8) throws -> Int {
            if value == 0 || value == 0xff { return 100 }
            guard (1...251).contains(value) else { throw HojaProtocolError.invalidState }
            return Int(value) + 49
        }
        curves = try HojaAnalogCurves(
            leftHundredths: displayed(analog[Self.offsets[0]]),
            rightHundredths: displayed(analog[Self.offsets[1]]))
        self.source = source
    }

    public func targetArchive(_ desired: HojaAnalogCurves) throws -> Data {
        guard var analog = source.blocks[.analog] else { throw HojaProtocolError.invalidState }
        let before = [curves.leftHundredths, curves.rightHundredths]
        let after = [desired.leftHundredths, desired.rightHundredths]
        for (index, offset) in Self.offsets.enumerated() where before[index] != after[index] {
            analog[offset] = UInt8(after[index] - 49)
        }
        var blocks = source.blocks
        blocks[.analog] = analog
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
