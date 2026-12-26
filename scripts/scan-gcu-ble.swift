import AppKit
import CoreBluetooth
import IOBluetooth
import OSLog

private let appTitle = "GC Ultimate BLE Check"
private let configurationService = CBUUID(string: "B4C1F0A0-3E6D-4C5A-9F2E-6D1A7C8B9E10")
private let intervalBenchService = CBUUID(string: "B9FA8268-31B6-4624-8C3D-D5B58723AC1E")
private let log = Logger(subsystem: "com.rconescu.gcu-ble-check", category: "scan")

private final class Scanner: NSObject, NSApplicationDelegate, CBCentralManagerDelegate {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 190),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
    private let status = NSTextField(wrappingLabelWithString: "Connect the controller by USB in wired Switch mode. Start the scan, then press Start and Select together.")
    private let startButton = NSButton(title: "Start Scan", target: nil, action: nil)
    private var central: CBCentralManager?
    private var timeout: Timer?
    private var pending = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        window.title = appTitle
        window.isReleasedWhenClosed = false
        let content = NSView()
        window.contentView = content

        startButton.target = self
        startButton.action = #selector(startScan)
        startButton.keyEquivalent = "\r"
        let stack = NSStackView(views: [status, startButton])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            status.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        log.notice("Ready")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    @objc private func startScan() {
        guard !pending else { return }
        pending = true
        startButton.isEnabled = false
        status.stringValue = "Waiting for Bluetooth. If macOS asks, allow access for GC Ultimate BLE Check."
        timeout = Timer.scheduledTimer(withTimeInterval: 45, repeats: false) { [weak self] _ in
            log.notice("Bluetooth startup timed out")
            self?.finish("Bluetooth did not become ready. Check Bluetooth access, then start another scan.")
        }
        if let central {
            centralManagerDidUpdateState(central)
        } else {
            central = CBCentralManager(delegate: self, queue: nil,
                                       options: [CBCentralManagerOptionShowPowerAlertKey: false])
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard pending else { return }
        switch central.state {
        case .poweredOn:
            guard !central.isScanning else { return }
            timeout?.invalidate()
            central.scanForPeripherals(withServices: [configurationService], options: nil)
            status.stringValue = "Scanning for 45 seconds. Press Start (+) and Select (−) together on the controller now."
            log.notice("Scanning")
            timeout = Timer.scheduledTimer(withTimeInterval: 45, repeats: false) { [weak self] _ in
                log.notice("Scan timed out without a HOJA configuration beacon")
                self?.finish("No HOJA configuration beacon received. This scan is inconclusive.")
            }
        case .unauthorized:
            log.notice("Bluetooth access denied")
            finish("Bluetooth access is off for this app. Enable GC Ultimate BLE Check in System Settings > Privacy & Security > Bluetooth, then restart the app.")
        case .poweredOff:
            log.notice("Bluetooth is off")
            finish("Bluetooth is off. Turn it on in System Settings, then start another scan.")
        case .unsupported:
            finish("BLE scanning is unavailable on this Mac.")
        case .unknown, .resetting:
            break
        @unknown default:
            finish("Bluetooth reported an unexpected state. Try restarting the app.")
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        guard pending, central.isScanning else { return }
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String
            ?? peripheral.name ?? "unnamed HOJA device"
        log.notice("HOJA configuration beacon detected")
        finish("BLE beacon detected\n\(name) · \(RSSI) dBm")
    }

    private func finish(_ message: String) {
        timeout?.invalidate()
        if central?.isScanning == true {
            central?.stopScan()
        }
        pending = false
        status.stringValue = message
        startButton.isEnabled = true
    }
}

private final class IntervalBench: NSObject, NSApplicationDelegate, CBCentralManagerDelegate {
    private var central: CBCentralManager?
    private var peer: CBPeripheral?
    private var connected = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        print("GCU-BLE Bluetooth authorization \(CBCentralManager.authorization.rawValue)")
        fflush(stdout)
        central = CBCentralManager(delegate: self, queue: nil,
                                   options: [CBCentralManagerOptionShowPowerAlertKey: false])
        Timer.scheduledTimer(withTimeInterval: 45, repeats: false) { [weak self] _ in
            self?.finish(3, "Diagnostic connection did not finish in 45 seconds.")
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        print("GCU-BLE CoreBluetooth state \(central.state.rawValue)")
        fflush(stdout)
        switch central.state {
        case .poweredOn:
            if peer == nil && !central.isScanning {
                central.scanForPeripherals(withServices: [intervalBenchService], options: nil)
                print("GCU-BLE scanning for the isolated interval diagnostic")
                fflush(stdout)
            }
        case .unknown, .resetting:
            break
        default:
            finish(2, "Bluetooth unavailable. CoreBluetooth state \(central.state.rawValue).")
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard peer == nil, advertisementData[CBAdvertisementDataIsConnectable] as? Bool == true else { return }
        peer = peripheral
        central.stopScan()
        print("GCU-BLE isolated peripheral discovered")
        fflush(stdout)
        central.connect(peripheral, options: nil)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connected = true
        print("GCU-BLE connected without requesting pairing or discovering services")
        fflush(stdout)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        finish(1, "Diagnostic link failed to connect.")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        finish(connected ? 0 : 1, "Diagnostic link disconnected.")
    }

    private func finish(_ status: Int32, _ message: String) {
        central?.stopScan()
        if let peer { central?.cancelPeripheralConnection(peer) }
        print("GCU-BLE \(message)")
        fflush(stdout)
        exit(status)
    }
}

private final class NativeWakeBench: NSObject, NSApplicationDelegate, CBCentralManagerDelegate {
    private let hostReversed: [UInt8]
    private var central: CBCentralManager?

    init(host: [UInt8]) {
        hostReversed = Array(host.reversed())
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        central = CBCentralManager(delegate: self, queue: nil,
                                   options: [CBCentralManagerOptionShowPowerAlertKey: false])
        Timer.scheduledTimer(withTimeInterval: 180, repeats: false) { _ in
            self.finish(3, "Native wake beacon not observed within 180 seconds.")
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            guard !central.isScanning else { return }
            central.scanForPeripherals(withServices: nil,
                                       options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
            print("GCU-BLE scanning for isolated native wake beacon")
            fflush(stdout)
        case .unknown, .resetting:
            break
        default:
            finish(2, "Bluetooth unavailable. CoreBluetooth state \(central.state.rawValue).")
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard let payload = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data else { return }
        let bytes = [UInt8](payload)
        guard bytes.count == 26, bytes[0] == 0x53, bytes[1] == 0x05,
              bytes[7] == 0x73, bytes[8] == 0x20, bytes[11] == 0x81,
              Array(bytes[12..<18]) == hostReversed else { return }
        finish(0, "Native wake-shaped beacon observed at \(RSSI) dBm.")
    }

    private func finish(_ status: Int32, _ message: String) {
        central?.stopScan()
        print("GCU-BLE \(message)")
        fflush(stdout)
        exit(status)
    }
}

private final class ClassicPageBench: NSObject {
    private let device: IOBluetoothDevice
    private var completion: IOReturn?

    init(device: IOBluetoothDevice) { self.device = device }

    @objc(connectionComplete:status:)
    func connectionComplete(_ device: IOBluetoothDevice?, status: IOReturn) {
        completion = status
        print("GCU-BLE classic_open_completion=\(status)")
        fflush(stdout)
    }

    func run() -> Int32 {
        let status = device.openConnection(self, withPageTimeout: 4800, authenticationRequired: false)
        print("GCU-BLE classic_open_command=\(status)")
        fflush(stdout)
        guard status == kIOReturnSuccess else { return 1 }
        let deadline = Date().addingTimeInterval(6.5)
        while completion == nil && Date() < deadline {
            RunLoop.current.run(until: min(Date().addingTimeInterval(0.05), deadline))
        }
        if let completion {
            guard completion == kIOReturnSuccess else { return 1 }
            // Keep serving events while the SRAM diagnostic tests and closes the link.
            RunLoop.current.run(until: deadline)
        } else {
            // The USB side requires a controller connection event and a response
            // from this Mac. A missing API callback alone cannot prove link failure.
            print("GCU-BLE classic_open_completion=unreported")
        }
        let paired = device.isPaired()
        if device.isConnected() { device.closeConnection() }
        print("GCU-BLE classic_paired=\(paired)")
        return paired ? 1 : 0
    }
}

// Refuse the old `swift …` launch before touching CoreBluetooth. macOS needs
// the bundle's usage description when the app first requests Bluetooth.
guard let reason = Bundle.main.object(forInfoDictionaryKey: "NSBluetoothAlwaysUsageDescription") as? String,
      !reason.isEmpty, Bundle.main.bundleURL.pathExtension == "app" else {
    fputs("Open GC Ultimate BLE Check.app from GCU-R4K-Local. Running this source directly cannot request Bluetooth access.\n", stderr)
    exit(2)
}

if CommandLine.arguments.dropFirst().first == "--classic-adapter" {
    guard let address = IOBluetoothHostController.default()?.addressAsString() else { exit(2) }
    print(address)
    exit(0)
}

if CommandLine.arguments.dropFirst().first == "--classic-page" {
    guard CommandLine.arguments.count == 3 else { exit(2) }
    let address = CommandLine.arguments[2]
    guard address.range(of: "^02-00-00-00-[0-9a-fA-F]{2}-[0-9a-fA-F]{2}$", options: .regularExpression) != nil,
          let device = IOBluetoothDevice(addressString: address), !device.isPaired(), !device.isConnected() else {
        fputs("The Classic test requires the unpaired SRAM lab address.\n", stderr)
        exit(2)
    }
    exit(ClassicPageBench(device: device).run())
}

let application = NSApplication.shared
private let intervalBench = CommandLine.arguments.contains("--interval-bench")
private let nativeWakeBench = CommandLine.arguments.dropFirst().first == "--native-wake-scan"
private let nativeWakeFile = CommandLine.arguments.dropFirst().first == "--native-wake-scan-file"
private let controller: NSApplicationDelegate
if nativeWakeBench || nativeWakeFile {
    let bytes: [UInt8]
    if nativeWakeFile {
        guard CommandLine.arguments.count == 3,
              let bond = try? Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])),
              bond.count == 28 else {
            fputs("Expected a private 28-byte GCU native reference file.\n", stderr)
            exit(2)
        }
        bytes = Array(bond[6..<12])
    } else {
        guard CommandLine.arguments.count == 3,
              CommandLine.arguments[2].range(of: "^[0-9a-f]{12}$", options: .regularExpression) != nil else {
            fputs("Expected one lowercase, six-byte host address.\n", stderr)
            exit(2)
        }
        let hex = CommandLine.arguments[2]
        bytes = stride(from: 0, to: 12, by: 2).map { offset -> UInt8 in
            let first = hex.index(hex.startIndex, offsetBy: offset)
            let last = hex.index(first, offsetBy: 2)
            return UInt8(hex[first..<last], radix: 16)!
        }
    }
    controller = NativeWakeBench(host: bytes)
} else {
    controller = intervalBench ? IntervalBench() : Scanner()
}
application.delegate = controller
application.setActivationPolicy(intervalBench || nativeWakeBench || nativeWakeFile ? .accessory : .regular)
application.run()
