import Combine
import Foundation
import GCUUSBBridge
import HojaConfigCore

private enum HojaUSBError: LocalizedError {
    case open(String)
    case disconnected
    case request
    case settings
    case previewUnavailable
    case previewUnconfirmed

    var errorDescription: String? {
        switch self {
        case .open(let message): message
        case .disconnected: "Leviathan USB read stopped; reconnect and try again"
        case .request: "The controller rejected a read-only settings request"
        case .settings: "The controller did not acknowledge the settings write; read current settings before retrying"
        case .previewUnavailable: "This firmware did not confirm safe mapping preview support. No preview was started."
        case .previewUnconfirmed: "Mapping preview cleanup was not confirmed. Disconnect USB before gameplay."
        }
    }
}

final class HojaUSBConnection: HojaUSBIMUCalibrationTransport,
                               HojaUSBHapticTestTransport,
                               HojaUSBGuidedCalibrationTransport,
                               HojaUSBProfileSwitchTransport,
                               HojaUSBProfileRenameTransport,
                               HojaUSBProfileCopyTransport,
                               HojaUSBProfileRestoreTransport,
                               HojaUSBFaceSequenceWriteTransport,
                               HojaUSBFaceSequenceV5WriteTransport,
                               HojaUSBHostSelectionTransport,
                               HojaUSBHostMetadataTransport,
                               HojaUSBForgetHostTransport,
                               HojaUSBMapperResetTransport,
                               HojaUSBMapperPreviewTransport,
                               HojaUSBStartupProfilesTransport,
                               HojaUSBModeSwitchTransport {
    private let handle: OpaquePointer

    init() throws {
        var selected: OpaquePointer?
        var error = [CChar](repeating: 0, count: 256)
        let result = error.withUnsafeMutableBufferPointer {
            gcu_usb_open(&selected, $0.baseAddress, $0.count)
        }
        guard result == 0, let selected else {
            let message = String(decoding: error.prefix { $0 != 0 }.map {
                UInt8(bitPattern: $0)
            }, as: UTF8.self)
            throw HojaUSBError.open(message.isEmpty ? "Leviathan USB interface unavailable (GCU 1)" : message)
        }
        handle = selected
    }

    deinit { gcu_usb_close(handle) }

    func sendReadRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write(handle, raw.bindMemory(to: UInt8.self).baseAddress,
                          Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.request }
    }

    func sendModeSwitchRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_mode_switch(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func sendProfileSwitchRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_profile_switch(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func sendProfileRenameRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_profile_rename(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func sendProfileCopyRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_profile_copy(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func sendProfileRestoreRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_profile_restore(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func sendFaceSequenceRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_face_sequence(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func sendFaceSequenceV5Request(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_face_sequence_v5(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func sendStartupProfilesEditRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_startup_profiles(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func sendHostSelectionRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_host_selection(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func sendHostMetadataRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_host_metadata(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func sendForgetHostRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_forget_host(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func receivePacket(timeoutMs: Int) throws -> Data? {
        var buffer = [UInt8](repeating: 0, count: 64)
        let result = buffer.withUnsafeMutableBufferPointer {
            gcu_usb_read(handle, $0.baseAddress, Int32($0.count), Int32(timeoutMs))
        }
        guard result >= 0 else { throw HojaUSBError.disconnected }
        return result == 0 ? nil : Data(buffer.prefix(Int(result)))
    }

    func sendSettingsRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_settings(handle, raw.bindMemory(to: UInt8.self).baseAddress,
                                   Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func sendMapperResetRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_mapper_reset(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func sendMapperPreviewRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_mapper_preview(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.request }
    }

    func sendIMUCalibrationRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_imu_calibration(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func sendHapticTestRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_haptic_test(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }

    func sendGuidedCalibrationRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write_guided_calibration(handle,
                raw.bindMemory(to: UInt8.self).baseAddress, Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.settings }
    }
}

private final class HojaMonitorCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false

    var isStopped: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped
    }

    func stop() {
        lock.lock()
        stopped = true
        lock.unlock()
    }
}

@MainActor
final class HojaUSBReadClient: ObservableObject {
    // A test may provide a stateful USB transport; production always opens
    // the same guarded libusb connection as before. Capture, hardware inventory
    // and ordinary nine-block restore use this seam.
    private let makeSettingsTransport: @Sendable () throws -> any HojaUSBSettingsTransport
    private let makeMapperResetTransport: @Sendable () throws -> any HojaUSBMapperResetTransport
    private let makeForgetHostTransport: @Sendable () throws -> any HojaUSBForgetHostTransport
    private let makeModeTransport: @Sendable () throws -> any HojaUSBModeSwitchTransport

    init(makeSettingsTransport: @escaping @Sendable () throws -> any HojaUSBSettingsTransport = {
        try HojaUSBConnection()
    }, makeMapperResetTransport: @escaping @Sendable () throws -> any HojaUSBMapperResetTransport = {
        try HojaUSBConnection()
    }, makeForgetHostTransport: @escaping @Sendable () throws -> any HojaUSBForgetHostTransport = {
        try HojaUSBConnection()
    }, makeModeTransport: @escaping @Sendable () throws -> any HojaUSBModeSwitchTransport = {
        try HojaUSBConnection()
    }) {
        self.makeSettingsTransport = makeSettingsTransport
        self.makeMapperResetTransport = makeMapperResetTransport
        self.makeForgetHostTransport = makeForgetHostTransport
        self.makeModeTransport = makeModeTransport
    }

    @Published private(set) var busy = false
    @Published private(set) var status = "Connect Leviathan to this Mac by USB in normal mode (device name GCU 1)."
    @Published private(set) var snapshot: HojaUSBReadSnapshot? {
        didSet {
            savedProfilesArchive = nil
            faceSequenceArchive = nil
            faceSequenceV5Archive = nil
            faceSequenceV5MigrationReady = false
            startupProfiles = nil
        }
    }
    @Published private(set) var hardwareDetails: HojaUSBHardwareDetails?
    @Published private(set) var profileInfo: HojaUSBProfileInfo?
    @Published private(set) var savedHosts: [HojaConsoleHostInfo]?
    @Published private(set) var hostMetadataSupported = false
    @Published private(set) var savedProfilesArchive: Data?
    @Published private(set) var faceSequenceArchive: Data?
    @Published private(set) var faceSequenceV5Archive: Data?
    @Published private(set) var faceSequenceV5MigrationReady = false
    @Published private(set) var startupProfiles: HojaStartupProfiles?
    @Published private(set) var readingHardware = false
    @Published private(set) var monitoring = false
    @Published private(set) var restoring = false
    @Published private(set) var calibratingIMU = false
    @Published private(set) var testingHaptic = false
    @Published private(set) var guidingCalibration = false
    @Published private(set) var finishingGuidedCalibration = false
    @Published private(set) var guidedKind: HojaUSBGuidedCalibrationKind?
    private var guidedSession: HojaUSBGuidedCalibrationSession?
    var canFinishGuidedCalibration: Bool {
        guidingCalibration && !finishingGuidedCalibration && guidedSession != nil
    }
    @Published private(set) var liveInput: HojaLiveInputReport?
    @Published private(set) var liveRawInput: HojaLiveInputReport?
    @Published private(set) var liveStickInput: HojaLiveInputReport?
    @Published private(set) var liveLEDFrame: HojaLEDFrame?
    @Published private(set) var reportRate: Int?
    @Published private(set) var streamTiming: HojaUSBStreamTimingSummary?
    @Published private(set) var monitoredFocusCode: Int?
    @Published private(set) var monitoredPreviewMode: HojaRemapMode?
    @Published private(set) var gripTrace: HojaGripTrace?
    @Published private(set) var gamepadRuntime: HojaGamepadRuntimeStatus?
    private var monitorCancellation: HojaMonitorCancellation?

    var canStartInputMonitor: Bool {
        !busy && !monitoring && !restoring && !calibratingIMU &&
        !testingHaptic && !guidingCalibration && !readingHardware
    }

    func noteUSBDetached() {
        guard canStartInputMonitor else { return }
        snapshot = nil
        hardwareDetails = nil
        profileInfo = nil
        savedHosts = nil
        hostMetadataSupported = false
        gripTrace = nil
        gamepadRuntime = nil
        liveInput = nil
        liveRawInput = nil
        liveStickInput = nil
        liveLEDFrame = nil
        status = "Leviathan disconnected. Connect it by USB in a supported normal mode."
    }

    func capture() {
        guard !busy && !monitoring && !restoring && !calibratingIMU && !testingHaptic && !guidingCalibration && !readingHardware else { return }
        busy = true
        snapshot = nil
        hardwareDetails = nil
        savedHosts = nil
        hostMetadataSupported = false
        gripTrace = nil
        gamepadRuntime = nil
        status = "Reading firmware, hardware and all nine settings blocks twice…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<HojaUSBReadSnapshot, Error> = Result {
                try HojaUSBReadWorkflow.capture(from: makeTransport())
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let snapshot):
                    self.snapshot = snapshot
                    self.status = "Leviathan USB read complete. Settings matched on both passes; export the private backup before editing."
                case .failure(let error):
                    self.status = error.localizedDescription
                }
            }
        }
    }

    func readGripTrace() {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware else { return }
        busy = true
        gripTrace = nil
        status = "Reading the optional volatile wake and disconnect trace…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<HojaGripTrace, Error> = Result {
                try HojaGripTraceWorkflow.capture(from: makeTransport())
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let trace):
                    self.gripTrace = trace
                    self.status = "Volatile diagnostic trace read; a full battery shutdown clears this history"
                case .failure:
                    self.status = "Trace unavailable or changed during read. This firmware may not expose the optional diagnostic command."
                }
            }
        }
    }

    func readGamepadRuntime() {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware else { return }
        busy = true
        gamepadRuntime = nil
        status = "Reading manufacturer transport and sent-report count…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<HojaGamepadRuntimeStatus, Error> = Result {
                try HojaUSBGamepadRuntimeWorkflow.read(from: makeTransport())
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let value):
                    self.gamepadRuntime = value
                    self.status = "Manufacturer runtime status read. Rate is the reports sent since its previous STATUS request."
                case .failure:
                    self.status = "Runtime status unavailable or invalid on this firmware. No settings changed."
                }
            }
        }
    }

    func switchUSBMode(to target: HojaUSBManageableMode) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let snapshot, let runtime = gamepadRuntime,
              runtime.transport == 3, runtime.mode != Int8(target.rawValue) else { return }
        busy = true
        status = "Rechecking the controller before a temporary USB mode change…"
        let makeMode = makeModeTransport
        let makeSettings = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<(HojaUSBReadSnapshot, HojaGamepadRuntimeStatus), Error> = Result {
                do {
                    let connection = try makeMode()
                    let fresh = try HojaUSBReadWorkflow.capture(from: connection)
                    guard fresh.privateBackup == snapshot.privateBackup,
                          fresh.firmware == snapshot.firmware else {
                        throw HojaUSBModeSwitchError.preflight
                    }
                    try HojaUSBModeSwitchWorkflow.perform(on: connection,
                                                          expected: runtime, target: target)
                } catch let error as HojaUSBModeSwitchError {
                    throw error
                } catch { throw HojaUSBModeSwitchError.preflight }

                // The previous handle is closed before opening the new identity.
                // A timeout is uncertain, even if the acknowledgement was sent.
                let deadline = Date().addingTimeInterval(6)
                while Date() < deadline {
                    if let connection = try? makeSettings(),
                       let now = try? HojaUSBGamepadRuntimeWorkflow.read(from: connection),
                       now.transport == 3, now.mode == Int8(target.rawValue),
                       let fresh = try? HojaUSBReadWorkflow.capture(from: connection),
                       fresh.privateBackup == snapshot.privateBackup,
                       fresh.firmware == snapshot.firmware {
                        return (fresh, now)
                    }
                    Thread.sleep(forTimeInterval: 0.15)
                }
                throw HojaUSBModeSwitchError.uncertain
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let value):
                    self.snapshot = value.0
                    self.gamepadRuntime = value.1
                    self.status = "Temporary \(target.title) USB mode verified. The saved default was not changed."
                case .failure(let error):
                    self.snapshot = nil
                    self.gamepadRuntime = nil
                    self.status = (error as? HojaUSBModeSwitchError) == .preflight ?
                        "No mode change sent; the controller state changed. Read it again." :
                        "USB mode change is uncertain. Reconnect and read the device before another request."
                }
            }
        }
    }

    func readHardwareDetails() {
        guard !busy && !monitoring && !restoring && !calibratingIMU && !testingHaptic && !guidingCalibration && !readingHardware else { return }
        readingHardware = true
        hardwareDetails = nil
        status = "Reading manufacturer hardware capabilities…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<HojaUSBHardwareDetails, Error> = Result {
                try HojaUSBHardwareWorkflow.capture(from: makeTransport())
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.readingHardware = false
                switch outcome {
                case .success(let details):
                    self.hardwareDetails = details
                    self.status = "Leviathan hardware inventory read"
                case .failure(let error): self.status = error.localizedDescription
                }
            }
        }
    }

    func readProfileInfo() {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware else { return }
        busy = true
        profileInfo = nil
        status = "Reading four manufacturer profile names twice…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<HojaUSBProfileInfo?, Error> = Result {
                try HojaUSBProfileInfoWorkflow.capture(from: HojaUSBConnection())
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let info):
                    self.profileInfo = info
                    self.status = info == nil ? "This firmware does not report ready profile records" :
                        "Four profile names and active slot matched on both reads"
                case .failure(let error): self.status = error.localizedDescription
                }
            }
        }
    }

    func readStartupProfiles() {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let expected = snapshot?.privateBackup else { return }
        busy = true
        startupProfiles = nil
        status = "Reading optional startup profile shortcuts twice…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<HojaStartupProfiles?, Error> = Result {
                let connection = try makeTransport()
                guard let profiles = try HojaUSBStartupProfilesWorkflow.capture(from: connection) else {
                    return nil
                }
                let fresh = try HojaUSBReadWorkflow.capture(from: connection)
                guard fresh.privateBackup == expected else { throw HojaProtocolError.invalidState }
                return profiles
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                guard self.snapshot?.privateBackup == expected else {
                    self.status = "Controller snapshot changed; read settings again"
                    return
                }
                switch outcome {
                case .success(let profiles):
                    self.startupProfiles = profiles
                    self.status = profiles == nil ?
                        "This firmware does not expose startup profile shortcuts" :
                        "Startup profile shortcuts matched on two USB reads"
                case .failure:
                    self.status = "Startup profile read failed or changed; no settings changed"
                }
            }
        }
    }

    func updateStartupProfiles(_ desired: HojaStartupProfiles,
                               exportedSettings: Data, exportedShortcut: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let before = snapshot, before.privateBackup == exportedSettings,
              let current = startupProfiles,
              current.wireVersion == desired.wireVersion else { return }
        busy = true
        snapshot = nil
        status = "Rechecking firmware, settings and startup shortcuts before one save…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<(HojaUSBReadSnapshot, HojaStartupProfiles), Error> = Result {
                guard let connection = try makeTransport() as? HojaUSBStartupProfilesTransport else {
                    throw HojaUSBStartupProfilesError.preflight
                }
                let saved = try HojaUSBStartupProfilesWorkflow.perform(
                    on: connection, expectedFirmware: before.firmware,
                    exportedSettings: exportedSettings, exportedShortcut: exportedShortcut,
                    desired: desired)
                let after = try HojaUSBReadWorkflow.capture(from: connection)
                guard after.privateBackup == exportedSettings,
                      after.firmware == before.firmware else {
                    throw HojaUSBStartupProfilesError.uncertain
                }
                return (after, saved)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let result):
                    self.snapshot = result.0
                    self.startupProfiles = result.1
                    self.status = "Startup shortcuts saved and verified. Export fresh private backups."
                case .failure(let error):
                    self.snapshot = nil
                    self.status = (error as? HojaUSBStartupProfilesError) == .preflight ?
                        "No shortcut write was sent; preflight changed or failed. Read settings again." :
                        "Shortcut save outcome is uncertain. Reconnect and read before another edit."
                }
            }
        }
    }

    func exportSavedProfiles() {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let expected = snapshot?.privateBackup else { return }
        busy = true
        savedProfilesArchive = nil
        status = "Reading four saved profile records twice without changing the controller…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<Data, Error> = Result {
                try HojaUSBProfileSnapshotWorkflow.capture(
                    from: makeTransport(), expectedSettings: expected)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let archive):
                    guard self.snapshot?.privateBackup == expected else {
                        self.status = "Controller snapshot changed; read settings again"
                        return
                    }
                    self.savedProfilesArchive = archive
                    self.status = "Four saved profiles matched on both reads; export the private archive"
                case .failure:
                    self.status = "Saved profile read failed or is unavailable on this firmware; no device data was changed"
                }
            }
        }
    }

    func readSavedHosts() {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware else { return }
        busy = true
        savedHosts = nil
        hostMetadataSupported = false
        status = "Reading saved console metadata twice…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<([HojaConsoleHostInfo], Bool), Error> = Result {
                let connection = try makeTransport()
                let hosts = try HojaUSBHostReadWorkflow.capture(from: connection)
                let supportsControl = (try? HojaUSBHostControlCapability.probe(on: connection)) != nil
                return (hosts, supportsControl)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let result):
                    self.savedHosts = result.0
                    self.hostMetadataSupported = result.1
                    self.status = result.1 ?
                        "Saved consoles verified; optional metadata controls available" :
                        "Saved consoles verified; this firmware has no B2 metadata editor"
                case .failure:
                    self.status = "Saved host metadata is unavailable or changed during read; no pairing data was modified"
                }
            }
        }
    }

    func readFaceSequences() {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let expected = snapshot?.privateBackup else { return }
        busy = true
        faceSequenceArchive = nil
        faceSequenceV5MigrationReady = false
        status = "Reading optional face sequences and checking settings…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<Data, Error> = Result {
                try HojaUSBFaceSequenceReadWorkflow.capture(
                    from: makeTransport(), expectedSettings: expected)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let archive):
                    guard self.snapshot?.privateBackup == expected else {
                        self.status = "Controller snapshot changed; read settings again"
                        return
                    }
                    self.faceSequenceArchive = archive
                    self.status = "Four face sequences matched on two USB reads; export the private archive"
                case .failure:
                    self.status = "Face-sequence read failed or is unavailable on this firmware; no settings changed"
                }
            }
        }
    }

    func probeFaceSequenceV5Migration(exportedSettings: Data,
                                       exportedLegacyArchive: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let before = snapshot, before.privateBackup == exportedSettings,
              faceSequenceArchive == exportedLegacyArchive else { return }
        busy = true
        faceSequenceV5MigrationReady = false
        status = "Checking V5 support and current legacy macros without writing…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<Void, Error> = Result {
                _ = try HojaUSBFaceSequenceV5MigrationWorkflow.probe(
                    on: makeTransport(), expectedFirmware: before.firmware,
                    expectedSettings: exportedSettings,
                    exportedLegacyArchive: exportedLegacyArchive)
                return ()
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                guard self.snapshot?.privateBackup == exportedSettings,
                      self.faceSequenceArchive == exportedLegacyArchive else {
                    self.status = "Controller changed; read and export settings and legacy macros again"
                    return
                }
                switch outcome {
                case .success:
                    self.faceSequenceV5MigrationReady = true
                    self.status = "V5 migration supported; review a new assignment before any write"
                case .failure:
                    self.status = "V5 migration unavailable or legacy state changed; no write was sent"
                }
            }
        }
    }

    func migrateFaceSequenceV5(target: HojaV5MacroRecord,
                               exportedSettings: Data, exportedLegacyArchive: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              faceSequenceV5MigrationReady,
              let before = snapshot, before.privateBackup == exportedSettings,
              faceSequenceArchive == exportedLegacyArchive else { return }
        busy = true
        faceSequenceV5MigrationReady = false
        snapshot = nil
        status = "Rechecking legacy macros before one guarded V5 migration…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<(HojaUSBReadSnapshot, Data), Error> = Result {
                guard let connection = try makeTransport() as?
                        HojaUSBFaceSequenceV5WriteTransport else {
                    throw HojaUSBFaceSequenceV5WriteError.preflight
                }
                let saved = try HojaUSBFaceSequenceV5MigrationWorkflow.perform(
                    on: connection, expectedFirmware: before.firmware,
                    expectedSettings: exportedSettings,
                    exportedLegacyArchive: exportedLegacyArchive,
                    targetRecord: target)
                let after = try HojaUSBReadWorkflow.capture(from: connection)
                guard after.privateBackup == exportedSettings,
                      after.firmware == before.firmware else {
                    throw HojaUSBFaceSequenceV5WriteError.uncertain
                }
                return (after, saved)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let result):
                    self.snapshot = result.0
                    self.faceSequenceV5Archive = result.1
                    self.status = "Legacy macros preserved in V5 and twice verified. Restart to activate; export new private backups."
                case .failure(let error):
                    self.snapshot = nil
                    self.faceSequenceV5Archive = nil
                    self.status = (error as? HojaUSBFaceSequenceV5WriteError) == .preflight ?
                        "No migration write was sent; read and export settings and legacy macros again." :
                        "Migration result is uncertain. Reconnect and read before another action."
                }
            }
        }
    }

    func readFaceSequencesV5() {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let expected = snapshot?.privateBackup else { return }
        busy = true
        faceSequenceV5Archive = nil
        status = "Reading optional V5 macro record and checking settings…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<Data, Error> = Result {
                try HojaUSBFaceSequenceV5ReadWorkflow.capture(
                    from: makeTransport(), expectedSettings: expected)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let archive):
                    guard self.snapshot?.privateBackup == expected else {
                        self.status = "Controller snapshot changed; read settings again"
                        return
                    }
                    self.faceSequenceV5Archive = archive
                    self.status = "V5 macro record matched on two reads; export the private archive"
                case .failure:
                    self.status = "V5 record unavailable or changed; no settings were written"
                }
            }
        }
    }

    func updateFaceSequence(profile: UInt8, value: HojaFaceSequenceValue,
                            exportedSettings: Data, exportedFaceArchive: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let before = snapshot, before.privateBackup == exportedSettings,
              faceSequenceArchive == exportedFaceArchive else { return }
        busy = true
        snapshot = nil
        status = "Rechecking settings and face sequences before one guarded save…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<(HojaUSBReadSnapshot, Data), Error> = Result {
                guard let connection = try makeTransport() as? HojaUSBFaceSequenceWriteTransport else {
                    throw HojaUSBFaceSequenceWriteError.preflight
                }
                let saved = try HojaUSBFaceSequenceWriteWorkflow.perform(
                    on: connection, expectedFirmware: before.firmware,
                    expectedSettings: exportedSettings,
                    exportedFaceArchive: exportedFaceArchive,
                    profile: profile, value: value)
                let after = try HojaUSBReadWorkflow.capture(from: connection)
                guard after.privateBackup == exportedSettings,
                      after.firmware == before.firmware else {
                    throw HojaUSBFaceSequenceWriteError.uncertain
                }
                return (after, saved)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let result):
                    self.snapshot = result.0
                    self.faceSequenceArchive = result.1
                    self.status = "Face sequence saved; all four profiles and settings passed two readbacks. Export fresh private backups."
                case .failure(let error):
                    self.snapshot = nil
                    self.status = (error as? HojaUSBFaceSequenceWriteError) == .preflight ?
                        "No sequence write was sent; preflight changed or failed. Read settings and sequences again." :
                        "Sequence save outcome is uncertain. Reconnect and read settings and sequences before another edit."
                }
            }
        }
    }

    // Keep V5 whole-record writes isolated from the V1-V4 per-profile writer.
    // The editor requires both fresh private exports and an explicit review.
    func updateFaceSequenceV5(target: HojaV5MacroRecord,
                              exportedSettings: Data, exportedV5Archive: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let before = snapshot, before.privateBackup == exportedSettings,
              faceSequenceV5Archive == exportedV5Archive else { return }
        busy = true
        snapshot = nil
        status = "Rechecking the private V5 backup before one guarded save…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<(HojaUSBReadSnapshot, Data), Error> = Result {
                guard let connection = try makeTransport() as?
                        HojaUSBFaceSequenceV5WriteTransport else {
                    throw HojaUSBFaceSequenceV5WriteError.preflight
                }
                let saved = try HojaUSBFaceSequenceV5WriteWorkflow.perform(
                    on: connection, expectedFirmware: before.firmware,
                    expectedSettings: exportedSettings,
                    exportedV5Archive: exportedV5Archive, targetRecord: target)
                let after = try HojaUSBReadWorkflow.capture(from: connection)
                guard after.privateBackup == exportedSettings,
                      after.firmware == before.firmware else {
                    throw HojaUSBFaceSequenceV5WriteError.uncertain
                }
                return (after, saved)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let result):
                    self.snapshot = result.0
                    self.faceSequenceV5Archive = result.1
                    self.status = "V5 record saved and twice verified. Restart to activate it; export fresh private backups."
                case .failure(let error):
                    self.snapshot = nil
                    self.faceSequenceV5Archive = nil
                    self.status = (error as? HojaUSBFaceSequenceV5WriteError) == .preflight ?
                        "No V5 write was sent; read settings and the record again." :
                        "V5 save outcome is uncertain. Reconnect and read before another edit."
                }
            }
        }
    }

    func restoreFaceSequenceV5(importedArchive: Data,
                               exportedSettings: Data, exportedV5Archive: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let before = snapshot, before.privateBackup == exportedSettings,
              faceSequenceV5Archive == exportedV5Archive,
              let hardware = hardwareDetails else { return }
        let allowedModes = Set(HojaV5Mode.allCases.filter {
            $0.isSupported(device: before.device, hardware: hardware)
        })
        guard (try? HojaFaceSequenceV5Restore.target(
            importedArchive: importedArchive, currentArchive: exportedV5Archive,
            allowedModes: allowedModes)) != nil else {
            status = "Previous V5 backup is invalid or does not match this controller"
            return
        }
        busy = true
        snapshot = nil
        status = "Rechecking both private backups before one whole-record restore…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<(HojaUSBReadSnapshot, Data), Error> = Result {
                guard let connection = try makeTransport() as?
                        HojaUSBFaceSequenceV5WriteTransport else {
                    throw HojaUSBFaceSequenceV5WriteError.preflight
                }
                let saved = try HojaUSBFaceSequenceV5RestoreWorkflow.perform(
                    on: connection, expectedFirmware: before.firmware,
                    expectedSettings: exportedSettings,
                    exportedV5Archive: exportedV5Archive,
                    importedV5Archive: importedArchive,
                    allowedModes: allowedModes)
                let after = try HojaUSBReadWorkflow.capture(from: connection)
                guard after.privateBackup == exportedSettings,
                      after.firmware == before.firmware else {
                    throw HojaUSBFaceSequenceV5WriteError.uncertain
                }
                return (after, saved)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let result):
                    self.snapshot = result.0
                    self.faceSequenceV5Archive = result.1
                    self.status = "Whole V5 record restored and twice verified. Restart to activate it; export fresh private backups."
                case .failure(let error):
                    self.snapshot = nil
                    self.faceSequenceV5Archive = nil
                    self.status = (error as? HojaUSBFaceSequenceV5WriteError) == .preflight ?
                        "No V5 restore was sent; read settings and the record again." :
                        "V5 restore outcome is uncertain. Reconnect and read before another action."
                }
            }
        }
    }

    func selectSavedHost(_ selected: UInt8, exportedSettings: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let snapshot, snapshot.privateBackup == exportedSettings,
              let expectedHosts = savedHosts, !expectedHosts.isEmpty else { return }
        busy = true
        self.snapshot = nil
        savedHosts = nil
        hostMetadataSupported = false
        status = "Rechecking firmware and saved hosts before one selection change…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<(HojaUSBReadSnapshot, [HojaConsoleHostInfo]), Error> = Result {
                guard let connection = try makeTransport() as? HojaUSBHostSelectionTransport else {
                    throw HojaUSBHostSelectionError.preflight
                }
                let hosts = try HojaUSBHostSelectionWorkflow.perform(
                    on: connection, expectedFirmware: snapshot.firmware,
                    expectedSettings: exportedSettings,
                    expectedHosts: expectedHosts, selected: selected)
                let after = try HojaUSBReadWorkflow.capture(from: connection)
                guard after.firmware == snapshot.firmware,
                      after.privateBackup == exportedSettings else {
                    throw HojaUSBHostSelectionError.uncertain
                }
                return (after, hosts)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let value):
                    self.snapshot = value.0
                    self.savedHosts = value.1
                    self.status = "Saved-host selection verified; export a fresh private backup"
                case .failure(let error):
                    self.status = (error as? HojaUSBHostSelectionError) == .preflight ?
                        "No host selection was sent; read hosts and export settings again" :
                        "Host selection outcome is uncertain. Read current hosts before retrying"
                }
            }
        }
    }

    func editSavedHost(_ change: HojaUSBHostMetadataChange,
                       exportedSettings: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware &&
              hostMetadataSupported,
              let before = snapshot, before.privateBackup == exportedSettings,
              let hosts = savedHosts, !hosts.isEmpty else { return }
        busy = true
        snapshot = nil
        savedHosts = nil
        hostMetadataSupported = false
        status = "Rechecking saved console and settings before one metadata change…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<(HojaUSBReadSnapshot, [HojaConsoleHostInfo]), Error> = Result {
                guard let connection = try makeTransport() as? HojaUSBHostMetadataTransport else {
                    throw HojaUSBHostMetadataError.preflight
                }
                do { try HojaUSBHostControlCapability.probe(on: connection) }
                catch { throw HojaUSBHostMetadataError.preflight }
                let updated = try HojaUSBHostMetadataWorkflow.perform(
                    on: connection, expectedFirmware: before.firmware,
                    expectedSettings: exportedSettings,
                    expectedHosts: hosts, change: change)
                let after = try HojaUSBReadWorkflow.capture(from: connection)
                guard after.privateBackup == exportedSettings,
                      after.firmware == before.firmware else {
                    throw HojaUSBHostMetadataError.uncertain
                }
                return (after, updated)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let result):
                    self.snapshot = result.0
                    self.savedHosts = result.1
                    self.hostMetadataSupported = true
                    self.status = "Saved console metadata passed two readbacks. Export a fresh private settings backup."
                case .failure(let error):
                    self.snapshot = nil
                    self.status = (error as? HojaUSBHostMetadataError) == .preflight ?
                        "No host metadata write was sent; read settings and consoles again." :
                        "Host metadata outcome is uncertain. Reconnect and read settings and consoles before another edit."
                }
            }
        }
    }

    func restoreSavedProfile(targetArchive: Data, exportedSettings: Data,
                             exportedProfiles: Data, profile: UInt8) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let snapshot, let info = profileInfo,
              snapshot.privateBackup == exportedSettings,
              savedProfilesArchive == exportedProfiles,
              profile < HojaProfiles.count,
              Int(profile) != info.active else { return }
        busy = true
        self.snapshot = nil
        profileInfo = nil
        status = "Rechecking both private backups before restoring one inactive saved profile…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<(HojaUSBReadSnapshot, HojaUSBProfileInfo, Data), Error> = Result {
                guard let connection = try makeTransport() as? HojaUSBProfileRestoreTransport else {
                    throw HojaUSBProfileRestoreError.preflight
                }
                let after = try HojaUSBProfileRestoreWorkflow.perform(
                    on: connection, expectedSettings: exportedSettings,
                    exportedCurrentProfiles: exportedProfiles,
                    targetArchive: targetArchive, profile: profile,
                    expectedInfo: info)
                let settings = try HojaUSBReadWorkflow.capture(from: connection)
                guard settings.privateBackup == exportedSettings,
                      let latest = try HojaUSBProfileInfoWorkflow.capture(from: connection),
                      latest == info else { throw HojaUSBProfileRestoreError.uncertain }
                return (settings, latest, after)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let value):
                    self.snapshot = value.0
                    self.profileInfo = value.1
                    self.savedProfilesArchive = value.2
                    self.status = "Inactive profile restored and verified; export fresh private backups"
                case .failure(let error):
                    self.status = (error as? HojaUSBProfileRestoreError) == .preflight ?
                        "No profile restore began; read and export fresh private backups" :
                        "Restore outcome may have changed flash. Read both current backups before another action; do not retry automatically"
                }
            }
        }
    }

    func forgetLegacyHost(_ host: HojaLegacyHost, exportedCurrentArchive: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let snapshot, snapshot.privateBackup == exportedCurrentArchive,
              hardwareDetails?.hostForget == true else { return }
        busy = true
        status = "Rechecking the current backup before forgetting one saved host…"
        let makeTransport = makeForgetHostTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<(HojaUSBReadSnapshot, HojaUSBHardwareDetails), Error> = Result {
                let connection: any HojaUSBForgetHostTransport
                do { connection = try makeTransport() }
                catch { throw HojaUSBForgetHostError.preflight }
                let after = try HojaUSBForgetHostWorkflow.perform(
                    host: host, exportedCurrentArchive: exportedCurrentArchive,
                    on: connection)
                do { return (after, try HojaUSBHardwareWorkflow.capture(from: connection)) }
                catch { throw HojaUSBForgetHostError.uncertain }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                self.savedHosts = nil
                self.snapshot = nil
                switch outcome {
                case .success(let after):
                    self.snapshot = after.0
                    self.hardwareDetails = after.1
                    self.status = "\(host.title) saved address cleared and nine settings blocks verified. Confirm the wireless link before relying on it; export a new backup."
                case .failure(let error):
                    self.status = (error as? HojaUSBForgetHostError) == .preflight ?
                        "No forget command was sent. Read settings and export a fresh backup." :
                        "Forget result is uncertain. Reconnect and read settings and pairing before any retry."
                }
            }
        }
    }

    func switchProfile(to target: Int, exportedCurrentArchive: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let snapshot, let expected = profileInfo,
              exportedCurrentArchive == snapshot.privateBackup,
              (0..<4).contains(target), target != expected.active else { return }
        busy = true
        status = "Rechecking settings and profiles before one manufacturer profile switch…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<(HojaUSBReadSnapshot, HojaUSBProfileInfo), Error> = Result {
                let connection: HojaUSBConnection
                do { connection = try HojaUSBConnection() }
                catch { throw HojaUSBProfileSwitchError.preflight }
                let fresh: HojaUSBReadSnapshot
                do {
                    fresh = try HojaUSBReadWorkflow.capture(from: connection)
                    guard fresh.privateBackup == exportedCurrentArchive else {
                        throw HojaProtocolError.invalidState
                    }
                } catch { throw HojaUSBProfileSwitchError.preflight }
                let switched = try HojaUSBProfileSwitchWorkflow.perform(
                    on: connection, expected: expected, target: target)
                do {
                    let after = try HojaUSBReadWorkflow.capture(from: connection)
                    let beforeBinding = try HojaBoundConfigurationBackup.decode(fresh.privateBackup)
                    let afterBinding = try HojaBoundConfigurationBackup.decode(after.privateBackup)
                    guard after.firmware == fresh.firmware,
                          afterBinding.deviceMAC == beforeBinding.deviceMAC else {
                        throw HojaProtocolError.invalidState
                    }
                    return (after, switched)
                } catch { throw HojaUSBProfileSwitchError.uncertain }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let value):
                    self.snapshot = value.0
                    self.profileInfo = value.1
                    self.status = "Profile \(target + 1) active; names and settings passed two readbacks. Export a fresh backup before another edit."
                case .failure(let error):
                    self.profileInfo = nil
                    self.snapshot = nil
                    self.status = (error as? HojaUSBProfileSwitchError) == .preflight ?
                        "No profile command was sent; preflight changed or failed. Read settings and profiles again and export a fresh private backup." :
                        "Profile switch outcome is uncertain. Reconnect, read settings and profiles, and export a fresh private backup before any other edit."
                }
            }
        }
    }

    func renameProfile(at target: Int, to name: String, exportedCurrentArchive: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let snapshot, let expected = profileInfo,
              exportedCurrentArchive == snapshot.privateBackup,
              (try? HojaUSBProfileRenameWorkflow.request(target: target, name: name)) != nil,
              expected.names[target] != name else { return }
        busy = true
        status = "Rechecking settings and profiles before one manufacturer profile rename…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<(HojaUSBReadSnapshot, HojaUSBProfileInfo), Error> = Result {
                let connection: HojaUSBConnection
                do { connection = try HojaUSBConnection() }
                catch { throw HojaUSBProfileSwitchError.preflight }
                let fresh: HojaUSBReadSnapshot
                do {
                    fresh = try HojaUSBReadWorkflow.capture(from: connection)
                    guard fresh.privateBackup == exportedCurrentArchive else {
                        throw HojaProtocolError.invalidState
                    }
                } catch { throw HojaUSBProfileSwitchError.preflight }
                let renamed = try HojaUSBProfileRenameWorkflow.perform(
                    on: connection, expected: expected, target: target, name: name)
                do {
                    let after = try HojaUSBReadWorkflow.capture(from: connection)
                    guard after.firmware == fresh.firmware,
                          after.privateBackup == fresh.privateBackup else {
                        throw HojaProtocolError.invalidState
                    }
                    return (after, renamed)
                } catch { throw HojaUSBProfileSwitchError.uncertain }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let value):
                    self.snapshot = value.0
                    self.profileInfo = value.1
                    self.status = "Profile \(target + 1) renamed and verified twice. Export a fresh backup before another edit."
                case .failure(let error):
                    self.profileInfo = nil
                    self.snapshot = nil
                    self.status = (error as? HojaUSBProfileSwitchError) == .preflight ?
                        "No profile command was sent; preflight changed or failed. Read settings and profiles again." :
                        "Profile rename outcome is uncertain. Reconnect and read settings and profiles before another edit."
                }
            }
        }
    }

    func copyProfile(from source: Int, intoActiveWith exportedCurrentArchive: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              let snapshot, let expected = profileInfo,
              exportedCurrentArchive == snapshot.privateBackup,
              (0..<4).contains(source), source != expected.active else { return }
        busy = true
        status = "Rechecking settings and profiles before copying into the backed-up active slot…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<(HojaUSBReadSnapshot, HojaUSBProfileInfo), Error> = Result {
                let connection: HojaUSBConnection
                do { connection = try HojaUSBConnection() }
                catch { throw HojaUSBProfileSwitchError.preflight }
                let fresh: HojaUSBReadSnapshot
                do {
                    fresh = try HojaUSBReadWorkflow.capture(from: connection)
                    guard fresh.privateBackup == exportedCurrentArchive else {
                        throw HojaProtocolError.invalidState
                    }
                } catch { throw HojaUSBProfileSwitchError.preflight }
                let copied = try HojaUSBProfileCopyWorkflow.perform(
                    on: connection, expected: expected, source: source,
                    target: expected.active)
                do {
                    let after = try HojaUSBReadWorkflow.capture(from: connection)
                    let beforeBinding = try HojaBoundConfigurationBackup.decode(fresh.privateBackup)
                    let afterBinding = try HojaBoundConfigurationBackup.decode(after.privateBackup)
                    guard after.firmware == fresh.firmware,
                          afterBinding.deviceMAC == beforeBinding.deviceMAC else {
                        throw HojaProtocolError.invalidState
                    }
                    return (after, copied)
                } catch { throw HojaUSBProfileSwitchError.uncertain }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let value):
                    self.snapshot = value.0
                    self.profileInfo = value.1
                    self.status = "Source profile copied into the active slot; settings and profile names passed two readbacks. Export a fresh backup."
                case .failure(let error):
                    self.profileInfo = nil
                    self.snapshot = nil
                    self.status = (error as? HojaUSBProfileSwitchError) == .preflight ?
                        "No profile command was sent; preflight changed or failed. Read settings and profiles again." :
                        "Profile copy outcome is uncertain. Reconnect and read settings and profiles before another edit."
                }
            }
        }
    }

    func monitorForTwentySeconds() { monitorInputs(for: 20) }

    func monitorInputs(for duration: TimeInterval = 120,
                       focusedInputCode: Int? = nil,
                       publishEveryRawReport: Bool = false,
                       previewMode: HojaRemapMode? = nil) {
        guard canStartInputMonitor else { return }
        guard duration > 0 && duration <= 120 else { return }
        guard previewMode == nil || focusedInputCode == nil else { return }
        if let previewMode {
            guard let snapshot, let hardwareDetails,
                  previewMode.isSupported(device: snapshot.device,
                                          hardware: hardwareDetails) else { return }
        }
        if let focusedInputCode {
            guard (0..<36).contains(focusedInputCode) else { return }
        }
        let cancellation = HojaMonitorCancellation()
        monitorCancellation = cancellation
        monitoring = true
        liveInput = nil
        liveRawInput = nil
        liveStickInput = nil
        liveLEDFrame = nil
        reportRate = nil
        streamTiming = nil
        monitoredFocusCode = focusedInputCode
        monitoredPreviewMode = previewMode
        status = previewMode.map { "Previewing \($0.title) mapping from the USB stream." } ??
            "Monitoring live USB input. Stop anytime; the session ends after \(Int(duration)) seconds."
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<Void, Error> = Result {
                let connection = try makeTransport()
                let previewTransport: (any HojaUSBMapperPreviewTransport)? = previewMode == nil ?
                    nil : connection as? any HojaUSBMapperPreviewTransport
                if previewMode != nil && previewTransport == nil {
                    throw HojaUSBError.previewUnavailable
                }
                // An ordinary static read starts the manufacturer's USB stream.
                // This call uses the bridge's read-only entry point.
                try connection.sendReadRequest(HojaStaticBlock.device.readRequest)
                if let previewMode, let previewTransport {
                    do { try HojaUSBMapperPreview.begin(previewMode, using: previewTransport) }
                    catch {
                        if case HojaUSBMapperPreviewError.unsupported = error {
                            throw HojaUSBError.previewUnavailable
                        }
                        // END is idempotent; try it even if the preview ACK was
                        // lost after the controller accepted the mode command.
                        do { try HojaUSBMapperPreview.end(using: previewTransport) }
                        catch { throw HojaUSBError.previewUnconfirmed }
                        throw HojaUSBError.previewUnavailable
                    }
                }
                var streamError: Error?
                do {
                if let focusedInputCode {
                    try connection.sendReadRequest(Data([0x05, 1, UInt8(focusedInputCode)]))
                }
                try connection.sendReadRequest(HojaLiveInputReport.Mode.raw.request)
                let stop = Date().addingTimeInterval(duration)
                var lastPublish = Date()
                var lastModeChange = Date()
                var lastLEDRequest = Date.distantPast
                var mode = HojaLiveInputReport.Mode.raw
                var reportCount = 0
                var validCount = 0
                var timing = HojaUSBStreamTiming()
                while Date() < stop && !cancellation.isStopped {
                    if cancellation.isStopped { break }
                    if Date().timeIntervalSince(lastLEDRequest) >= 0.5 {
                        try connection.sendReadRequest(HojaLEDFrame.request)
                        lastLEDRequest = Date()
                    }
                    if Date().timeIntervalSince(lastModeChange) >= 0.25 {
                        mode = mode == .raw ? .joysticks : .raw
                        try connection.sendReadRequest(mode.request)
                        lastModeChange = Date()
                    }
                    guard let packet = try connection.receivePacket(timeoutMs: 250) else { continue }
                    if cancellation.isStopped { break }
                    if let frame = HojaLEDFrame(packet) {
                        DispatchQueue.main.async { [weak self] in self?.liveLEDFrame = frame }
                        continue
                    }
                    guard packet.count == 64,
                          let report = try? HojaLiveInputReport(packet) else { continue }
                    timing.note(arrivalUptime: ProcessInfo.processInfo.systemUptime,
                                mode: report.mode.rawValue)
                    validCount += 1
                    reportCount += 1
                    if publishEveryRawReport && report.mode == .raw {
                        DispatchQueue.main.async { [weak self] in
                            guard let self, self.monitoring,
                                  !cancellation.isStopped else { return }
                            self.liveRawInput = report
                        }
                    }
                    let elapsed = Date().timeIntervalSince(lastPublish)
                    if elapsed >= 0.08 {
                        let rate = Int((Double(reportCount) / elapsed).rounded())
                        let timingSummary = timing.summary()
                        DispatchQueue.main.async { [weak self] in
                            guard let self, self.monitoring,
                                  !cancellation.isStopped else { return }
                            self.liveInput = report
                            if report.mode == .raw { self.liveRawInput = report }
                            else { self.liveStickInput = report }
                            self.reportRate = rate
                            self.streamTiming = timingSummary
                        }
                        lastPublish = Date()
                        reportCount = 0
                    }
                }
                guard validCount > 0 || cancellation.isStopped else {
                    throw HojaUSBError.disconnected
                }
                } catch { streamError = error }
                if let previewTransport {
                    do { try HojaUSBMapperPreview.end(using: previewTransport) }
                    catch { throw HojaUSBError.previewUnconfirmed }
                }
                if let streamError { throw streamError }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.monitoring = false
                self.monitoredFocusCode = nil
                self.monitoredPreviewMode = nil
                self.monitorCancellation = nil
                self.liveLEDFrame = nil
                self.liveRawInput = nil
                self.liveStickInput = nil
                self.liveInput = nil
                switch outcome {
                case .success:
                    self.status = "Live USB input monitoring ended. The displayed rate is the configuration stream, not gameplay latency."
                case .failure(let error): self.status = error.localizedDescription
                }
            }
        }
    }

    func stopInputMonitor() {
        monitorCancellation?.stop()
    }

    func restore(targetArchive: Data, exportedCurrentArchive: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU && !testingHaptic && !guidingCalibration && !readingHardware,
              snapshot?.privateBackup == exportedCurrentArchive else { return }
        restoring = true
        snapshot = nil // The read is stale as soon as staging begins.
        status = "Rechecking the exact current settings, then restoring and verifying…"
        let makeTransport = makeSettingsTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<HojaUSBReadSnapshot, Error> = Result {
                try HojaUSBSettingsWorkflow.restore(
                    targetArchive: targetArchive,
                    exportedCurrentArchive: exportedCurrentArchive,
                    using: makeTransport())
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.restoring = false
                switch outcome {
                case .success(let verified):
                    self.snapshot = verified
                    self.status = "Settings restored and verified twice. Reconnect the controller to check persistence after a power cycle."
                case .failure:
                    self.status = "Settings outcome uncertain or preflight failed. Do not retry blindly; reconnect and read current settings first."
                }
            }
        }
    }

    func resetMapping(mode: HojaRemapMode, exportedCurrentArchive: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              snapshot?.privateBackup == exportedCurrentArchive,
              let hardware = hardwareDetails else { return }
        restoring = true
        snapshot = nil
        status = "Rechecking and resetting only the \(mode.title) layout…"
        let makeTransport = makeMapperResetTransport
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<HojaUSBReadSnapshot, Error> = Result {
                try HojaUSBMapperResetWorkflow.reset(
                    mode: mode, exportedCurrentArchive: exportedCurrentArchive,
                    hardware: hardware, using: makeTransport())
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.restoring = false
                switch outcome {
                case .success(let verified):
                    self.snapshot = verified
                    self.status = "\(mode.title) defaults verified. Export a fresh private backup."
                case .failure:
                    self.status = "Mapping reset outcome uncertain or preflight failed. Reconnect and read current settings before any retry."
                }
            }
        }
    }

    func calibrateIMU(exportedCurrentArchive: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU && !testingHaptic && !guidingCalibration && !readingHardware,
              snapshot?.privateBackup == exportedCurrentArchive else { return }
        calibratingIMU = true
        snapshot = nil
        status = "Calibrating stationary motion sensors and verifying the saved result…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<HojaUSBReadSnapshot, Error> = Result {
                try HojaUSBIMUCalibrationWorkflow.calibrate(
                    exportedCurrentArchive: exportedCurrentArchive,
                    using: HojaUSBConnection())
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.calibratingIMU = false
                switch outcome {
                case .success(let verified):
                    self.snapshot = verified
                    self.status = "Motion calibration saved and verified twice. Export a fresh private backup."
                case .failure:
                    self.status = "Motion calibration outcome uncertain. Reconnect, read all settings and compare with the exported backup before retrying."
                }
            }
        }
    }

    func testHaptic() {
        guard !busy && !monitoring && !restoring && !calibratingIMU && !testingHaptic && !guidingCalibration &&
              !readingHardware else { return }
        testingHaptic = true
        status = "Running the manufacturer's one-second motor test…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<Void, Error> = Result {
                try HojaUSBHapticTestWorkflow.run(using: HojaUSBConnection())
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.testingHaptic = false
                switch outcome {
                case .success: self.status = "Motor test acknowledged; no settings changed"
                case .failure: self.status = "Motor test was not acknowledged; check the USB connection"
                }
            }
        }
    }

    func startGuidedCalibration(kind: HojaUSBGuidedCalibrationKind,
                                exportedCurrentArchive: Data) {
        guard !busy && !monitoring && !restoring && !calibratingIMU &&
              !testingHaptic && !guidingCalibration && !readingHardware,
              snapshot?.privateBackup == exportedCurrentArchive else { return }
        guidingCalibration = true
        guidedKind = kind
        snapshot = nil
        status = "Rechecking the current settings and starting calibration…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<HojaUSBGuidedCalibrationSession, Error> = Result {
                try HojaUSBGuidedCalibrationSession.start(
                    kind: kind, exportedCurrentArchive: exportedCurrentArchive,
                    using: HojaUSBConnection())
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                switch outcome {
                case .success(let session):
                    self.guidedSession = session
                    self.status = kind == .sticks ?
                        "Roll both sticks around their edges three times, then select Finish." :
                        "Fully squeeze and release both analog triggers three times, then select Finish."
                case .failure:
                    self.guidingCalibration = false
                    self.guidedKind = nil
                    self.status = "Calibration did not start safely. Power cycle the controller if sampling began, then read settings again."
                }
            }
        }
    }

    func finishGuidedCalibration() {
        guard canFinishGuidedCalibration, let session = guidedSession else { return }
        finishingGuidedCalibration = true
        status = "Finishing calibration, checking samples and saving once…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<HojaUSBReadSnapshot, Error> = Result {
                try session.finish()
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.guidedSession = nil
                self.guidedKind = nil
                self.guidingCalibration = false
                self.finishingGuidedCalibration = false
                switch outcome {
                case .success(let verified):
                    self.snapshot = verified
                    self.status = "Calibration saved and verified twice. Export a fresh private backup."
                case .failure:
                    self.snapshot = nil
                    self.status = "Calibration outcome uncertain. Power cycle the controller, then read and compare settings before retrying."
                }
            }
        }
    }

    func abandonGuidedCalibration() {
        guard canFinishGuidedCalibration else { return }
        guidedSession = nil
        guidedKind = nil
        guidingCalibration = false
        snapshot = nil
        status = "Sampling abandoned without SAVE_ALL. Power cycle the controller and read settings before trying again."
    }
}
