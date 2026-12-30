import Combine
import CoreBluetooth
import Foundation
import HojaConfigCore

public enum HojaConnectionState: String {
    case unavailable, idle, scanning, connecting, authenticating, pairing, ready, disconnecting
}

public struct HojaDiscoveredController: Identifiable {
    public let id: UUID
    public let name: String
    public let rssi: Int
}

// A bundle with NSBluetoothAlwaysUsageDescription is required. The controller
// must open its short-lived configuration beacon with Plus + Minus first.
public final class HojaBluetoothClient: NSObject, ObservableObject {
    private static let disconnectTimeoutMessage =
        "Bluetooth disconnect did not finish; restart the app before reconnecting"
    @Published public private(set) var state: HojaConnectionState = .unavailable
    @Published public private(set) var availabilityMessage: String?
    @Published public private(set) var isCheckingBluetooth = false
    @Published public private(set) var pairingCode: String?
    @Published public private(set) var pairingProgress: String?
    @Published public private(set) var lastError: String?
    @Published public private(set) var lastRead: String?
    @Published public private(set) var hosts: [HojaConsoleHostInfo] = []
    @Published public private(set) var hostReadStatus: String?
    @Published public private(set) var hostSelected: UInt8?
    @Published public private(set) var profiles: [HojaProfileInfo] = []
    @Published public private(set) var profileReadStatus: String?
    @Published public private(set) var startupProfiles: HojaStartupProfiles?
    @Published public private(set) var startupProfilesStatus: String?
    public var startupProfilesBackupData: Data? {
        guard let startupProfiles, let backupData,
              let bound = try? HojaBoundConfigurationBackup.decode(backupData),
              bound.firmware == firmwarePair else { return nil }
        return HojaStartupProfilesBackup.encode(settings: startupProfiles, bound: bound)
    }
    @Published public private(set) var turboSettings: [HojaTurboSetting] = []
    @Published public private(set) var turboReadStatus: String?
    @Published public private(set) var turboBackupData: Data?
    @Published public private(set) var turboToggleSupported = false
    @Published public private(set) var turboCapabilityStatus: String?
    @Published public private(set) var faceSequences: [HojaFaceSequenceReply] = []
    @Published public private(set) var faceSequenceStatus: String?
    @Published public private(set) var faceSequenceBackupData: Data?
    @Published public private(set) var rgbRules: [HojaRGBRuleReply] = []
    @Published public private(set) var rgbThreshold: UInt8?
    @Published public private(set) var rgbReadStatus: String?
    @Published public private(set) var rgbBackupData: Data?
    @Published public private(set) var firmwarePair: HojaFirmwarePair?
    @Published public private(set) var deviceCapabilities: HojaDeviceCapabilities?
    @Published public private(set) var analogCapabilities: HojaAnalogHardwareCapabilities?
    @Published public private(set) var identityStatus: String?
    @Published public private(set) var linkInfo: HojaLinkInfo?
    @Published public private(set) var updateInfo: HojaUpdateInfo?
    @Published public private(set) var diagnosticStatus: String?
    @Published public private(set) var hapticTestStatus: String?
    @Published public private(set) var liveInput: HojaLiveInputReport?
    @Published public private(set) var liveReportRate: Double?
    @Published public private(set) var liveInputStatus: String?
    @Published public private(set) var backupStatus: String?
    @Published public private(set) var backupData: Data?
    @Published public private(set) var restoreStatus: String?
    @Published public private(set) var imuCalibrationStatus: String?
    @Published public private(set) var triggerCalibrationStatus: String?
    @Published public private(set) var stickCalibrationStatus: String?
    @Published public private(set) var profileSnapshotStatus: String?
    @Published public private(set) var profileSnapshotData: Data?
    @Published public private(set) var profileCopyStatus: String?
    @Published public private(set) var profileRestoreStatus: String?
    @Published public private(set) var discovered: [HojaDiscoveredController] = []

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var writes: CBCharacteristic?
    private var notifies: CBCharacteristic?
    private var session = HojaSession()
    private var reader: HojaBlockReader?
    private var readerTimer: Timer?
    private var identityReader: HojaStaticBlockReader?
    private var identityTimer: Timer?
    private var identityDevice: Data?
    private var backupIndex: Int?
    private var backupBlocks: [HojaConfigBlock: Data] = [:]
    private var backupFirstBlocks: [HojaConfigBlock: Data] = [:]
    private var backupPass = 0
    private var restore: HojaConfigurationRestore?
    private var restorePackets: [Data] = []
    private var restoreWriting = false
    private var restoreAdvancePending = false
    private var restoreTimer: Timer?
    private var imuCalibration: HojaIMUCalibration?
    private var imuCalibrationTimer: Timer?
    private var triggerCalibration: HojaTriggerCalibration?
    private var triggerCalibrationTimer: Timer?
    private var stickCalibration: HojaStickCalibration?
    private var stickCalibrationTimer: Timer?
    private var stickCalibrationPackets: [Data] = []
    private var stickCalibrationWriting = false
    private var outstandingWrites = 0
    private var requestedHostIndex: UInt8?
    private var hostReadTimer: Timer?
    private var hostSelectionEdit: HojaHostSelectionEdit?
    private var hostClassificationEdit: HojaHostClassificationEdit?
    private var hostProfileEdit: HojaHostProfileEdit?
    private var hostPriorityEdit: HojaHostPriorityEdit?
    private var requestedProfileIndex: UInt8?
    private var profileReadTimer: Timer?
    private var profileReadBuffer: [HojaProfileInfo] = []
    private var profileSwitch: HojaProfileSwitch?
    private var profileRename: HojaProfileRename?
    private var profileCopy: HojaProfileCopy?
    private var profileCopyTimer: Timer?
    private var profileCopyStarted: Date?
    private var confirmedActiveProfile: UInt8?
    private var startupProfilesTimer: Timer?
    private var startupProfilesFirst: HojaStartupProfiles?
    private var startupProfilesReadPass = 0
    private var startupProfilesProbeVersion: UInt8 = 2
    private var startupProfilesEdit: HojaStartupProfilesEdit?
    private var profileSnapshot: HojaProfileSnapshotTransaction?
    private var profileSnapshotTimer: Timer?
    private var profileSnapshotStarted: Date?
    private var profileRestore: HojaProfileRestoreTransaction?
    private var profileRestoreTimer: Timer?
    private var profileRestoreStarted: Date?
    private var profileRestoreAdvancePending = false
    private var turboReadTimer: Timer?
    private var turboCapabilityTimer: Timer?
    private var turboReadPass: UInt8 = 0
    private var turboFirstSettings: [HojaTurboSetting] = []
    private var turboEdit: HojaTurboEdit?
    private var faceSequenceTimer: Timer?
    private var faceSequenceRequested: UInt8?
    private var faceSequencePass: UInt8 = 0
    private var faceSequenceFirst: [HojaFaceSequenceReply] = []
    private var faceSequenceVersion: UInt8 = 2
    private var faceSequenceEdit: HojaFaceSequenceEdit?
    private var rgbReadTimer: Timer?
    private var rgbRequestedIndex: UInt8?
    private var rgbExpectedCount: UInt8 = 0
    private var rgbReadPass: UInt8 = 0
    private var rgbFirstRules: [HojaRGBRuleReply] = []
    private var rgbFirstThreshold: UInt8?
    private var rgbEdit: HojaRGBEdit?
    private var rgbThresholdEdit: HojaRGBThresholdEdit?
    private var diagnosticTimer: Timer?
    private var hapticTestTimer: Timer?
    private var liveWindowStart: Date?
    private var liveWindowCount = 0
    private var liveLastPublished: Date?
    private let tokens = HojaTokenStore()
    private var keepalive: Timer?
    private var scanTimer: Timer?
    private var connectionTimer: Timer?
    private var disconnectingPeripheral: CBPeripheral?
    private var disconnectTimer: Timer?
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]

    public override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
        availabilityMessage = Self.availabilityMessage(for: central.state,
                                                        authorization: CBManager.authorization)
        // One bounded retry covers a manager that never receives its initial
        // delegate state. No scan, connection, or device command is issued.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self else { return }
            if Self.shouldRetryInitialManager(state: self.central.state,
                                              authorization: CBManager.authorization) {
                self.central.delegate = nil
                self.central = CBCentralManager(delegate: self, queue: .main)
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                    self?.refreshInitialAvailability()
                }
            } else {
                self.refreshInitialAvailability()
            }
        }
    }

    static func shouldRetryInitialManager(state: CBManagerState,
                                          authorization: CBManagerAuthorization) -> Bool {
        state == .unknown && authorization == .allowedAlways
    }

    private func refreshInitialAvailability() {
        if central.state == .unknown {
            availabilityMessage = Self.availabilityMessage(for: .unknown,
                                                            authorization: CBManager.authorization,
                                                            afterInitialization: true)
        } else {
            centralManagerDidUpdateState(central)
        }
    }

    // A user action after NSApplication launch gives macOS a fresh opportunity
    // to request Bluetooth access. It never scans or contacts a controller.
    public func checkBluetoothAccess() {
        guard state == .unavailable, !isCheckingBluetooth,
              peripheral == nil, disconnectingPeripheral == nil else { return }
        isCheckingBluetooth = true
        availabilityMessage = "Waiting for macOS Bluetooth authorization…"
        central.delegate = nil
        central = CBCentralManager(delegate: self, queue: .main,
                                   options: [CBCentralManagerOptionShowPowerAlertKey: false])
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self else { return }
            self.isCheckingBluetooth = false
            self.refreshInitialAvailability()
        }
    }

    static func availabilityMessage(for state: CBManagerState,
                                    authorization: CBManagerAuthorization,
                                    afterInitialization: Bool = false) -> String? {
        switch state {
        case .poweredOn:
            return nil
        case .poweredOff:
            return "Mac Bluetooth is off. Turn it on in System Settings."
        case .unauthorized:
            switch authorization {
            case .denied:
                return "Leviathan's Bluetooth access is denied. Enable it in System Settings → Privacy & Security → Bluetooth."
            case .restricted:
                return "Bluetooth access is restricted by this Mac's settings."
            default:
                return "Bluetooth permission is pending. Check the macOS permission prompt or Bluetooth privacy settings."
            }
        case .unsupported:
            return "This Mac does not provide a CoreBluetooth adapter. USB configuration remains available."
        case .resetting:
            return "Mac Bluetooth is restarting. Wait for it to become available."
        case .unknown:
            if !afterInitialization { return "Checking Mac Bluetooth availability…" }
            switch authorization {
            case .allowedAlways:
                return "Mac CoreBluetooth did not initialize. USB configuration remains available; restart Bluetooth or Leviathan."
            case .denied:
                return "Leviathan's Bluetooth access is denied. Enable it in System Settings → Privacy & Security → Bluetooth."
            case .restricted:
                return "Bluetooth access is restricted by this Mac's settings."
            case .notDetermined:
                return "Bluetooth permission has not been decided. Check the macOS prompt or Bluetooth privacy settings."
            @unknown default:
                return "Mac Bluetooth authorization is unknown. USB configuration remains available."
            }
        @unknown default:
            return "Mac Bluetooth state is unknown. USB configuration remains available."
        }
    }

    public func scan() {
        guard central.state == .poweredOn, state == .idle,
              peripheral == nil, disconnectingPeripheral == nil else { return }
        pairingCode = nil
        pairingProgress = nil
        lastError = nil
        discovered = []
        discoveredPeripherals = [:]
        state = .scanning
        central.scanForPeripherals(withServices: [CBUUID(nsuuid: HojaBLE.service)],
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        scanTimer?.invalidate()
        scanTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: false) { [weak self] _ in
            self?.stopScan()
        }
    }

    public func stopScan() {
        central.stopScan()
        scanTimer?.invalidate()
        scanTimer = nil
        if state == .scanning { state = .idle }
    }

    public func connect(to id: UUID) {
        guard state == .scanning || state == .idle,
              disconnectingPeripheral == nil,
              let found = discoveredPeripherals[id] else { return }
        stopScan()
        peripheral = found
        found.delegate = self
        state = .connecting
        connectionTimer?.invalidate()
        connectionTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) { [weak self, weak found] _ in
            guard let self, let found, self.peripheral === found,
                  self.state == .connecting else { return }
            self.fail("Bluetooth connection or service discovery timed out")
        }
        central.connect(found)
    }

    public func disconnect() {
        stopScan()
        if restore != nil {
            lastError = "Settings restore interrupted; reconnect and read current settings before another write"
        } else if imuCalibration != nil {
            lastError = "IMU calibration interrupted; reconnect and inspect current settings"
        } else if triggerCalibration != nil {
            lastError = "Trigger calibration interrupted; power cycle, then compare settings with the private backup"
        } else if stickCalibration != nil {
            lastError = "Stick calibration interrupted; power cycle, then compare settings with the private backup"
        } else if profileSnapshot != nil {
            lastError = "Saved-profile backup interrupted; reconnect and read it again"
        } else if profileRestore != nil {
            lastError = "Saved-profile restore interrupted; reconnect and inspect the durable profiles"
        }
        let toCancel = peripheral
        if let toCancel, disconnectingPeripheral == nil {
            disconnectingPeripheral = toCancel
        }
        reset()
        if let pending = disconnectingPeripheral {
            state = central.state == .poweredOn ? .disconnecting : .unavailable
            if toCancel === pending {
                disconnectTimer?.invalidate()
                disconnectTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) {
                    [weak self, weak pending] _ in
                    guard let self, let pending,
                          self.disconnectingPeripheral === pending else { return }
                    self.lastError = Self.disconnectTimeoutMessage
                }
                pending.delegate = nil
                central.cancelPeripheralConnection(pending)
            }
        }
    }

    private func finishPendingDisconnect(_ candidate: CBPeripheral) -> Bool {
        guard disconnectingPeripheral === candidate else { return false }
        disconnectTimer?.invalidate()
        disconnectTimer = nil
        disconnectingPeripheral = nil
        if lastError == Self.disconnectTimeoutMessage { lastError = nil }
        state = central.state == .poweredOn ? .idle : .unavailable
        return true
    }

    // Public manufacturer block reads and restores must not overlap an edit or
    // another read. A late response from a prior operation could otherwise be
    // mistaken for the current snapshot. Keep this one list in sync with every
    // asynchronous operation added to this client.
    private var hasPendingConfigurationWork: Bool {
        outstandingWrites != 0 || reader != nil || identityReader != nil ||
        backupIndex != nil || restore != nil || imuCalibration != nil ||
        triggerCalibration != nil || stickCalibration != nil ||
        requestedHostIndex != nil || requestedProfileIndex != nil ||
        startupProfilesTimer != nil || startupProfilesEdit != nil ||
        profileSwitch != nil || profileRename != nil || profileCopy != nil ||
        profileSnapshot != nil || profileRestore != nil ||
        hostSelectionEdit != nil || hostClassificationEdit != nil ||
        hostProfileEdit != nil || hostPriorityEdit != nil ||
        turboReadTimer != nil || turboCapabilityTimer != nil || turboEdit != nil ||
        faceSequenceTimer != nil || faceSequenceEdit != nil ||
        rgbReadTimer != nil || rgbEdit != nil || rgbThresholdEdit != nil ||
        diagnosticTimer != nil || hapticTestTimer != nil
    }

    public func read(_ block: HojaConfigBlock) throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        try requestBlock(block)
    }

    // Reads every manufacturer block over the existing authenticated session.
    // The resulting private bytes stay in memory until the owner exports them.
    public func readBackup() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard firmwarePair != nil, !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        try beginBackupRead()
    }

    private func beginBackupRead() throws {
        backupData = nil
        profileSnapshotData = nil
        profileSnapshotStatus = nil
        backupBlocks = [:]
        backupFirstBlocks = [:]
        backupPass = 0
        backupIndex = 0
        backupStatus = "Reading active HHL blocks (pass 1 of 2)"
        do { try requestBlock(HojaConfigBlock.allCases[0]) }
        catch { backupIndex = nil; backupBlocks = [:]; backupFirstBlocks = [:]; throw error }
    }

    // A current, twice-read bound snapshot must already have been exported by
    // the owner. The target is another bound archive for this exact device and
    // firmware pair. No write starts when either identity differs.
    public func restoreActiveSettings(targetArchive: Data,
                                      exportedCurrentBackup: Data) throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard let current = backupData, current == exportedCurrentBackup,
              !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        let plan = try HojaConfigurationRestore(targetArchive: targetArchive,
                                                currentArchive: current)
        guard plan.phase != .complete else {
            restoreStatus = "Selected archive matches the exported snapshot; no write requested"
            return
        }
        restore = plan
        backupData = nil
        restoreStatus = "Re-reading current settings twice before any write"
        do { try beginBackupRead() }
        catch { failRestore(); throw error }
    }

    // Match HHL's stationary six-second IMU calibration using its existing
    // command. Require a separately exported current backup; verify all nine
    // blocks before the command and after the persistent save.
    public func calibrateIMU(exportedCurrentBackup: Data) throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard let current = backupData, current == exportedCurrentBackup,
              let pair = firmwarePair, !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        let transaction = try HojaIMUCalibration(currentArchive: current)
        guard try HojaBoundConfigurationBackup.decode(current).firmware == pair else {
            throw HojaProtocolError.invalidState
        }
        imuCalibration = transaction
        imuCalibrationStatus = "Checking current settings twice before calibration"
        do { try beginBackupRead() }
        catch { failIMUCalibration(); throw error }
    }

    private func armIMUCalibrationTimer(_ seconds: TimeInterval) {
        imuCalibrationTimer?.invalidate()
        imuCalibrationTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            guard let self, self.imuCalibration != nil else { return }
            self.failIMUCalibration()
        }
    }

    private func failIMUCalibration() {
        disconnect()
        lastError = "IMU calibration unverified. Reconnect, read current settings and compare with the exported private backup before another write."
        imuCalibrationStatus = "Calibration unverified; current RAM may differ from saved settings"
    }

    public var triggerCalibrationCanFinish: Bool {
        triggerCalibration?.phase == .sampling
    }

    public func startTriggerCalibration(exportedCurrentBackup: Data) throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard let current = backupData, current == exportedCurrentBackup,
              let pair = firmwarePair, !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        let transaction = try HojaTriggerCalibration(currentArchive: current)
        guard try HojaBoundConfigurationBackup.decode(current).firmware == pair else {
            throw HojaProtocolError.invalidState
        }
        triggerCalibration = transaction
        triggerCalibrationStatus = "Checking current settings twice before calibration"
        do { try beginBackupRead() }
        catch { failTriggerCalibration(); throw error }
    }

    public func finishTriggerCalibration() throws {
        guard state == .ready, var transaction = triggerCalibration else {
            throw HojaProtocolError.invalidState
        }
        let command = try transaction.beginFinish()
        triggerCalibration = transaction
        triggerCalibrationStatus = "Stopping trigger sampling"
        do {
            try send(HojaWrite.webPacket(command))
            armTriggerCalibrationTimer(10)
        } catch { failTriggerCalibration(); throw error }
    }

    private func armTriggerCalibrationTimer(_ seconds: TimeInterval) {
        triggerCalibrationTimer?.invalidate()
        triggerCalibrationTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            guard let self, self.triggerCalibration != nil else { return }
            self.failTriggerCalibration()
        }
    }

    private func failTriggerCalibration() {
        disconnect()
        lastError = "Trigger calibration unverified. Power cycle the controller, then reconnect and compare all settings with the exported private backup before another write."
        triggerCalibrationStatus = "Trigger calibration unverified; live RAM may differ from saved settings"
    }

    public var stickCalibrationCanFinish: Bool {
        stickCalibration?.phase == .sampling
    }

    public func startStickCalibration(exportedCurrentBackup: Data) throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard let current = backupData, current == exportedCurrentBackup,
              let pair = firmwarePair, !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        let transaction = try HojaStickCalibration(currentArchive: current)
        guard try HojaBoundConfigurationBackup.decode(current).firmware == pair else {
            throw HojaProtocolError.invalidState
        }
        stickCalibration = transaction
        stickCalibrationStatus = "Checking current settings twice before calibration"
        do { try beginBackupRead() }
        catch { failStickCalibration(); throw error }
    }

    public func finishStickCalibration() throws {
        guard state == .ready, var transaction = stickCalibration else {
            throw HojaProtocolError.invalidState
        }
        let command = try transaction.beginFinish()
        stickCalibration = transaction
        stickCalibrationStatus = "Stopping stick sampling"
        do {
            try send(HojaWrite.webPacket(command))
            armStickCalibrationTimer(10)
        } catch { failStickCalibration(); throw error }
    }

    private func armStickCalibrationTimer(_ seconds: TimeInterval) {
        stickCalibrationTimer?.invalidate()
        stickCalibrationTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            guard let self, self.stickCalibration != nil else { return }
            self.failStickCalibration()
        }
    }

    private func failStickCalibration() {
        disconnect()
        lastError = "Stick calibration unverified. Power cycle the controller, then reconnect and compare all settings with the exported private backup before another write."
        stickCalibrationStatus = "Stick calibration unverified; live RAM may differ from saved settings"
    }

    private func sendNextStickCalibrationPacket() throws {
        guard var transaction = stickCalibration else { throw HojaProtocolError.invalidState }
        if !stickCalibrationPackets.isEmpty {
            try send(HojaWrite.webPacket(stickCalibrationPackets.removeFirst()))
        } else if outstandingWrites == 0 {
            stickCalibrationWriting = false
            try transaction.didSendCurveRestore()
            stickCalibration = transaction
            stickCalibrationStatus = "Checking preserved stick response curves"
            try requestBlock(.analog)
        }
    }

    private func startNextRestoreBlock() throws {
        guard let restore, restore.nextBlock != nil else {
            throw HojaProtocolError.invalidState
        }
        if outstandingWrites != 0 {
            restoreAdvancePending = true
            armRestoreTimer(seconds: 5)
            return
        }
        restoreAdvancePending = false
        restorePackets = try restore.writePacketsForNextBlock()
        restoreWriting = true
        try sendNextRestorePacket()
    }

    private func sendNextRestorePacket() throws {
        if restorePackets.isEmpty {
            restoreWriting = false
            restoreTimer?.invalidate()
            restoreTimer = nil
            guard let block = restore?.nextBlock else { throw HojaProtocolError.invalidState }
            try requestBlock(block)
            restoreStatus = "Reading staged \(block) block before save"
        } else {
            try send(HojaWrite.webPacket(restorePackets.removeFirst()))
            armRestoreTimer(seconds: 5)
        }
    }

    private func armRestoreTimer(seconds: TimeInterval) {
        restoreTimer?.invalidate()
        restoreTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            guard let self, self.restore != nil else { return }
            self.failRestore()
        }
    }

    private func failRestore() {
        restore = nil
        restorePackets = []
        restoreWriting = false
        restoreAdvancePending = false
        restoreTimer?.invalidate()
        restoreTimer = nil
        reader = nil
        readerTimer?.invalidate()
        readerTimer = nil
        backupIndex = nil
        backupBlocks = [:]
        backupFirstBlocks = [:]
        backupPass = 0
        backupData = nil
        backupStatus = nil
        restoreStatus = "Restore unverified. Stop writes; reconnect and read current settings. Live RAM may be partial."
    }

    private func requestBlock(_ block: HojaConfigBlock) throws {
        reader = HojaBlockReader(block: block)
        lastRead = nil
        do { try send(HojaWrite.webPacket(block.readRequest)) }
        catch { reader = nil; throw error }
        armReaderTimer()
    }

    private func armReaderTimer() {
        readerTimer?.invalidate()
        readerTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.reader != nil else { return }
            if self.restore != nil { self.failRestore(); return }
            if self.imuCalibration != nil { self.failIMUCalibration(); return }
            if self.triggerCalibration != nil { self.failTriggerCalibration(); return }
            if self.stickCalibration != nil { self.failStickCalibration(); return }
            self.reader = nil
            if self.backupIndex == nil { self.lastRead = "Configuration read timed out" }
            else { self.backupStatus = "Backup read timed out" }
            self.backupIndex = nil
            self.backupBlocks = [:]
            self.backupFirstBlocks = [:]
            self.backupPass = 0
        }
    }

    public func readHosts() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        hosts = []
        hostSelected = nil
        hostReadStatus = "Reading host metadata"
        try requestHost(HojaConsoleHosts.headerOnly)
    }

    public func readHostCaptureStatus() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        try requestHost(HojaConsoleHosts.captureStatus)
    }

    private func requestHost(_ index: UInt8) throws {
        requestedHostIndex = index
        do { try send(HojaWrite.webPacket(HojaConsoleHosts.request(index: index))) }
        catch { requestedHostIndex = nil; throw error }
        hostReadTimer?.invalidate()
        hostReadTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.requestedHostIndex != nil else { return }
            self.requestedHostIndex = nil
            self.hostSelectionEdit = nil
            self.hostClassificationEdit = nil
            self.hostProfileEdit = nil
            self.hostPriorityEdit = nil
            self.hosts = []
            self.hostSelected = nil
            self.hostReadStatus = "Host extension unavailable or timed out"
        }
    }

    public func selectHost(_ index: UInt8) throws {
        guard state == .ready, !hasPendingConfigurationWork else { throw HojaProtocolError.invalidState }
        let edit = try HojaHostSelectionEdit(selected: index, current: hostSelected,
                                            hosts: hosts)
        try send(HojaWrite.webPacket(edit.writeRequest()))
        confirmedActiveProfile = nil
        invalidateProfileBackups()
        hostSelectionEdit = edit
        requestedHostIndex = 0xFD // Busy sentinel until the 0xB2 acknowledgement.
        hostReadStatus = "Saving selected host; waiting for controller acknowledgement"
        hostReadTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.hostSelectionEdit != nil else { return }
            self.hostSelectionEdit = nil
            self.requestedHostIndex = nil
            self.hostReadTimer = nil
            self.hostSelected = nil
            self.hostReadStatus = "Host selection unverified; read host metadata again"
        }
    }

    // The owner identifies the saved console. No type is inferred from a
    // Bluetooth address; the guarded command preserves the bond and profile.
    public func classifyHost(_ index: UInt8, consoleType: UInt8, wake: UInt8) throws {
        guard state == .ready, firmwarePair != nil,
              !hasPendingConfigurationWork else { throw HojaProtocolError.invalidState }
        let edit = try HojaHostClassificationEdit(index: index, consoleType: consoleType,
                                                  wake: wake, selected: hostSelected, hosts: hosts)
        try send(HojaWrite.webPacket(edit.writeRequest()))
        hostClassificationEdit = edit
        requestedHostIndex = 0xFD
        hostReadStatus = "Saving owner console classification; waiting for acknowledgement"
        hostReadTimer?.invalidate()
        hostReadTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.hostClassificationEdit != nil else { return }
            self.failHostClassification()
        }
    }

    private func failHostClassification() {
        hostClassificationEdit = nil
        requestedHostIndex = nil
        hostReadTimer?.invalidate()
        hostReadTimer = nil
        hosts = []
        hostSelected = nil
        hostReadStatus = "Console classification unverified; read host metadata again"
    }

    public func associateHostProfile(_ index: UInt8, profile: UInt8) throws {
        guard state == .ready, firmwarePair != nil, !hasPendingConfigurationWork,
              profiles.count == HojaProfiles.count else { throw HojaProtocolError.invalidState }
        let edit = try HojaHostProfileEdit(index: index, profile: profile,
                                           selected: hostSelected, hosts: hosts)
        try send(HojaWrite.webPacket(edit.writeRequest()))
        hostProfileEdit = edit
        requestedHostIndex = 0xFD
        hostReadStatus = "Saving host profile association; waiting for acknowledgement"
        hostReadTimer?.invalidate()
        hostReadTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.hostProfileEdit != nil else { return }
            self.failHostProfile()
        }
    }

    private func failHostProfile() {
        hostProfileEdit = nil
        requestedHostIndex = nil
        hostReadTimer?.invalidate()
        hostReadTimer = nil
        hosts = []
        hostSelected = nil
        hostReadStatus = "Host profile association unverified; read host metadata again"
    }

    public func setHostPriority(_ index: UInt8, priority: UInt8) throws {
        guard state == .ready, firmwarePair != nil,
              !hasPendingConfigurationWork else { throw HojaProtocolError.invalidState }
        let edit = try HojaHostPriorityEdit(index: index, priority: priority,
                                            selected: hostSelected, hosts: hosts)
        try send(HojaWrite.webPacket(edit.writeRequest()))
        hostPriorityEdit = edit
        requestedHostIndex = 0xFD
        hostReadStatus = "Saving automatic host priority; waiting for acknowledgement"
        hostReadTimer?.invalidate()
        hostReadTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.hostPriorityEdit != nil else { return }
            self.failHostPriority()
        }
    }

    private func failHostPriority() {
        hostPriorityEdit = nil
        requestedHostIndex = nil
        hostReadTimer?.invalidate()
        hostReadTimer = nil
        hosts = []
        hostSelected = nil
        hostReadStatus = "Host priority unverified; read host metadata again"
    }

    public func readProfiles() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        profiles = []
        profileReadBuffer = []
        profileReadStatus = "Reading profiles"
        do { try requestProfile(0) }
        catch { profileReadStatus = "Profile request could not be sent"; throw error }
    }

    public func readStartupProfiles() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard !hasPendingConfigurationWork else { throw HojaProtocolError.invalidState }
        startupProfiles = nil
        startupProfilesFirst = nil
        startupProfilesReadPass = 0
        startupProfilesProbeVersion = 2
        startupProfilesStatus = "Reading optional startup profile chords"
        do { try requestStartupProfiles() }
        catch { failStartupProfiles("Startup profile request could not be sent"); throw error }
    }

    private func requestStartupProfiles() throws {
        try send(HojaWrite.webPacket(Data([HojaStartupProfiles.id,
                                            startupProfilesProbeVersion, 0])))
        startupProfilesTimer?.invalidate()
        startupProfilesTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) {
            [weak self] _ in
            guard let self else { return }
            if self.startupProfilesReadPass == 0 && self.startupProfilesProbeVersion == 2 {
                self.startupProfilesProbeVersion = 1
                do { try self.requestStartupProfiles() }
                catch { self.failStartupProfiles("Startup profile fallback request failed") }
            } else {
                self.failStartupProfiles("Startup profile extension unavailable or timed out")
            }
        }
    }

    private func failStartupProfiles(_ message: String) {
        startupProfilesTimer?.invalidate()
        startupProfilesTimer = nil
        startupProfiles = nil
        startupProfilesFirst = nil
        startupProfilesEdit = nil
        startupProfilesStatus = message
    }

    public func updateStartupProfiles(_ desired: HojaStartupProfiles,
                                      exportedSettingsBackup: Data,
                                      exportedShortcutBackup: Data) throws {
        guard state == .ready, let current = startupProfiles,
              let backupData, backupData == exportedSettingsBackup,
              let firmwarePair, !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        let backup = try HojaBoundConfigurationBackup.decode(backupData)
        guard backup.firmware == firmwarePair else { throw HojaProtocolError.invalidState }
        guard try HojaStartupProfilesBackup.decode(exportedShortcutBackup,
                                                   bound: backup,
                                                   active: current.active,
                                                   wireVersion: current.wireVersion) == current else {
            throw HojaProtocolError.invalidState
        }
        let edit = try HojaStartupProfilesEdit(current: current, desired: desired)
        try send(HojaWrite.webPacket(edit.request))
        startupProfilesEdit = edit
        startupProfiles = nil
        startupProfilesStatus = "Saving startup chord; waiting for durable acknowledgement"
        startupProfilesTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: false) {
            [weak self] _ in
            self?.failStartupProfiles("Startup chord outcome unknown; read again before retrying")
        }
    }

    public func switchProfile(to index: UInt8) throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        let transaction = try HojaProfileSwitch(target: index, current: profiles)
        profileSwitch = transaction
        confirmedActiveProfile = nil
        invalidateProfileBackups()
        requestedProfileIndex = .max // Distinguishes the deferred SWITCH reply from INFO.
        profiles = []
        profileReadStatus = "Switching profile and verifying two full reads"
        do { try send(HojaWrite.webPacket(transaction.request)) }
        catch { failProfileSwitch(); throw error }
        armProfileTimer()
    }

    private func failProfileSwitch() {
        profileReadTimer?.invalidate()
        profileReadTimer = nil
        requestedProfileIndex = nil
        profileReadBuffer = []
        profileSwitch = nil
        profiles = []
        profileReadStatus = "Profile switch unverified; read profiles again"
    }

    public func renameProfile(_ index: UInt8, to name: String,
                              exportedSettingsBackup: Data,
                              exportedProfileBackup: Data) throws {
        guard state == .ready,
              let settingsData = backupData, settingsData == exportedSettingsBackup,
              let profileData = profileSnapshotData, profileData == exportedProfileBackup,
              let firmwarePair, !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        let settings = try HojaBoundConfigurationBackup.decode(settingsData)
        let saved = try HojaPrivateProfilesBackup.decode(profileData)
        guard settings.firmware == firmwarePair, saved.firmware == firmwarePair,
              saved.deviceMAC == settings.deviceMAC,
              try saved.matchesProfileNames(profiles) else { throw HojaProtocolError.invalidState }
        profileRename = try HojaProfileRename(target: index, name: name, current: profiles)
        profileReadBuffer = []
        profileReadStatus = "Checking current profile twice before rename"
        do { try requestProfile(0) }
        catch { failProfileRename(); throw error }
    }

    private func failProfileRename() {
        profileReadTimer?.invalidate()
        profileReadTimer = nil
        requestedProfileIndex = nil
        profileReadBuffer = []
        profileRename = nil
        profiles = []
        invalidateProfileBackups()
        profileReadStatus = "Profile rename unverified; read profiles and saved backup again"
    }

    public func copyInactiveProfile(from source: UInt8, to target: UInt8,
                                    exportedSettingsBackup: Data,
                                    exportedProfileBackup: Data) throws {
        guard state == .ready, let pair = firmwarePair,
              let settingsData = backupData, settingsData == exportedSettingsBackup,
              let profileData = profileSnapshotData, profileData == exportedProfileBackup,
              !hasPendingConfigurationWork else { throw HojaProtocolError.invalidState }
        let settings = try HojaBoundConfigurationBackup.decode(settingsData)
        let saved = try HojaPrivateProfilesBackup.decode(profileData)
        guard settings.firmware == pair, saved.firmware == pair,
              settings.deviceMAC == saved.deviceMAC else { throw HojaProtocolError.invalidState }
        profileCopy = try HojaProfileCopy(source: source, target: target,
                                         profiles: profiles, saved: saved)
        profileCopyStarted = Date()
        profileCopyStatus = "Checking both saved records twice before copy"
        do { try sendProfileCopyRequest() }
        catch { failProfileCopy(); throw error }
    }

    private func sendProfileCopyRequest() throws {
        guard let request = profileCopy?.request else { throw HojaProtocolError.invalidState }
        try send(HojaWrite.webPacket(request))
        profileCopyTimer?.invalidate()
        profileCopyTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
            guard let self, self.profileCopy != nil else { return }
            self.failProfileCopy()
        }
    }

    private func failProfileCopy() {
        profileCopyTimer?.invalidate()
        profileCopyTimer = nil
        profileCopy = nil
        profileCopyStarted = nil
        profiles = []
        invalidateProfileBackups()
        profileCopyStatus = "Profile copy unverified; read profiles and export fresh backups"
    }

    private func invalidateProfileBackups() {
        // A profile switch changes live HHL blocks and can save its previous
        // profile record. Old exports must never be offered as current state.
        backupData = nil
        backupStatus = nil
        lastRead = nil
        profileSnapshotData = nil
        profileSnapshotStatus = nil
    }

    // Binding to a twice-read active HHL archive supplies this controller's
    // own MAC and firmware pair for the private profile export.
    public func readSavedProfileBackup() throws {
        guard state == .ready, let activeBackup = backupData, firmwarePair != nil,
              !hasPendingConfigurationWork else { throw HojaProtocolError.invalidState }
        let bound = try HojaBoundConfigurationBackup.decode(activeBackup)
        guard bound.firmware == firmwarePair else { throw HojaProtocolError.invalidState }
        profileSnapshotData = nil
        profileSnapshot = try HojaProfileSnapshotTransaction(boundSettings: bound)
        profileSnapshotStarted = Date()
        profileSnapshotStatus = profileSnapshot?.progress
        do { try sendProfileSnapshotRequest() }
        catch { failProfileSnapshot(); throw error }
    }

    private func sendProfileSnapshotRequest() throws {
        guard let request = profileSnapshot?.request else {
            throw HojaProtocolError.invalidState
        }
        try send(HojaWrite.webPacket(request))
        profileSnapshotTimer?.invalidate()
        profileSnapshotTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
            guard let self, self.profileSnapshot != nil else { return }
            self.failProfileSnapshot()
        }
    }

    private func failProfileSnapshot() {
        profileSnapshotTimer?.invalidate()
        profileSnapshotTimer = nil
        profileSnapshot = nil
        profileSnapshotStarted = nil
        profileSnapshotData = nil
        profileSnapshotStatus = "Saved-profile read incomplete or unsupported; no backup exported"
    }

    public func restoreSavedProfile(targetArchive: Data, exportedCurrentArchive: Data,
                                    profile: UInt8) throws {
        guard state == .ready, let pair = firmwarePair,
              let peripheral, peripheral.maximumWriteValueLength(for: .withResponse) >= 43,
              let current = profileSnapshotData,
              let active = profiles.first?.activeIndex,
              profiles.count == HojaProfiles.count,
              !hasPendingConfigurationWork else { throw HojaProtocolError.invalidState }
        let transaction = try HojaProfileRestoreTransaction(
            targetArchive: targetArchive, currentArchive: current,
            exportedCurrentArchive: exportedCurrentArchive, firmware: pair,
            activeProfile: active, profile: profile,
            token: UInt32.random(in: 1...UInt32.max))
        profileRestore = transaction
        profileRestoreStarted = Date()
        profileRestoreStatus = "Staging inactive profile \(profile + 1) in controller RAM"
        do { try sendProfileRestoreRequest() }
        catch { failProfileRestore(); throw error }
    }

    private func armProfileRestoreTimer() {
        profileRestoreTimer?.invalidate()
        profileRestoreTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
            guard let self, self.profileRestore != nil else { return }
            self.failProfileRestore()
        }
    }

    private func sendProfileRestoreRequest() throws {
        guard let request = profileRestore?.request,
              outstandingWrites == 0 else { throw HojaProtocolError.invalidState }
        try send(HojaWrite.webPacket(request))
        profileRestoreAdvancePending = false
        armProfileRestoreTimer()
    }

    private func failProfileRestore() {
        profileRestoreTimer?.invalidate()
        profileRestoreTimer = nil
        profileRestore = nil
        profileRestoreStarted = nil
        profileRestoreAdvancePending = false
        profileSnapshotData = nil
        profileSnapshotStatus = nil
        profiles = []
        profileReadStatus = nil
        profileRestoreStatus = "Saved-profile restore unverified; read all profiles again before retrying"
    }

    public func readDiagnostics() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        updateInfo = nil
        diagnosticStatus = "Reading battery and updater status"
        do { try send(HojaWrite.requestUpdateInfo) }
        catch { diagnosticStatus = "Diagnostics request could not be sent"; throw error }
        diagnosticTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.diagnosticTimer != nil else { return }
            self.diagnosticTimer = nil
            self.diagnosticStatus = "Diagnostics request timed out"
        }
    }

    public func testHaptics() throws {
        guard state == .ready, !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        hapticTestStatus = "Testing motor for approximately one second"
        do { try send(HojaWrite.webPacket(HojaHapticTest.request)) }
        catch { hapticTestStatus = "Haptic test request failed"; throw error }
        hapticTestTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
            guard let self, self.hapticTestTimer != nil else { return }
            self.hapticTestTimer = nil
            self.hapticTestStatus = "Haptic test not acknowledged; check the connection"
        }
    }

    public func setLiveInputMode(_ mode: HojaLiveInputReport.Mode) throws {
        guard state == .ready, !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        try send(HojaWrite.webPacket(mode.request))
        liveInputStatus = "Requested \(mode.title.lowercased()) reports; waiting for controller data"
    }

    private func requestProfile(_ index: UInt8) throws {
        requestedProfileIndex = index
        do { try send(HojaWrite.webPacket(HojaProfiles.infoRequest(index: index))) }
        catch { requestedProfileIndex = nil; throw error }
        armProfileTimer()
    }

    private func armProfileTimer() {
        profileReadTimer?.invalidate()
        profileReadTimer = Timer.scheduledTimer(withTimeInterval: 8, repeats: false) { [weak self] _ in
            guard let self, self.requestedProfileIndex != nil else { return }
            if self.profileSwitch != nil { self.failProfileSwitch(); return }
            if self.profileRename != nil { self.failProfileRename(); return }
            self.requestedProfileIndex = nil
            self.profileReadBuffer = []
            self.profiles = []
            self.profileReadStatus = "Profile read timed out"
        }
    }

    public func readTurboSettings() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard !hasPendingConfigurationWork else { throw HojaProtocolError.invalidState }
        turboSettings = []
        turboFirstSettings = []
        turboReadPass = 0
        turboBackupData = nil
        turboReadStatus = "Reading optional turbo settings"
        try requestTurbo()
    }

    public func readTurboCapabilities() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard !hasPendingConfigurationWork else { throw HojaProtocolError.invalidState }
        turboToggleSupported = false
        turboCapabilityStatus = "Checking optional toggle repeat support"
        do { try send(HojaWrite.webPacket(HojaTurbo.capabilities())) }
        catch {
            turboCapabilityStatus = "Toggle support check could not be sent"
            throw error
        }
        turboCapabilityTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) {
            [weak self] _ in
            guard let self, self.turboCapabilityTimer != nil else { return }
            self.turboCapabilityTimer = nil
            self.turboCapabilityStatus = "Toggle repeat unavailable on this firmware"
        }
    }

    private func requestTurbo() throws {
        try send(HojaWrite.webPacket(HojaTurbo.read()))
        turboReadTimer?.invalidate()
        turboReadTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.turboReadTimer != nil else { return }
            self.turboReadTimer = nil
            self.turboSettings = []
            self.turboFirstSettings = []
            self.turboBackupData = nil
            self.turboReadStatus = "Turbo extension unavailable or timed out"
        }
    }

    // A persistent settings write is available only after a matching private
    // backup has been exported by the UI. The extension ACK is followed by two
    // complete reads; an uncertain result clears the in-memory setting view.
    public func updateTurboSetting(profile: UInt8, setting: HojaTurboSetting,
                                   exportedBackup: Data) throws {
        guard state == .ready, let pair = firmwarePair,
              exportedBackup == turboBackupData,
              !hasPendingConfigurationWork else { throw HojaProtocolError.invalidState }
        let edit = try HojaTurboEdit(profile: profile, setting: setting,
                                     current: turboSettings, backup: exportedBackup,
                                     rp2040: pair.rp2040, esp32: pair.esp32)
        try send(HojaWrite.webPacket(edit.writeRequest()))
        turboEdit = edit
        turboReadStatus = "Saving turbo setting; waiting for controller acknowledgement"
        armTurboEditTimer()
    }

    private func armTurboEditTimer() {
        turboReadTimer?.invalidate()
        turboReadTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.turboEdit != nil else { return }
            self.turboReadTimer = nil
            self.turboEdit = nil
            self.turboSettings = []
            self.turboBackupData = nil
            self.turboReadStatus = "Turbo edit unverified; read settings again before retrying"
        }
    }

    public func readFaceSequences() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        faceSequences = []
        faceSequenceFirst = []
        faceSequencePass = 0
        faceSequenceVersion = 2
        faceSequenceBackupData = nil
        faceSequenceStatus = "Reading optional face sequences"
        try requestFaceSequence(0)
    }

    private func requestFaceSequence(_ profile: UInt8) throws {
        let command = try HojaFaceSequence.read(profile: profile,
                                                version: faceSequenceVersion)
        try send(HojaWrite.webPacket(command))
        faceSequenceRequested = profile
        faceSequenceTimer?.invalidate()
        faceSequenceTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.faceSequenceRequested != nil else { return }
            self.faceSequenceTimer = nil
            self.faceSequenceRequested = nil
            self.faceSequenceFirst = []
            self.faceSequences = []
            self.faceSequenceBackupData = nil
            self.faceSequenceStatus = "Face sequence extension unavailable or timed out"
        }
    }

    public func updateFaceSequence(profile: UInt8, value: HojaFaceSequenceValue,
                                   exportedBackup: Data) throws {
        guard state == .ready, let pair = firmwarePair,
              exportedBackup == faceSequenceBackupData,
              !hasPendingConfigurationWork else { throw HojaProtocolError.invalidState }
        let edit = try HojaFaceSequenceEdit(profile: profile, value: value,
                                            current: faceSequences, backup: exportedBackup,
                                            rp2040: pair.rp2040, esp32: pair.esp32)
        try send(HojaWrite.webPacket(edit.writeRequest()))
        faceSequenceEdit = edit
        faceSequenceStatus = "Saving face sequence; waiting for acknowledgement"
        armFaceSequenceEditTimer()
    }

    private func armFaceSequenceEditTimer() {
        faceSequenceTimer?.invalidate()
        faceSequenceTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.faceSequenceEdit != nil else { return }
            self.faceSequenceTimer = nil
            self.faceSequenceEdit = nil
            self.faceSequences = []
            self.faceSequenceBackupData = nil
            self.faceSequenceStatus = "Face sequence edit unverified; read again before retrying"
        }
    }

    private func acceptFaceSequenceEdit(_ packet: Data) throws {
        guard var edit = faceSequenceEdit else { throw HojaProtocolError.invalidState }
        faceSequenceTimer?.invalidate()
        faceSequenceTimer = nil
        let next = try edit.phase == .awaitingAck ?
            edit.acceptAck(packet) : edit.acceptRead(packet)
        if edit.phase == .complete {
            faceSequences[Int(edit.profile)] = HojaFaceSequenceReply(
                profile: edit.profile, value: edit.expected,
                protocolVersion: faceSequences[Int(edit.profile)].protocolVersion)
            faceSequenceEdit = nil
            faceSequenceStatus = "Face sequence saved and verified twice"
            if let pair = firmwarePair {
                faceSequenceBackupData = try HojaFaceSequenceBackup.encode(
                    rp2040: pair.rp2040, esp32: pair.esp32, replies: faceSequences)
            }
        } else {
            faceSequenceEdit = edit
            guard let next else { throw HojaProtocolError.invalidState }
            try send(HojaWrite.webPacket(next))
            faceSequenceStatus = "Verifying face sequence on controller"
            armFaceSequenceEditTimer()
        }
    }

    private func acceptFaceSequence(_ packet: Data) throws {
        guard let profile = faceSequenceRequested else { throw HojaProtocolError.invalidState }
        if profile == 0 && faceSequenceVersion == 2 && packet.count == 5 &&
            packet[0] == HojaFaceSequence.id && packet[2] == 0 &&
            packet[3] == 1 && packet[4] == 0 && (packet[1] == 1 || packet[1] == 2) {
            faceSequenceTimer?.invalidate()
            faceSequenceTimer = nil
            faceSequenceRequested = nil
            faceSequenceVersion = 1
            try requestFaceSequence(0)
            return
        }
        let reply = try HojaFaceSequenceReply.decode(packet, profile: profile)
        guard reply.protocolVersion == faceSequenceVersion else {
            throw HojaProtocolError.invalidState
        }
        faceSequenceTimer?.invalidate()
        faceSequenceTimer = nil
        faceSequenceRequested = nil
        faceSequences.append(reply)
        if profile < 3 {
            try requestFaceSequence(profile + 1)
        } else if faceSequencePass == 0 {
            faceSequenceFirst = faceSequences
            faceSequences = []
            faceSequencePass = 1
            try requestFaceSequence(0)
        } else if faceSequences == faceSequenceFirst {
            faceSequenceFirst = []
            faceSequenceStatus = "Verified four optional face sequences twice"
            if let pair = firmwarePair {
                faceSequenceBackupData = try HojaFaceSequenceBackup.encode(
                    rp2040: pair.rp2040, esp32: pair.esp32, replies: faceSequences)
            }
        } else {
            faceSequences = []
            faceSequenceFirst = []
            faceSequenceBackupData = nil
            faceSequenceStatus = "Face sequences changed during read; retry"
        }
    }

    public func readRGBRules() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        try beginRGBRulesRead()
    }

    // An acknowledged RGB edit owns the session and must read its result back
    // without passing the public operation-start gate.
    private func beginRGBRulesRead() throws {
        rgbRules = []
        rgbFirstRules = []
        rgbThreshold = nil
        rgbFirstThreshold = nil
        rgbReadPass = 0
        rgbBackupData = nil
        rgbReadStatus = "Reading optional RGB rules"
        try requestRGB(.max)
    }

    private func rgbEditPair(exportedBackup: Data) throws -> HojaFirmwarePair {
        guard state == .ready, let pair = firmwarePair,
              exportedBackup == rgbBackupData,
              !hasPendingConfigurationWork,
              rgbThreshold != nil else { throw HojaProtocolError.invalidState }
        return pair
    }

    public func appendRGBRule(_ rule: HojaRGBRule, exportedBackup: Data) throws {
        let pair = try rgbEditPair(exportedBackup: exportedBackup)
        guard let threshold = rgbThreshold else { throw HojaProtocolError.invalidState }
        let edit = try HojaRGBEdit(appending: rule, current: rgbRules.map(\.rule),
                                   backup: exportedBackup, rp2040: pair.rp2040,
                                   esp32: pair.esp32, threshold: threshold)
        try beginRGBEdit(edit)
    }

    public func replaceRGBRule(index: UInt8, with rule: HojaRGBRule,
                               exportedBackup: Data) throws {
        let pair = try rgbEditPair(exportedBackup: exportedBackup)
        guard let threshold = rgbThreshold else { throw HojaProtocolError.invalidState }
        let edit = try HojaRGBEdit(replacing: index, with: rule,
                                   current: rgbRules.map(\.rule), backup: exportedBackup,
                                   rp2040: pair.rp2040, esp32: pair.esp32,
                                   threshold: threshold)
        try beginRGBEdit(edit)
    }

    public func deleteRGBRule(index: UInt8, exportedBackup: Data) throws {
        let pair = try rgbEditPair(exportedBackup: exportedBackup)
        guard let threshold = rgbThreshold else { throw HojaProtocolError.invalidState }
        let edit = try HojaRGBEdit(deleting: index, current: rgbRules.map(\.rule),
                                   backup: exportedBackup, rp2040: pair.rp2040,
                                   esp32: pair.esp32, threshold: threshold)
        try beginRGBEdit(edit)
    }

    public func setRGBThreshold(_ percent: UInt8, exportedBackup: Data) throws {
        let pair = try rgbEditPair(exportedBackup: exportedBackup)
        guard let current = rgbThreshold else { throw HojaProtocolError.invalidState }
        let edit = try HojaRGBThresholdEdit(percent: percent, current: current,
                                            rules: rgbRules.map(\.rule),
                                            backup: exportedBackup, rp2040: pair.rp2040,
                                            esp32: pair.esp32)
        try send(HojaWrite.webPacket(edit.writeRequest()))
        rgbThresholdEdit = edit
        rgbReadStatus = "Saving RGB lighting threshold; awaiting acknowledgement"
        rgbReadTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.rgbThresholdEdit != nil else { return }
            self.rgbReadTimer = nil
            self.rgbThresholdEdit = nil
            self.rgbBackupData = nil
            self.rgbReadStatus = "RGB threshold unverified; read settings again"
        }
    }

    private func beginRGBEdit(_ edit: HojaRGBEdit) throws {
        try send(HojaWrite.webPacket(edit.writeRequest()))
        rgbEdit = edit
        rgbReadStatus = "Saving RGB rule; waiting for controller acknowledgement"
        rgbReadTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.rgbEdit != nil else { return }
            self.rgbReadTimer = nil
            self.rgbEdit = nil
            self.rgbRules = []
            self.rgbBackupData = nil
            self.rgbReadStatus = "RGB edit unverified; read rules again before retrying"
        }
    }

    private func finishRGBPass() throws {
        if rgbReadPass == 0 {
            rgbFirstRules = rgbRules
            rgbFirstThreshold = rgbThreshold
            rgbRules = []
            rgbThreshold = nil
            rgbReadPass = 1
            try requestRGB(.max)
            return
        }
        guard rgbRules == rgbFirstRules, let threshold = rgbThreshold,
              let firstThreshold = rgbFirstThreshold,
              threshold == firstThreshold else {
            rgbRules = []
            rgbFirstRules = []
            rgbFirstThreshold = nil
            rgbEdit = nil
            rgbThresholdEdit = nil
            rgbBackupData = nil
            rgbReadStatus = "RGB rules changed during read; retry"
            return
        }
        var editCompleted = false
        if var edit = rgbEdit {
            do {
                try edit.acceptReadback(first: rgbFirstRules.map(\.rule),
                                        second: rgbRules.map(\.rule),
                                        firstThreshold: firstThreshold,
                                        secondThreshold: threshold)
                editCompleted = true
            } catch {
                rgbRules = []
                rgbBackupData = nil
                rgbReadStatus = "RGB edit unverified; read rules again before retrying"
            }
            rgbEdit = nil
            rgbFirstRules = []
            guard editCompleted else { return }
        }
        if var edit = rgbThresholdEdit {
            do {
                try edit.acceptReadback(first: rgbFirstRules.map(\.rule),
                                        second: rgbRules.map(\.rule),
                                        firstThreshold: firstThreshold,
                                        secondThreshold: threshold)
                editCompleted = true
            } catch {
                rgbBackupData = nil
                rgbReadStatus = "RGB threshold unverified; read settings again"
            }
            rgbThresholdEdit = nil
            guard editCompleted else { return }
        }
        rgbFirstRules = []
        rgbFirstThreshold = nil
        rgbReadStatus = editCompleted ? "RGB change saved and verified twice" :
            rgbRules.isEmpty ? "No custom RGB rules" :
            "Verified \(rgbRules.count) custom RGB rules twice"
        if let pair = firmwarePair {
            rgbBackupData = try HojaRGBBackup.encode(rp2040: pair.rp2040,
                                                     esp32: pair.esp32,
                                                     rules: rgbRules.map(\.rule),
                                                     threshold: threshold)
        }
    }

    public func readFirmwarePair() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard !hasPendingConfigurationWork else {
            throw HojaProtocolError.invalidState
        }
        firmwarePair = nil
        deviceCapabilities = nil
        analogCapabilities = nil
        backupData = nil
        backupStatus = nil
        profileSnapshotData = nil
        profileSnapshotStatus = nil
        rgbBackupData = nil
        turboBackupData = nil
        faceSequenceTimer?.invalidate()
        faceSequenceTimer = nil
        faceSequenceRequested = nil
        faceSequencePass = 0
        faceSequenceFirst = []
        faceSequences = []
        faceSequenceStatus = nil
        faceSequenceBackupData = nil
        faceSequenceEdit = nil
        identityDevice = nil
        identityStatus = "Reading RP2040 and radio firmware versions"
        try requestStatic(.device)
    }

    private func requestStatic(_ block: HojaStaticBlock) throws {
        identityReader = HojaStaticBlockReader(block: block)
        do { try send(HojaWrite.webPacket(block.readRequest)) }
        catch { identityReader = nil; throw error }
        armIdentityTimer()
    }

    private func armIdentityTimer() {
        identityTimer?.invalidate()
        identityTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.identityReader != nil else { return }
            let optionalAnalog = self.firmwarePair != nil && self.identityReader?.block == .analog
            self.identityReader = nil
            self.identityDevice = nil
            self.identityStatus = optionalAnalog ?
                "Firmware pair read; stick inversion capability unavailable" :
                "Firmware version read timed out"
        }
    }

    private func requestRGB(_ index: UInt8) throws {
        rgbRequestedIndex = index
        do {
            let command = index == .max ? HojaRGBRules.headerRequest() :
                index == .max - 1 ? HojaRGBRules.thresholdRequest() :
                try HojaRGBRules.ruleRequest(index)
            try send(HojaWrite.webPacket(command))
        } catch { rgbRequestedIndex = nil; throw error }
        rgbReadTimer?.invalidate()
        rgbReadTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.rgbRequestedIndex != nil else { return }
            self.rgbReadTimer = nil
            self.rgbRequestedIndex = nil
            self.rgbFirstRules = []
            self.rgbFirstThreshold = nil
            self.rgbEdit = nil
            self.rgbThresholdEdit = nil
            self.rgbRules = []
            self.rgbThreshold = nil
            self.rgbBackupData = nil
            self.rgbReadStatus = "RGB extension unavailable or timed out"
        }
    }

    private func send(_ data: Data) throws {
        guard let peripheral, let writes,
              peripheral.state == .connected,
              outstandingWrites < 8,
              data.count <= peripheral.maximumWriteValueLength(for: .withResponse) else {
            throw HojaProtocolError.invalidState
        }
        outstandingWrites += 1
        peripheral.writeValue(data, for: writes, type: .withResponse)
    }

    private func reset() {
        connectionTimer?.invalidate()
        connectionTimer = nil
        keepalive?.invalidate()
        keepalive = nil
        peripheral = nil
        writes = nil
        notifies = nil
        reader = nil
        readerTimer?.invalidate()
        readerTimer = nil
        identityReader = nil
        identityTimer?.invalidate()
        identityTimer = nil
        identityDevice = nil
        firmwarePair = nil
        deviceCapabilities = nil
        analogCapabilities = nil
        identityStatus = nil
        hapticTestTimer?.invalidate()
        hapticTestTimer = nil
        hapticTestStatus = nil
        liveInput = nil
        liveReportRate = nil
        liveInputStatus = nil
        liveWindowStart = nil
        liveWindowCount = 0
        liveLastPublished = nil
        backupIndex = nil
        backupBlocks = [:]
        backupFirstBlocks = [:]
        backupPass = 0
        backupData = nil
        backupStatus = nil
        restore = nil
        restorePackets = []
        restoreWriting = false
        restoreAdvancePending = false
        restoreTimer?.invalidate()
        restoreTimer = nil
        imuCalibrationTimer?.invalidate()
        imuCalibrationTimer = nil
        imuCalibration = nil
        imuCalibrationStatus = nil
        triggerCalibrationTimer?.invalidate()
        triggerCalibrationTimer = nil
        triggerCalibration = nil
        triggerCalibrationStatus = nil
        stickCalibrationTimer?.invalidate()
        stickCalibrationTimer = nil
        stickCalibration = nil
        stickCalibrationStatus = nil
        stickCalibrationPackets = []
        stickCalibrationWriting = false
        outstandingWrites = 0
        restoreStatus = nil
        requestedHostIndex = nil
        hostSelectionEdit = nil
        hostClassificationEdit = nil
        hostProfileEdit = nil
        hostPriorityEdit = nil
        hostSelected = nil
        hostReadTimer?.invalidate()
        hostReadTimer = nil
        requestedProfileIndex = nil
        profileReadTimer?.invalidate()
        profileReadTimer = nil
        profileReadBuffer = []
        profileSwitch = nil
        profileRename = nil
        profileCopyTimer?.invalidate()
        profileCopyTimer = nil
        profileCopy = nil
        profileCopyStarted = nil
        profileCopyStatus = nil
        confirmedActiveProfile = nil
        profiles = []
        profileReadStatus = nil
        profileSnapshotTimer?.invalidate()
        profileSnapshotTimer = nil
        profileSnapshot = nil
        profileSnapshotStarted = nil
        profileSnapshotData = nil
        profileSnapshotStatus = nil
        profileRestoreTimer?.invalidate()
        profileRestoreTimer = nil
        profileRestore = nil
        profileRestoreStarted = nil
        profileRestoreAdvancePending = false
        profileRestoreStatus = nil
        startupProfilesTimer?.invalidate()
        startupProfilesTimer = nil
        startupProfilesFirst = nil
        startupProfilesEdit = nil
        startupProfiles = nil
        startupProfilesStatus = nil
        turboReadTimer?.invalidate()
        turboReadTimer = nil
        turboCapabilityTimer?.invalidate()
        turboCapabilityTimer = nil
        turboToggleSupported = false
        turboCapabilityStatus = nil
        turboSettings = []
        turboFirstSettings = []
        turboReadPass = 0
        turboEdit = nil
        turboReadStatus = nil
        turboBackupData = nil
        faceSequenceTimer?.invalidate()
        faceSequenceTimer = nil
        faceSequenceRequested = nil
        faceSequencePass = 0
        faceSequenceFirst = []
        faceSequences = []
        faceSequenceStatus = nil
        faceSequenceBackupData = nil
        rgbReadTimer?.invalidate()
        rgbReadTimer = nil
        rgbRequestedIndex = nil
        rgbExpectedCount = 0
        rgbReadPass = 0
        rgbFirstRules = []
        rgbFirstThreshold = nil
        rgbEdit = nil
        rgbThresholdEdit = nil
        rgbRules = []
        rgbThreshold = nil
        rgbReadStatus = nil
        rgbBackupData = nil
        diagnosticTimer?.invalidate()
        diagnosticTimer = nil
        linkInfo = nil
        updateInfo = nil
        diagnosticStatus = nil
        session.disconnect()
        pairingCode = nil
        pairingProgress = nil
        state = central.state == .poweredOn ? .idle : .unavailable
    }

    private func fail(_ message: String) {
        lastError = message
        disconnect()
    }
}

extension HojaBluetoothClient: CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        availabilityMessage = Self.availabilityMessage(for: central.state,
                                                        authorization: CBManager.authorization)
        if central.state != .poweredOn { disconnect() }
        else if disconnectingPeripheral != nil { state = .disconnecting }
        else if peripheral == nil { state = .idle }
    }

    public func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                               advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard state == .scanning else { return }
        discoveredPeripherals[peripheral.identifier] = peripheral
        let item = HojaDiscoveredController(id: peripheral.identifier,
                                            name: peripheral.name ?? "Leviathan-compatible controller",
                                            rssi: RSSI.intValue)
        if let index = discovered.firstIndex(where: { $0.id == item.id }) {
            discovered[index] = item
        } else { discovered.append(item) }
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard self.peripheral === peripheral, state == .connecting else { return }
        peripheral.discoverServices([CBUUID(nsuuid: HojaBLE.service)])
    }

    public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral,
                               error: Error?) {
        if finishPendingDisconnect(peripheral) { return }
        guard self.peripheral === peripheral, state == .connecting else { return }
        lastError = "Bluetooth connection failed"
        reset()
    }

    public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
                               error: Error?) {
        if finishPendingDisconnect(peripheral) { return }
        guard self.peripheral === peripheral else { return }
        if restore != nil {
            lastError = "Settings restore interrupted; reconnect and read current settings before another write"
        } else if imuCalibration != nil {
            lastError = "IMU calibration interrupted; reconnect and inspect current settings"
        } else if triggerCalibration != nil {
            lastError = "Trigger calibration interrupted; power cycle, then compare settings with the private backup"
        } else if stickCalibration != nil {
            lastError = "Stick calibration interrupted; power cycle, then compare settings with the private backup"
        } else if profileSnapshot != nil {
            lastError = "Saved-profile backup interrupted; reconnect and read it again"
        }
        reset()
    }
}

extension HojaBluetoothClient: CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard self.peripheral === peripheral, state == .connecting else { return }
        guard error == nil,
              let service = peripheral.services?.first(where: { $0.uuid == CBUUID(nsuuid: HojaBLE.service) })
        else { fail("Configuration service unavailable"); return }
        peripheral.discoverCharacteristics([CBUUID(nsuuid: HojaBLE.appWrites),
                                            CBUUID(nsuuid: HojaBLE.padNotifies)], for: service)
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
                           error: Error?) {
        guard self.peripheral === peripheral, state == .connecting,
              service.uuid == CBUUID(nsuuid: HojaBLE.service) else { return }
        guard error == nil else { fail("Configuration characteristics unavailable"); return }
        writes = service.characteristics?.first(where: { $0.uuid == CBUUID(nsuuid: HojaBLE.appWrites) })
        notifies = service.characteristics?.first(where: { $0.uuid == CBUUID(nsuuid: HojaBLE.padNotifies) })
        guard writes?.properties.contains(.write) == true,
              notifies?.properties.contains(.notify) == true,
              let notifies else { fail("Unexpected configuration characteristic properties"); return }
        peripheral.setNotifyValue(true, for: notifies)
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic,
                           error: Error?) {
        guard self.peripheral === peripheral, state == .connecting,
              characteristic === notifies else { return }
        guard error == nil, characteristic.isNotifying else {
            fail("Configuration notifications unavailable"); return
        }
        connectionTimer?.invalidate()
        connectionTimer = nil
        do {
            let token = tokens.read(for: peripheral.identifier)
            let frame = try session.begin(savedToken: token)
            state = token == nil ? .pairing : .authenticating
            try send(frame)
            keepalive?.invalidate()
            keepalive = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                guard let self else { return }
                if self.restoreWriting { return }
                do { try self.send(HojaWrite.keepAlive) }
                catch { self.fail("Configuration keepalive failed") }
            }
        } catch { fail("Configuration session could not start") }
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic,
                           error: Error?) {
        guard self.peripheral === peripheral, characteristic === notifies,
              state == .ready || state == .pairing || state == .authenticating else { return }
        guard error == nil,
              let data = characteristic.value else { fail("Invalid configuration notification"); return }
        do {
            switch try session.receive(data) {
            case .code(let code): pairingCode = code
            case .codeProgress(let entered, let progress):
                pairingProgress = "\(entered)/6 (state \(progress))"
            case .pairingStopped:
                fail("Configuration pairing stopped. Reconnect and request a new code")
            case .ready(let newToken):
                if let newToken, !tokens.save(newToken, for: peripheral.identifier) {
                    fail("Could not save the configuration token in Keychain"); return
                }
                pairingCode = nil
                state = .ready
            case .packet(let packet):
                if packet.first == 0x04, hapticTestTimer != nil {
                    do {
                        try HojaHapticTest.accept(packet)
                        hapticTestTimer?.invalidate()
                        hapticTestTimer = nil
                        hapticTestStatus = "Motor test acknowledged"
                    } catch {
                        hapticTestStatus = "Unexpected motor test response"
                    }
                    break
                }
                if (packet.first == 0xB6 || packet.first == HojaProfiles.id),
                   var transaction = profileCopy {
                    do {
                        profileCopyTimer?.invalidate()
                        profileCopyTimer = nil
                        guard let started = profileCopyStarted,
                              Date().timeIntervalSince(started) < 180 else {
                            throw HojaProtocolError.invalidState
                        }
                        if try transaction.accept(packet) {
                            profileCopy = nil
                            profileCopyStarted = nil
                            invalidateProfileBackups()
                            profileCopyStatus = "Inactive profile copied and read back twice; verify after power cycle"
                        } else {
                            profileCopy = transaction
                            if transaction.phase == .awaitingAck {
                                invalidateProfileBackups()
                                profileCopyStatus = "Waiting for durable profile copy"
                            } else {
                                profileCopyStatus = "Checking saved profile records"
                            }
                            try sendProfileCopyRequest()
                        }
                    } catch { failProfileCopy() }
                    break
                }
                if (packet.first == 0xB7 || packet.first == 0xB6),
                   var transaction = profileRestore {
                    do {
                        profileRestoreTimer?.invalidate()
                        profileRestoreTimer = nil
                        guard let started = profileRestoreStarted,
                              Date().timeIntervalSince(started) < 180 else {
                            throw HojaProtocolError.invalidState
                        }
                        if try transaction.accept(packet) {
                            profileRestore = nil
                            profileRestoreStarted = nil
                            profileRestoreAdvancePending = false
                            profileSnapshotData = nil
                            profileSnapshotStatus = nil
                            profiles = []
                            profileReadStatus = nil
                            profileRestoreStatus = "Inactive profile saved and read back twice; verify persistence after a power cycle"
                        } else {
                            profileRestore = transaction
                            profileRestoreStatus = transaction.phase == .committing ?
                                "Waiting for durable profile write" :
                                "Transferring or verifying inactive profile"
                            profileRestoreAdvancePending = true
                            if outstandingWrites == 0 { try sendProfileRestoreRequest() }
                            else { armProfileRestoreTimer() }
                        }
                    } catch { failProfileRestore() }
                    break
                }
                if packet.first == 0xB6, var active = profileSnapshot {
                    do {
                        profileSnapshotTimer?.invalidate()
                        profileSnapshotTimer = nil
                        guard let started = profileSnapshotStarted,
                              Date().timeIntervalSince(started) < 180 else {
                            throw HojaProtocolError.invalidState
                        }
                        if let archive = try active.accept(packet) {
                            guard let pair = firmwarePair, let current = backupData else {
                                throw HojaProtocolError.invalidState
                            }
                            let bound = try HojaBoundConfigurationBackup.decode(current)
                            let saved = try HojaPrivateProfilesBackup.decode(archive)
                            guard saved.firmware == pair, saved.firmware == bound.firmware,
                                  saved.deviceMAC == bound.deviceMAC else {
                                throw HojaProtocolError.invalidState
                            }
                            profileSnapshot = nil
                            profileSnapshotStarted = nil
                            profileSnapshotData = archive
                            profileSnapshotStatus = "Four saved profiles verified twice; export private backup"
                        } else {
                            profileSnapshot = active
                            profileSnapshotStatus = active.progress
                            try sendProfileSnapshotRequest()
                        }
                    } catch { failProfileSnapshot() }
                    break
                }
                if packet.first == 0x04, var transaction = stickCalibration,
                   transaction.phase == .awaitingStart ||
                   transaction.phase == .awaitingStop ||
                   transaction.phase == .awaitingSave {
                    do {
                        stickCalibrationTimer?.invalidate()
                        stickCalibrationTimer = nil
                        switch transaction.phase {
                        case .awaitingStart:
                            try transaction.acceptStartReply(packet)
                            stickCalibration = transaction
                            stickCalibrationStatus = "Roll both sticks along their outer edge, then select Finish"
                            armStickCalibrationTimer(120)
                        case .awaitingStop:
                            try transaction.acceptStopReply(packet)
                            stickCalibration = transaction
                            stickCalibrationStatus = "Checking stick calibration twice"
                            try requestBlock(.analog)
                        case .awaitingSave:
                            try transaction.acceptSaveReply(packet)
                            stickCalibration = transaction
                            stickCalibrationStatus = "Save confirmed; verifying all settings twice"
                            try beginBackupRead()
                        default: throw HojaProtocolError.invalidState
                        }
                    } catch { failStickCalibration() }
                    break
                }
                if packet.first == 0x04, var transaction = triggerCalibration,
                   transaction.phase == .awaitingStart ||
                   transaction.phase == .awaitingStop ||
                   transaction.phase == .awaitingSave {
                    do {
                        triggerCalibrationTimer?.invalidate()
                        triggerCalibrationTimer = nil
                        switch transaction.phase {
                        case .awaitingStart:
                            try transaction.acceptStartReply(packet)
                            triggerCalibration = transaction
                            triggerCalibrationStatus = "Sample both triggers through their full travel, then select Finish"
                            armTriggerCalibrationTimer(120)
                        case .awaitingStop:
                            try transaction.acceptStopReply(packet)
                            triggerCalibration = transaction
                            triggerCalibrationStatus = "Checking trigger ranges twice"
                            try requestBlock(.hover)
                        case .awaitingSave:
                            try transaction.acceptSaveReply(packet)
                            triggerCalibration = transaction
                            triggerCalibrationStatus = "Save confirmed; verifying all settings twice"
                            try beginBackupRead()
                        default: throw HojaProtocolError.invalidState
                        }
                    } catch { failTriggerCalibration() }
                    break
                }
                if packet.first == 0x04, var transaction = imuCalibration,
                   transaction.phase == .awaitingCalibration ||
                   transaction.phase == .awaitingSave {
                    do {
                        imuCalibrationTimer?.invalidate()
                        imuCalibrationTimer = nil
                        if transaction.phase == .awaitingCalibration {
                            try transaction.acceptCalibrationReply(packet)
                            imuCalibration = transaction
                            imuCalibrationStatus = "Calibration confirmed; checking IMU offsets twice"
                            try requestBlock(.imu)
                        } else {
                            try transaction.acceptSaveReply(packet)
                            imuCalibration = transaction
                            imuCalibrationStatus = "Save confirmed; verifying all settings twice"
                            try beginBackupRead()
                        }
                    } catch { failIMUCalibration() }
                    break
                }
                if packet.first == 0x04, var transaction = restore,
                   transaction.phase == .awaitingSave {
                    do {
                        restoreTimer?.invalidate()
                        restoreTimer = nil
                        try transaction.acceptSaveReply(packet)
                        restore = transaction
                        restoreStatus = "Save acknowledged; verifying all active HHL blocks twice"
                        try beginBackupRead()
                    } catch { failRestore() }
                    break
                }
                if packet.first == HojaStartupProfiles.id,
                   startupProfilesTimer != nil {
                    if startupProfilesEdit == nil && packet.count > 1 &&
                        packet[1] != startupProfilesProbeVersion {
                        break // A late V2 reply cannot replace the V1 fallback read.
                    }
                    startupProfilesTimer?.invalidate()
                    startupProfilesTimer = nil
                    do {
                        if var edit = startupProfilesEdit {
                            let next = try edit.accept(packet)
                            if edit.phase == .complete {
                                startupProfiles = edit.verified
                                startupProfilesEdit = nil
                                startupProfilesStatus = "Startup chord saved and verified twice; power-cycle check remains"
                            } else {
                                startupProfilesEdit = edit
                                guard let next else { throw HojaProtocolError.invalidState }
                                try send(HojaWrite.webPacket(next))
                                startupProfilesTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) {
                                    [weak self] _ in
                                    self?.failStartupProfiles("Startup chord outcome unknown; read again before retrying")
                                }
                            }
                        } else {
                            let value = try HojaStartupProfiles.decode(packet, operation: 0)
                            guard value.wireVersion == startupProfilesProbeVersion else {
                                throw HojaProtocolError.invalidState
                            }
                            if startupProfilesReadPass == 0 {
                                startupProfilesFirst = value
                                startupProfilesReadPass = 1
                                try requestStartupProfiles()
                            } else if value == startupProfilesFirst {
                                startupProfiles = value
                                startupProfilesFirst = nil
                                startupProfilesStatus = "Startup chords read twice and agree"
                            } else {
                                failStartupProfiles("Startup chords changed during read; retry")
                            }
                        }
                    } catch { failStartupProfiles("Startup chord reply invalid or operation unverified") }
                    break
                }
                if packet.first == HojaFaceSequence.id,
                   faceSequenceEdit != nil, faceSequenceTimer != nil {
                    do { try acceptFaceSequenceEdit(packet) }
                    catch {
                        faceSequenceTimer?.invalidate()
                        faceSequenceTimer = nil
                        faceSequenceEdit = nil
                        faceSequences = []
                        faceSequenceBackupData = nil
                        faceSequenceStatus = "Face sequence edit unverified; read again before retrying"
                    }
                    break
                }
                if packet.first == HojaFaceSequence.id,
                   faceSequenceRequested != nil {
                    do { try acceptFaceSequence(packet) }
                    catch {
                        faceSequenceTimer?.invalidate()
                        faceSequenceTimer = nil
                        faceSequenceRequested = nil
                        faceSequenceFirst = []
                        faceSequences = []
                        faceSequenceBackupData = nil
                        faceSequenceStatus = "Unsupported face sequence format; retry read"
                    }
                    break
                }
                if packet.first == 0x03, var active = identityReader {
                    if let data = try active.accept(packet) {
                        identityReader = nil
                        identityTimer?.invalidate()
                        identityTimer = nil
                        if active.block == .device {
                            identityDevice = data
                            try requestStatic(.bluetooth)
                        } else if active.block == .analog {
                            analogCapabilities = try? HojaAnalogHardwareCapabilities(staticBlock: data)
                            identityStatus = analogCapabilities == nil ?
                                "Firmware pair read; stick inversion capability unavailable" :
                                "Firmware and hardware capabilities read from the controller"
                        } else {
                            guard let identityDevice else {
                                throw HojaProtocolError.invalidState
                            }
                            firmwarePair = try HojaFirmwarePair.decode(device: identityDevice,
                                                                       bluetooth: data)
                            deviceCapabilities = try HojaDeviceCapabilities(device: identityDevice)
                            self.identityDevice = nil
                            identityStatus = "Firmware pair read from the controller"
                            do { try requestStatic(.analog) }
                            catch {
                                identityStatus = "Firmware pair read; stick inversion capability unavailable"
                            }
                        }
                    } else {
                        identityReader = active
                        armIdentityTimer()
                    }
                    break
                }
                if packet.first == HojaRGBRules.id, let index = rgbRequestedIndex {
                    rgbReadTimer?.invalidate()
                    rgbReadTimer = nil
                    rgbRequestedIndex = nil
                    do {
                        if index == .max {
                            rgbExpectedCount = try HojaRGBRuleHeader.decode(packet).count
                            if rgbExpectedCount == 0 {
                                try requestRGB(.max - 1)
                            } else {
                                try requestRGB(0)
                            }
                        } else if index == .max - 1 {
                            rgbThreshold = try HojaRGBRules.thresholdReply(packet)
                            try finishRGBPass()
                        } else {
                            rgbRules.append(try HojaRGBRuleReply.decode(packet, index: index))
                            if index + 1 < rgbExpectedCount {
                                try requestRGB(index + 1)
                            } else {
                                try requestRGB(.max - 1)
                            }
                        }
                    } catch {
                        rgbRules = []
                        rgbFirstRules = []
                        rgbFirstThreshold = nil
                        rgbEdit = nil
                        rgbThresholdEdit = nil
                        rgbBackupData = nil
                        rgbReadStatus = "Unsupported RGB rule format"
                    }
                    break
                }
                if packet.first == HojaRGBRules.id, var edit = rgbEdit,
                   edit.phase == .awaitingAck, rgbReadTimer != nil {
                    rgbReadTimer?.invalidate()
                    rgbReadTimer = nil
                    do {
                        try edit.acceptAck(packet)
                        rgbEdit = edit
                        try beginRGBRulesRead()
                        rgbReadStatus = "Verifying new RGB rule on controller"
                    } catch {
                        rgbEdit = nil
                        rgbRules = []
                        rgbBackupData = nil
                        rgbReadStatus = "RGB edit unverified; read rules again before retrying"
                    }
                    break
                }
                if packet.first == HojaRGBRules.id, var edit = rgbThresholdEdit,
                   edit.phase == .awaitingAck,
                   rgbReadTimer != nil {
                    rgbReadTimer?.invalidate()
                    rgbReadTimer = nil
                    do {
                        try edit.acceptAck(packet)
                        rgbThresholdEdit = edit
                        try beginRGBRulesRead()
                    } catch {
                        rgbBackupData = nil
                        rgbThresholdEdit = nil
                        rgbReadStatus = "RGB threshold rejected; read settings again"
                    }
                    break
                }
                if packet.first == HojaTurbo.id, var edit = turboEdit,
                   turboReadTimer != nil {
                    turboReadTimer?.invalidate()
                    turboReadTimer = nil
                    do {
                        let next = try edit.phase == .awaitingAck ?
                            edit.acceptAck(packet) : edit.acceptRead(packet)
                        if edit.phase == .complete {
                            turboSettings = edit.expected
                            turboReadStatus = "Turbo setting saved and verified twice"
                            if let pair = firmwarePair {
                                turboBackupData = try HojaTurboBackup.encode(
                                    rp2040: pair.rp2040, esp32: pair.esp32,
                                    settings: edit.expected)
                            }
                            turboEdit = nil
                        } else {
                            turboEdit = edit
                            guard let next else { throw HojaProtocolError.invalidState }
                            try send(HojaWrite.webPacket(next))
                            turboReadStatus = "Verifying turbo setting on controller"
                            armTurboEditTimer()
                        }
                    } catch {
                        turboEdit = nil
                        turboSettings = []
                        turboBackupData = nil
                        turboReadStatus = "Turbo edit unverified; read settings again before retrying"
                    }
                    break
                }
                if packet.first == HojaTurbo.id, turboCapabilityTimer != nil,
                   packet.count >= 3, packet[2] == 2 {
                    turboCapabilityTimer?.invalidate()
                    turboCapabilityTimer = nil
                    turboToggleSupported = HojaTurbo.supportsToggle(packet)
                    turboCapabilityStatus = turboToggleSupported ?
                        "Toggle repeat supported by this firmware" :
                        "Toggle repeat unavailable on this firmware"
                    break
                }
                if packet.first == HojaTurbo.id, turboReadTimer != nil {
                    turboReadTimer?.invalidate()
                    turboReadTimer = nil
                    do {
                        let received = try HojaTurboSnapshot.decode(packet).settings
                        if turboReadPass == 0 {
                            turboFirstSettings = received
                            turboReadPass = 1
                            try requestTurbo()
                        } else if received == turboFirstSettings {
                            turboSettings = received
                            turboFirstSettings = []
                            turboReadStatus = "Verified optional turbo settings twice"
                            if let pair = firmwarePair {
                                turboBackupData = try HojaTurboBackup.encode(
                                    rp2040: pair.rp2040, esp32: pair.esp32,
                                    settings: received)
                            }
                        } else {
                            turboSettings = []
                            turboFirstSettings = []
                            turboBackupData = nil
                            turboReadStatus = "Turbo settings changed during read; retry"
                        }
                    } catch {
                        turboSettings = []
                        turboFirstSettings = []
                        turboBackupData = nil
                        turboReadStatus = "Unsupported turbo settings format"
                    }
                    break
                }
                if packet.first == HojaProfiles.id,
                   let requestedProfileIndex {
                    self.requestedProfileIndex = nil
                    profileReadTimer?.invalidate()
                    profileReadTimer = nil
                    do {
                        if requestedProfileIndex == .max {
                            if var transaction = profileRename {
                                try transaction.acceptAck(packet)
                                profileRename = transaction
                            } else {
                                guard var transaction = profileSwitch else {
                                    throw HojaProtocolError.invalidState
                                }
                                try transaction.acceptAck(packet)
                                profileSwitch = transaction
                            }
                            try requestProfile(0)
                            break
                        }
                        let info = try HojaProfileInfo.decode(packet, requestedIndex: requestedProfileIndex)
                        profileReadBuffer.append(info)
                        if requestedProfileIndex + 1 < UInt8(HojaProfiles.count) {
                            try requestProfile(requestedProfileIndex + 1)
                        } else {
                            try HojaProfiles.validateSnapshot(profileReadBuffer)
                            let activeIndex = profileReadBuffer[0].activeIndex
                            if let previous = confirmedActiveProfile,
                               previous != activeIndex {
                                invalidateProfileBackups()
                            }
                            confirmedActiveProfile = activeIndex
                            if var transaction = profileRename {
                                try transaction.acceptRead(profileReadBuffer)
                                switch transaction.phase {
                                case .awaitingAck:
                                    // The second preflight matched. Stale backups must not
                                    // remain eligible once the write is dispatched.
                                    profileRename = transaction
                                    invalidateProfileBackups()
                                    profiles = []
                                    profileReadBuffer = []
                                    self.requestedProfileIndex = .max
                                    try send(HojaWrite.webPacket(transaction.request))
                                    armProfileTimer()
                                case .complete:
                                    profiles = profileReadBuffer
                                    profileRename = nil
                                    profileReadStatus = "Profile renamed and verified twice"
                                    profileReadBuffer = []
                                default:
                                    profileRename = transaction
                                    profileReadBuffer = []
                                    try requestProfile(0)
                                }
                            } else if var transaction = profileSwitch {
                                try transaction.acceptRead(profileReadBuffer)
                                if transaction.phase == .complete {
                                    profiles = profileReadBuffer
                                    profileSwitch = nil
                                    profileReadStatus = "Profile switched and verified twice"
                                } else {
                                    profileSwitch = transaction
                                    profileReadBuffer = []
                                    try requestProfile(0)
                                }
                            } else {
                                profiles = profileReadBuffer
                                profileReadStatus = "Read \(profiles.count) consistent profiles"
                            }
                            profileReadBuffer = []
                        }
                    } catch {
                        if profileRename != nil { failProfileRename() }
                        else if profileSwitch != nil { failProfileSwitch() }
                        else {
                            profileReadBuffer = []
                            profiles = []
                            profileReadStatus = "Profile read incomplete or changed; retry"
                        }
                    }
                    break
                }
                if packet.first == HojaConsoleHosts.id,
                   let requestedHostIndex, requestedHostIndex != 0xFD {
                    if requestedHostIndex == HojaConsoleHosts.captureStatus {
                        let status = try HojaHostCaptureStatus.decode(packet)
                        self.requestedHostIndex = nil
                        hostReadTimer?.invalidate()
                        hostReadTimer = nil
                        hostReadStatus = "Pair capture: \(status)"
                        break
                    }
                    let info = try HojaConsoleHostInfo.decode(packet, requestedIndex: requestedHostIndex)
                    self.requestedHostIndex = nil
                    hostReadTimer?.invalidate()
                    hostReadTimer = nil
                    if var edit = hostClassificationEdit {
                        do {
                            if let next = try edit.acceptRow(packet) {
                                hostClassificationEdit = edit
                                try requestHost(next[2])
                                hostReadStatus = "Verifying console classification on controller"
                            } else {
                                hosts[Int(edit.index)] = info
                                hostClassificationEdit = nil
                                hostReadStatus = "Console classification saved and verified twice"
                            }
                        } catch { failHostClassification() }
                        break
                    }
                    if var edit = hostProfileEdit {
                        do {
                            if let next = try edit.acceptRow(packet) {
                                hostProfileEdit = edit
                                try requestHost(next[2])
                                hostReadStatus = "Verifying associated profile on controller"
                            } else {
                                hosts[Int(edit.index)] = info
                                hostProfileEdit = nil
                                hostReadStatus = "Host profile saved and verified twice"
                            }
                        } catch { failHostProfile() }
                        break
                    }
                    if var edit = hostSelectionEdit {
                        do {
                            if let next = try edit.acceptRow(packet) {
                                hostSelectionEdit = edit
                                try requestHost(next[2])
                                hostReadStatus = "Verifying selected host on controller"
                            } else {
                                hostSelectionEdit = nil
                                hosts = []
                                hostSelected = nil
                                try requestHost(HojaConsoleHosts.headerOnly)
                                hostReadStatus = "Host selection verified; refreshing saved hosts"
                            }
                        } catch {
                            hostSelectionEdit = nil
                            hostSelected = nil
                            hostReadStatus = "Host selection unverified; read host metadata again"
                        }
                        break
                    }
                    if var edit = hostPriorityEdit {
                        do {
                            if let next = try edit.acceptRow(packet) {
                                hostPriorityEdit = edit
                                try requestHost(next[2])
                                hostReadStatus = "Verifying automatic host priority"
                            } else {
                                hosts[Int(edit.index)] = info
                                hostPriorityEdit = nil
                                hostReadStatus = "Automatic host priority saved and verified twice"
                            }
                        } catch { failHostPriority() }
                        break
                    }
                    if requestedHostIndex == HojaConsoleHosts.headerOnly {
                        if var edit = hostSelectionEdit {
                            do {
                                if let next = try edit.acceptHeader(packet) {
                                    hostSelectionEdit = edit
                                    try requestHost(next[2])
                                    hostReadStatus = "Verifying selected host on controller"
                                } else {
                                    hostSelectionEdit = nil
                                    hosts = []
                                    hostSelected = nil
                                    try requestHost(HojaConsoleHosts.headerOnly)
                                    hostReadStatus = "Host selection verified; refreshing saved hosts"
                                }
                            } catch {
                                hostSelectionEdit = nil
                                hostSelected = nil
                                hostReadStatus = "Host selection unverified; read host metadata again"
                            }
                            break
                        }
                        hostSelected = info.selected
                        hostReadStatus = info.available ? "\(info.count) saved hosts" : "No host database yet"
                        if info.available && info.count > 0 { try requestHost(0) }
                    } else {
                        hosts.append(info)
                        if requestedHostIndex + 1 < info.count {
                            try requestHost(requestedHostIndex + 1)
                        }
                    }
                    break
                }
                if packet.first == HojaHostControl.id,
                   var edit = hostSelectionEdit,
                   edit.phase == .awaitingAck, requestedHostIndex == 0xFD {
                    hostReadTimer?.invalidate()
                    hostReadTimer = nil
                    requestedHostIndex = nil
                    do {
                        let next = try edit.acceptAck(packet)
                        hostSelectionEdit = edit
                        try requestHost(next[2])
                        hostReadStatus = "Verifying selected host on controller"
                    } catch {
                        hostSelectionEdit = nil
                        hostSelected = nil
                        hostReadStatus = "Host selection unverified; read host metadata again"
                    }
                    break
                }
                if packet.first == HojaHostControl.id,
                   var edit = hostClassificationEdit,
                   edit.phase == .awaitingAck, requestedHostIndex == 0xFD {
                    hostReadTimer?.invalidate()
                    hostReadTimer = nil
                    requestedHostIndex = nil
                    do {
                        let next = try edit.acceptAck(packet)
                        hostClassificationEdit = edit
                        try requestHost(next[2])
                        hostReadStatus = "Verifying console classification on controller"
                    } catch { failHostClassification() }
                    break
                }
                if packet.first == HojaHostControl.id,
                   var edit = hostProfileEdit,
                   edit.phase == .awaitingAck, requestedHostIndex == 0xFD {
                    hostReadTimer?.invalidate()
                    hostReadTimer = nil
                    requestedHostIndex = nil
                    do {
                        let next = try edit.acceptAck(packet)
                        hostProfileEdit = edit
                        try requestHost(next[2])
                        hostReadStatus = "Verifying associated profile on controller"
                    } catch { failHostProfile() }
                    break
                }
                if packet.first == HojaHostControl.id,
                   var edit = hostPriorityEdit,
                   edit.phase == .awaitingAck, requestedHostIndex == 0xFD {
                    hostReadTimer?.invalidate()
                    hostReadTimer = nil
                    requestedHostIndex = nil
                    do {
                        let next = try edit.acceptAck(packet)
                        hostPriorityEdit = edit
                        try requestHost(next[2])
                        hostReadStatus = "Verifying automatic host priority"
                    } catch { failHostPriority() }
                    break
                }
                if var active = reader {
                    if let data = try active.accept(packet) {
                        reader = nil
                        readerTimer?.invalidate()
                        readerTimer = nil
                        if var transaction = imuCalibration,
                           transaction.phase == .checkingIMU {
                            do {
                                guard active.block == .imu else { throw HojaProtocolError.invalidState }
                                try transaction.acceptIMURead(data)
                                imuCalibration = transaction
                                if let command = transaction.saveCommand {
                                    imuCalibrationStatus = "Offsets match twice; saving calibration"
                                    try send(HojaWrite.webPacket(command))
                                    armIMUCalibrationTimer(10)
                                } else {
                                    try requestBlock(.imu)
                                }
                            } catch { failIMUCalibration() }
                            break
                        }
                        if var transaction = triggerCalibration,
                           transaction.phase == .checkingHover {
                            do {
                                guard active.block == .hover else { throw HojaProtocolError.invalidState }
                                try transaction.acceptHoverRead(data)
                                triggerCalibration = transaction
                                if let command = transaction.saveCommand {
                                    triggerCalibrationStatus = "Trigger ranges match twice; saving calibration"
                                    try send(HojaWrite.webPacket(command))
                                    armTriggerCalibrationTimer(10)
                                } else {
                                    try requestBlock(.hover)
                                }
                            } catch { failTriggerCalibration() }
                            break
                        }
                        if var transaction = stickCalibration,
                           transaction.phase == .checkingAnalog ||
                           transaction.phase == .checkingStaged {
                            do {
                                guard active.block == .analog else { throw HojaProtocolError.invalidState }
                                if transaction.phase == .checkingStaged {
                                    try transaction.acceptStagedRead(data)
                                } else {
                                    try transaction.acceptAnalogRead(data)
                                }
                                stickCalibration = transaction
                                switch transaction.phase {
                                case .checkingAnalog:
                                    try requestBlock(.analog)
                                case .stagingCurves:
                                    stickCalibrationStatus = "Restoring original response curves in live RAM"
                                    stickCalibrationPackets = try transaction.curveRestorePackets()
                                    stickCalibrationWriting = true
                                    armStickCalibrationTimer(20)
                                    try sendNextStickCalibrationPacket()
                                case .awaitingSave:
                                    guard let command = transaction.saveCommand else {
                                        throw HojaProtocolError.invalidState
                                    }
                                    stickCalibrationStatus = "Stick calibration and curves checked; saving"
                                    try send(HojaWrite.webPacket(command))
                                    armStickCalibrationTimer(10)
                                default: throw HojaProtocolError.invalidState
                                }
                            } catch { failStickCalibration() }
                            break
                        }
                        if var transaction = restore,
                           transaction.phase == .staging {
                            do {
                                try transaction.acceptStagedRead(block: active.block, bytes: data)
                                restore = transaction
                                if let command = transaction.saveCommand {
                                    restoreStatus = "Staged blocks match; requesting persistent save"
                                    try send(HojaWrite.webPacket(command))
                                    armRestoreTimer(seconds: 10)
                                } else {
                                    try startNextRestoreBlock()
                                }
                            } catch { failRestore() }
                            break
                        }
                        if let index = backupIndex {
                            backupBlocks[active.block] = data
                            let next = index + 1
                            if next == HojaConfigBlock.allCases.count {
                                if backupPass == 0 {
                                    backupFirstBlocks = backupBlocks
                                    backupBlocks = [:]
                                    backupPass = 1
                                    backupIndex = 0
                                    backupStatus = "Reading active HHL blocks (pass 2 of 2)"
                                    try requestBlock(HojaConfigBlock.allCases[0])
                                } else {
                                    guard backupBlocks == backupFirstBlocks,
                                          let pair = firmwarePair else {
                                        if restore != nil { failRestore() }
                                        else if imuCalibration != nil { failIMUCalibration() }
                                        else if triggerCalibration != nil { failTriggerCalibration() }
                                        else if stickCalibration != nil { failStickCalibration() }
                                        else {
                                            backupIndex = nil
                                            backupBlocks = [:]
                                            backupFirstBlocks = [:]
                                            backupStatus = "Active settings changed during read; retry"
                                        }
                                        break
                                    }
                                    if var transaction = restore,
                                       transaction.phase == .verifying {
                                        do {
                                            try transaction.acceptFinalReads(
                                                first: backupFirstBlocks, second: backupBlocks)
                                            restore = nil
                                            restoreStatus = "Active settings restored and verified twice"
                                        } catch {
                                            failRestore()
                                            break
                                        }
                                    }
                                    if var transaction = imuCalibration,
                                       transaction.phase == .verifying {
                                        do {
                                            try transaction.acceptFinalReads(
                                                first: backupFirstBlocks, second: backupBlocks)
                                            imuCalibrationTimer?.invalidate()
                                            imuCalibrationTimer = nil
                                            imuCalibration = nil
                                            imuCalibrationStatus = "IMU calibration saved and all settings verified twice; check persistence after power cycle"
                                        } catch { failIMUCalibration(); break }
                                    }
                                    if var transaction = triggerCalibration,
                                       transaction.phase == .verifying {
                                        do {
                                            try transaction.acceptFinalReads(
                                                first: backupFirstBlocks, second: backupBlocks)
                                            triggerCalibrationTimer?.invalidate()
                                            triggerCalibrationTimer = nil
                                            triggerCalibration = nil
                                            triggerCalibrationStatus = "Trigger calibration saved and all settings verified twice; check persistence after power cycle"
                                        } catch { failTriggerCalibration(); break }
                                    }
                                    if var transaction = stickCalibration,
                                       transaction.phase == .verifying {
                                        do {
                                            try transaction.acceptFinalReads(
                                                first: backupFirstBlocks, second: backupBlocks)
                                            stickCalibrationTimer?.invalidate()
                                            stickCalibrationTimer = nil
                                            stickCalibration = nil
                                            stickCalibrationStatus = "Stick calibration saved with original curves; all settings verified twice. Check persistence after power cycle"
                                        } catch { failStickCalibration(); break }
                                    }
                                    let captured = try HojaBoundConfigurationBackup.capture(
                                        first: backupFirstBlocks, second: backupBlocks,
                                        firmware: pair)
                                    let wasPreflight = restore?.phase == .preflight
                                    let wasIMUPreflight = imuCalibration?.phase == .preflight
                                    let wasTriggerPreflight = triggerCalibration?.phase == .preflight
                                    let wasStickPreflight = stickCalibration?.phase == .preflight
                                    if var transaction = restore,
                                       transaction.phase == .preflight {
                                        do {
                                            try transaction.acceptPreflightReads(
                                                first: backupFirstBlocks, second: backupBlocks)
                                            restore = transaction
                                        } catch { failRestore(); break }
                                    }
                                    if var transaction = imuCalibration,
                                       transaction.phase == .preflight {
                                        do {
                                            try transaction.acceptPreflight(
                                                first: backupFirstBlocks, second: backupBlocks)
                                            imuCalibration = transaction
                                        } catch { failIMUCalibration(); break }
                                    }
                                    if var transaction = triggerCalibration,
                                       transaction.phase == .preflight {
                                        do {
                                            try transaction.acceptPreflight(
                                                first: backupFirstBlocks, second: backupBlocks)
                                            triggerCalibration = transaction
                                        } catch { failTriggerCalibration(); break }
                                    }
                                    if var transaction = stickCalibration,
                                       transaction.phase == .preflight {
                                        do {
                                            try transaction.acceptPreflight(
                                                first: backupFirstBlocks, second: backupBlocks)
                                            stickCalibration = transaction
                                        } catch { failStickCalibration(); break }
                                    }
                                    backupBlocks = [:]
                                    backupFirstBlocks = [:]
                                    backupIndex = nil
                                    if wasPreflight {
                                        backupStatus = nil
                                        restoreStatus = "Current settings unchanged; staging \(restore?.changedBlocks.count ?? 0) changed blocks"
                                        try startNextRestoreBlock()
                                    } else if wasIMUPreflight {
                                        backupStatus = nil
                                        guard let command = imuCalibration?.calibrationCommand else {
                                            failIMUCalibration()
                                            break
                                        }
                                        imuCalibrationStatus = "Calibrating; keep the controller still"
                                        do {
                                            try send(HojaWrite.webPacket(command))
                                            armIMUCalibrationTimer(100)
                                        } catch { failIMUCalibration() }
                                    } else if wasTriggerPreflight {
                                        backupStatus = nil
                                        guard let command = triggerCalibration?.startCommand else {
                                            failTriggerCalibration()
                                            break
                                        }
                                        triggerCalibrationStatus = "Starting trigger sampling"
                                        do {
                                            try send(HojaWrite.webPacket(command))
                                            armTriggerCalibrationTimer(10)
                                        } catch { failTriggerCalibration() }
                                    } else if wasStickPreflight {
                                        backupStatus = nil
                                        guard let command = stickCalibration?.startCommand else {
                                            failStickCalibration()
                                            break
                                        }
                                        stickCalibrationStatus = "Starting stick calibration; leave both sticks centered"
                                        do {
                                            try send(HojaWrite.webPacket(command))
                                            armStickCalibrationTimer(10)
                                        } catch { failStickCalibration() }
                                    } else {
                                        backupData = captured
                                        backupStatus = "Nine active HHL blocks verified twice; save the private bound backup"
                                    }
                                }
                            } else {
                                backupIndex = next
                                backupStatus = "Reading \(next + 1) of \(HojaConfigBlock.allCases.count) (pass \(backupPass + 1) of 2)"
                                try requestBlock(HojaConfigBlock.allCases[next])
                            }
                        } else {
                            lastRead = "\(active.block) read: \(data.count) bytes"
                        }
                    } else {
                        reader = active
                        armReaderTimer() // Large blocks can span many BLE notifications.
                    }
                }
            case .authenticationRejected:
                tokens.remove(for: peripheral.identifier)
                fail("Saved configuration token was rejected; reopen pairing mode")
            case .link(let info): linkInfo = info
            case .updateInfo(let bytes):
                diagnosticTimer?.invalidate()
                diagnosticTimer = nil
                do {
                    updateInfo = try HojaUpdateInfo.decode(bytes)
                    diagnosticStatus = "Battery and updater status read"
                } catch {
                    diagnosticStatus = "Unsupported update-info format"
                }
            case .input(let bytes):
                do {
                    let report = try HojaLiveInputReport(bytes)
                    let now = Date()
                    if liveWindowStart == nil { liveWindowStart = now }
                    liveWindowCount += 1
                    if let start = liveWindowStart,
                       now.timeIntervalSince(start) >= 1 {
                        liveReportRate = Double(liveWindowCount) / now.timeIntervalSince(start)
                        liveWindowStart = now
                        liveWindowCount = 0
                    }
                    let modeChanged = liveInput?.mode != report.mode
                    if modeChanged || liveLastPublished.map({ now.timeIntervalSince($0) >= 0.05 }) != false {
                        liveInput = report
                        liveLastPublished = now
                        if modeChanged {
                            liveInputStatus = "Live \(report.mode.title.lowercased()) from controller"
                        }
                    }
                } catch {
                    liveInputStatus = "Unsupported live input report; display paused"
                }
            case .updateState: break
            }
        } catch {
            if stickCalibration != nil {
                failStickCalibration()
            } else if triggerCalibration != nil {
                failTriggerCalibration()
            } else if imuCalibration != nil {
                failIMUCalibration()
            } else if profileSnapshot != nil {
                fail("Saved-profile response invalid; reconnect and read again")
            } else {
                fail(restore == nil ? "Invalid configuration protocol frame" :
                     "Restore readback invalid; reconnect and inspect current settings")
            }
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic,
                           error: Error?) {
        guard self.peripheral === peripheral, characteristic === writes,
              outstandingWrites > 0 else { return }
        outstandingWrites = max(0, outstandingWrites - 1)
        if error != nil {
            if stickCalibration != nil { failStickCalibration(); return }
            if triggerCalibration != nil { failTriggerCalibration(); return }
            if imuCalibration != nil { failIMUCalibration(); return }
            fail(restore == nil ? "Configuration request was not acknowledged" :
                 "Settings restore write unacknowledged; reconnect and inspect current settings")
            return
        }
        if stickCalibrationWriting {
            do {
                armStickCalibrationTimer(10)
                try sendNextStickCalibrationPacket()
            }
            catch { failStickCalibration() }
        } else if restoreWriting {
            do { try sendNextRestorePacket() }
            catch { failRestore() }
        } else if restoreAdvancePending && outstandingWrites == 0 {
            do { try startNextRestoreBlock() }
            catch { failRestore() }
        } else if profileRestoreAdvancePending && outstandingWrites == 0 {
            do { try sendProfileRestoreRequest() }
            catch { failProfileRestore() }
        }
    }
}
