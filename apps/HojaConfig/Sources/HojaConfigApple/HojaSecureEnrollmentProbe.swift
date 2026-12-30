import CoreBluetooth
import Foundation
import HojaConfigCore

// An isolated diagnostic for the opt-in service. Reads are the default; the
// debug-only view can request one guarded optional edit after private backups.
public final class HojaSecureEnrollmentProbe: NSObject, ObservableObject {
    static func shouldRetryPendingWebResult(_ error: Error, attempts: Int) -> Bool {
        let att = error as NSError
        return attempts < 30 && att.domain == CBATTErrorDomain &&
               att.code == CBATTError.Code.insufficientResources.rawValue
    }

    static func canWrite(_ frame: Data, maximum: Int) -> Bool {
        maximum > 0 && frame.count <= maximum
    }

    public enum State: String {
        case unavailable, idle, scanning, connecting, disconnecting, readingNonce, sendingPing, readingResult, sendingAck
        case sendingStatus, readingStatus, sendingStatusAck, passed, failed
        case sendingChunk, readingChunk, sendingChunkAck
        case sendingIdentity, readingIdentity, sendingIdentityAck
        case sendingRGBHeader, readingRGBHeader, sendingRGBHeaderAck
        case sendingRGBRule, readingRGBRule, sendingRGBRuleAck
        case sendingRGBThreshold, readingRGBThreshold, sendingRGBThresholdAck
        case sendingRGBThresholdWrite, readingRGBThresholdWrite, sendingRGBThresholdWriteAck
        case sendingTurbo, readingTurbo, sendingTurboAck
        case sendingTurboWrite, readingTurboWrite, sendingTurboWriteAck
        case sendingFace, readingFace, sendingFaceAck
        case sendingFaceWrite, readingFaceWrite, sendingFaceWriteAck
        case sendingHost, readingHost, sendingHostAck
        case sendingHostWrite, readingHostWrite, sendingHostWriteAck
        case sendingProfile, readingProfile, sendingProfileAck
        case sendingActiveProfile, readingActiveProfile, sendingActiveProfileAck
        case sendingProfileRestore, readingProfileRestore, sendingProfileRestoreAck
    }

    @Published public private(set) var state: State = .unavailable
    @Published public private(set) var isCheckingBluetooth = false
    @Published public private(set) var message: String?
    @Published public private(set) var closingError: String?
    @Published public private(set) var discovered: [UUID: String] = [:]
    @Published public private(set) var status: HojaSecureBLEStatus?
    @Published public private(set) var firmwarePair: HojaFirmwarePair?
    @Published public private(set) var rgbBackupData: Data?
    @Published public private(set) var turboBackupData: Data?
    @Published public private(set) var faceBackupData: Data?
    @Published public private(set) var settingsBackupData: Data?
    @Published public private(set) var profileBackupData: Data?
    @Published public private(set) var verifiedActiveProfile: UInt8?
    @Published public private(set) var settingsBlocksVerified = 0
    @Published public private(set) var verifiedHosts: [HojaConsoleHostInfo]?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var closingPeripheral: CBPeripheral?
    private var closingReturnState: State = .idle
    private var closingTimer: Timer?
    private var candidates: [UUID: CBPeripheral] = [:]
    private var expectedPing: Data?
    private var expectedStatus: Data?
    private var expectedChunk: Data?
    private var expectedIdentity: Data?
    private var blockReader: HojaSecureConfigBlockReader?
    private var verifiedBlockLength: Int?
    private var completedBlockData: Data?
    private var settingsReader: HojaSecureConfigurationRead?
    private var fullSettingsRequested = false
    private var codec: HojaSecureBLEFrame?
    private var timer: Timer?
    private var replyRetryTimer: Timer?
    private var rgbRulesRequested = false
    private var expectedRGBHeader: Data?
    private var expectedRGBRule: Data?
    private var expectedRGBThreshold: Data?
    private var rgbReader: HojaSecureRGBRead?
    private var firstRGBRead: HojaSecureRGBRead?
    private var rgbBeforeEdit: HojaSecureRGBRead?
    private struct RGBThresholdRequest {
        let percent: UInt8
        let settingsBackup: Data
        let rgbBackup: Data
    }
    private var rgbThresholdRequest: RGBThresholdRequest?
    private var rgbThresholdEdit: HojaRGBThresholdEdit?
    private var expectedRGBThresholdWrite: Data?
    private var rgbWriteAttempted = false
    private var turboRequested = false
    private var expectedTurbo: Data?
    private var turboSnapshot: HojaTurboSnapshot?
    private var firstTurboSnapshot: HojaTurboSnapshot?
    private struct TurboEditRequest {
        let profile: UInt8
        let setting: HojaTurboSetting
        let settingsBackup: Data
        let turboBackup: Data
    }
    private var turboEditRequest: TurboEditRequest?
    private var turboEdit: HojaTurboEdit?
    private var expectedTurboWrite: Data?
    private var turboWriteAttempted = false
    private var faceRequested = false
    private var expectedFace: Data?
    private var faceReader: HojaSecureFaceRead?
    private var firstFaceRead: HojaSecureFaceRead?
    private var faceBeforeEdit: HojaSecureFaceRead?
    private struct FaceEditRequest {
        let profile: UInt8
        let value: HojaFaceSequenceValue
        let settingsBackup: Data
        let faceBackup: Data
    }
    private var faceEditRequest: FaceEditRequest?
    private var faceEdit: HojaFaceSequenceEdit?
    private var expectedFaceWrite: Data?
    private var faceWriteAttempted = false
    private var hostsRequested = false
    private var hostReader: HojaSecureHostRead?
    private var expectedHost: Data?
    private struct HostSelectionRequest {
        let selected: UInt8
        let firmware: HojaFirmwarePair
        let hosts: [HojaConsoleHostInfo]
    }
    private var hostSelectionRequest: HostSelectionRequest?
    private var hostSelectionEdit: HojaHostSelectionEdit?
    private var hostSelectionNextRead: Data?
    private var expectedHostWrite: Data?
    private var hostWriteAttempted = false
    private var profilesRequested = false
    private var profileTransaction: HojaProfileSnapshotTransaction?
    private var expectedProfile: Data?
    private var activeProfileRead: HojaSecureActiveProfileRead?
    private var expectedActiveProfile: Data?
    private struct ProfileRestoreRequest {
        let targetArchive: Data
        let exportedCurrentArchive: Data
        let profile: UInt8
    }
    private var profileRestoreRequest: ProfileRestoreRequest?
    private var profileRestore: HojaProfileRestoreTransaction?
    private var expectedProfileRestore: Data?
    private var profileRestoreWriteAttempted = false
    private var pendingReadAttempts = 0
    private let service = CBUUID(nsuuid: HojaSecureBLE.service)
    private let nonce = CBUUID(nsuuid: HojaSecureBLE.nonce)
    private let command = CBUUID(nsuuid: HojaSecureBLE.command)
    private let result = CBUUID(nsuuid: HojaSecureBLE.result)

    public override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // The opt-in diagnostic has its own manager. A user-triggered retry only
    // checks macOS authorization; it does not open a radio connection.
    public func checkBluetoothAccess() {
        guard state == .unavailable, !isCheckingBluetooth,
              peripheral == nil, closingPeripheral == nil else { return }
        isCheckingBluetooth = true
        message = "Waiting for macOS Bluetooth authorization…"
        central.delegate = nil
        central = CBCentralManager(delegate: self, queue: .main,
                                   options: [CBCentralManagerOptionShowPowerAlertKey: false])
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self else { return }
            self.isCheckingBluetooth = false
            if self.central.state == .poweredOn {
                self.centralManagerDidUpdateState(self.central)
            } else if self.central.state == .unknown {
                self.message = "Mac Bluetooth has not reported a ready state. Check Privacy & Security → Bluetooth."
            }
        }
    }

    public func scan(includeAllSettings: Bool = false, includeRGBRules: Bool = false,
                     includeTurbo: Bool = false,
                     includeFaceSequences: Bool = false,
                     includeHosts: Bool = false,
                     includeProfiles: Bool = false) {
        guard central.state == .poweredOn, peripheral == nil,
              closingPeripheral == nil,
              state == .idle || state == .passed || state == .failed else { return }
        stopScan()
        discovered = [:]
        candidates = [:]
        message = nil
        status = nil
        firmwarePair = nil
        rgbBackupData = nil
        turboBackupData = nil
        faceBackupData = nil
        settingsBackupData = nil
        profileBackupData = nil
        verifiedActiveProfile = nil
        settingsBlocksVerified = 0
        verifiedHosts = nil
        hostsRequested = includeHosts
        hostReader = nil
        expectedHost = nil
        hostSelectionRequest = nil
        hostSelectionEdit = nil
        hostSelectionNextRead = nil
        expectedHostWrite = nil
        hostWriteAttempted = false
        fullSettingsRequested = includeAllSettings || includeProfiles
        profilesRequested = includeProfiles
        profileTransaction = nil
        expectedProfile = nil
        activeProfileRead = nil
        expectedActiveProfile = nil
        profileRestoreRequest = nil
        profileRestore = nil
        expectedProfileRestore = nil
        profileRestoreWriteAttempted = false
        settingsReader = nil
        completedBlockData = nil
        rgbRulesRequested = includeRGBRules
        turboRequested = includeTurbo
        faceRequested = includeFaceSequences
        rgbReader = nil
        firstRGBRead = nil
        rgbBeforeEdit = nil
        rgbThresholdRequest = nil
        rgbThresholdEdit = nil
        expectedRGBThresholdWrite = nil
        rgbWriteAttempted = false
        expectedRGBRule = nil
        expectedRGBThreshold = nil
        expectedTurbo = nil
        turboSnapshot = nil
        firstTurboSnapshot = nil
        turboEditRequest = nil
        turboEdit = nil
        expectedTurboWrite = nil
        turboWriteAttempted = false
        expectedFace = nil
        faceReader = nil
        firstFaceRead = nil
        faceBeforeEdit = nil
        faceEditRequest = nil
        faceEdit = nil
        expectedFaceWrite = nil
        faceWriteAttempted = false
        hostReader = nil
        expectedHost = nil
        verifiedHosts = nil
        state = .scanning
        central.scanForPeripherals(withServices: [service], options: nil)
        armTimeout(15, expected: .scanning)
    }

    // A one-shot edit scans afresh. It never trusts an earlier authenticated
    // link or a backup that merely happens to match the firmware version.
    public func scanForTurboEdit(profile: UInt8, setting: HojaTurboSetting,
                                 exportedSettings: Data, exportedTurbo: Data) throws {
        guard central.state == .poweredOn, peripheral == nil,
              profile < 4, setting.isValid(for: profile),
              state == .idle || state == .passed || state == .failed else {
            throw HojaProtocolError.invalidState
        }
        let settings = try HojaBoundConfigurationBackup.decode(exportedSettings)
        let turbo = try HojaTurboBackup.decode(exportedTurbo)
        guard settings.firmware.rp2040 == turbo.rp2040,
              settings.firmware.esp32 == turbo.esp32 else {
            throw HojaProtocolError.invalidState
        }
        scan(includeAllSettings: true, includeTurbo: true)
        guard state == .scanning else { throw HojaProtocolError.invalidState }
        turboEditRequest = TurboEditRequest(profile: profile, setting: setting,
                                            settingsBackup: exportedSettings,
                                            turboBackup: exportedTurbo)
    }

    public func scanForRGBThresholdEdit(_ percent: UInt8,
                                        exportedSettings: Data,
                                        exportedRGB: Data) throws {
        guard central.state == .poweredOn, peripheral == nil,
              (5...50).contains(percent),
              state == .idle || state == .passed || state == .failed else {
            throw HojaProtocolError.invalidState
        }
        let settings = try HojaBoundConfigurationBackup.decode(exportedSettings)
        let rgb = try HojaRGBBackup.decode(exportedRGB)
        guard settings.firmware.rp2040 == rgb.rp2040,
              settings.firmware.esp32 == rgb.esp32 else {
            throw HojaProtocolError.invalidState
        }
        scan(includeAllSettings: true, includeRGBRules: true)
        guard state == .scanning else { throw HojaProtocolError.invalidState }
        rgbThresholdRequest = RGBThresholdRequest(
            percent: percent, settingsBackup: exportedSettings,
            rgbBackup: exportedRGB)
    }

    public func scanForFaceEdit(profile: UInt8, value: HojaFaceSequenceValue,
                                exportedSettings: Data, exportedFace: Data) throws {
        guard central.state == .poweredOn, peripheral == nil,
              state == .idle || state == .passed || state == .failed else {
            throw HojaProtocolError.invalidState
        }
        _ = try value.encode(profile: profile)
        let settings = try HojaBoundConfigurationBackup.decode(exportedSettings)
        let face = try HojaFaceSequenceBackup.decode(exportedFace)
        guard settings.firmware.rp2040 == face.rp2040,
              settings.firmware.esp32 == face.esp32 else {
            throw HojaProtocolError.invalidState
        }
        scan(includeAllSettings: true, includeFaceSequences: true)
        guard state == .scanning else { throw HojaProtocolError.invalidState }
        faceEditRequest = FaceEditRequest(profile: profile, value: value,
                                          settingsBackup: exportedSettings,
                                          faceBackup: exportedFace)
    }

    public func scanForHostSelection(_ selected: UInt8) throws {
        guard central.state == .poweredOn, peripheral == nil, state == .passed,
              let firmwarePair, let verifiedHosts else {
            throw HojaProtocolError.invalidState
        }
        let current = verifiedHosts.first?.selected
        _ = try HojaHostSelectionEdit(selected: selected, current: current,
                                      hosts: verifiedHosts)
        let reviewed = HostSelectionRequest(selected: selected, firmware: firmwarePair,
                                             hosts: verifiedHosts)
        scan(includeHosts: true)
        guard state == .scanning else { throw HojaProtocolError.invalidState }
        hostSelectionRequest = reviewed
    }

    public func scanForProfileRestore(targetArchive: Data,
                                      exportedCurrentArchive: Data,
                                      profile: UInt8) throws {
        guard central.state == .poweredOn, peripheral == nil, state == .passed,
              let current = profileBackupData, current == exportedCurrentArchive,
              let firmwarePair,
              let active = verifiedActiveProfile,
              profile < HojaProfiles.count, profile != active else {
            throw HojaProtocolError.invalidState
        }
        _ = try HojaProfileRestoreTransaction(
            targetArchive: targetArchive, currentArchive: current,
            exportedCurrentArchive: exportedCurrentArchive, firmware: firmwarePair,
            activeProfile: active, profile: profile, token: 1)
        scan(includeProfiles: true)
        guard state == .scanning else { throw HojaProtocolError.invalidState }
        profileRestoreRequest = ProfileRestoreRequest(
            targetArchive: targetArchive,
            exportedCurrentArchive: exportedCurrentArchive, profile: profile)
    }

    public func connect(_ id: UUID) {
        guard state == .scanning, closingPeripheral == nil,
              let found = candidates[id] else { return }
        stopScan()
        peripheral = found
        found.delegate = self
        state = .connecting
        central.connect(found)
        armTimeout(20, expected: .connecting)
    }

    public func disconnect() {
        let uncertainHostSelection = hostWriteAttempted
        let uncertainEdit = turboWriteAttempted || faceWriteAttempted ||
                            rgbWriteAttempted || hostWriteAttempted ||
                            profileRestoreWriteAttempted
        let uncertainProfileRestore = profileRestoreWriteAttempted
        stopScan()
        timer?.invalidate()
        timer = nil
        replyRetryTimer?.invalidate()
        replyRetryTimer = nil
        if let peripheral { beginClosing(peripheral, returningTo: .idle) }
        else if closingPeripheral != nil { closingReturnState = .idle }
        peripheral = nil
        expectedPing = nil
        expectedStatus = nil
        expectedChunk = nil
        expectedIdentity = nil
        expectedRGBHeader = nil
        expectedRGBRule = nil
        expectedRGBThreshold = nil
        rgbReader = nil
        firstRGBRead = nil
        rgbBeforeEdit = nil
        rgbThresholdRequest = nil
        rgbThresholdEdit = nil
        expectedRGBThresholdWrite = nil
        rgbWriteAttempted = false
        expectedTurbo = nil
        turboSnapshot = nil
        firstTurboSnapshot = nil
        expectedFace = nil
        faceReader = nil
        firstFaceRead = nil
        faceBeforeEdit = nil
        faceEditRequest = nil
        faceEdit = nil
        expectedFaceWrite = nil
        faceWriteAttempted = false
        hostReader = nil
        expectedHost = nil
        verifiedHosts = nil
        hostSelectionRequest = nil
        hostSelectionEdit = nil
        hostSelectionNextRead = nil
        expectedHostWrite = nil
        hostWriteAttempted = false
        expectedProfile = nil
        profileTransaction = nil
        profilesRequested = false
        activeProfileRead = nil
        expectedActiveProfile = nil
        profileRestoreRequest = nil
        profileRestore = nil
        expectedProfileRestore = nil
        profileRestoreWriteAttempted = false
        blockReader = nil
        verifiedBlockLength = nil
        codec = nil
        status = nil
        firmwarePair = nil
        rgbBackupData = nil
        turboBackupData = nil
        faceBackupData = nil
        settingsBackupData = nil
        profileBackupData = nil
        verifiedActiveProfile = nil
        settingsBlocksVerified = 0
        settingsReader = nil
        completedBlockData = nil
        turboEditRequest = nil
        turboEdit = nil
        expectedTurboWrite = nil
        turboWriteAttempted = false
        if uncertainEdit {
            message = uncertainProfileRestore ?
                "Saved-profile restore outcome unknown after disconnect. Read all saved profiles again before retrying." :
                uncertainHostSelection ?
                "Host selection outcome unknown after disconnect. Read hosts again before retrying." :
                "Optional edit outcome unknown after disconnect. Read settings again before retrying."
        }
        state = central.state == .poweredOn ?
            (closingPeripheral == nil ? .idle : .disconnecting) : .unavailable
    }

    private func beginClosing(_ candidate: CBPeripheral, returningTo target: State) {
        guard closingPeripheral == nil else { return }
        closingPeripheral = candidate
        closingReturnState = target
        closingError = nil
        closingTimer?.invalidate()
        closingTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) {
            [weak self, weak candidate] _ in
            guard let self, let candidate,
                  self.closingPeripheral === candidate else { return }
            self.closingError = "Bluetooth disconnect did not finish; restart the app before another check"
        }
        candidate.delegate = nil
        central.cancelPeripheralConnection(candidate)
        state = central.state == .poweredOn ? .disconnecting : .unavailable
    }

    private func finishClosing(_ candidate: CBPeripheral) -> Bool {
        guard closingPeripheral === candidate else { return false }
        closingTimer?.invalidate()
        closingTimer = nil
        closingPeripheral = nil
        closingError = nil
        state = central.state == .poweredOn ? closingReturnState : .unavailable
        return true
    }

    private func stopScan() {
        central.stopScan()
        timer?.invalidate()
        timer = nil
        replyRetryTimer?.invalidate()
        replyRetryTimer = nil
        if state == .scanning { state = .idle }
    }

    private func armTimeout(_ seconds: TimeInterval, expected: State) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            guard let self, self.state == expected else { return }
            self.fail("Secure BLE probe timed out")
        }
    }

    private func fail(_ reason: String) {
        let uncertainHostSelection = hostWriteAttempted
        let uncertainEdit = turboWriteAttempted || faceWriteAttempted ||
                            rgbWriteAttempted || hostWriteAttempted ||
                            profileRestoreWriteAttempted
        let uncertainProfileRestore = profileRestoreWriteAttempted
        central.stopScan()
        timer?.invalidate()
        timer = nil
        replyRetryTimer?.invalidate()
        replyRetryTimer = nil
        if let peripheral { beginClosing(peripheral, returningTo: .failed) }
        peripheral = nil
        expectedPing = nil
        expectedStatus = nil
        expectedChunk = nil
        expectedIdentity = nil
        expectedRGBHeader = nil
        expectedRGBRule = nil
        expectedRGBThreshold = nil
        rgbReader = nil
        firstRGBRead = nil
        rgbBeforeEdit = nil
        rgbThresholdRequest = nil
        rgbThresholdEdit = nil
        expectedRGBThresholdWrite = nil
        rgbWriteAttempted = false
        expectedTurbo = nil
        turboSnapshot = nil
        firstTurboSnapshot = nil
        expectedFace = nil
        faceReader = nil
        firstFaceRead = nil
        faceBeforeEdit = nil
        faceEditRequest = nil
        faceEdit = nil
        expectedFaceWrite = nil
        faceWriteAttempted = false
        hostReader = nil
        expectedHost = nil
        verifiedHosts = nil
        hostSelectionRequest = nil
        hostSelectionEdit = nil
        hostSelectionNextRead = nil
        expectedHostWrite = nil
        hostWriteAttempted = false
        expectedProfile = nil
        profileTransaction = nil
        profilesRequested = false
        activeProfileRead = nil
        expectedActiveProfile = nil
        profileRestoreRequest = nil
        profileRestore = nil
        expectedProfileRestore = nil
        profileRestoreWriteAttempted = false
        blockReader = nil
        verifiedBlockLength = nil
        codec = nil
        status = nil
        firmwarePair = nil
        rgbBackupData = nil
        turboBackupData = nil
        faceBackupData = nil
        settingsBackupData = nil
        profileBackupData = nil
        verifiedActiveProfile = nil
        settingsBlocksVerified = 0
        settingsReader = nil
        completedBlockData = nil
        turboEditRequest = nil
        turboEdit = nil
        expectedTurboWrite = nil
        turboWriteAttempted = false
        message = reason + (uncertainEdit ?
            (uncertainProfileRestore ?
             ". Saved-profile restore outcome unknown; read all profiles again before retrying." :
             uncertainHostSelection ?
             ". Host selection outcome unknown; read hosts again before retrying." :
             ". Optional edit outcome unknown; read settings again before retrying.") : "")
        state = closingPeripheral == nil ? .failed : .disconnecting
    }
}

extension HojaSecureEnrollmentProbe: CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state != .poweredOn { disconnect() }
        else if closingPeripheral != nil { state = .disconnecting }
        else if state == .unavailable { state = .idle }
    }

    public func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                               advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard state == .scanning else { return }
        candidates[peripheral.identifier] = peripheral
        discovered[peripheral.identifier] = "\(peripheral.name ?? "GCU") (RSSI \(RSSI))"
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard self.peripheral === peripheral, state == .connecting else { return }
        peripheral.discoverServices([service])
    }

    public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral,
                               error: Error?) {
        if finishClosing(peripheral) { return }
        guard self.peripheral === peripheral, state == .connecting else { return }
        self.peripheral = nil
        fail("Secure BLE connection failed: \(error?.localizedDescription ?? "unknown error")")
    }

    public func centralManager(_ central: CBCentralManager,
                               didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if finishClosing(peripheral) { return }
        guard self.peripheral === peripheral else { return }
        self.peripheral = nil
        if state != .passed && state != .failed {
            fail("Secure BLE link closed before diagnostic completed")
        }
    }
}

extension HojaSecureEnrollmentProbe: CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard self.peripheral === peripheral, state == .connecting else { return }
        guard error == nil,
              let found = peripheral.services?.first(where: { $0.uuid == service }) else {
            fail("Secure BLE service not found"); return
        }
        peripheral.discoverCharacteristics([nonce, command, result], for: found)
    }

    public func peripheral(_ peripheral: CBPeripheral,
                           didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard self.peripheral === peripheral, state == .connecting,
              service.uuid == self.service else { return }
        guard error == nil,
              let n = service.characteristics?.first(where: { $0.uuid == nonce }),
              let c = service.characteristics?.first(where: { $0.uuid == command }),
              let r = service.characteristics?.first(where: { $0.uuid == result }),
              n.properties.contains(.read), c.properties.contains(.write),
              r.properties.contains(.read) else {
            fail("Secure BLE attributes are missing or have wrong permissions"); return
        }
        state = .readingNonce
        peripheral.readValue(for: n)
        armTimeout(20, expected: .readingNonce)
    }

    public func peripheral(_ peripheral: CBPeripheral,
                           didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard self.peripheral === peripheral else { return }
        if state == .readingResult && characteristic.uuid == result {
            guard error == nil, let value = characteristic.value,
                  let expectedPing else {
                fail("Authenticated PING readback failed"); return
            }
            do {
                try HojaSecureBLEFrame.verifyPingReply(value, matches: expectedPing)
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expectedPing)
                self.codec = codec
                state = .sendingAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingAck)
            } catch { fail("Authenticated PING readback did not match") }
            return
        }
        if state == .readingStatus && characteristic.uuid == result {
            guard error == nil, let value = characteristic.value,
                  let expectedStatus else { fail("Authenticated status read failed"); return }
            do {
                status = try HojaSecureBLEFrame.parseStatusReply(value, matches: expectedStatus)
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE status ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expectedStatus)
                self.codec = codec
                state = .sendingStatusAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingStatusAck)
            } catch { fail("Authenticated status readback was malformed") }
            return
        }
        if state == .readingChunk && characteristic.uuid == result {
            guard error == nil, let value = characteristic.value,
                  let expectedChunk, var blockReader else {
                fail("Authenticated configuration read failed"); return
            }
            do {
                let chunk = try HojaSecureBLEFrame.parseConfigChunk(value, matches: expectedChunk)
                if let complete = try blockReader.append(chunk) {
                    verifiedBlockLength = complete.count
                    completedBlockData = complete
                }
                self.blockReader = blockReader
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE configuration ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expectedChunk)
                self.codec = codec
                state = .sendingChunkAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingChunkAck)
            } catch { fail("Authenticated configuration block was invalid or changed during read") }
            return
        }
        if state == .readingIdentity && characteristic.uuid == result {
            guard error == nil, let value = characteristic.value,
                  let expectedIdentity else {
                fail("Authenticated firmware identity read failed"); return
            }
            do {
                firmwarePair = try HojaSecureBLEFrame.parseIdentityReply(value, matches: expectedIdentity)
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE identity ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expectedIdentity)
                self.codec = codec
                state = .sendingIdentityAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingIdentityAck)
            } catch { fail("Authenticated firmware identity was invalid") }
            return
        }
        if state == .readingHostWrite && characteristic.uuid == result {
            if let error {
                if Self.shouldRetryPendingWebResult(error, attempts: pendingReadAttempts) {
                    pendingReadAttempts += 1
                    replyRetryTimer?.invalidate()
                    replyRetryTimer = Timer.scheduledTimer(withTimeInterval: 0.2,
                                                            repeats: false) { [weak self, weak peripheral] _ in
                        guard let self, let peripheral,
                              self.peripheral === peripheral,
                              self.state == .readingHostWrite else { return }
                        peripheral.readValue(for: characteristic)
                    }
                    return
                }
                fail("Authenticated host selection result failed: \(error.localizedDescription)")
                return
            }
            guard let value = characteristic.value, let expectedHostWrite,
                  var edit = hostSelectionEdit else {
                fail("Authenticated host selection result was missing"); return
            }
            replyRetryTimer?.invalidate()
            replyRetryTimer = nil
            do {
                let packet = try HojaSecureBLEFrame.parseWebPacketReply(value, matches: expectedHostWrite)
                hostSelectionNextRead = try edit.acceptAck(packet)
                hostSelectionEdit = edit
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE host selection ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expectedHostWrite)
                self.codec = codec
                state = .sendingHostWriteAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingHostWriteAck)
            } catch { fail("Authenticated host selection was rejected or unverified") }
            return
        }
        if state == .readingHost && characteristic.uuid == result {
            if let error {
                if Self.shouldRetryPendingWebResult(error, attempts: pendingReadAttempts) {
                    pendingReadAttempts += 1
                    replyRetryTimer?.invalidate()
                    replyRetryTimer = Timer.scheduledTimer(withTimeInterval: 0.2,
                                                            repeats: false) { [weak self, weak peripheral] _ in
                        guard let self, let peripheral,
                              self.peripheral === peripheral, self.state == .readingHost else { return }
                        peripheral.readValue(for: characteristic)
                    }
                    return
                }
                fail("Authenticated host metadata read failed: \(error.localizedDescription)")
                return
            }
            guard let value = characteristic.value, let expectedHost else {
                fail("Authenticated host metadata was missing"); return
            }
            replyRetryTimer?.invalidate()
            replyRetryTimer = nil
            do {
                let packet = try HojaSecureBLEFrame.parseWebPacketReply(value, matches: expectedHost)
                if var edit = hostSelectionEdit {
                    switch edit.phase {
                    case .firstHeader, .secondHeader:
                        hostSelectionNextRead = try edit.acceptHeader(packet)
                    case .firstRow, .secondRow:
                        hostSelectionNextRead = try edit.acceptRow(packet)
                    default: throw HojaProtocolError.invalidState
                    }
                    hostSelectionEdit = edit
                } else {
                    guard var hostReader else { throw HojaProtocolError.invalidState }
                    try hostReader.accept(packet)
                    self.hostReader = hostReader
                }
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE host ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expectedHost)
                self.codec = codec
                state = .sendingHostAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingHostAck)
            } catch { fail("Authenticated host metadata changed or was malformed") }
            return
        }
        if state == .readingProfile && characteristic.uuid == result {
            if let error {
                if Self.shouldRetryPendingWebResult(error, attempts: pendingReadAttempts) {
                    pendingReadAttempts += 1
                    replyRetryTimer?.invalidate()
                    replyRetryTimer = Timer.scheduledTimer(withTimeInterval: 0.2,
                                                            repeats: false) { [weak self, weak peripheral] _ in
                        guard let self, let peripheral,
                              self.peripheral === peripheral, self.state == .readingProfile else { return }
                        peripheral.readValue(for: characteristic)
                    }
                    return
                }
                fail("Authenticated saved-profile read failed: \(error.localizedDescription)")
                return
            }
            guard let value = characteristic.value, let expectedProfile,
                  var profileTransaction else {
                fail("Authenticated saved-profile result was missing"); return
            }
            replyRetryTimer?.invalidate()
            replyRetryTimer = nil
            do {
                let packet = try HojaSecureBLEFrame.parseWebPacketReply(value, matches: expectedProfile)
                profileBackupData = try profileTransaction.accept(packet)
                self.profileTransaction = profileTransaction
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE saved-profile ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expectedProfile)
                self.codec = codec
                state = .sendingProfileAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingProfileAck)
            } catch { fail("Authenticated saved profiles changed or were malformed") }
            return
        }
        if state == .readingActiveProfile && characteristic.uuid == result {
            if let error {
                if Self.shouldRetryPendingWebResult(error, attempts: pendingReadAttempts) {
                    pendingReadAttempts += 1
                    replyRetryTimer?.invalidate()
                    replyRetryTimer = Timer.scheduledTimer(withTimeInterval: 0.2,
                                                            repeats: false) { [weak self, weak peripheral] _ in
                        guard let self, let peripheral,
                              self.peripheral === peripheral,
                              self.state == .readingActiveProfile else { return }
                        peripheral.readValue(for: characteristic)
                    }
                    return
                }
                fail("Authenticated active-profile read failed: \(error.localizedDescription)")
                return
            }
            guard let value = characteristic.value, let expectedActiveProfile,
                  var activeProfileRead else {
                fail("Authenticated active-profile result was missing"); return
            }
            replyRetryTimer?.invalidate()
            replyRetryTimer = nil
            do {
                let packet = try HojaSecureBLEFrame.parseWebPacketReply(
                    value, matches: expectedActiveProfile)
                verifiedActiveProfile = try activeProfileRead.accept(packet)?.activeIndex
                self.activeProfileRead = activeProfileRead
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE active-profile ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expectedActiveProfile)
                self.codec = codec
                state = .sendingActiveProfileAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingActiveProfileAck)
            } catch { fail("Authenticated active-profile reads differed or were malformed") }
            return
        }
        if state == .readingProfileRestore && characteristic.uuid == result {
            if let error {
                if Self.shouldRetryPendingWebResult(error, attempts: pendingReadAttempts) {
                    pendingReadAttempts += 1
                    replyRetryTimer?.invalidate()
                    replyRetryTimer = Timer.scheduledTimer(withTimeInterval: 0.2,
                                                            repeats: false) { [weak self, weak peripheral] _ in
                        guard let self, let peripheral,
                              self.peripheral === peripheral,
                              self.state == .readingProfileRestore else { return }
                        peripheral.readValue(for: characteristic)
                    }
                    return
                }
                fail("Authenticated saved-profile restore result failed: \(error.localizedDescription)")
                return
            }
            guard let value = characteristic.value, let expectedProfileRestore,
                  var profileRestore else {
                fail("Authenticated saved-profile restore result was missing"); return
            }
            replyRetryTimer?.invalidate()
            replyRetryTimer = nil
            do {
                let packet = try HojaSecureBLEFrame.parseWebPacketReply(
                    value, matches: expectedProfileRestore)
                _ = try profileRestore.accept(packet)
                self.profileRestore = profileRestore
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE saved-profile restore ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expectedProfileRestore)
                self.codec = codec
                state = .sendingProfileRestoreAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingProfileRestoreAck)
            } catch { fail("Authenticated saved-profile restore was rejected or readback differed") }
            return
        }
        if (state == .readingRGBHeader || state == .readingRGBRule ||
            state == .readingRGBThreshold) && characteristic.uuid == result {
            if let error {
                if Self.shouldRetryPendingWebResult(error, attempts: pendingReadAttempts) {
                    pendingReadAttempts += 1
                    replyRetryTimer?.invalidate()
                    replyRetryTimer = Timer.scheduledTimer(withTimeInterval: 0.2,
                                                            repeats: false) { [weak self, weak peripheral] _ in
                        guard let self, let peripheral,
                              self.peripheral === peripheral,
                              (self.state == .readingRGBHeader || self.state == .readingRGBRule ||
                               self.state == .readingRGBThreshold) else { return }
                        peripheral.readValue(for: characteristic)
                    }
                    return
                }
                fail("Authenticated RGB read failed: \(error.localizedDescription)")
                return
            }
            guard let value = characteristic.value,
                  let expected = state == .readingRGBHeader ? expectedRGBHeader :
                                 state == .readingRGBRule ? expectedRGBRule : expectedRGBThreshold else {
                fail("Authenticated RGB result was missing"); return
            }
            replyRetryTimer?.invalidate()
            replyRetryTimer = nil
            do {
                let packet = try HojaSecureBLEFrame.parseWebPacketReply(
                    value, matches: expected)
                var reader = rgbReader ?? HojaSecureRGBRead()
                if state == .readingRGBHeader {
                    try reader.acceptHeader(packet)
                } else if state == .readingRGBRule {
                    try reader.acceptRule(packet)
                } else {
                    try reader.acceptThreshold(packet)
                }
                rgbReader = reader
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE RGB ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expected)
                self.codec = codec
                state = state == .readingRGBHeader ? .sendingRGBHeaderAck :
                        state == .readingRGBRule ? .sendingRGBRuleAck : .sendingRGBThresholdAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: state)
            } catch { fail("Authenticated RGB result was invalid or timed out") }
            return
        }
        if state == .readingRGBThresholdWrite && characteristic.uuid == result {
            if let error {
                if Self.shouldRetryPendingWebResult(error, attempts: pendingReadAttempts) {
                    pendingReadAttempts += 1
                    replyRetryTimer?.invalidate()
                    replyRetryTimer = Timer.scheduledTimer(withTimeInterval: 0.2,
                                                            repeats: false) { [weak self, weak peripheral] _ in
                        guard let self, let peripheral,
                              self.peripheral === peripheral,
                              self.state == .readingRGBThresholdWrite else { return }
                        peripheral.readValue(for: characteristic)
                    }
                    return
                }
                fail("Authenticated RGB threshold write result failed: \(error.localizedDescription)")
                return
            }
            guard let value = characteristic.value, let expectedRGBThresholdWrite,
                  var rgbThresholdEdit else {
                fail("Authenticated RGB threshold write result was missing"); return
            }
            replyRetryTimer?.invalidate()
            replyRetryTimer = nil
            do {
                let packet = try HojaSecureBLEFrame.parseWebPacketReply(
                    value, matches: expectedRGBThresholdWrite)
                try rgbThresholdEdit.acceptAck(packet)
                self.rgbThresholdEdit = rgbThresholdEdit
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE RGB threshold ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expectedRGBThresholdWrite)
                self.codec = codec
                state = .sendingRGBThresholdWriteAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingRGBThresholdWriteAck)
            } catch { fail("Authenticated RGB threshold write was rejected or unverified") }
            return
        }
        if state == .readingTurboWrite && characteristic.uuid == result {
            if let error {
                if Self.shouldRetryPendingWebResult(error, attempts: pendingReadAttempts) {
                    pendingReadAttempts += 1
                    replyRetryTimer?.invalidate()
                    replyRetryTimer = Timer.scheduledTimer(withTimeInterval: 0.2,
                                                            repeats: false) { [weak self, weak peripheral] _ in
                        guard let self, let peripheral,
                              self.peripheral === peripheral,
                              self.state == .readingTurboWrite else { return }
                        peripheral.readValue(for: characteristic)
                    }
                    return
                }
                fail("Authenticated turbo write result failed: \(error.localizedDescription)")
                return
            }
            guard let value = characteristic.value, let expectedTurboWrite,
                  var turboEdit else { fail("Authenticated turbo write result was missing"); return }
            replyRetryTimer?.invalidate()
            replyRetryTimer = nil
            do {
                let packet = try HojaSecureBLEFrame.parseWebPacketReply(
                    value, matches: expectedTurboWrite)
                _ = try turboEdit.acceptAck(packet)
                self.turboEdit = turboEdit
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE turbo write ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expectedTurboWrite)
                self.codec = codec
                state = .sendingTurboWriteAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingTurboWriteAck)
            } catch { fail("Authenticated turbo write was rejected or unverified") }
            return
        }
        if state == .readingTurbo && characteristic.uuid == result {
            if let error {
                if Self.shouldRetryPendingWebResult(error, attempts: pendingReadAttempts) {
                    pendingReadAttempts += 1
                    replyRetryTimer?.invalidate()
                    replyRetryTimer = Timer.scheduledTimer(withTimeInterval: 0.2,
                                                            repeats: false) { [weak self, weak peripheral] _ in
                        guard let self, let peripheral,
                              self.peripheral === peripheral,
                              self.state == .readingTurbo else { return }
                        peripheral.readValue(for: characteristic)
                    }
                    return
                }
                fail("Authenticated turbo read failed: \(error.localizedDescription)")
                return
            }
            guard let value = characteristic.value, let expectedTurbo else {
                fail("Authenticated turbo result was missing"); return
            }
            replyRetryTimer?.invalidate()
            replyRetryTimer = nil
            do {
                let packet = try HojaSecureBLEFrame.parseWebPacketReply(value, matches: expectedTurbo)
                turboSnapshot = try HojaTurboSnapshot.decode(packet)
                if var turboEdit {
                    _ = try turboEdit.acceptRead(packet)
                    self.turboEdit = turboEdit
                }
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE turbo ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expectedTurbo)
                self.codec = codec
                state = .sendingTurboAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingTurboAck)
            } catch { fail("Authenticated turbo result was invalid or timed out") }
            return
        }
        if state == .readingFaceWrite && characteristic.uuid == result {
            if let error {
                if Self.shouldRetryPendingWebResult(error, attempts: pendingReadAttempts) {
                    pendingReadAttempts += 1
                    replyRetryTimer?.invalidate()
                    replyRetryTimer = Timer.scheduledTimer(withTimeInterval: 0.2,
                                                            repeats: false) { [weak self, weak peripheral] _ in
                        guard let self, let peripheral,
                              self.peripheral === peripheral,
                              self.state == .readingFaceWrite else { return }
                        peripheral.readValue(for: characteristic)
                    }
                    return
                }
                fail("Authenticated face write result failed: \(error.localizedDescription)")
                return
            }
            guard let value = characteristic.value, let expectedFaceWrite,
                  var faceEdit else { fail("Authenticated face write result was missing"); return }
            replyRetryTimer?.invalidate()
            replyRetryTimer = nil
            do {
                let packet = try HojaSecureBLEFrame.parseWebPacketReply(
                    value, matches: expectedFaceWrite)
                _ = try faceEdit.acceptAck(packet)
                self.faceEdit = faceEdit
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE face write ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expectedFaceWrite)
                self.codec = codec
                state = .sendingFaceWriteAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingFaceWriteAck)
            } catch { fail("Authenticated face write was rejected or unverified") }
            return
        }
        if state == .readingFace && characteristic.uuid == result {
            if let error {
                if Self.shouldRetryPendingWebResult(error, attempts: pendingReadAttempts) {
                    pendingReadAttempts += 1
                    replyRetryTimer?.invalidate()
                    replyRetryTimer = Timer.scheduledTimer(withTimeInterval: 0.2,
                                                            repeats: false) { [weak self, weak peripheral] _ in
                        guard let self, let peripheral,
                              self.peripheral === peripheral,
                              self.state == .readingFace else { return }
                        peripheral.readValue(for: characteristic)
                    }
                    return
                }
                fail("Authenticated face-sequence read failed: \(error.localizedDescription)")
                return
            }
            guard let value = characteristic.value, let expectedFace else {
                fail("Authenticated face-sequence result was missing"); return
            }
            replyRetryTimer?.invalidate()
            replyRetryTimer = nil
            do {
                let packet = try HojaSecureBLEFrame.parseWebPacketReply(value, matches: expectedFace)
                var reader = faceReader ?? HojaSecureFaceRead()
                if var faceEdit, reader.nextProfile == faceEdit.profile {
                    _ = try faceEdit.acceptRead(packet)
                    self.faceEdit = faceEdit
                }
                try reader.accept(packet)
                faceReader = reader
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE face-sequence ACK could not start"); return }
                let acknowledgement = try codec.acknowledge(expectedFace)
                self.codec = codec
                state = .sendingFaceAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingFaceAck)
            } catch { fail("Authenticated face-sequence result was invalid or timed out") }
            return
        }
        guard state == .readingNonce, characteristic.uuid == nonce else { return }
        guard error == nil, let value = characteristic.value else {
            fail("Authenticated nonce read failed: \(error?.localizedDescription ?? "unknown error")")
            return
        }
        guard let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command }) else {
            fail("Secure BLE command attribute disappeared"); return
        }
        do {
            var frame = try HojaSecureBLEFrame(authenticatedNonce: value)
            let ping = try frame.encode(.ping)
            codec = frame
            expectedPing = ping
            state = .sendingPing
            peripheral.writeValue(ping, for: write, type: .withResponse)
            armTimeout(10, expected: .sendingPing)
        } catch { fail("Invalid secure BLE nonce") }
    }

    public func peripheral(_ peripheral: CBPeripheral,
                           didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard self.peripheral === peripheral,
              (state == .sendingPing || state == .sendingAck ||
               state == .sendingStatus || state == .sendingStatusAck ||
               state == .sendingChunk || state == .sendingChunkAck ||
               state == .sendingIdentity || state == .sendingIdentityAck ||
               state == .sendingRGBHeader || state == .sendingRGBHeaderAck ||
               state == .sendingRGBRule || state == .sendingRGBRuleAck ||
               state == .sendingRGBThreshold || state == .sendingRGBThresholdAck ||
               state == .sendingRGBThresholdWrite || state == .sendingRGBThresholdWriteAck ||
               state == .sendingTurbo || state == .sendingTurboAck ||
               state == .sendingTurboWrite || state == .sendingTurboWriteAck ||
               state == .sendingFace || state == .sendingFaceAck ||
               state == .sendingFaceWrite || state == .sendingFaceWriteAck ||
               state == .sendingHost || state == .sendingHostAck ||
               state == .sendingHostWrite || state == .sendingHostWriteAck ||
               state == .sendingProfile || state == .sendingProfileAck ||
               state == .sendingActiveProfile || state == .sendingActiveProfileAck ||
               state == .sendingProfileRestore || state == .sendingProfileRestoreAck),
              characteristic.uuid == command else { return }
        if let error {
            fail("Secure BLE command rejected: \(error.localizedDescription)"); return
        }
        if state == .sendingAck {
            guard var codec else { fail("Secure BLE status could not start"); return }
            do {
                let request = try codec.encode(.status)
                self.codec = codec
                expectedStatus = request
                state = .sendingStatus
                peripheral.writeValue(request, for: characteristic, type: .withResponse)
                armTimeout(10, expected: .sendingStatus)
            } catch { fail("Secure BLE status request failed") }
            return
        }
        if state == .sendingStatusAck {
            if fullSettingsRequested {
                sendIdentity(to: peripheral, command: characteristic)
                return
            }
            blockReader = HojaSecureConfigBlockReader(block: 0)
            sendNextConfigChunk(to: peripheral, command: characteristic)
            return
        }
        if state == .sendingChunkAck {
            if verifiedBlockLength != nil {
                if fullSettingsRequested {
                    guard var settingsReader, let completedBlockData,
                          let block = HojaConfigBlock(rawValue: blockReader?.block ?? 0xff) else {
                        fail("Secure BLE settings block was incomplete"); return
                    }
                    do {
                        try settingsReader.accept(block: block, bytes: completedBlockData)
                    } catch { fail("Secure BLE settings blocks changed or were out of order"); return }
                    self.settingsReader = settingsReader
                    settingsBlocksVerified = settingsReader.completedBlocks
                    self.completedBlockData = nil
                    verifiedBlockLength = nil
                    if let next = settingsReader.nextBlock {
                        blockReader = HojaSecureConfigBlockReader(block: next.rawValue)
                        sendNextConfigChunk(to: peripheral, command: characteristic)
                    } else {
                        blockReader = nil
                        startOptionalReads(to: peripheral, command: characteristic)
                    }
                    return
                }
                sendIdentity(to: peripheral, command: characteristic)
                return
            }
            sendNextConfigChunk(to: peripheral, command: characteristic)
            return
        }
        if state == .sendingIdentityAck {
            if fullSettingsRequested {
                settingsReader = HojaSecureConfigurationRead()
                blockReader = HojaSecureConfigBlockReader(block: HojaConfigBlock.gamepad.rawValue)
                sendNextConfigChunk(to: peripheral, command: characteristic)
            } else { startOptionalReads(to: peripheral, command: characteristic) }
            return
        }
        if state == .sendingRGBHeaderAck {
            if rgbReader?.rulesComplete == true {
                sendRGBThreshold(to: peripheral, command: characteristic)
            } else { sendNextRGBRule(to: peripheral, command: characteristic) }
            return
        }
        if state == .sendingRGBRuleAck {
            if rgbReader?.rulesComplete == true {
                sendRGBThreshold(to: peripheral, command: characteristic)
            } else { sendNextRGBRule(to: peripheral, command: characteristic) }
            return
        }
        if state == .sendingRGBThresholdAck {
            guard let rgbReader, rgbReader.complete else {
                fail("Secure BLE RGB threshold sequence stopped"); return
            }
            if let firstRGBRead {
                if firstRGBRead == rgbReader {
                    if var edit = rgbThresholdEdit {
                        guard let rgbBeforeEdit else {
                            fail("RGB threshold edit lacked its original snapshot"); return
                        }
                        do {
                            try HojaSecureOptionalEdit.verifyRGBThresholdPostWrite(
                                before: rgbBeforeEdit, first: firstRGBRead,
                                second: rgbReader, edit: &edit)
                            rgbThresholdEdit = edit
                        } catch {
                            fail("RGB threshold edit changed rules or lacked two readbacks"); return
                        }
                    }
                    if turboRequested { sendTurbo(to: peripheral, command: characteristic) }
                    else if faceRequested { sendNextFace(to: peripheral, command: characteristic) }
                    else if hostsRequested { sendNextHost(to: peripheral, command: characteristic) }
                    else if profilesRequested { sendNextProfile(to: peripheral, command: characteristic) }
                    else { finishDiagnostic(peripheral) }
                }
                else { fail("RGB rules changed during authenticated read") }
            } else {
                firstRGBRead = rgbReader
                self.rgbReader = nil
                sendRGBHeader(to: peripheral, command: characteristic)
            }
            return
        }
        if state == .sendingTurboAck {
            guard let turboSnapshot else { fail("Secure BLE turbo sequence stopped"); return }
            if let turboEdit {
                firstTurboSnapshot = turboSnapshot
                if turboEdit.phase == .complete { finishDiagnostic(peripheral) }
                else { self.turboSnapshot = nil; sendTurbo(to: peripheral, command: characteristic) }
                return
            }
            if let firstTurboSnapshot {
                if firstTurboSnapshot == turboSnapshot {
                    if faceRequested { sendNextFace(to: peripheral, command: characteristic) }
                    else if hostsRequested { sendNextHost(to: peripheral, command: characteristic) }
                    else if profilesRequested { sendNextProfile(to: peripheral, command: characteristic) }
                    else { finishDiagnostic(peripheral) }
                }
                else { fail("Turbo settings changed during authenticated read") }
            } else {
                firstTurboSnapshot = turboSnapshot
                self.turboSnapshot = nil
                sendTurbo(to: peripheral, command: characteristic)
            }
            return
        }
        if state == .sendingTurboWriteAck {
            firstTurboSnapshot = nil
            turboSnapshot = nil
            sendTurbo(to: peripheral, command: characteristic)
            return
        }
        if state == .sendingRGBThresholdWriteAck {
            firstRGBRead = nil
            rgbReader = nil
            sendRGBHeader(to: peripheral, command: characteristic)
            return
        }
        if state == .sendingFaceWriteAck {
            firstFaceRead = nil
            faceReader = nil
            sendNextFace(to: peripheral, command: characteristic)
            return
        }
        if state == .sendingFaceAck {
            guard let faceReader else { fail("Secure BLE face-sequence sequence stopped"); return }
            if faceReader.complete {
                if let firstFaceRead {
                    guard firstFaceRead == faceReader else {
                        fail("Face sequences changed during authenticated read"); return
                    }
                    if let faceEdit {
                        guard let faceBeforeEdit else {
                            fail("Face edit changed another profile or lacked two readbacks"); return
                        }
                        do {
                            try HojaSecureOptionalEdit.verifyFacePostWrite(
                                before: faceBeforeEdit, first: firstFaceRead,
                                second: faceReader, edit: faceEdit)
                        } catch {
                            fail("Face edit changed another profile or lacked two readbacks"); return
                        }
                    }
                    if hostsRequested { sendNextHost(to: peripheral, command: characteristic) }
                    else if profilesRequested { sendNextProfile(to: peripheral, command: characteristic) }
                    else { finishDiagnostic(peripheral) }
                } else {
                    firstFaceRead = faceReader
                    self.faceReader = nil
                    sendNextFace(to: peripheral, command: characteristic)
                }
            } else { sendNextFace(to: peripheral, command: characteristic) }
            return
        }
        if state == .sendingHostAck {
            if let edit = hostSelectionEdit {
                if edit.phase == .complete { finishDiagnostic(peripheral) }
                else { sendHostEditRead(to: peripheral, command: characteristic) }
                return
            }
            guard let hostReader else { fail("Secure BLE host list stopped"); return }
            if let verified = hostReader.verified {
                verifiedHosts = verified
                if profilesRequested { sendNextProfile(to: peripheral, command: characteristic) }
                else { finishDiagnostic(peripheral) }
            } else { sendNextHost(to: peripheral, command: characteristic) }
            return
        }
        if state == .sendingHostWriteAck {
            sendHostEditRead(to: peripheral, command: characteristic)
            return
        }
        if state == .sendingProfileAck {
            if profileBackupData != nil { sendNextActiveProfile(to: peripheral, command: characteristic) }
            else { sendNextProfile(to: peripheral, command: characteristic) }
            return
        }
        if state == .sendingActiveProfileAck {
            if verifiedActiveProfile != nil { finishDiagnostic(peripheral) }
            else { sendNextActiveProfile(to: peripheral, command: characteristic) }
            return
        }
        if state == .sendingProfileRestoreAck {
            guard let profileRestore else { fail("Secure saved-profile restore stopped"); return }
            if profileRestore.phase == .complete { finishDiagnostic(peripheral) }
            else { sendNextProfileRestore(to: peripheral, command: characteristic) }
            return
        }
        guard let readback = characteristic.service?.characteristics?.first(where: { $0.uuid == result }) else {
            fail("Secure BLE result attribute disappeared"); return
        }
        state = state == .sendingStatus ? .readingStatus :
                state == .sendingChunk ? .readingChunk :
                state == .sendingIdentity ? .readingIdentity :
                state == .sendingRGBHeader ? .readingRGBHeader :
                state == .sendingRGBRule ? .readingRGBRule :
                state == .sendingRGBThreshold ? .readingRGBThreshold :
                state == .sendingRGBThresholdWrite ? .readingRGBThresholdWrite :
                state == .sendingTurbo ? .readingTurbo :
                state == .sendingTurboWrite ? .readingTurboWrite :
                state == .sendingFaceWrite ? .readingFaceWrite :
                state == .sendingFace ? .readingFace :
                state == .sendingHost ? .readingHost :
                state == .sendingHostWrite ? .readingHostWrite :
                state == .sendingProfile ? .readingProfile :
                state == .sendingActiveProfile ? .readingActiveProfile :
                state == .sendingProfileRestore ? .readingProfileRestore : .readingResult
        peripheral.readValue(for: readback)
        armTimeout(state == .readingRGBHeader || state == .readingRGBRule ||
                   state == .readingRGBThreshold || state == .readingTurbo ||
                   state == .readingRGBThresholdWrite ||
                   state == .readingFace || state == .readingTurboWrite ||
                   state == .readingFaceWrite || state == .readingHost ||
                   state == .readingHostWrite || state == .readingProfile ||
                   state == .readingActiveProfile || state == .readingProfileRestore ? 8 : 10,
                   expected: state)
    }

    private func sendRGBHeader(to peripheral: CBPeripheral, command: CBCharacteristic) {
        guard var codec else { fail("Secure BLE RGB read could not start"); return }
        do {
            let request = try codec.encode(.webPacket(HojaRGBRules.headerRequest()))
            self.codec = codec
            expectedRGBHeader = request
            pendingReadAttempts = 0
            state = .sendingRGBHeader
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingRGBHeader)
        } catch { fail("Secure BLE RGB header request failed") }
    }

    private func sendNextRGBRule(to peripheral: CBPeripheral, command: CBCharacteristic) {
        guard var codec, let index = rgbReader?.nextIndex else {
            fail("Secure BLE RGB rule sequence stopped"); return
        }
        do {
            let request = try codec.encode(.webPacket(HojaRGBRules.ruleRequest(index)))
            self.codec = codec
            expectedRGBRule = request
            pendingReadAttempts = 0
            state = .sendingRGBRule
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingRGBRule)
        } catch { fail("Secure BLE RGB rule request failed") }
    }

    private func sendRGBThreshold(to peripheral: CBPeripheral, command: CBCharacteristic) {
        guard var codec, rgbReader?.rulesComplete == true else {
            fail("Secure BLE RGB threshold read could not start"); return
        }
        do {
            let request = try codec.encode(.webPacket(HojaRGBRules.thresholdRequest()))
            self.codec = codec
            expectedRGBThreshold = request
            pendingReadAttempts = 0
            state = .sendingRGBThreshold
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingRGBThreshold)
        } catch { fail("Secure BLE RGB threshold request failed") }
    }

    private func sendTurbo(to peripheral: CBPeripheral, command: CBCharacteristic) {
        guard var codec else { fail("Secure BLE turbo read could not start"); return }
        do {
            let request = try codec.encode(.webPacket(HojaTurbo.read()))
            self.codec = codec
            expectedTurbo = request
            pendingReadAttempts = 0
            state = .sendingTurbo
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingTurbo)
        } catch { fail("Secure BLE turbo request failed") }
    }

    private func sendTurboWrite(_ edit: HojaTurboEdit, to peripheral: CBPeripheral) {
        guard var codec,
              let command = peripheral.services?.first(where: { $0.uuid == service })?
                  .characteristics?.first(where: { $0.uuid == self.command }) else {
            fail("Secure BLE turbo write attribute disappeared"); return
        }
        do {
            let request = try codec.encode(.webPacket(edit.writeRequest()))
            guard Self.canWrite(request,
                    maximum: peripheral.maximumWriteValueLength(for: .withResponse)) else {
                fail("Secure turbo edit needs a larger negotiated Bluetooth write length"); return
            }
            self.codec = codec
            expectedTurboWrite = request
            pendingReadAttempts = 0
            state = .sendingTurboWrite
            turboWriteAttempted = true
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingTurboWrite)
        } catch { fail("Secure BLE turbo write could not start") }
    }

    private func sendRGBThresholdWrite(_ edit: HojaRGBThresholdEdit,
                                       to peripheral: CBPeripheral) {
        guard var codec,
              let command = peripheral.services?.first(where: { $0.uuid == service })?
                  .characteristics?.first(where: { $0.uuid == self.command }) else {
            fail("Secure BLE RGB threshold attribute disappeared"); return
        }
        do {
            let request = try codec.encode(.webPacket(edit.writeRequest()))
            guard Self.canWrite(request,
                    maximum: peripheral.maximumWriteValueLength(for: .withResponse)) else {
                fail("Secure RGB threshold edit needs a larger Bluetooth write length"); return
            }
            self.codec = codec
            expectedRGBThresholdWrite = request
            pendingReadAttempts = 0
            rgbBackupData = nil
            state = .sendingRGBThresholdWrite
            rgbWriteAttempted = true
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingRGBThresholdWrite)
        } catch { fail("Secure BLE RGB threshold write could not start") }
    }

    private func sendFaceWrite(_ edit: HojaFaceSequenceEdit, to peripheral: CBPeripheral) {
        guard var codec,
              let command = peripheral.services?.first(where: { $0.uuid == service })?
                  .characteristics?.first(where: { $0.uuid == self.command }) else {
            fail("Secure BLE face write attribute disappeared"); return
        }
        do {
            let request = try codec.encode(.webPacket(edit.writeRequest()))
            guard Self.canWrite(request,
                    maximum: peripheral.maximumWriteValueLength(for: .withResponse)) else {
                fail("Secure face edit needs a larger negotiated Bluetooth write length"); return
            }
            self.codec = codec
            expectedFaceWrite = request
            pendingReadAttempts = 0
            faceBackupData = nil
            state = .sendingFaceWrite
            faceWriteAttempted = true
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingFaceWrite)
        } catch { fail("Secure BLE face write could not start") }
    }

    private func sendNextFace(to peripheral: CBPeripheral, command: CBCharacteristic) {
        guard var codec, let profile = (faceReader ?? HojaSecureFaceRead()).nextProfile else {
            fail("Secure BLE face-sequence sequence stopped"); return
        }
        do {
            let request = try codec.encode(.webPacket(HojaFaceSequence.read(profile: profile)))
            self.codec = codec
            expectedFace = request
            pendingReadAttempts = 0
            state = .sendingFace
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingFace)
        } catch { fail("Secure BLE face-sequence request failed") }
    }

    private func sendIdentity(to peripheral: CBPeripheral, command: CBCharacteristic) {
        guard var codec else { fail("Secure BLE identity read could not start"); return }
        do {
            let request = try codec.encode(.identity)
            self.codec = codec
            expectedIdentity = request
            state = .sendingIdentity
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingIdentity)
        } catch { fail("Secure BLE identity request failed") }
    }

    private func startOptionalReads(to peripheral: CBPeripheral, command: CBCharacteristic) {
        if rgbRulesRequested { sendRGBHeader(to: peripheral, command: command) }
        else if turboRequested { sendTurbo(to: peripheral, command: command) }
        else if faceRequested { sendNextFace(to: peripheral, command: command) }
        else if hostsRequested { sendNextHost(to: peripheral, command: command) }
        else if profilesRequested { sendNextProfile(to: peripheral, command: command) }
        else { finishDiagnostic(peripheral) }
    }

    private func sendNextProfile(to peripheral: CBPeripheral, command: CBCharacteristic) {
        guard let firmwarePair, let settingsReader, settingsReader.complete else {
            fail("Secure saved-profile read needs verified manufacturer settings"); return
        }
        do {
            if profileTransaction == nil {
                let settings = try HojaBoundConfigurationBackup.decode(
                    settingsReader.archive(firmware: firmwarePair))
                profileTransaction = try HojaProfileSnapshotTransaction(boundSettings: settings)
            }
            guard let packet = profileTransaction?.request, var codec else {
                fail("Secure saved-profile sequence stopped"); return
            }
            let request = try codec.encode(.webPacket(packet))
            self.codec = codec
            expectedProfile = request
            pendingReadAttempts = 0
            state = .sendingProfile
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingProfile)
        } catch { fail("Secure saved-profile request could not start") }
    }

    private func sendNextActiveProfile(to peripheral: CBPeripheral, command: CBCharacteristic) {
        guard profileBackupData != nil else {
            fail("Secure active-profile read needs verified saved profiles"); return
        }
        do {
            if activeProfileRead == nil { activeProfileRead = HojaSecureActiveProfileRead() }
            guard let packet = activeProfileRead?.request, var codec else {
                fail("Secure active-profile sequence stopped"); return
            }
            let request = try codec.encode(.webPacket(packet))
            self.codec = codec
            expectedActiveProfile = request
            pendingReadAttempts = 0
            state = .sendingActiveProfile
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingActiveProfile)
        } catch { fail("Secure active-profile request could not start") }
    }

    private func sendNextProfileRestore(to peripheral: CBPeripheral, command: CBCharacteristic) {
        guard let packet = profileRestore?.request, var codec else {
            fail("Secure saved-profile restore sequence stopped"); return
        }
        do {
            let request = try codec.encode(.webPacket(packet))
            guard Self.canWrite(request,
                    maximum: peripheral.maximumWriteValueLength(for: .withResponse)) else {
                fail("Secure saved-profile restore needs a larger negotiated Bluetooth write length")
                return
            }
            self.codec = codec
            expectedProfileRestore = request
            pendingReadAttempts = 0
            state = .sendingProfileRestore
            if packet[0] == 0xB7 { profileRestoreWriteAttempted = true }
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingProfileRestore)
        } catch { fail("Secure saved-profile restore request could not start") }
    }

    private func sendNextHost(to peripheral: CBPeripheral, command: CBCharacteristic) {
        let reader = hostReader ?? HojaSecureHostRead()
        guard var codec, let index = reader.nextIndex else {
            fail("Secure BLE host list stopped"); return
        }
        do {
            let request = try codec.encode(.webPacket(HojaConsoleHosts.request(index: index)))
            hostReader = reader
            self.codec = codec
            expectedHost = request
            pendingReadAttempts = 0
            state = .sendingHost
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingHost)
        } catch { fail("Secure BLE host request failed") }
    }

    private func sendHostSelectionWrite(_ edit: HojaHostSelectionEdit,
                                        to peripheral: CBPeripheral) {
        guard var codec,
              let command = peripheral.services?.first(where: { $0.uuid == service })?
                  .characteristics?.first(where: { $0.uuid == self.command }) else {
            fail("Secure BLE host selection attribute disappeared"); return
        }
        do {
            let request = try codec.encode(.webPacket(edit.writeRequest()))
            guard Self.canWrite(request,
                    maximum: peripheral.maximumWriteValueLength(for: .withResponse)) else {
                fail("Secure host selection needs a larger negotiated Bluetooth write length"); return
            }
            self.codec = codec
            expectedHostWrite = request
            pendingReadAttempts = 0
            state = .sendingHostWrite
            hostWriteAttempted = true
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingHostWrite)
        } catch { fail("Secure BLE host selection could not start") }
    }

    private func sendHostEditRead(to peripheral: CBPeripheral, command: CBCharacteristic) {
        guard var codec, let packet = hostSelectionNextRead else {
            fail("Secure BLE host selection readback stopped"); return
        }
        do {
            let request = try codec.encode(.webPacket(packet))
            self.codec = codec
            expectedHost = request
            hostSelectionNextRead = nil
            pendingReadAttempts = 0
            state = .sendingHost
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingHost)
        } catch { fail("Secure BLE host selection readback could not start") }
    }

    private func finishDiagnostic(_ peripheral: CBPeripheral) {
        if fullSettingsRequested {
            guard let firmwarePair, let settingsReader, settingsReader.complete else {
                fail("Secure settings backup requires two complete reads"); return
            }
            do { settingsBackupData = try settingsReader.archive(firmware: firmwarePair) }
            catch { fail("Secure settings backup could not be bound to this controller"); return }
        }
        if rgbRulesRequested {
            guard let firmwarePair, let rgbReader, rgbReader.complete,
                  firstRGBRead == rgbReader, let threshold = rgbReader.threshold else {
                fail("Secure RGB backup requires two matching complete reads"); return
            }
            do {
                rgbBackupData = try HojaRGBBackup.encode(
                    rp2040: firmwarePair.rp2040, esp32: firmwarePair.esp32,
                    rules: rgbReader.rules.map(\.rule), threshold: threshold)
            } catch { fail("Secure RGB backup could not be encoded"); return }
        }
        if turboRequested {
            guard let firmwarePair, let turboSnapshot,
                  firstTurboSnapshot == turboSnapshot else {
                fail("Secure turbo backup requires two matching reads"); return
            }
            do {
                turboBackupData = try HojaTurboBackup.encode(
                    rp2040: firmwarePair.rp2040, esp32: firmwarePair.esp32,
                    settings: turboSnapshot.settings)
            } catch { fail("Secure turbo backup could not be encoded"); return }
        }
        if faceRequested {
            guard let firmwarePair, let faceReader, faceReader.complete,
                  firstFaceRead == faceReader else {
                fail("Secure face-sequence backup requires two matching complete reads"); return
            }
            do {
                faceBackupData = try HojaFaceSequenceBackup.encode(
                    rp2040: firmwarePair.rp2040, esp32: firmwarePair.esp32,
                    replies: faceReader.replies)
            } catch { fail("Secure face-sequence backup could not be encoded"); return }
        }
        if hostsRequested && verifiedHosts == nil {
            fail("Secure host list needs two matching complete reads"); return
        }
        if profilesRequested && profileBackupData == nil {
            fail("Secure saved-profile backup needs two matching complete reads"); return
        }
        if profilesRequested && verifiedActiveProfile == nil {
            fail("Secure active-profile index needs two matching INFO reads"); return
        }
        if let rgbThresholdRequest, rgbThresholdEdit == nil {
            guard let firmwarePair, let settingsBackupData,
                  let rgbReader, rgbReader.complete else {
                fail("Secure RGB threshold edit needs verified live settings"); return
            }
            do {
                let edit = try HojaSecureOptionalEdit.rgbThreshold(
                    rgbThresholdRequest.percent,
                    exportedSettings: rgbThresholdRequest.settingsBackup,
                    liveSettings: settingsBackupData,
                    exportedRGB: rgbThresholdRequest.rgbBackup,
                    liveRGB: rgbReader, firmware: firmwarePair)
                rgbBeforeEdit = rgbReader
                rgbThresholdEdit = edit
                sendRGBThresholdWrite(edit, to: peripheral)
            } catch { fail("Secure RGB threshold backup or controller identity changed") }
            return
        }
        if let turboEditRequest, turboEdit == nil {
            guard let firmwarePair, let settingsBackupData, let turboSnapshot else {
                fail("Secure turbo edit needs verified live settings"); return
            }
            do {
                let edit = try HojaSecureOptionalEdit.turbo(
                    profile: turboEditRequest.profile, setting: turboEditRequest.setting,
                    exportedSettings: turboEditRequest.settingsBackup,
                    liveSettings: settingsBackupData,
                    exportedTurbo: turboEditRequest.turboBackup,
                    liveTurbo: turboSnapshot, firmware: firmwarePair)
                turboEdit = edit
                sendTurboWrite(edit, to: peripheral)
            } catch { fail("Secure turbo edit backup or controller identity changed") }
            return
        }
        if let faceEditRequest, faceEdit == nil {
            guard let firmwarePair, let settingsBackupData, let faceReader else {
                fail("Secure face edit needs verified live settings"); return
            }
            do {
                let edit = try HojaSecureOptionalEdit.faceSequence(
                    profile: faceEditRequest.profile, value: faceEditRequest.value,
                    exportedSettings: faceEditRequest.settingsBackup,
                    liveSettings: settingsBackupData,
                    exportedSequences: faceEditRequest.faceBackup,
                    liveSequences: faceReader, firmware: firmwarePair)
                faceBeforeEdit = faceReader
                faceEdit = edit
                sendFaceWrite(edit, to: peripheral)
            } catch { fail("Secure face edit backup or controller identity changed") }
            return
        }
        if let hostSelectionRequest, hostSelectionEdit == nil {
            guard let firmwarePair, let verifiedHosts else {
                fail("Secure host selection needs a fresh host list"); return
            }
            do {
                let edit = try HojaSecureHostSelection.prepare(
                    selected: hostSelectionRequest.selected,
                    reviewedFirmware: hostSelectionRequest.firmware,
                    liveFirmware: firmwarePair,
                    reviewedHosts: hostSelectionRequest.hosts,
                    liveHosts: verifiedHosts)
                hostSelectionEdit = edit
                sendHostSelectionWrite(edit, to: peripheral)
            } catch { fail("Secure host selection changed before the write") }
            return
        }
        if let profileRestoreRequest, profileRestore == nil {
            guard let firmwarePair, let current = profileBackupData,
                  let active = verifiedActiveProfile,
                  peripheral.maximumWriteValueLength(for: .withResponse) >= 56 else {
                fail("Secure saved-profile restore needs live backups and 56-byte Bluetooth writes")
                return
            }
            do {
                profileRestore = try HojaProfileRestoreTransaction(
                    targetArchive: profileRestoreRequest.targetArchive,
                    currentArchive: current,
                    exportedCurrentArchive: profileRestoreRequest.exportedCurrentArchive,
                    firmware: firmwarePair, activeProfile: active,
                    profile: profileRestoreRequest.profile,
                    token: UInt32.random(in: 1...UInt32.max))
                guard let command = peripheral.services?.first(where: { $0.uuid == service })?
                    .characteristics?.first(where: { $0.uuid == self.command }) else {
                    fail("Secure saved-profile restore attribute disappeared"); return
                }
                sendNextProfileRestore(to: peripheral, command: command)
            } catch { fail("Secure saved-profile restore backup or active profile changed") }
            return
        }
        if turboEditRequest != nil && turboEdit?.phase != .complete {
            fail("Secure turbo edit did not pass two readbacks"); return
        }
        if rgbThresholdRequest != nil && rgbThresholdEdit?.phase != .complete {
            fail("Secure RGB threshold edit did not pass two readbacks"); return
        }
        if faceEditRequest != nil && faceEdit?.phase != .complete {
            fail("Secure face edit did not pass two readbacks"); return
        }
        if hostSelectionRequest != nil && hostSelectionEdit?.phase != .complete {
            fail("Secure host selection did not pass two readbacks"); return
        }
        if profileRestoreRequest != nil && profileRestore?.phase != .complete {
            fail("Secure saved-profile restore did not pass two durable readbacks"); return
        }
        timer?.invalidate()
        timer = nil
        replyRetryTimer?.invalidate()
        replyRetryTimer = nil
        state = .passed
        let editName = rgbThresholdRequest != nil ? "RGB threshold" :
                       turboEditRequest != nil ? "turbo" :
                       faceEditRequest != nil ? "face sequence" :
                       hostSelectionRequest != nil ? "host selection" :
                       profileRestoreRequest != nil ? "saved profile" : nil
        message = (editName.map { "Authenticated \($0) edit saved and verified twice" } ??
                   "Authenticated PING and power status passed") +
                  (fullSettingsRequested ? ", all nine settings blocks verified twice" :
                   ", \(verifiedBlockLength ?? 0) configuration bytes passed") +
                  (firmwarePair.map { ", RP2040 \($0.rp2040), ESP32 0x\(String($0.esp32, radix: 16))" } ?? "") +
                  (rgbReader?.complete == true ?
                    ", RGB rules verified twice: \(rgbReader?.rules.count ?? 0), low threshold: \(rgbReader?.threshold ?? 0)%" : "") +
                  (turboSnapshot != nil ? ", turbo profiles verified twice" : "") +
                  (faceReader?.complete == true ? ", face-sequence profiles verified twice" : "") +
                  (verifiedHosts.map { ", \($0.count) console hosts verified twice" } ?? "") +
                  (profileBackupData != nil ? ", four saved profiles verified twice" : "") +
                  (verifiedActiveProfile.map { ", active profile \($0 + 1) verified twice" } ?? "") +
                  (hostSelectionRequest != nil ? ". Re-read hosts before another edit." :
                   editName.map { ". Re-export the updated private \($0) backup before another edit." } ??
                   ". No settings changed.")
        beginClosing(peripheral, returningTo: .passed)
        if profileRestoreRequest != nil {
            // The prewrite archive is no longer a current controller backup.
            profileBackupData = nil
            verifiedActiveProfile = nil
        }
        self.peripheral = nil
        expectedPing = nil
        expectedStatus = nil
        expectedChunk = nil
        expectedIdentity = nil
        expectedRGBHeader = nil
        expectedRGBRule = nil
        expectedRGBThreshold = nil
        expectedTurbo = nil
        expectedFace = nil
        rgbReader = nil
        firstRGBRead = nil
        rgbBeforeEdit = nil
        rgbThresholdRequest = nil
        rgbThresholdEdit = nil
        expectedRGBThresholdWrite = nil
        rgbWriteAttempted = false
        turboSnapshot = nil
        firstTurboSnapshot = nil
        faceReader = nil
        firstFaceRead = nil
        faceBeforeEdit = nil
        faceEditRequest = nil
        faceEdit = nil
        expectedFaceWrite = nil
        faceWriteAttempted = false
        hostReader = nil
        expectedHost = nil
        if hostSelectionRequest != nil { verifiedHosts = nil }
        hostSelectionRequest = nil
        hostSelectionEdit = nil
        hostSelectionNextRead = nil
        expectedHostWrite = nil
        hostWriteAttempted = false
        expectedProfile = nil
        profileTransaction = nil
        expectedActiveProfile = nil
        activeProfileRead = nil
        profileRestoreRequest = nil
        profileRestore = nil
        expectedProfileRestore = nil
        profileRestoreWriteAttempted = false
        blockReader = nil
        settingsReader = nil
        completedBlockData = nil
        turboEditRequest = nil
        turboEdit = nil
        expectedTurboWrite = nil
        turboWriteAttempted = false
        verifiedBlockLength = nil
        codec = nil
    }

    private func sendNextConfigChunk(to peripheral: CBPeripheral, command: CBCharacteristic) {
        guard var codec, let blockReader, let part = blockReader.nextChunkIndex else {
            fail("Secure BLE configuration sequence stopped"); return
        }
        do {
            let request = try codec.encode(.configChunk(block: blockReader.block, part: part))
            self.codec = codec
            expectedChunk = request
            state = .sendingChunk
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingChunk)
        } catch { fail("Secure BLE configuration request failed") }
    }
}
