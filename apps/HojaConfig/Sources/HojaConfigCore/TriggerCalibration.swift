import Foundation

// GCU 1 has two manufacturer hover inputs: LT_ANALOG (11) and RT_ANALOG (13).
// START/STOP change live RAM; only SAVE_ALL persists the checked result.
public struct HojaTriggerCalibration {
    public enum Phase {
        case preflight, awaitingStart, sampling, awaitingStop, checkingHover
        case awaitingSave, verifying, complete
    }

    public private(set) var phase: Phase = .preflight
    private let sourceArchive: Data
    private let source: HojaBoundConfigurationBackup
    private var firstHover: Data?
    private var calibratedHover: Data?

    private static let slots = [11, 13]
    private static let hardwareOffset = 2 + 36 * 4

    public init(currentArchive: Data) throws {
        source = try HojaBoundConfigurationBackup.decode(currentArchive)
        guard let hover = source.blocks[.hover], hover[0] == 0x15,
              hover[Self.hardwareOffset] == 1 else {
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
        phase == .awaitingStart ? Data([4, HojaConfigBlock.hover.rawValue, 0x7f, 0xff]) : nil
    }

    public mutating func acceptStartReply(_ packet: Data) throws {
        guard phase == .awaitingStart,
              packet == Data([4, HojaConfigBlock.hover.rawValue, 0x7f, 1]) else {
            throw HojaProtocolError.invalidState
        }
        phase = .sampling
    }

    public mutating func beginFinish() throws -> Data {
        guard phase == .sampling else { throw HojaProtocolError.invalidState }
        phase = .awaitingStop
        return Data([4, HojaConfigBlock.hover.rawValue, 0, 0xff])
    }

    public mutating func acceptStopReply(_ packet: Data) throws {
        guard phase == .awaitingStop,
              packet == Data([4, HojaConfigBlock.hover.rawValue, 0, 1]) else {
            throw HojaProtocolError.invalidState
        }
        phase = .checkingHover
    }

    public mutating func acceptHoverRead(_ bytes: Data) throws {
        guard phase == .checkingHover, let old = source.blocks[.hover],
              bytes.count == old.count, bytes[0] == 0x15, bytes[1] == 1,
              bytes[Self.hardwareOffset] == 1 else {
            throw HojaProtocolError.invalidState
        }
        for index in bytes.indices {
            if index == 1 || Self.slots.contains(where: { (2 + $0 * 4 ..< 6 + $0 * 4).contains(index) }) {
                continue
            }
            if index == Self.hardwareOffset + 1 || index == Self.hardwareOffset + 2 {
                guard bytes[index] & 0x7f == old[index] & 0x7f else {
                    throw HojaProtocolError.invalidState
                }
            } else {
                guard bytes[index] == old[index] else { throw HojaProtocolError.invalidState }
            }
        }
        for (side, slot) in Self.slots.enumerated() {
            let offset = 2 + slot * 4
            let minimum = Int(UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8) >> 1
            let maximum = Int(UInt16(bytes[offset + 2]) | UInt16(bytes[offset + 3]) << 8)
            let hardware = bytes[Self.hardwareOffset + 1 + side]
            let mechanical = hardware & 0x03 == 2 ||
                (hardware & 0x03 == 0 && hardware & 0x80 != 0)
            guard minimum <= 4095, maximum <= 4095,
                  mechanical || maximum - minimum > 128 else {
                throw HojaProtocolError.invalidState
            }
        }
        if let firstHover {
            guard bytes == firstHover else { throw HojaProtocolError.invalidState }
            calibratedHover = bytes
            phase = .awaitingSave
        } else {
            firstHover = bytes
        }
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
        guard phase == .verifying, let calibratedHover else {
            throw HojaProtocolError.invalidState
        }
        var expected = source.blocks
        expected[.hover] = calibratedHover
        guard first == expected, second == expected else {
            throw HojaProtocolError.invalidState
        }
        phase = .complete
    }
}
