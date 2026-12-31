import Foundation

/// B5/V5 output indices are report-format indices, not physical button IDs.
/// This conservative table mirrors the production firmware's reviewed output
/// policy; a firmware-side validator still has final authority over a write.
public enum HojaV5Mode: UInt8, CaseIterable, Sendable {
    case switchPro = 1, xinput, slippi, gameCube, n64, snes, steamInput
    case wiiNunchuk, wiiClassic, wiiSideways

    public var title: String {
        switch self {
        case .switchPro: "Switch compatibility"
        case .xinput: "XInput"
        case .slippi: "Slippi"
        case .gameCube: "GameCube"
        case .n64: "N64"
        case .snes: "SNES"
        case .steamInput: "Steam Input"
        case .wiiNunchuk: "Wii Remote + Nunchuk"
        case .wiiClassic: "Wii Classic"
        case .wiiSideways: "Wii Remote sideways"
        }
    }

    public var digitalCodes: Set<Int> {
        switch self {
        case .switchPro: Set(0...11).union([16, 17])
        case .xinput: Set(0...9).union([13, 14])
        case .slippi, .gameCube: Set(0...7).union([9, 10, 11])
        case .n64: Set(0...12)
        case .snes: Set(0...9)
        case .steamInput: Set(0...10).union([12, 14, 15, 16, 17, 26, 31])
        case .wiiNunchuk: Set(0...7).union([11, 12])
        case .wiiClassic: Set(0...7).union(17...24).union([27, 28])
        case .wiiSideways: Set(0...7)
        }
    }

    public var analogCodes: Set<Int> {
        switch self {
        case .switchPro: Set(18...25)
        case .xinput: Set(15...24)
        case .slippi, .gameCube: Set(12...21)
        case .n64: Set(14...17)
        case .snes, .wiiSideways: []
        case .steamInput: Set([11, 13]).union(27...30).union(32...35)
        case .wiiNunchuk: Set(13...16)
        case .wiiClassic: Set([25, 26]).union(32...39)
        }
    }

    private var remapMode: HojaRemapMode {
        switch self {
        case .switchPro: .switchPro
        case .xinput: .xinput
        case .slippi, .gameCube: .gamecube
        case .n64: .n64
        case .snes: .snes
        case .steamInput: .steam
        case .wiiNunchuk: .wiiUpright
        case .wiiClassic: .wiiClassic
        case .wiiSideways: .wiiSideways
        }
    }

    public var digitalOutputChoices: [HojaRemapOutput] {
        remapMode.outputChoices.filter { digitalCodes.contains($0.code) }
    }

    public var analogOutputChoices: [HojaRemapOutput] {
        remapMode.analogOutputChoices.filter { analogCodes.contains($0.code) }
    }

    public func isSupported(device: HojaDeviceCapabilities,
                            hardware: HojaUSBHardwareDetails) -> Bool {
        remapMode.isSupported(device: device, hardware: hardware)
    }

    private var dpadPairs: [(Int, Int)] {
        switch self {
        case .n64: [(6, 7), (8, 9)]
        case .wiiNunchuk, .wiiClassic, .wiiSideways:
            [(4, 5), (6, 7), (21, 22), (23, 24)]
        default: [(4, 5), (6, 7)]
        }
    }

    func permits(_ mask: UInt64) -> Bool {
        let allowed = digitalCodes.reduce(UInt64(0)) { $0 | (UInt64(1) << $1) }
        guard mask & ~allowed == 0 else { return false }
        return !dpadPairs.contains { a, b in
            mask & (UInt64(1) << a) != 0 && mask & (UInt64(1) << b) != 0
        }
    }

    var collidesWithLegacy: Bool {
        switch self {
        case .n64, .wiiNunchuk, .wiiClassic, .wiiSideways: false
        default: true
        }
    }
}

public struct HojaV5MacroStep: Equatable, Sendable {
    public let digitalMask: UInt64
    public let analogCode: UInt8
    public let analogValue: UInt16
    public let durationMs: UInt16

    public init(digitalMask: UInt64, analogCode: UInt8 = 0xFF,
                analogValue: UInt16 = 0, durationMs: UInt16) {
        self.digitalMask = digitalMask
        self.analogCode = analogCode
        self.analogValue = analogValue
        self.durationMs = durationMs
    }
}

public struct HojaV5MacroAssignment: Equatable, Sendable {
    public let profile: UInt8
    public let mode: HojaV5Mode
    public let triggerCode: UInt8
    public let steps: [HojaV5MacroStep]

    public init(profile: UInt8, mode: HojaV5Mode, triggerCode: UInt8,
                steps: [HojaV5MacroStep]) {
        self.profile = profile
        self.mode = mode
        self.triggerCode = triggerCode
        self.steps = steps
    }

    fileprivate func validate(legacy: [HojaFaceSequenceValue]) throws {
        guard (1...3).contains(profile),
              mode.digitalCodes.contains(Int(triggerCode)),
              (1...8).contains(steps.count),
              !(mode.collidesWithLegacy && !legacy[Int(profile)].steps.isEmpty) else {
            throw HojaProtocolError.invalidLength
        }
        var total = 0
        for step in steps {
            guard (20...500).contains(step.durationMs),
                  mode.permits(step.digitalMask),
                  (step.analogCode == 0xFF && step.analogValue == 0) ||
                    (mode.analogCodes.contains(Int(step.analogCode)) &&
                     step.analogValue <= 4095) else {
                throw HojaProtocolError.invalidLength
            }
            total += Int(step.durationMs)
        }
        guard total <= 2000 else { throw HojaProtocolError.invalidLength }
    }
}

public struct HojaV5MacroRecord: Equatable, Sendable {
    private static let headerLength = 156
    private static let entryLength = 108
    public let legacy: [HojaFaceSequenceValue]
    public let assignments: [HojaV5MacroAssignment]

    public init(legacy: [HojaFaceSequenceValue], assignments: [HojaV5MacroAssignment]) throws {
        guard legacy.count == 4, assignments.count <= 8 else {
            throw HojaProtocolError.invalidLength
        }
        for index in 0..<4 { _ = try legacy[index].encode(profile: UInt8(index)) }
        var keys = Set<String>()
        for assignment in assignments {
            try assignment.validate(legacy: legacy)
            let key = "\(assignment.profile):\(assignment.mode.rawValue):\(assignment.triggerCode)"
            guard keys.insert(key).inserted else { throw HojaProtocolError.invalidLength }
        }
        self.legacy = legacy
        self.assignments = assignments
    }

    public func replacingAssignment(at index: Int?, with value: HojaV5MacroAssignment)
        throws -> Self {
        var next = assignments
        if let index {
            guard next.indices.contains(index) else { throw HojaProtocolError.invalidLength }
            next[index] = value
        } else {
            guard next.count < 8 else { throw HojaProtocolError.invalidLength }
            next.append(value)
        }
        return try Self(legacy: legacy, assignments: next)
    }

    public func removingAssignment(at index: Int) throws -> Self {
        guard assignments.indices.contains(index) else {
            throw HojaProtocolError.invalidLength
        }
        var next = assignments
        next.remove(at: index)
        return try Self(legacy: legacy, assignments: next)
    }

    public static func decode(_ bytes: Data) throws -> Self {
        guard HojaFaceSequenceV5SnapshotReader.validRecord(bytes) else {
            throw HojaProtocolError.invalidLength
        }
        var legacy: [HojaFaceSequenceValue] = []
        for index in 0..<4 {
            let start = 8 + index * 36
            legacy.append(try HojaFaceSequenceValue.decode(
                Data(bytes[start..<(start + 36)]), profile: UInt8(index)))
        }
        var assignments: [HojaV5MacroAssignment] = []
        for index in 0..<Int(bytes[152]) {
            let start = headerLength + index * entryLength
            guard let mode = HojaV5Mode(rawValue: bytes[start + 1]),
                  (1...8).contains(bytes[start + 3]) else {
                throw HojaProtocolError.invalidLength
            }
            var steps: [HojaV5MacroStep] = []
            for stepIndex in 0..<Int(bytes[start + 3]) {
                let at = start + 4 + stepIndex * 13
                let mask = read64(bytes, at: at)
                steps.append(.init(digitalMask: mask, analogCode: bytes[at + 8],
                                   analogValue: read16(bytes, at: at + 9),
                                   durationMs: read16(bytes, at: at + 11)))
            }
            assignments.append(.init(profile: bytes[start], mode: mode,
                                     triggerCode: bytes[start + 2], steps: steps))
        }
        let record = try Self(legacy: legacy, assignments: assignments)
        guard try record.encode() == bytes else { throw HojaProtocolError.invalidLength }
        return record
    }

    public func encode() throws -> Data {
        var bytes = Data([0x46, 0x45, 0x53, 0x51, 5, 0, 0, 0])
        for index in 0..<4 { bytes.append(try legacy[index].encode(profile: UInt8(index))) }
        bytes.append(contentsOf: [UInt8(assignments.count), 0, 0, 0])
        for assignment in assignments {
            bytes.append(contentsOf: [assignment.profile, assignment.mode.rawValue,
                                      assignment.triggerCode, UInt8(assignment.steps.count)])
            for step in assignment.steps {
                append64(step.digitalMask, to: &bytes)
                bytes.append(step.analogCode)
                append16(step.analogValue, to: &bytes)
                append16(step.durationMs, to: &bytes)
            }
            for _ in assignment.steps.count..<8 {
                append64(0, to: &bytes)
                bytes.append(0xFF)
                append16(0, to: &bytes)
                append16(0, to: &bytes)
            }
        }
        return bytes
    }

    private static func read16(_ bytes: Data, at index: Int) -> UInt16 {
        UInt16(bytes[index]) | UInt16(bytes[index + 1]) << 8
    }

    private static func read64(_ bytes: Data, at index: Int) -> UInt64 {
        (0..<8).reduce(UInt64(0)) { $0 | UInt64(bytes[index + $1]) << ($1 * 8) }
    }

    private func append16(_ value: UInt16, to bytes: inout Data) {
        bytes.append(UInt8(truncatingIfNeeded: value))
        bytes.append(UInt8(truncatingIfNeeded: value >> 8))
    }

    private func append64(_ value: UInt64, to bytes: inout Data) {
        for shift in stride(from: 0, through: 56, by: 8) {
            bytes.append(UInt8(truncatingIfNeeded: value >> shift))
        }
    }
}
