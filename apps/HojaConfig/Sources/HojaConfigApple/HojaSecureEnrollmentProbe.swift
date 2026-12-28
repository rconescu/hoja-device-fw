import CoreBluetooth
import Foundation
import HojaConfigCore

// A separate, read-only enrollment diagnostic for the opt-in service. Its
// optional requests read manufacturer, RGB, turbo and sequence records; it never writes settings.
public final class HojaSecureEnrollmentProbe: NSObject, ObservableObject {
    static func shouldRetryPendingWebResult(_ error: Error, attempts: Int) -> Bool {
        let att = error as NSError
        return attempts < 30 && att.domain == CBATTErrorDomain &&
               att.code == CBATTError.Code.insufficientResources.rawValue
    }

    public enum State: String {
        case unavailable, idle, scanning, connecting, readingNonce, sendingPing, readingResult, sendingAck
        case sendingStatus, readingStatus, sendingStatusAck, passed, failed
        case sendingChunk, readingChunk, sendingChunkAck
        case sendingIdentity, readingIdentity, sendingIdentityAck
        case sendingRGBHeader, readingRGBHeader, sendingRGBHeaderAck
        case sendingRGBRule, readingRGBRule, sendingRGBRuleAck
        case sendingRGBThreshold, readingRGBThreshold, sendingRGBThresholdAck
        case sendingTurbo, readingTurbo, sendingTurboAck
        case sendingTurboWrite, readingTurboWrite, sendingTurboWriteAck
        case sendingFace, readingFace, sendingFaceAck
    }

    @Published public private(set) var state: State = .unavailable
    @Published public private(set) var message: String?
    @Published public private(set) var discovered: [UUID: String] = [:]
    @Published public private(set) var status: HojaSecureBLEStatus?
    @Published public private(set) var firmwarePair: HojaFirmwarePair?
    @Published public private(set) var rgbBackupData: Data?
    @Published public private(set) var turboBackupData: Data?
    @Published public private(set) var faceBackupData: Data?
    @Published public private(set) var settingsBackupData: Data?
    @Published public private(set) var settingsBlocksVerified = 0

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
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
    private var pendingReadAttempts = 0
    private let service = CBUUID(nsuuid: HojaSecureBLE.service)
    private let nonce = CBUUID(nsuuid: HojaSecureBLE.nonce)
    private let command = CBUUID(nsuuid: HojaSecureBLE.command)
    private let result = CBUUID(nsuuid: HojaSecureBLE.result)

    public override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    public func scan(includeAllSettings: Bool = false, includeRGBRules: Bool = false,
                     includeTurbo: Bool = false,
                     includeFaceSequences: Bool = false) {
        guard central.state == .poweredOn, peripheral == nil else { return }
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
        settingsBlocksVerified = 0
        fullSettingsRequested = includeAllSettings
        settingsReader = nil
        completedBlockData = nil
        rgbRulesRequested = includeRGBRules
        turboRequested = includeTurbo
        faceRequested = includeFaceSequences
        rgbReader = nil
        firstRGBRead = nil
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

    public func connect(_ id: UUID) {
        guard state == .scanning, let found = candidates[id] else { return }
        stopScan()
        peripheral = found
        found.delegate = self
        state = .connecting
        central.connect(found)
        armTimeout(20, expected: .connecting)
    }

    public func disconnect() {
        let uncertainEdit = turboWriteAttempted
        stopScan()
        timer?.invalidate()
        timer = nil
        replyRetryTimer?.invalidate()
        replyRetryTimer = nil
        if let peripheral { central.cancelPeripheralConnection(peripheral) }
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
        expectedTurbo = nil
        turboSnapshot = nil
        firstTurboSnapshot = nil
        expectedFace = nil
        faceReader = nil
        firstFaceRead = nil
        blockReader = nil
        verifiedBlockLength = nil
        codec = nil
        status = nil
        firmwarePair = nil
        rgbBackupData = nil
        turboBackupData = nil
        faceBackupData = nil
        settingsBackupData = nil
        settingsBlocksVerified = 0
        settingsReader = nil
        completedBlockData = nil
        turboEditRequest = nil
        turboEdit = nil
        expectedTurboWrite = nil
        turboWriteAttempted = false
        if uncertainEdit {
            message = "Turbo edit outcome unknown after disconnect. Read settings again before retrying."
        }
        state = central.state == .poweredOn ? .idle : .unavailable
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
        let uncertainEdit = turboWriteAttempted
        central.stopScan()
        timer?.invalidate()
        timer = nil
        replyRetryTimer?.invalidate()
        replyRetryTimer = nil
        if let peripheral { central.cancelPeripheralConnection(peripheral) }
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
        expectedTurbo = nil
        turboSnapshot = nil
        firstTurboSnapshot = nil
        expectedFace = nil
        faceReader = nil
        firstFaceRead = nil
        blockReader = nil
        verifiedBlockLength = nil
        codec = nil
        status = nil
        firmwarePair = nil
        rgbBackupData = nil
        turboBackupData = nil
        faceBackupData = nil
        settingsBackupData = nil
        settingsBlocksVerified = 0
        settingsReader = nil
        completedBlockData = nil
        turboEditRequest = nil
        turboEdit = nil
        expectedTurboWrite = nil
        turboWriteAttempted = false
        message = reason + (uncertainEdit ?
            ". Turbo edit outcome unknown; read settings again before retrying." : "")
        state = .failed
    }
}

extension HojaSecureEnrollmentProbe: CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state != .poweredOn { disconnect() }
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
        guard self.peripheral === peripheral, state == .connecting else { return }
        fail("Secure BLE connection failed: \(error?.localizedDescription ?? "unknown error")")
    }

    public func centralManager(_ central: CBCentralManager,
                               didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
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
                let acknowledgement = try codec.encode(.acknowledge(1))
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
                let acknowledgement = try codec.encode(.acknowledge(3))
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
                let sequence = UInt32(expectedChunk[10]) | UInt32(expectedChunk[11]) << 8 |
                               UInt32(expectedChunk[12]) << 16 | UInt32(expectedChunk[13]) << 24
                let acknowledgement = try codec.encode(.acknowledge(sequence))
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
                let sequence = UInt32(expectedIdentity[10]) | UInt32(expectedIdentity[11]) << 8 |
                               UInt32(expectedIdentity[12]) << 16 | UInt32(expectedIdentity[13]) << 24
                let acknowledgement = try codec.encode(.acknowledge(sequence))
                self.codec = codec
                state = .sendingIdentityAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingIdentityAck)
            } catch { fail("Authenticated firmware identity was invalid") }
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
                let sequence = UInt32(expected[10]) |
                               UInt32(expected[11]) << 8 |
                               UInt32(expected[12]) << 16 |
                               UInt32(expected[13]) << 24
                let acknowledgement = try codec.encode(.acknowledge(sequence))
                self.codec = codec
                state = state == .readingRGBHeader ? .sendingRGBHeaderAck :
                        state == .readingRGBRule ? .sendingRGBRuleAck : .sendingRGBThresholdAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: state)
            } catch { fail("Authenticated RGB result was invalid or timed out") }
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
                let sequence = UInt32(expectedTurboWrite[10]) |
                               UInt32(expectedTurboWrite[11]) << 8 |
                               UInt32(expectedTurboWrite[12]) << 16 |
                               UInt32(expectedTurboWrite[13]) << 24
                let acknowledgement = try codec.encode(.acknowledge(sequence))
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
                let sequence = UInt32(expectedTurbo[10]) | UInt32(expectedTurbo[11]) << 8 |
                               UInt32(expectedTurbo[12]) << 16 | UInt32(expectedTurbo[13]) << 24
                let acknowledgement = try codec.encode(.acknowledge(sequence))
                self.codec = codec
                state = .sendingTurboAck
                peripheral.writeValue(acknowledgement, for: write, type: .withResponse)
                armTimeout(10, expected: .sendingTurboAck)
            } catch { fail("Authenticated turbo result was invalid or timed out") }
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
                try reader.accept(packet)
                faceReader = reader
                guard var codec,
                      let write = characteristic.service?.characteristics?.first(where: { $0.uuid == command })
                else { fail("Secure BLE face-sequence ACK could not start"); return }
                let sequence = UInt32(expectedFace[10]) | UInt32(expectedFace[11]) << 8 |
                               UInt32(expectedFace[12]) << 16 | UInt32(expectedFace[13]) << 24
                let acknowledgement = try codec.encode(.acknowledge(sequence))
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
               state == .sendingTurbo || state == .sendingTurboAck ||
               state == .sendingTurboWrite || state == .sendingTurboWriteAck ||
               state == .sendingFace || state == .sendingFaceAck),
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
                    if turboRequested { sendTurbo(to: peripheral, command: characteristic) }
                    else if faceRequested { sendNextFace(to: peripheral, command: characteristic) }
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
        if state == .sendingFaceAck {
            guard let faceReader else { fail("Secure BLE face-sequence sequence stopped"); return }
            if faceReader.complete {
                if let firstFaceRead {
                    if firstFaceRead == faceReader { finishDiagnostic(peripheral) }
                    else { fail("Face sequences changed during authenticated read") }
                } else {
                    firstFaceRead = faceReader
                    self.faceReader = nil
                    sendNextFace(to: peripheral, command: characteristic)
                }
            } else { sendNextFace(to: peripheral, command: characteristic) }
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
                state == .sendingTurbo ? .readingTurbo :
                state == .sendingTurboWrite ? .readingTurboWrite :
                state == .sendingFace ? .readingFace : .readingResult
        peripheral.readValue(for: readback)
        armTimeout(state == .readingRGBHeader || state == .readingRGBRule ||
                   state == .readingRGBThreshold || state == .readingTurbo ||
                   state == .readingFace || state == .readingTurboWrite ? 8 : 10,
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
            self.codec = codec
            expectedTurboWrite = request
            pendingReadAttempts = 0
            state = .sendingTurboWrite
            turboWriteAttempted = true
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingTurboWrite)
        } catch { fail("Secure BLE turbo write could not start") }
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
        else { finishDiagnostic(peripheral) }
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
        if turboEditRequest != nil && turboEdit?.phase != .complete {
            fail("Secure turbo edit did not pass two readbacks"); return
        }
        timer?.invalidate()
        timer = nil
        replyRetryTimer?.invalidate()
        replyRetryTimer = nil
        state = .passed
        message = (turboEditRequest == nil ? "Authenticated PING and power status passed" :
                   "Authenticated turbo edit saved and verified twice") +
                  (fullSettingsRequested ? ", all nine settings blocks verified twice" :
                   ", \(verifiedBlockLength ?? 0) configuration bytes passed") +
                  (firmwarePair.map { ", RP2040 \($0.rp2040), ESP32 0x\(String($0.esp32, radix: 16))" } ?? "") +
                  (rgbReader?.complete == true ?
                    ", RGB rules verified twice: \(rgbReader?.rules.count ?? 0), low threshold: \(rgbReader?.threshold ?? 0)%" : "") +
                  (turboSnapshot != nil ? ", turbo profiles verified twice" : "") +
                  (faceReader?.complete == true ? ", face-sequence profiles verified twice" : "") +
                  (turboEditRequest == nil ? ". No settings changed." : ". Re-export the updated private turbo backup before another edit.")
        central.cancelPeripheralConnection(peripheral)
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
        turboSnapshot = nil
        firstTurboSnapshot = nil
        faceReader = nil
        firstFaceRead = nil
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
