import Foundation

// HHL imuConfig_s v0x14: six sensitivity bytes follow the calibration and
// disabled fields. Retain calibration, mode mask and unknown bytes exactly.
public struct HojaIMUSensitivities: Equatable, Sendable {
    public let gyro: [Int]
    public let accelerometer: [Int]

    public init(gyro: [Int], accelerometer: [Int]) throws {
        guard gyro.count == 3, accelerometer.count == 3,
              (gyro + accelerometer).allSatisfy({ (50...200).contains($0) }) else {
            throw HojaProtocolError.invalidState
        }
        self.gyro = gyro
        self.accelerometer = accelerometer
    }
}

public struct HojaIMUSensitivitySnapshot: Sendable {
    private let source: HojaBoundConfigurationBackup
    public let settings: HojaIMUSensitivities

    public init(archive: Data) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let imu = source.blocks[.imu], imu.count == 32,
              imu[0] == 0x14 else { throw HojaProtocolError.invalidState }
        self.source = source
        settings = try HojaIMUSensitivities(
            gyro: (14..<17).map { Int(imu[$0]) },
            accelerometer: (17..<20).map { Int(imu[$0]) })
    }

    public func targetArchive(_ desired: HojaIMUSensitivities) throws -> Data {
        guard var imu = source.blocks[.imu] else { throw HojaProtocolError.invalidState }
        for axis in 0..<3 {
            if desired.gyro[axis] != settings.gyro[axis] {
                imu[14 + axis] = UInt8(desired.gyro[axis])
            }
            if desired.accelerometer[axis] != settings.accelerometer[axis] {
                imu[17 + axis] = UInt8(desired.accelerometer[axis])
            }
        }
        var blocks = source.blocks
        blocks[.imu] = imu
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }
}
