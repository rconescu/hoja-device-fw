import Foundation

// Guided manufacturer IMU calibration over USB. The firmware computes the
// offsets; this workflow checks precisely which bytes changed before the
// single SAVE_ALL. An uncertain acknowledgement is never retried.
public enum HojaUSBIMUCalibrationWorkflow {
    public static func calibrate(exportedCurrentArchive: Data,
                                 using transport: HojaUSBIMUCalibrationTransport) throws
        -> HojaUSBReadSnapshot {
        var transaction = try HojaIMUCalibration(currentArchive: exportedCurrentArchive)
        let preflight = try HojaUSBReadWorkflow.capture(from: transport)
        guard preflight.privateBackup == exportedCurrentArchive else {
            throw HojaProtocolError.invalidState
        }
        let blocks = try HojaBoundConfigurationBackup.decode(preflight.privateBackup).blocks
        try transaction.acceptPreflight(first: blocks, second: blocks)
        guard let command = transaction.calibrationCommand else {
            throw HojaProtocolError.invalidState
        }
        try transport.sendIMUCalibrationRequest(command)
        try transaction.acceptCalibrationReply(
            try HojaUSBCommandReply.read(from: transport, command: 4, block: HojaConfigBlock.imu.rawValue,
                      action: 1, timeoutSeconds: 100))
        try transaction.acceptIMURead(
            try HojaUSBReadWorkflow.readBlock(.imu, from: transport))
        try transaction.acceptIMURead(
            try HojaUSBReadWorkflow.readBlock(.imu, from: transport))
        guard let save = transaction.saveCommand else {
            throw HojaProtocolError.invalidState
        }
        try transport.sendSettingsRequest(save)
        try transaction.acceptSaveReply(
            try HojaUSBCommandReply.read(from: transport, command: 4, block: HojaConfigBlock.gamepad.rawValue,
                      action: 0xff, timeoutSeconds: 8))
        let verified = try HojaUSBReadWorkflow.capture(from: transport)
        let final = try HojaBoundConfigurationBackup.decode(verified.privateBackup).blocks
        try transaction.acceptFinalReads(first: final, second: final)
        return verified
    }

}

enum HojaUSBCommandReply {
    static func read(from transport: HojaUSBReadTransport, command: UInt8,
                     block: UInt8, action: UInt8,
                     timeoutSeconds: TimeInterval) throws -> Data {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while Date() < deadline {
            guard let packet = try transport.receivePacket(timeoutMs: 1000) else { continue }
            if packet.first == 254 || packet.first == 255 { continue }
            guard packet.count >= 3, packet[0] == command,
                  packet[1] == block, packet[2] == action else { continue }
            if packet.count == 4 { return packet }
            guard packet.count == 64,
                  packet.dropFirst(4).allSatisfy({ $0 == 0 }) else {
                throw HojaProtocolError.invalidLength
            }
            return Data(packet.prefix(4))
        }
        throw HojaProtocolError.invalidState
    }
}
