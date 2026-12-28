import CoreBluetooth
import Foundation
import HojaConfigCore

// A separate, read-only enrollment diagnostic for the opt-in service. It
// never enters the manufacturer configuration session or sends WebUSB data.
public final class HojaSecureEnrollmentProbe: NSObject, ObservableObject {
    public enum State: String {
        case unavailable, idle, scanning, connecting, readingNonce, sendingPing, readingResult, sendingAck
        case sendingStatus, readingStatus, sendingStatusAck, passed, failed
        case sendingChunk, readingChunk, sendingChunkAck
    }

    @Published public private(set) var state: State = .unavailable
    @Published public private(set) var message: String?
    @Published public private(set) var discovered: [UUID: String] = [:]
    @Published public private(set) var status: HojaSecureBLEStatus?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var candidates: [UUID: CBPeripheral] = [:]
    private var expectedPing: Data?
    private var expectedStatus: Data?
    private var expectedChunk: Data?
    private var blockReader: HojaSecureConfigBlockReader?
    private var verifiedBlockLength: Int?
    private var codec: HojaSecureBLEFrame?
    private var timer: Timer?
    private let service = CBUUID(nsuuid: HojaSecureBLE.service)
    private let nonce = CBUUID(nsuuid: HojaSecureBLE.nonce)
    private let command = CBUUID(nsuuid: HojaSecureBLE.command)
    private let result = CBUUID(nsuuid: HojaSecureBLE.result)

    public override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    public func scan() {
        guard central.state == .poweredOn, peripheral == nil else { return }
        stopScan()
        discovered = [:]
        candidates = [:]
        message = nil
        status = nil
        state = .scanning
        central.scanForPeripherals(withServices: [service], options: nil)
        armTimeout(15, expected: .scanning)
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
        stopScan()
        timer?.invalidate()
        timer = nil
        if let peripheral { central.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        expectedPing = nil
        expectedStatus = nil
        expectedChunk = nil
        blockReader = nil
        verifiedBlockLength = nil
        codec = nil
        status = nil
        state = central.state == .poweredOn ? .idle : .unavailable
    }

    private func stopScan() {
        central.stopScan()
        timer?.invalidate()
        timer = nil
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
        central.stopScan()
        timer?.invalidate()
        timer = nil
        if let peripheral { central.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        expectedPing = nil
        expectedStatus = nil
        expectedChunk = nil
        blockReader = nil
        verifiedBlockLength = nil
        codec = nil
        status = nil
        message = reason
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
                if let complete = try blockReader.append(chunk) { verifiedBlockLength = complete.count }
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
               state == .sendingChunk || state == .sendingChunkAck),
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
            blockReader = HojaSecureConfigBlockReader(block: 0)
            sendNextConfigChunk(to: peripheral, command: characteristic)
            return
        }
        if state == .sendingChunkAck {
            if let verifiedBlockLength {
                timer?.invalidate()
                timer = nil
                state = .passed
                message = "Authenticated PING, power status and \(verifiedBlockLength) configuration bytes passed. No settings changed."
                central.cancelPeripheralConnection(peripheral)
                self.peripheral = nil
                self.expectedPing = nil
                self.expectedStatus = nil
                self.expectedChunk = nil
                self.blockReader = nil
                self.verifiedBlockLength = nil
                self.codec = nil
                return
            }
            sendNextConfigChunk(to: peripheral, command: characteristic)
            return
        }
        guard let readback = characteristic.service?.characteristics?.first(where: { $0.uuid == result }) else {
            fail("Secure BLE result attribute disappeared"); return
        }
        state = state == .sendingStatus ? .readingStatus :
                state == .sendingChunk ? .readingChunk : .readingResult
        peripheral.readValue(for: readback)
        armTimeout(10, expected: state)
    }

    private func sendNextConfigChunk(to peripheral: CBPeripheral, command: CBCharacteristic) {
        guard var codec, let part = blockReader?.nextChunkIndex else {
            fail("Secure BLE configuration sequence stopped"); return
        }
        do {
            let request = try codec.encode(.configChunk(block: 0, part: part))
            self.codec = codec
            expectedChunk = request
            state = .sendingChunk
            peripheral.writeValue(request, for: command, type: .withResponse)
            armTimeout(10, expected: .sendingChunk)
        } catch { fail("Secure BLE configuration request failed") }
    }
}
