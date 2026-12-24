#!/usr/bin/swift

import CoreBluetooth
import Foundation

// HOJA's configuration beacon service. CoreBluetooth filters on this service
// before delivering discoveries. This diagnostic never opens a connection.
private let configurationService = CBUUID(string: "B4C1F0A0-3E6D-4C5A-9F2E-6D1A7C8B9E10")

private final class Scanner: NSObject, CBCentralManagerDelegate {
    var result: Int32?
    private var scanStarted = false

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            guard !scanStarted else { return }
            scanStarted = true
            central.scanForPeripherals(withServices: [configurationService], options: nil)
            print("Scanning for 45 seconds. Press Start (+) and Select (-) together on the controller now.")
            fflush(stdout)
            DispatchQueue.main.asyncAfter(deadline: .now() + 45) {
                guard self.result == nil else { return }
                central.stopScan()
                print("No HOJA configuration beacon received. This scan is inconclusive.")
                self.result = 1
            }
        case .unauthorized:
            print("macOS denied Bluetooth access. Check System Settings > Privacy & Security > Bluetooth.")
            result = 2
        case .poweredOff:
            print("Bluetooth is off. Turn it on and run the scan again.")
            result = 2
        case .unsupported:
            print("CoreBluetooth scanning is unavailable on this Mac.")
            result = 2
        case .unknown, .resetting:
            break
        @unknown default:
            result = 2
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        guard result == nil else { return }
        central.stopScan()
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String
            ?? peripheral.name ?? "unnamed HOJA device"
        print("BLE beacon detected: \(name) (RSSI \(RSSI) dBm).")
        result = 0
    }

    func checkStartup() {
        guard !scanStarted, result == nil else { return }
        print("Bluetooth did not become ready. Check Bluetooth permissions and run the scan again.")
        result = 2
    }
}

private let scanner = Scanner()
private let central = CBCentralManager(delegate: scanner, queue: nil)
DispatchQueue.main.asyncAfter(deadline: .now() + 30) { scanner.checkStartup() }
withExtendedLifetime(central) {
    while scanner.result == nil {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
    }
}
exit(scanner.result ?? 2)
