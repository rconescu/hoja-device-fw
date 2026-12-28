import Foundation

// Uses the manufacturer's existing IMU calibration command and SAVE_ALL path.
// Only gyro-offset bytes may change. A failed command or uncertain save leaves
// the owner to inspect current settings; this transaction never retries a write.
public struct HojaIMUCalibration {
    public enum Phase { case preflight, awaitingCalibration, checkingIMU, awaitingSave, verifying, complete }
    public private(set) var phase: Phase = .preflight
    private let sourceArchive: Data
    private let source: HojaBoundConfigurationBackup
    private var firstIMU: Data?
    private var calibratedIMU: Data?

    public init(currentArchive: Data) throws {
        source = try HojaBoundConfigurationBackup.decode(currentArchive)
        guard source.blocks[.imu]?[0] == 0x14 else {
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
        phase = .awaitingCalibration
    }

    public var calibrationCommand: Data? {
        phase == .awaitingCalibration ? Data([0x04, HojaConfigBlock.imu.rawValue, 1, 0xff]) : nil
    }

    public mutating func acceptCalibrationReply(_ packet: Data) throws {
        guard phase == .awaitingCalibration,
              packet == Data([0x04, HojaConfigBlock.imu.rawValue, 1, 1]) else {
            throw HojaProtocolError.invalidState
        }
        phase = .checkingIMU
    }

    public mutating func acceptIMURead(_ bytes: Data) throws {
        guard phase == .checkingIMU,
              let old = source.blocks[.imu], bytes.count == old.count else {
            throw HojaProtocolError.invalidState
        }
        for index in bytes.indices where !(1...3).contains(index) && !(7...9).contains(index) {
            guard bytes[index] == old[index] else { throw HojaProtocolError.invalidState }
        }
        if let firstIMU {
            guard bytes == firstIMU else { throw HojaProtocolError.invalidState }
            calibratedIMU = bytes
            phase = .awaitingSave
        } else {
            firstIMU = bytes
        }
    }

    public var saveCommand: Data? {
        phase == .awaitingSave ? HojaBlockWriter.saveAll : nil
    }

    public mutating func acceptSaveReply(_ packet: Data) throws {
        guard phase == .awaitingSave,
              packet == Data([0x04, HojaConfigBlock.gamepad.rawValue, 0xff, 1]) else {
            throw HojaProtocolError.invalidState
        }
        phase = .verifying
    }

    public mutating func acceptFinalReads(first: [HojaConfigBlock: Data],
                                          second: [HojaConfigBlock: Data]) throws {
        guard phase == .verifying, let calibratedIMU else {
            throw HojaProtocolError.invalidState
        }
        var expected = source.blocks
        expected[.imu] = calibratedIMU
        guard first == expected, second == expected else {
            throw HojaProtocolError.invalidState
        }
        phase = .complete
    }
}
