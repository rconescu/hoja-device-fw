import Foundation

public enum HojaUSBGuidedCalibrationKind: Sendable {
    case sticks, triggers
}

// Retains one USB connection from Start through Finish, so no other app action
// can interrupt the manufacturer's volatile sampling session. The owner must
// keep the cable attached while moving the controls. Failure needs a fresh
// read and, if sampling was left active, an ordinary controller power cycle.
// The app transfers ownership to one worker for Finish. The lock enforces
// that invariant even if a caller accidentally requests Finish twice.
public final class HojaUSBGuidedCalibrationSession: @unchecked Sendable {
    private let lock = NSLock()
    private let transport: HojaUSBGuidedCalibrationTransport
    public let kind: HojaUSBGuidedCalibrationKind
    private var stick: HojaStickCalibration?
    private var trigger: HojaTriggerCalibration?

    private init(transport: HojaUSBGuidedCalibrationTransport,
                 kind: HojaUSBGuidedCalibrationKind) {
        self.transport = transport
        self.kind = kind
    }

    public static func start(kind: HojaUSBGuidedCalibrationKind,
                             exportedCurrentArchive: Data,
                             using transport: HojaUSBGuidedCalibrationTransport) throws
        -> HojaUSBGuidedCalibrationSession {
        let session = HojaUSBGuidedCalibrationSession(transport: transport, kind: kind)
        let preflight = try HojaUSBReadWorkflow.capture(from: transport)
        guard preflight.privateBackup == exportedCurrentArchive else {
            throw HojaProtocolError.invalidState
        }
        let blocks = try HojaBoundConfigurationBackup.decode(preflight.privateBackup).blocks
        switch kind {
        case .sticks:
            var transaction = try HojaStickCalibration(currentArchive: exportedCurrentArchive)
            try transaction.acceptPreflight(first: blocks, second: blocks)
            guard let command = transaction.startCommand else { throw HojaProtocolError.invalidState }
            try transport.sendGuidedCalibrationRequest(command)
            try transaction.acceptStartReply(try HojaUSBCommandReply.read(
                from: transport, command: 4, block: 2, action: 1,
                timeoutSeconds: 8))
            session.stick = transaction
        case .triggers:
            var transaction = try HojaTriggerCalibration(currentArchive: exportedCurrentArchive)
            try transaction.acceptPreflight(first: blocks, second: blocks)
            guard let command = transaction.startCommand else { throw HojaProtocolError.invalidState }
            try transport.sendGuidedCalibrationRequest(command)
            try transaction.acceptStartReply(try HojaUSBCommandReply.read(
                from: transport, command: 4, block: 1, action: 0x7f,
                timeoutSeconds: 8))
            session.trigger = transaction
        }
        return session
    }

    public func finish() throws -> HojaUSBReadSnapshot {
        lock.lock()
        defer { lock.unlock() }
        switch kind {
        case .sticks:
            guard var transaction = stick else { throw HojaProtocolError.invalidState }
            let command = try transaction.beginFinish()
            try transport.sendGuidedCalibrationRequest(command)
            try transaction.acceptStopReply(try HojaUSBCommandReply.read(
                from: transport, command: 4, block: 2, action: 2,
                timeoutSeconds: 8))
            try transaction.acceptAnalogRead(try HojaUSBReadWorkflow.readBlock(.analog, from: transport))
            try transaction.acceptAnalogRead(try HojaUSBReadWorkflow.readBlock(.analog, from: transport))
            if transaction.phase == .stagingCurves {
                for packet in try transaction.curveRestorePackets() {
                    try transport.sendSettingsRequest(packet)
                }
                try transaction.didSendCurveRestore()
                try transaction.acceptStagedRead(
                    try HojaUSBReadWorkflow.readBlock(.analog, from: transport))
            }
            guard let save = transaction.saveCommand else { throw HojaProtocolError.invalidState }
            try transport.sendSettingsRequest(save)
            try transaction.acceptSaveReply(try HojaUSBCommandReply.read(
                from: transport, command: 4, block: 0, action: 0xff,
                timeoutSeconds: 8))
            let verified = try HojaUSBReadWorkflow.capture(from: transport)
            let final = try HojaBoundConfigurationBackup.decode(verified.privateBackup).blocks
            try transaction.acceptFinalReads(first: final, second: final)
            stick = nil
            return verified
        case .triggers:
            guard var transaction = trigger else { throw HojaProtocolError.invalidState }
            let command = try transaction.beginFinish()
            try transport.sendGuidedCalibrationRequest(command)
            try transaction.acceptStopReply(try HojaUSBCommandReply.read(
                from: transport, command: 4, block: 1, action: 0,
                timeoutSeconds: 8))
            try transaction.acceptHoverRead(try HojaUSBReadWorkflow.readBlock(.hover, from: transport))
            try transaction.acceptHoverRead(try HojaUSBReadWorkflow.readBlock(.hover, from: transport))
            guard let save = transaction.saveCommand else { throw HojaProtocolError.invalidState }
            try transport.sendSettingsRequest(save)
            try transaction.acceptSaveReply(try HojaUSBCommandReply.read(
                from: transport, command: 4, block: 0, action: 0xff,
                timeoutSeconds: 8))
            let verified = try HojaUSBReadWorkflow.capture(from: transport)
            let final = try HojaBoundConfigurationBackup.decode(verified.privateBackup).blocks
            try transaction.acceptFinalReads(first: final, second: final)
            trigger = nil
            return verified
        }
    }
}
