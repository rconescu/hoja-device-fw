import Combine
import CoreBluetooth
import Foundation
import HojaConfigCore

public enum HojaConnectionState: String {
    case unavailable, idle, scanning, connecting, authenticating, pairing, ready
}

public struct HojaDiscoveredController: Identifiable {
    public let id: UUID
    public let name: String
    public let rssi: Int
}

// A bundle with NSBluetoothAlwaysUsageDescription is required. The controller
// must open its short-lived configuration beacon with Plus + Minus first.
public final class HojaBluetoothClient: NSObject, ObservableObject {
    @Published public private(set) var state: HojaConnectionState = .unavailable
    @Published public private(set) var pairingCode: String?
    @Published public private(set) var pairingProgress: String?
    @Published public private(set) var lastError: String?
    @Published public private(set) var lastRead: String?
    @Published public private(set) var hosts: [HojaConsoleHostInfo] = []
    @Published public private(set) var hostReadStatus: String?
    @Published public private(set) var profiles: [HojaProfileInfo] = []
    @Published public private(set) var profileReadStatus: String?
    @Published public private(set) var turboSettings: [HojaTurboSetting] = []
    @Published public private(set) var turboReadStatus: String?
    @Published public private(set) var rgbRules: [HojaRGBRuleReply] = []
    @Published public private(set) var rgbReadStatus: String?
    @Published public private(set) var linkInfo: HojaLinkInfo?
    @Published public private(set) var updateInfo: HojaUpdateInfo?
    @Published public private(set) var diagnosticStatus: String?
    @Published public private(set) var backupStatus: String?
    @Published public private(set) var backupData: Data?
    @Published public private(set) var discovered: [HojaDiscoveredController] = []

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var writes: CBCharacteristic?
    private var notifies: CBCharacteristic?
    private var session = HojaSession()
    private var reader: HojaBlockReader?
    private var readerTimer: Timer?
    private var backupIndex: Int?
    private var backupBlocks: [HojaConfigBlock: Data] = [:]
    private var requestedHostIndex: UInt8?
    private var hostReadTimer: Timer?
    private var requestedProfileIndex: UInt8?
    private var profileReadTimer: Timer?
    private var turboReadTimer: Timer?
    private var rgbReadTimer: Timer?
    private var rgbRequestedIndex: UInt8?
    private var rgbExpectedCount: UInt8 = 0
    private var diagnosticTimer: Timer?
    private let tokens = HojaTokenStore()
    private var keepalive: Timer?
    private var scanTimer: Timer?
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]

    public override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    public func scan() {
        guard central.state == .poweredOn, peripheral == nil else { return }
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
              let found = discoveredPeripherals[id] else { return }
        stopScan()
        peripheral = found
        found.delegate = self
        state = .connecting
        central.connect(found)
    }

    public func disconnect() {
        stopScan()
        if let peripheral { central.cancelPeripheralConnection(peripheral) }
        reset()
    }

    // Read-only WebUSB command. Writes and firmware-update frames are deliberately
    // absent until app-level backup, confirmation and readback are implemented.
    public func read(_ block: HojaConfigBlock) throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard reader == nil, backupIndex == nil,
              requestedHostIndex == nil, requestedProfileIndex == nil,
              diagnosticTimer == nil, turboReadTimer == nil, rgbReadTimer == nil else {
            throw HojaProtocolError.invalidState
        }
        try requestBlock(block)
    }

    // Reads every manufacturer block over the existing authenticated session.
    // The resulting private bytes stay in memory until the owner exports them.
    public func readBackup() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard reader == nil, backupIndex == nil,
              requestedHostIndex == nil, requestedProfileIndex == nil,
              diagnosticTimer == nil, turboReadTimer == nil, rgbReadTimer == nil else {
            throw HojaProtocolError.invalidState
        }
        backupData = nil
        backupBlocks = [:]
        backupIndex = 0
        backupStatus = "Reading 1 of \(HojaConfigBlock.allCases.count)"
        do { try requestBlock(HojaConfigBlock.allCases[0]) }
        catch { backupIndex = nil; backupBlocks = [:]; throw error }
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
            self.reader = nil
            if self.backupIndex == nil { self.lastRead = "Configuration read timed out" }
            else { self.backupStatus = "Backup read timed out" }
            self.backupIndex = nil
            self.backupBlocks = [:]
        }
    }

    public func readHosts() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard reader == nil, requestedHostIndex == nil, requestedProfileIndex == nil,
              diagnosticTimer == nil, turboReadTimer == nil, rgbReadTimer == nil else {
            throw HojaProtocolError.invalidState
        }
        hosts = []
        hostReadStatus = "Reading host metadata"
        try requestHost(HojaConsoleHosts.headerOnly)
    }

    public func readHostCaptureStatus() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard reader == nil, requestedHostIndex == nil, requestedProfileIndex == nil,
              diagnosticTimer == nil, turboReadTimer == nil, rgbReadTimer == nil else {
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
            self.hostReadStatus = "Host extension unavailable or timed out"
        }
    }

    public func readProfiles() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard reader == nil, requestedHostIndex == nil, requestedProfileIndex == nil,
              diagnosticTimer == nil, turboReadTimer == nil, rgbReadTimer == nil else {
            throw HojaProtocolError.invalidState
        }
        profiles = []
        profileReadStatus = "Reading profiles"
        try requestProfile(0)
    }

    public func readDiagnostics() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard reader == nil, backupIndex == nil, requestedHostIndex == nil,
              requestedProfileIndex == nil, diagnosticTimer == nil,
              turboReadTimer == nil, rgbReadTimer == nil else {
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

    private func requestProfile(_ index: UInt8) throws {
        requestedProfileIndex = index
        do { try send(HojaWrite.webPacket(HojaProfiles.infoRequest(index: index))) }
        catch { requestedProfileIndex = nil; throw error }
        profileReadTimer?.invalidate()
        profileReadTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.requestedProfileIndex != nil else { return }
            self.requestedProfileIndex = nil
            self.profileReadStatus = "Profile read timed out"
        }
    }

    public func readTurboSettings() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard reader == nil, backupIndex == nil, requestedHostIndex == nil,
              requestedProfileIndex == nil, diagnosticTimer == nil,
              turboReadTimer == nil, rgbReadTimer == nil else { throw HojaProtocolError.invalidState }
        turboSettings = []
        turboReadStatus = "Reading optional turbo settings"
        try send(HojaWrite.webPacket(HojaTurbo.read()))
        turboReadTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.turboReadTimer != nil else { return }
            self.turboReadTimer = nil
            self.turboReadStatus = "Turbo extension unavailable or timed out"
        }
    }

    public func readRGBRules() throws {
        guard state == .ready else { throw HojaProtocolError.authenticationRequired }
        guard reader == nil, backupIndex == nil, requestedHostIndex == nil,
              requestedProfileIndex == nil, diagnosticTimer == nil,
              turboReadTimer == nil, rgbReadTimer == nil else {
            throw HojaProtocolError.invalidState
        }
        rgbRules = []
        rgbReadStatus = "Reading optional RGB rules"
        try requestRGB(.max)
    }

    private func requestRGB(_ index: UInt8) throws {
        rgbRequestedIndex = index
        do {
            let command = index == .max ? HojaRGBRules.headerRequest() :
                try HojaRGBRules.ruleRequest(index)
            try send(HojaWrite.webPacket(command))
        } catch { rgbRequestedIndex = nil; throw error }
        rgbReadTimer?.invalidate()
        rgbReadTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            guard let self, self.rgbRequestedIndex != nil else { return }
            self.rgbReadTimer = nil
            self.rgbRequestedIndex = nil
            self.rgbReadStatus = "RGB extension unavailable or timed out"
        }
    }

    private func send(_ data: Data) throws {
        guard let peripheral, let writes,
              peripheral.state == .connected,
              data.count <= peripheral.maximumWriteValueLength(for: .withResponse) else {
            throw HojaProtocolError.invalidState
        }
        peripheral.writeValue(data, for: writes, type: .withResponse)
    }

    private func reset() {
        keepalive?.invalidate()
        keepalive = nil
        peripheral = nil
        writes = nil
        notifies = nil
        reader = nil
        readerTimer?.invalidate()
        readerTimer = nil
        backupIndex = nil
        backupBlocks = [:]
        backupData = nil
        backupStatus = nil
        requestedHostIndex = nil
        hostReadTimer?.invalidate()
        hostReadTimer = nil
        requestedProfileIndex = nil
        profileReadTimer?.invalidate()
        profileReadTimer = nil
        turboReadTimer?.invalidate()
        turboReadTimer = nil
        turboSettings = []
        turboReadStatus = nil
        rgbReadTimer?.invalidate()
        rgbReadTimer = nil
        rgbRequestedIndex = nil
        rgbExpectedCount = 0
        rgbRules = []
        rgbReadStatus = nil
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
        if central.state != .poweredOn { disconnect() }
        else if peripheral == nil { state = .idle }
    }

    public func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                               advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard state == .scanning else { return }
        discoveredPeripherals[peripheral.identifier] = peripheral
        let item = HojaDiscoveredController(id: peripheral.identifier,
                                            name: peripheral.name ?? "HOJA controller",
                                            rssi: RSSI.intValue)
        if let index = discovered.firstIndex(where: { $0.id == item.id }) {
            discovered[index] = item
        } else { discovered.append(item) }
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([CBUUID(nsuuid: HojaBLE.service)])
    }

    public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral,
                               error: Error?) {
        fail("Bluetooth connection failed")
    }

    public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
                               error: Error?) {
        reset()
    }
}

extension HojaBluetoothClient: CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil,
              let service = peripheral.services?.first(where: { $0.uuid == CBUUID(nsuuid: HojaBLE.service) })
        else { fail("Configuration service unavailable"); return }
        peripheral.discoverCharacteristics([CBUUID(nsuuid: HojaBLE.appWrites),
                                            CBUUID(nsuuid: HojaBLE.padNotifies)], for: service)
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService,
                           error: Error?) {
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
        guard error == nil, characteristic.isNotifying else {
            fail("Configuration notifications unavailable"); return
        }
        do {
            let token = tokens.read(for: peripheral.identifier)
            let frame = try session.begin(savedToken: token)
            state = token == nil ? .pairing : .authenticating
            try send(frame)
            keepalive?.invalidate()
            keepalive = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                guard let self else { return }
                do { try self.send(HojaWrite.keepAlive) }
                catch { self.fail("Configuration keepalive failed") }
            }
        } catch { fail("Configuration session could not start") }
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic,
                           error: Error?) {
        guard error == nil, characteristic.uuid == CBUUID(nsuuid: HojaBLE.padNotifies),
              let data = characteristic.value else { fail("Invalid configuration notification"); return }
        do {
            switch try session.receive(data) {
            case .code(let code): pairingCode = code
            case .codeProgress(let entered, let progress):
                pairingProgress = "\(entered)/6 (state \(progress))"
            case .ready(let newToken):
                if let newToken, !tokens.save(newToken, for: peripheral.identifier) {
                    fail("Could not save the configuration token in Keychain"); return
                }
                pairingCode = nil
                state = .ready
            case .packet(let packet):
                if packet.first == HojaRGBRules.id, let index = rgbRequestedIndex {
                    rgbReadTimer?.invalidate()
                    rgbReadTimer = nil
                    rgbRequestedIndex = nil
                    do {
                        if index == .max {
                            rgbExpectedCount = try HojaRGBRuleHeader.decode(packet).count
                            if rgbExpectedCount == 0 {
                                rgbReadStatus = "No custom RGB rules"
                            } else {
                                try requestRGB(0)
                            }
                        } else {
                            rgbRules.append(try HojaRGBRuleReply.decode(packet, index: index))
                            if index + 1 < rgbExpectedCount {
                                try requestRGB(index + 1)
                            } else {
                                rgbReadStatus = "Read \(rgbRules.count) custom RGB rules"
                            }
                        }
                    } catch {
                        rgbReadStatus = "Unsupported RGB rule format"
                    }
                    break
                }
                if packet.first == HojaTurbo.id, turboReadTimer != nil {
                    turboReadTimer?.invalidate()
                    turboReadTimer = nil
                    do {
                        turboSettings = try HojaTurboSnapshot.decode(packet).settings
                        turboReadStatus = "Optional turbo settings read"
                    } catch {
                        turboReadStatus = "Unsupported turbo settings format"
                    }
                    break
                }
                if packet.first == HojaProfiles.id,
                   let requestedProfileIndex {
                    let info = try HojaProfileInfo.decode(packet, requestedIndex: requestedProfileIndex)
                    self.requestedProfileIndex = nil
                    profileReadTimer?.invalidate()
                    profileReadTimer = nil
                    profiles.append(info)
                    if requestedProfileIndex + 1 < UInt8(HojaProfiles.count) {
                        try requestProfile(requestedProfileIndex + 1)
                    } else {
                        profileReadStatus = "Read \(profiles.count) profiles"
                    }
                    break
                }
                if packet.first == HojaConsoleHosts.id,
                   let requestedHostIndex {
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
                    if requestedHostIndex == HojaConsoleHosts.headerOnly {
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
                if var active = reader {
                    if let data = try active.accept(packet) {
                        reader = nil
                        readerTimer?.invalidate()
                        readerTimer = nil
                        if let index = backupIndex {
                            backupBlocks[active.block] = data
                            let next = index + 1
                            if next == HojaConfigBlock.allCases.count {
                                backupData = try HojaConfigurationBackup.encode(backupBlocks)
                                backupBlocks = [:]
                                backupIndex = nil
                                backupStatus = "Nine active HHL blocks read; choose a private backup location"
                            } else {
                                backupIndex = next
                                backupStatus = "Reading \(next + 1) of \(HojaConfigBlock.allCases.count)"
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
            case .input, .updateState: break
            }
        } catch { fail("Invalid configuration protocol frame") }
    }

    public func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic,
                           error: Error?) {
        if error != nil { fail("Configuration request was not acknowledged") }
    }
}
