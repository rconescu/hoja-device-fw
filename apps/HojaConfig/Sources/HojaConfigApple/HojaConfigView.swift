import HojaConfigCore
import SwiftUI

// Shared interface. Optional turbo editing requires an exported private backup,
// explicit confirmation and two controller readbacks. No firmware write path.
public struct HojaConfigView: View {
    @StateObject private var client = HojaBluetoothClient()
    @State private var selectedBlock: HojaConfigBlock = .gamepad
    @State private var readError: String?
    @State private var backupDocument: HojaBackupDocument?
    @State private var exportingBackup = false
    @State private var rgbBackupDocument: HojaRGBBackupDocument?
    @State private var exportingRGBBackup = false
    @State private var exportedRGBBackup: Data?
    @State private var rgbProfile = 0
    @State private var rgbCondition = 0
    @State private var rgbHex = "0080FF"
    @State private var confirmingRGBEdit = false
    @State private var selectedHostChoice = -1
    @State private var confirmingHostSelection = false
    @State private var turboBackupDocument: HojaTurboBackupDocument?
    @State private var exportingTurboBackup = false
    @State private var exportedTurboBackup: Data?
    @State private var turboProfile = 1
    @State private var turboMask = 0
    @State private var turboDuty = 50
    @State private var turboPeriod = 100
    @State private var confirmingTurboEdit = false

    public init() {}

    private let rgbConditions: [(String, UInt32)] = [
        ("Always", 0), ("Connected", 1), ("Wireless", 2),
        ("Charging", 4), ("External power", 8), ("Low battery", 16),
        ("Pairing", 32), ("Firmware update", 128),
        ("Confirmed Switch 1", 512), ("Confirmed Switch 2", 1024),
    ]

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
            Section("Firmware identity") {
                Button("Read both firmware versions") {
                    do { try client.readFirmwarePair(); readError = nil }
                    catch { readError = "Firmware version request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.identityStatus { Text(status) }
                if let pair = client.firmwarePair {
                    Text("RP2040: \(pair.rp2040), ESP32: 0x\(String(format: "%04X", pair.esp32))")
                }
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
                if let selected = client.hostSelected {
                    Text(selected == .max ? "Next connection: automatic" :
                         "Next connection: slot \(selected + 1)")
                }
                ForEach(client.hosts, id: \.index) { host in
                    Text("Slot \(host.index + 1): \(host.consoleType == 2 ? "Switch 2" : host.consoleType == 1 ? "Switch 1" : "Unconfirmed"), profile \((host.profile ?? 0) + 1)")
                }
                Text("Selection applies on the next connection. It does not classify a console or enable a wake protocol.")
                Picker("Next connection", selection: $selectedHostChoice) {
                    Text("Automatic").tag(-1)
                    ForEach(client.hosts, id: \.index) { host in
                        Text("Slot \(host.index + 1): \(host.consoleType == 2 ? "Switch 2" : host.consoleType == 1 ? "Switch 1" : "Unconfirmed")")
                            .tag(Int(host.index))
                    }
                }
                Button("Save next-connection choice") { confirmingHostSelection = true }
                    .disabled(client.state != .ready || client.hostSelected == nil ||
                              client.hosts.isEmpty ||
                              (selectedHostChoice >= 0 &&
                               !client.hosts.contains(where: { Int($0.index) == selectedHostChoice })))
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
                Text("Read both firmware versions first. The app verifies turbo settings twice before offering a private backup.")
                Button("Read turbo settings") {
                    do { try client.readTurboSettings(); readError = nil }
                    catch { readError = "Turbo settings request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.turboReadStatus { Text(status) }
                ForEach(client.turboSettings.indices, id: \.self) { index in
                    let setting = client.turboSettings[index]
                    Text("Profile \(index + 1): \(setting.faceMask == 0 ? "off" : "face mask \(setting.faceMask), \(setting.periodMs) ms")")
                }
                Button("Save private turbo settings backup") {
                    guard let data = client.turboBackupData else { return }
                    do {
                        turboBackupDocument = try HojaTurboBackupDocument(contents: data)
                        exportingTurboBackup = true
                    } catch { readError = "Turbo backup integrity check failed" }
                }.disabled(client.turboBackupData == nil)
                Picker("Edit profile", selection: $turboProfile) {
                    ForEach(1..<4, id: \.self) { index in
                        Text("Profile \(index + 1)").tag(index)
                    }
                }
                Button("Load this profile into the editor") {
                    guard client.turboSettings.count == 4 else { return }
                    let value = client.turboSettings[turboProfile]
                    turboMask = Int(value.faceMask)
                    turboDuty = value.faceMask == 0 ? 50 : Int(value.dutyPercent)
                    turboPeriod = value.faceMask == 0 ? 100 : Int(value.periodMs)
                }.disabled(client.turboSettings.count != 4)
                Text("Turbo acts on mapped face positions: south, east, west and north. Profile 1 always disables automation.")
                ForEach(0..<4, id: \.self) { bit in
                    Toggle(["South", "East", "West", "North"][bit],
                           isOn: Binding(get: { turboMask & (1 << bit) != 0 },
                                         set: { enabled in
                                             if enabled { turboMask |= 1 << bit }
                                             else { turboMask &= ~(1 << bit) }
                                         }))
                }
                if turboMask != 0 {
                    Stepper("Period: \(turboPeriod) ms", value: $turboPeriod, in: 40...250)
                    Stepper("On time: \(turboDuty)%", value: $turboDuty, in: 25...75)
                }
                Button("Save turbo setting to controller") {
                    confirmingTurboEdit = true
                }.disabled(client.state != .ready || client.turboSettings.count != 4 ||
                           exportedTurboBackup == nil ||
                           exportedTurboBackup != client.turboBackupData)
            }
            Section("Custom RGB") {
                Text("Read both firmware versions first. The app verifies the rules twice before offering a private backup.")
                Button("Read RGB rules") {
                    do { try client.readRGBRules(); readError = nil }
                    catch { readError = "RGB rule request could not be sent" }
                }.disabled(client.state != .ready)
                if let status = client.rgbReadStatus { Text(status) }
                ForEach(client.rgbRules, id: \.index) { item in
                    Text("Rule \(item.index + 1): #\(String(format: "%06X", item.rule.rgb)), priority \(item.rule.priority), profiles \(item.rule.profileMask)")
                }
                Button("Save private RGB rules backup") {
                    guard let data = client.rgbBackupData else { return }
                    do {
                        rgbBackupDocument = try HojaRGBBackupDocument(contents: data)
                        exportingRGBBackup = true
                    } catch { readError = "RGB backup integrity check failed" }
                }.disabled(client.rgbBackupData == nil)
                Text("Append a background color rule. Player and notification LEDs keep manufacturer priority. Export a fresh private backup before each change.")
                Picker("Profile", selection: $rgbProfile) {
                    ForEach(0..<4, id: \.self) { index in
                        Text("Profile \(index + 1)").tag(index)
                    }
                }
                Picker("When", selection: $rgbCondition) {
                    ForEach(rgbConditions.indices, id: \.self) { index in
                        Text(rgbConditions[index].0).tag(index)
                    }
                }
                TextField("RGB color (six hex digits)", text: $rgbHex)
                Button("Add background rule") { confirmingRGBEdit = true }
                    .disabled(client.state != .ready || client.rgbRules.count >= HojaRGBRules.maximum ||
                              rgbHex.count != 6 || UInt32(rgbHex, radix: 16) == nil ||
                              exportedRGBBackup == nil || exportedRGBBackup != client.rgbBackupData)
            }
        }
        .frame(minWidth: 360, minHeight: 280)
        .fileExporter(isPresented: $exportingBackup, document: backupDocument,
                      contentType: .data, defaultFilename: "gcu-private-settings.hjbk") { result in
            if case .failure = result { readError = "Backup was not saved" }
        }
        .fileExporter(isPresented: $exportingRGBBackup, document: rgbBackupDocument,
                      contentType: .data, defaultFilename: "gcu-private-rgb.gcrb") { result in
            switch result {
            case .success: exportedRGBBackup = rgbBackupDocument?.contents
            case .failure: readError = "RGB backup was not saved"
            }
        }
        .fileExporter(isPresented: $exportingTurboBackup, document: turboBackupDocument,
                      contentType: .data, defaultFilename: "gcu-private-turbo.gctb") { result in
            switch result {
            case .success: exportedTurboBackup = turboBackupDocument?.contents
            case .failure: readError = "Turbo backup was not saved"
            }
        }
        .confirmationDialog("Write profile \(turboProfile + 1) turbo settings?",
                            isPresented: $confirmingTurboEdit) {
            Button("Write and verify turbo setting") {
                guard let backup = exportedTurboBackup else { return }
                let value = HojaTurboSetting(faceMask: UInt8(turboMask),
                    dutyPercent: turboMask == 0 ? 0 : UInt8(turboDuty),
                    periodMs: turboMask == 0 ? 0 : UInt16(turboPeriod))
                do {
                    try client.updateTurboSetting(profile: UInt8(turboProfile),
                                                  setting: value, exportedBackup: backup)
                    readError = nil
                } catch { readError = "Turbo edit could not start; read settings and check the private backup" }
            }
        } message: {
            Text("This changes controller settings. Keep the exported private backup. Success requires two matching readbacks; a timeout needs a fresh read before retrying.")
        }
        .confirmationDialog("Append a background RGB rule?",
                            isPresented: $confirmingRGBEdit) {
            Button("Write and verify RGB rule") {
                guard let backup = exportedRGBBackup,
                      let color = UInt32(rgbHex, radix: 16), rgbHex.count == 6 else { return }
                let rule = HojaRGBRule(whenAll: rgbConditions[rgbCondition].1,
                    whenNone: 0, rgb: color, group: 0xff, priority: 0,
                    profileMask: UInt8(1 << rgbProfile))
                do {
                    try client.appendRGBRule(rule, exportedBackup: backup)
                    readError = nil
                } catch { readError = "RGB edit could not start; read rules and check the private backup" }
            }
        } message: {
            Text("This adds one persistent background rule for profile \(rgbProfile + 1). The app requires an acknowledgement and two full readbacks. Keep the exported private backup.")
        }
        .confirmationDialog("Change the next console connection?",
                            isPresented: $confirmingHostSelection) {
            Button("Save and verify host choice") {
                do {
                    try client.selectHost(selectedHostChoice < 0 ? .max : UInt8(selectedHostChoice))
                    readError = nil
                } catch { readError = "Host choice could not be saved; read the host list again" }
            }
        } message: {
            Text("This saves only the selected host slot. Pairing keys, confirmed console type, wake strategy and profile stay unchanged. The choice takes effect on the next connection.")
        }
        .onChange(of: client.turboBackupData) { _, current in
            if exportedTurboBackup != current { exportedTurboBackup = nil }
        }
        .onChange(of: client.rgbBackupData) { _, current in
            if exportedRGBBackup != current { exportedRGBBackup = nil }
        }
        .onChange(of: client.hostSelected) { _, selected in
            if let selected {
                selectedHostChoice = selected == .max ? -1 : Int(selected)
            }
        }
    }
}
