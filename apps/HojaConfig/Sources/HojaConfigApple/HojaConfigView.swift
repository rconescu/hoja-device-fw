import HojaConfigCore
import SwiftUI

// Initial read-only interface shared by macOS and iOS app bundles. It never
// displays token bytes, pairing keys or raw HHL configuration blocks.
public struct HojaConfigView: View {
    @StateObject private var client = HojaBluetoothClient()
    @State private var selectedBlock: HojaConfigBlock = .gamepad
    @State private var readError: String?
    @State private var backupDocument: HojaBackupDocument?
    @State private var exportingBackup = false

    public init() {}

    public var body: some View {
        Form {
            Section("Connection") {
                Text("On the controller, press Plus and Minus to open configuration mode.")
                Text("Status: \(client.state.rawValue)")
                if let error = client.lastError { Text(error).foregroundStyle(.red) }
                HStack {
                    Button("Find controller") { client.scan() }
                        .disabled(client.state != .idle)
                    Button("Stop scan") { client.stopScan() }
                        .disabled(client.state != .scanning)
                    Button("Disconnect") { client.disconnect() }
                        .disabled(client.state == .idle || client.state == .unavailable)
                }
                ForEach(client.discovered) { item in
                    Button("Connect \(item.name) (\(item.id.uuidString.prefix(8)), RSSI \(item.rssi))") {
                        client.connect(to: item.id)
                    }.disabled(client.state != .idle && client.state != .scanning)
                }
            }
            if let code = client.pairingCode {
                Section("Confirm on controller") {
                    Text("Press the displayed six-button code on the controller: \(code)")
                    if let progress = client.pairingProgress { Text(progress) }
                }
            }
            Section("Read settings") {
                Picker("Block", selection: $selectedBlock) {
                    ForEach(HojaConfigBlock.allCases, id: \.rawValue) { block in
                        Text(String(describing: block)).tag(block)
                    }
                }
                Button("Read selected block") {
                    do { try client.read(selectedBlock); readError = nil }
                    catch { readError = "Read request could not be sent" }
                }.disabled(client.state != .ready)
                if let readError { Text(readError).foregroundStyle(.red) }
                if let lastRead = client.lastRead { Text(lastRead) }
            }
            Section("Private backup") {
                Text("Backs up the nine active HHL blocks only. Contains private calibration and pairing data; saved profiles and recovery records need separate backups.")
                Button("Read active HHL blocks") {
                    do { try client.readBackup(); readError = nil }
                    catch { readError = "Backup read could not start" }
                }.disabled(client.state != .ready)
                if let status = client.backupStatus { Text(status) }
                Button("Save private active-settings backup") {
                    guard let data = client.backupData else { return }
                    do {
                        backupDocument = try HojaBackupDocument(contents: data)
                        exportingBackup = true
                    } catch { readError = "Backup integrity check failed" }
                }.disabled(client.backupData == nil)
            }
            Section("Saved consoles") {
                Button("Read host metadata") {
                    do { try client.readHosts(); readError = nil }
                    catch { readError = "Host request could not be sent" }
                }.disabled(client.state != .ready)
                Button("Check pairing backup status") {
                    do { try client.readHostCaptureStatus(); readError = nil }
                    catch { readError = "Pairing status request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.hostReadStatus { Text(status) }
                ForEach(client.hosts, id: \.index) { host in
                    Text("Slot \(host.index + 1): \(host.consoleType == 2 ? "Switch 2" : host.consoleType == 1 ? "Switch 1" : "Unconfirmed"), profile \((host.profile ?? 0) + 1)")
                }
            }
            Section("Live diagnostics") {
                Button("Read battery and updater status") {
                    do { try client.readDiagnostics(); readError = nil }
                    catch { readError = "Diagnostics request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.diagnosticStatus { Text(status) }
                if let info = client.updateInfo {
                    if let percent = info.batteryPercent {
                        Text("Controller battery: \(percent)%")
                    } else {
                        Text("Controller battery: unavailable")
                    }
                    Text("Firmware updater: \(info.supported ? "available" : "unavailable")")
                    Text("Updater battery gate: \(info.batteryEligible ? "ready" : "not ready")")
                }
                if let link = client.linkInfo {
                    Text("Configuration BLE interval: \(Double(link.intervalUnits) * 1.25) ms")
                    Text("Configuration BLE latency: \(link.latency), MTU: \(link.mtu)")
                }
            }
            Section("Profiles") {
                Button("Read profiles") {
                    do { try client.readProfiles(); readError = nil }
                    catch { readError = "Profile request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.profileReadStatus { Text(status) }
                ForEach(client.profiles, id: \.index) { profile in
                    Text("\(profile.name)\(profile.index == profile.activeIndex ? " (active)" : "")")
                }
            }
            Section("Optional automation") {
                Button("Read turbo settings") {
                    do { try client.readTurboSettings(); readError = nil }
                    catch { readError = "Turbo settings request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.turboReadStatus { Text(status) }
                ForEach(client.turboSettings.indices, id: \.self) { index in
                    let setting = client.turboSettings[index]
                    Text("Profile \(index + 1): \(setting.faceMask == 0 ? "off" : "face mask \(setting.faceMask), \(setting.periodMs) ms")")
                }
            }
            Section("Custom RGB") {
                Button("Read RGB rules") {
                    do { try client.readRGBRules(); readError = nil }
                    catch { readError = "RGB rule request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.rgbReadStatus { Text(status) }
                ForEach(client.rgbRules, id: \.index) { item in
                    Text("Rule \(item.index + 1): #\(String(format: "%06X", item.rule.rgb)), priority \(item.rule.priority), profiles \(item.rule.profileMask)")
                }
            }
        }
        .frame(minWidth: 360, minHeight: 280)
        .fileExporter(isPresented: $exportingBackup, document: backupDocument,
                      contentType: .data, defaultFilename: "gcu-private-settings.hjbk") { result in
            if case .failure = result { readError = "Backup was not saved" }
        }
    }
}
