import Foundation

// The manufacturer calibration command resets response curves to linear.
// This transaction restores the owner's previous curve bytes before SAVE_ALL.
public struct HojaStickCalibration {
    public enum Phase {
        case preflight, awaitingStart, sampling, awaitingStop, checkingAnalog
        case stagingCurves, checkingStaged, awaitingSave, verifying, complete
    }

    public private(set) var phase: Phase = .preflight
    private let sourceArchive: Data
    private let source: HojaBoundConfigurationBackup
    private var firstAnalog: Data?
    private var desiredAnalog: Data?

    private static let slotStarts = [10, 346]
    private static let exponentOffsets = [696, 697]

    public init(currentArchive: Data) throws {
        source = try HojaBoundConfigurationBackup.decode(currentArchive)
        guard let analog = source.blocks[.analog], analog.count == 1024,
              analog[0] == 0x13 else {
            throw HojaProtocolError.invalidState
        }
        sourceArchive = currentArchive
    }

    public mutating func acceptPreflight(first: [HojaConfigBlock: Data],
                                         second: [HojaConfigBlock: Data]) throws {
        guard phase == .preflight,
              try HojaBoundConfigurationBackup.capture(first: first, second: second,
                                                        firmware: source.firmware) == sourceArchive else {
            throw HojaProtocolError.invalidState
        }
        phase = .awaitingStart
    }

    public var startCommand: Data? {
        phase == .awaitingStart ? Data([4, HojaConfigBlock.analog.rawValue, 1, 0xff]) : nil
    }

    public mutating func acceptStartReply(_ packet: Data) throws {
        guard phase == .awaitingStart,
              packet == Data([4, HojaConfigBlock.analog.rawValue, 1, 1]) else {
            throw HojaProtocolError.invalidState
        }
        phase = .sampling
    }

    public mutating func beginFinish() throws -> Data {
        guard phase == .sampling else { throw HojaProtocolError.invalidState }
        phase = .awaitingStop
        return Data([4, HojaConfigBlock.analog.rawValue, 2, 0xff])
    }

    public mutating func acceptStopReply(_ packet: Data) throws {
        guard phase == .awaitingStop,
              packet == Data([4, HojaConfigBlock.analog.rawValue, 2, 1]) else {
            throw HojaProtocolError.invalidState
        }
        phase = .checkingAnalog
    }

    public mutating func acceptAnalogRead(_ bytes: Data) throws {
        guard phase == .checkingAnalog, let old = source.blocks[.analog],
              bytes.count == old.count, bytes[0] == 0x13, bytes[1] == 1,
              Self.exponentOffsets.allSatisfy({ bytes[$0] == 51 }) else {
            throw HojaProtocolError.invalidState
        }
        for index in bytes.indices {
            if index == 1 || Self.exponentOffsets.contains(index) { continue }
            if (2..<10).contains(index) {
                guard bytes[index] & 1 == old[index] & 1 || index % 2 == 1 else {
                    throw HojaProtocolError.invalidState
                }
                continue
            }
            if Self.slotStarts.contains(where: { base in
                (0..<16).contains(where: { slot in
                    (base + slot * 21 + 12 ..< base + slot * 21 + 16).contains(index)
                })
            }) { continue }
            guard bytes[index] == old[index] else { throw HojaProtocolError.invalidState }
        }
        for offset in stride(from: 2, to: 10, by: 2) {
            let packed = UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8
            guard packed >> 1 <= 4095 else { throw HojaProtocolError.invalidState }
        }
        for base in Self.slotStarts {
            var enabled = 0
            for slot in 0..<16 {
                let offset = base + slot * 21
                let raw = UInt32(bytes[offset + 12]) | UInt32(bytes[offset + 13]) << 8 |
                          UInt32(bytes[offset + 14]) << 16 | UInt32(bytes[offset + 15]) << 24
                let distance = Float(bitPattern: raw)
                guard distance.isFinite, distance >= 0, distance <= 4095 else {
                    throw HojaProtocolError.invalidState
                }
                if bytes[offset + 20] != 0 {
                    enabled += 1
                    guard distance > 400 else { throw HojaProtocolError.invalidState }
                }
            }
            guard enabled > 0 else { throw HojaProtocolError.invalidState }
        }
        if let firstAnalog {
            guard bytes == firstAnalog else { throw HojaProtocolError.invalidState }
            var desired = bytes
            for offset in Self.exponentOffsets { desired[offset] = old[offset] }
            desiredAnalog = desired
            phase = desired == bytes ? .awaitingSave : .stagingCurves
        } else {
            firstAnalog = bytes
        }
    }

    public func curveRestorePackets() throws -> [Data] {
        guard phase == .stagingCurves, let desiredAnalog else {
            throw HojaProtocolError.invalidState
        }
        return try HojaBlockWriter.packets(block: .analog, bytes: desiredAnalog)
    }

    public mutating func didSendCurveRestore() throws {
        guard phase == .stagingCurves else { throw HojaProtocolError.invalidState }
        phase = .checkingStaged
    }

    public mutating func acceptStagedRead(_ bytes: Data) throws {
        guard phase == .checkingStaged, bytes == desiredAnalog else {
            throw HojaProtocolError.invalidState
        }
        phase = .awaitingSave
    }

    public var saveCommand: Data? {
        phase == .awaitingSave ? HojaBlockWriter.saveAll : nil
    }

    public mutating func acceptSaveReply(_ packet: Data) throws {
        guard phase == .awaitingSave,
              packet == Data([4, HojaConfigBlock.gamepad.rawValue, 0xff, 1]) else {
            throw HojaProtocolError.invalidState
        }
        phase = .verifying
    }

    public mutating func acceptFinalReads(first: [HojaConfigBlock: Data],
                                          second: [HojaConfigBlock: Data]) throws {
        guard phase == .verifying, let desiredAnalog else {
            throw HojaProtocolError.invalidState
        }
        var expected = source.blocks
        expected[.analog] = desiredAnalog
        guard first == expected, second == expected else {
            throw HojaProtocolError.invalidState
        }
        phase = .complete
    }
}
