import HojaConfigCore
import SwiftUI
import UniformTypeIdentifiers

private struct HojaUSBBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    let contents: Data

    init(contents: Data) throws {
        _ = try HojaBoundConfigurationBackup.decode(contents)
        self.contents = contents
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        _ = try HojaBoundConfigurationBackup.decode(data)
        contents = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}

struct HojaUSBReadView: View {
    @StateObject private var client = HojaUSBReadClient()
    @State private var document: HojaUSBBackupDocument?
    @State private var exporting = false
    @State private var exportStatus: String?

    var body: some View {
        Form {
            Section("Connected controller") {
                Text("Read the controller through its manufacturer USB configuration interface. This page sends only read requests and cannot change firmware, settings or pairing.")
                    .foregroundStyle(.secondary)
                Button("Read GCU 1 over USB") { client.capture() }
                    .disabled(client.busy || client.monitoring)
                if client.busy { ProgressView("Reading two complete settings passes") }
                Text(client.status)
                if let snapshot = client.snapshot {
                    LabeledContent("RP2040", value: String(snapshot.firmware.rp2040))
                    LabeledContent("ESP32", value: "0x\(String(snapshot.firmware.esp32, radix: 16, uppercase: true))")
                    LabeledContent("Fitted trigger choices", value: snapshot.device.mechanicalTriggers ? "Supported" : "Unavailable")
                    LabeledContent("Stick axis inversion", value: snapshot.analog.invertAllowed ? "Supported" : "Unavailable")
                }
            }
            Section("Live input") {
                Button("Monitor USB inputs for 20 seconds") {
                    client.monitorForTwentySeconds()
                }
                .disabled(client.busy || client.monitoring)
                if client.monitoring { ProgressView("Listening to controller inputs") }
                if let report = client.liveInput {
                    LabeledContent("Pressed controls", value:
                        report.pressedInputs.isEmpty ? "None" : report.pressedInputs.joined(separator: ", "))
                    LabeledContent("L / R travel", value:
                        report.triggerTravel.map(String.init).joined(separator: " / "))
                    LabeledContent("Battery", value:
                        report.batteryPercent.map { "\($0)%" } ?? "Unavailable")
                    LabeledContent("Charging", value: report.charging ? "Yes" : "No")
                    LabeledContent("Accelerometer", value: report.acceleration.map(String.init).joined(separator: " / "))
                    LabeledContent("Gyroscope", value: report.gyro.map(String.init).joined(separator: " / "))
                    if let rate = client.reportRate {
                        LabeledContent("USB configuration report rate", value: "\(rate)/s")
                    }
                    Text("Diagnostic USB stream only; this is not an input-to-display latency measurement.")
                        .foregroundStyle(.secondary)
                }
            }
            Section("Private settings backup") {
                Text("The backup contains calibration, configuration and device-specific pairing information. Save it only to a private location. This export does not contain every separate saved host or profile record.")
                    .foregroundStyle(.secondary)
                Button("Export verified nine-block backup") {
                    guard let snapshot = client.snapshot else { return }
                    do {
                        document = try HojaUSBBackupDocument(contents: snapshot.privateBackup)
                        exporting = true
                        exportStatus = nil
                    } catch {
                        exportStatus = "Backup failed integrity validation"
                    }
                }
                .disabled(client.snapshot == nil || client.busy)
                .fileExporter(isPresented: $exporting,
                              document: document, contentType: .data,
                              defaultFilename: "gcu-usb-private-settings.hjb2") { result in
                    switch result {
                    case .success: exportStatus = "Private backup exported"
                    case .failure: exportStatus = "Backup export failed"
                    }
                }
                if let exportStatus { Text(exportStatus) }
            }
            if let snapshot = client.snapshot {
                Section("Current controller settings") {
                    if let trigger = try? HojaFittedTriggerSnapshot(
                        archive: snapshot.privateBackup, capabilities: snapshot.device) {
                        LabeledContent("L trigger", value: trigger.left.choice.title)
                        LabeledContent("R trigger", value: trigger.right.choice.title)
                    }
                    if let deadzones = try? HojaAnalogDeadzoneSnapshot(
                        archive: snapshot.privateBackup) {
                        LabeledContent("Left stick center / edge deadzone", value:
                            String(format: "%.1f%% / %.1f%%",
                                   Double(deadzones.tenths.leftCenter) / 10,
                                   Double(deadzones.tenths.leftEdge) / 10))
                        LabeledContent("C-stick center / edge deadzone", value:
                            String(format: "%.1f%% / %.1f%%",
                                   Double(deadzones.tenths.rightCenter) / 10,
                                   Double(deadzones.tenths.rightEdge) / 10))
                    }
                    if let snapback = try? HojaSnapbackSnapshot(
                        archive: snapshot.privateBackup) {
                        LabeledContent("Left stick snapback", value: snapback.settings.left.title)
                        LabeledContent("C-stick snapback", value: snapback.settings.right.title)
                    }
                    if let curves = try? HojaAnalogCurveSnapshot(
                        archive: snapshot.privateBackup) {
                        LabeledContent("Left / C-stick response", value:
                            String(format: "%.2f / %.2f",
                                   Double(curves.curves.leftHundredths) / 100,
                                   Double(curves.curves.rightHundredths) / 100))
                    }
                    if let haptic = try? HojaHapticSnapshot(
                        archive: snapshot.privateBackup) {
                        LabeledContent("Motor strength", value: "\(haptic.settings.strength)")
                        LabeledContent("Trigger rumble", value:
                            haptic.settings.triggerRumble ? "Enabled" : "Disabled")
                    }
                    Text("Values read from the controller. Editing remains in the guarded configuration service or official HHL application.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }
}
