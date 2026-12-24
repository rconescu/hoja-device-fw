import AppKit
import CoreBluetooth
import OSLog

private let appTitle = "GC Ultimate BLE Check"
private let configurationService = CBUUID(string: "B4C1F0A0-3E6D-4C5A-9F2E-6D1A7C8B9E10")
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

// Refuse the old `swift …` launch before touching CoreBluetooth. macOS needs
// the bundle's usage description when the app first requests Bluetooth.
guard let reason = Bundle.main.object(forInfoDictionaryKey: "NSBluetoothAlwaysUsageDescription") as? String,
      !reason.isEmpty, Bundle.main.bundleURL.pathExtension == "app" else {
    fputs("Open GC Ultimate BLE Check.app from GCU-R4K-Local. Running this source directly cannot request Bluetooth access.\n", stderr)
    exit(2)
}

let application = NSApplication.shared
private let scanner = Scanner()
application.delegate = scanner
application.setActivationPolicy(.regular)
application.run()
