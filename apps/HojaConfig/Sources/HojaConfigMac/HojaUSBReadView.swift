import HojaConfigApple
import HojaConfigCore
import SwiftUI
import UniformTypeIdentifiers

struct HojaUSBBackupDocument: FileDocument {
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

struct HojaUSBStreamTimingView: View {
    let timing: HojaUSBStreamTimingSummary

    var body: some View {
        Group {
            LabeledContent("USB receive intervals", value: "\(timing.samples) recent samples")
            LabeledContent("Median / 95th / 99th",
                           value: String(format: "%.1f / %.1f / %.1f ms",
                                         timing.medianMs, timing.p95Ms, timing.p99Ms))
            LabeledContent("Minimum / worst",
                           value: String(format: "%.1f / %.1f ms",
                                         timing.minimumMs, timing.worstMs))
            LabeledContent("Gaps over 20 ms", value: "\(timing.gapsOver20Ms)")
            if timing.samples < 100 {
                Text("Keep the input test running to collect at least 100 intervals before comparing percentiles.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("Measured at the Mac on the USB configuration stream. Includes host scheduling and does not measure controller-to-console gameplay or display latency.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct HojaUSBProfilesDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    let contents: Data

    init(contents: Data) throws {
        _ = try HojaPrivateProfilesBackup.decode(contents)
        self.contents = contents
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        _ = try HojaPrivateProfilesBackup.decode(data)
        contents = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}

struct HojaUSBStartupShortcutDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    let contents: Data

    init(contents: Data) { self.contents = contents }
    init(configuration: ReadConfiguration) throws {
        // The export is tied to a separately validated private settings
        // snapshot. Import is deliberately handled only by the guarded editor.
        throw CocoaError(.fileReadUnsupportedScheme)
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}

struct HojaUSBPortableProfileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    let contents: Data

    init(contents: Data) throws {
        _ = try HojaPortableProfilePreset.decode(contents)
        self.contents = contents
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        _ = try HojaPortableProfilePreset.decode(data)
        contents = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}

struct HojaUSBFaceSequenceDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    let contents: Data

    init(contents: Data) throws {
        _ = try HojaFaceSequenceBackup.decode(contents)
        self.contents = contents
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        _ = try HojaFaceSequenceBackup.decode(data)
        contents = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}

struct HojaUSBFaceSequenceV5Document: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    let contents: Data

    init(contents: Data) throws {
        _ = try HojaFaceSequenceV5Backup.decode(contents)
        self.contents = contents
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        _ = try HojaFaceSequenceV5Backup.decode(data)
        contents = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}

struct HojaGripTraceDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let contents: Data

    init(trace: HojaGripTrace) throws {
        contents = try trace.redactedJSON()
    }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents,
              let json = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              json["kind"] as? String == "volatile-gcu-grip-trace" else {
            throw CocoaError(.fileReadCorruptFile)
        }
        contents = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}

private struct HojaUSBFaceDraftStep: Identifiable {
    let id = UUID()
    var faceMask: Int
    var durationMs: Int
}

struct HojaUSBReadView: View {
    private var faceModeHelp: String {
        client.snapshot?.device.dpadMacrosOtherModes == true
            ? "V3/V4 face and D-pad sequences also work in GameCube, Slippi, SNES, XInput and Steam Input modes. Shoulder and trigger outputs remain Switch-only because their slots differ by mode. System and recovery controls cannot be automated."
            : client.snapshot?.device.faceMacrosOtherModes == true
            ? "Face-only V3 recordings and V4 face-button sequences also work in GameCube, Slippi, SNES, XInput and Steam Input modes. D-pad and shoulder triggers, and non-face outputs, remain Switch-only. System and recovery controls cannot be automated."
            : "Extended outputs work only in Switch mode. HOME, Power, Plus, Minus, Capture and recovery controls cannot be automated. A manual non-trigger press cancels the sequence."
    }
    @StateObject private var client: HojaUSBReadClient
    @Binding private var studioSelection: GCUVisualControl?
    private let controllerAction: HojaConfigPage?
    init(client: HojaUSBReadClient,
         studioSelection: Binding<GCUVisualControl?> = .constant(nil),
         controllerAction: HojaConfigPage? = nil) {
        _client = StateObject(wrappedValue: client)
        _studioSelection = studioSelection
        self.controllerAction = controllerAction
    }
    init() {
        _client = StateObject(wrappedValue: HojaUSBReadClient())
        _studioSelection = .constant(nil)
        controllerAction = nil
    }
    @State private var document: HojaUSBBackupDocument?
    @State private var exporting = false
    @State private var pendingBackup: Data?
    @State private var exportStatus: String?
    @State private var exportedCurrent: Data?
    @State private var importing = false
    @State private var importedTarget: Data?
    @State private var changedBlocks: [HojaConfigBlock] = []
    @State private var confirmingRestore = false
    @State private var pendingEditTarget: Data?
    @State private var pendingEditName = ""
    @State private var confirmingSettingsEdit = false
    @State private var confirmingMapperReset = false
    @State private var mapperResetMode: HojaRemapMode = .switchPro
    @State private var confirmingIMUCalibration = false
    @State private var confirmingStickCalibration = false
    @State private var confirmingTriggerCalibration = false
    @State private var profileSwitchTarget = 0
    @State private var requestedUSBMode: HojaUSBManageableMode = .steam
    @State private var confirmingUSBModeSwitch = false
    @State private var confirmingProfileSwitch = false
    @State private var profileRenameTarget = 0
    @State private var profileRenameName = ""
    @State private var confirmingProfileRename = false
    @State private var profileCopySource = 1
    @State private var confirmingProfileCopy = false
    @State private var traceDocument: HojaGripTraceDocument?
    @State private var exportingTrace = false
    @State private var traceExportStatus: String?
    @State private var profilesDocument: HojaUSBProfilesDocument?
    @State private var exportingProfiles = false
    @State private var profilesExportStatus: String?
    @State private var faceSequenceDocument: HojaUSBFaceSequenceDocument?
    @State private var exportingFaceSequences = false
    @State private var faceSequenceExportStatus: String?
    @State private var faceSequenceV5Document: HojaUSBFaceSequenceV5Document?
    @State private var exportingFaceSequencesV5 = false
    @State private var faceSequenceV5ExportStatus: String?
    @State private var exportedCurrentV5: Data?
    @State private var importingFaceSequencesV5 = false
    @State private var importedV5Record: HojaV5MacroRecord?
    @State private var importedV5Archive: Data?
    @State private var pendingV5Record: HojaV5MacroRecord?
    @State private var pendingV5MigrationRecord: HojaV5MacroRecord?
    @State private var pendingV5RestoreArchive: Data?
    @State private var confirmingV5Edit = false
    @State private var confirmingV5Migration = false
    @State private var exportedCurrentFaces: Data?
    @State private var faceProfile = 1
    @State private var loadedFaceProfile: Int?
    @State private var faceEnabled = false
    @State private var faceExtended = false
    @State private var faceSingleTrigger = false
    @State private var faceButtonTrigger = false
    @State private var faceTriggerMask = 3
    @State private var faceDraftSteps = [HojaUSBFaceDraftStep(faceMask: 1, durationMs: 100)]
    @State private var confirmingFaceSequenceEdit = false
    @State private var exportedCurrentProfiles: Data?
    @State private var startupShortcutDocument: HojaUSBStartupShortcutDocument?
    @State private var exportingStartupShortcut = false
    @State private var importingStartupShortcut = false
    @State private var exportedStartupShortcut: Data?
    @State private var startupShortcutStatus: String?
    @State private var startupShortcutChoices = [Int](repeating: 0, count: 5)
    @State private var confirmingStartupShortcutEdit = false
    @State private var importingProfiles = false
    @State private var importedProfiles: Data?
    @State private var preparedProfileTarget: Data?
    @State private var preparedProfileDestination: Int?
    @State private var profileSourceChoice = 0
    @State private var profileRestoreChoice = 1
    @State private var confirmingProfileRestore = false
    @State private var portableDocument: HojaUSBPortableProfileDocument?
    @State private var exportingPortablePreset = false
    @State private var importingPortablePreset = false
    @State private var importedPortablePreset: Data?
    @State private var portableSourceChoice = 0
    @State private var portableDestinationChoice = 1
    @State private var portableIncludeMappings = false
    @State private var selectedHostChoice = -1
    @State private var confirmingHostSelection = false
    @State private var hostEditSlot = 0
    @State private var hostTypeChoice = 0
    @State private var hostWakeChoice = 0
    @State private var hostProfileChoice = 0
    @State private var hostPriorityChoice = 0
    @State private var pendingHostMetadata: HojaUSBHostMetadataChange?
    @State private var confirmingHostMetadata = false
    @State private var pendingLegacyForget: HojaLegacyHost?
    @State private var confirmingLegacyForget = false
    @State private var selectedFocusedInput = -1
    @State private var previewModeChoice = -1

    private func loadHostEdit(_ hosts: [HojaConsoleHostInfo]?, slot: Int) {
        guard let hosts, hosts.indices.contains(slot) else { return }
        let host = hosts[slot]
        hostTypeChoice = Int(host.consoleType ?? 0)
        hostWakeChoice = host.consoleType == 2 ? Int(host.wake ?? 0) : 0
        hostProfileChoice = Int(host.profile ?? 0)
        hostPriorityChoice = Int(host.priority ?? 0)
    }

    private var canStartStickCalibration: Bool {
        guard let current = exportedCurrent,
              current == client.snapshot?.privateBackup,
              let hardware = client.hardwareDetails,
              hardware.inputs.contains(where: { $0.type == 3 }) else { return false }
        return (try? HojaStickCalibration(currentArchive: current)) != nil
    }

    private var canStartTriggerCalibration: Bool {
        guard let current = exportedCurrent,
              current == client.snapshot?.privateBackup,
              let hardware = client.hardwareDetails,
              [11, 13].allSatisfy({ code in
                  hardware.inputs.contains(where: { $0.code == code && $0.type == 2 })
              }) else { return false }
        return (try? HojaTriggerCalibration(currentArchive: current)) != nil
    }

    private var supportedV5Modes: Set<HojaV5Mode> {
        guard let device = client.snapshot?.device,
              let hardware = client.hardwareDetails else { return [] }
        return Set(HojaV5Mode.allCases.filter {
            $0.isSupported(device: device, hardware: hardware)
        })
    }

    private func faceDraftValue() -> HojaFaceSequenceValue? {
        let steps = faceEnabled ? faceDraftSteps.map {
            HojaFaceSequenceStep(outputMask: UInt16($0.faceMask),
                                 durationMs: UInt16($0.durationMs))
        } : []
        let value = HojaFaceSequenceValue(
            triggerMask: faceEnabled ? UInt8(faceTriggerMask) : 0, steps: steps,
            extended: faceEnabled && faceExtended,
            singleTrigger: faceEnabled && faceSingleTrigger,
            buttonTrigger: faceEnabled && faceButtonTrigger)
        guard (try? value.encode(profile: UInt8(faceProfile))) != nil else { return nil }
        return value
    }

    private func faceChordName(_ mask: Int) -> String {
        ["A", "B", "X", "Y"].enumerated().compactMap {
            mask & (1 << $0.offset) != 0 ? $0.element : nil
        }.joined(separator: " + ")
    }

    private func startupShortcutDraft(_ current: HojaStartupProfiles) -> HojaStartupProfiles? {
        guard startupShortcutChoices.count == 5 else { return nil }
        do {
            var next = current
            for direction in 0..<4 {
                next = try next.replacing(direction: direction,
                                          target: startupShortcutChoices[direction] == 0 ? nil :
                                              startupShortcutChoices[direction] - 1)
            }
            if current.wireVersion == 2 {
                next = try next.replacingCaptureOnly(
                    target: startupShortcutChoices[4] == 0 ? nil :
                        startupShortcutChoices[4] - 1)
            }
            return next
        } catch { return nil }
    }

    private var startupShortcutSection: some View {
        Section("Startup profile shortcuts") {
            Button("Read startup shortcuts") { client.readStartupProfiles() }
                .disabled(client.snapshot == nil || client.busy || client.monitoring ||
                          client.restoring || client.guidingCalibration)
            if let current = client.startupProfiles,
               let snapshot = client.snapshot {
                ForEach(0..<(current.wireVersion == 2 ? 5 : 4), id: \.self) { index in
                    Picker(index == 4 ? "Capture + Power" :
                           "Capture + \(["Up", "Right", "Down", "Left"][index]) + Power",
                           selection: $startupShortcutChoices[index]) {
                        Text("Off").tag(0)
                        ForEach(1...4, id: \.self) { slot in
                            Text("Profile \(slot)").tag(slot)
                        }
                    }
                }
                Button("Export current shortcut backup") {
                    guard exportedCurrent == snapshot.privateBackup,
                          let bound = try? HojaBoundConfigurationBackup.decode(snapshot.privateBackup) else {
                        startupShortcutStatus = "Export the matching private settings backup first"
                        return
                    }
                    let archive = HojaStartupProfilesBackup.encode(settings: current, bound: bound)
                    startupShortcutDocument = HojaUSBStartupShortcutDocument(contents: archive)
                    exportingStartupShortcut = true
                }
                .disabled(exportedCurrent != snapshot.privateBackup || client.busy)
                .fileExporter(isPresented: $exportingStartupShortcut,
                              document: startupShortcutDocument, contentType: .data,
                              defaultFilename: "leviathan-startup-shortcuts.gcsc") { outcome in
                    if case .success = outcome,
                       let archive = startupShortcutDocument?.contents,
                       client.startupProfiles == current,
                       client.snapshot?.privateBackup == snapshot.privateBackup {
                        exportedStartupShortcut = archive
                        startupShortcutStatus = "Current shortcuts exported privately"
                    } else {
                        exportedStartupShortcut = nil
                        startupShortcutStatus = "Shortcut export canceled or controller state changed"
                    }
                }
                Button("Choose previous shortcut backup") {
                    importingStartupShortcut = true
                }
                .disabled(exportedCurrent != snapshot.privateBackup ||
                          exportedStartupShortcut == nil || client.busy)
                if let draft = startupShortcutDraft(current) {
                    Button("Save startup shortcuts") { confirmingStartupShortcutEdit = true }
                        .disabled(client.busy || client.monitoring || client.restoring ||
                                  exportedCurrent != snapshot.privateBackup ||
                                  exportedStartupShortcut == nil || draft == current)
                }
                Text("Optional firmware only. Capture is the physical button, not a remappable gameplay input. Bootloader, recovery and mode chords keep priority. The current installed firmware may not support this editor.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let startupShortcutStatus { Text(startupShortcutStatus) }
        }
    }

    private func canPrepareEdit(_ snapshot: HojaUSBReadSnapshot) -> Bool {
        exportedCurrent == snapshot.privateBackup &&
        !client.restoring && !client.monitoring && !client.calibratingIMU &&
        !client.testingHaptic && !client.guidingCalibration && !client.busy
    }

    @ViewBuilder
    private func perModeMapping(_ snapshot: HojaUSBReadSnapshot,
                                hardware: HojaUSBHardwareDetails) -> some View {
        HojaUSBPerModeMappingView(
            snapshot: snapshot, hardware: hardware,
            preferredPhysicalCode: studioSelection?.gcuConfigurationInputCode,
            canPrepare: canPrepareEdit(snapshot),
            onTarget: { name, target in
                pendingEditName = name
                pendingEditTarget = target
                confirmingSettingsEdit = true
            }, onReset: { mode in
                mapperResetMode = mode
                confirmingMapperReset = true
            })
            .id(snapshot.privateBackup)
    }

    private var guidedCalibrationSection: some View {
        Section("Stick and trigger calibration") {
            if client.guidingCalibration {
                Text(client.guidedKind == .sticks ?
                     "Roll both sticks around their outer edges three times." :
                     "Fully squeeze and release both analog triggers three times.")
                Button("Finish, check and save calibration") {
                    client.finishGuidedCalibration()
                }.disabled(!client.canFinishGuidedCalibration)
                Button("Abandon without saving") {
                    client.abandonGuidedCalibration()
                }.disabled(!client.canFinishGuidedCalibration)
                if client.finishingGuidedCalibration {
                    ProgressView("Checking calibration and persistent settings")
                }
                Text("Keep the USB cable attached. If you abandon or disconnect, power cycle the controller before another attempt.")
                    .foregroundStyle(.secondary)
            } else {
                Button("Start both-stick calibration") {
                    confirmingStickCalibration = true
                }.disabled(!canStartStickCalibration || client.busy || client.monitoring ||
                           client.restoring || client.calibratingIMU || client.testingHaptic)
                Button("Start both-trigger calibration") {
                    confirmingTriggerCalibration = true
                }.disabled(!canStartTriggerCalibration || client.busy || client.monitoring ||
                           client.restoring || client.calibratingIMU || client.testingHaptic)
                Text("Export the current private backup first. The app keeps one USB connection open from Start through Finish and verifies the saved result before displaying it.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var privateBackupSection: some View {
        Section("Private settings backup") {
            Text("The backup contains calibration, configuration and saved host addresses. Save it privately. It does not contain the separate Switch link key, radio bond, native Switch 2 pairing record, or every saved host and profile record.")
                .foregroundStyle(.secondary)
            Button("Export verified nine-block backup") {
                guard let snapshot = client.snapshot else { return }
                do {
                    document = try HojaUSBBackupDocument(contents: snapshot.privateBackup)
                    pendingBackup = snapshot.privateBackup
                    exporting = true
                    exportStatus = nil
                } catch {
                    exportStatus = "Backup failed integrity validation"
                }
            }
            .disabled(client.snapshot == nil || client.busy || client.restoring ||
                      client.calibratingIMU || client.testingHaptic || client.guidingCalibration)
            .fileExporter(isPresented: $exporting,
                          document: document, contentType: .data,
                          defaultFilename: "gcu-usb-private-settings.hjb2") { result in
                switch result {
                case .success:
                    if let pendingBackup,
                       pendingBackup == client.snapshot?.privateBackup {
                        exportedCurrent = pendingBackup
                        exportStatus = "Private backup exported"
                    } else {
                        exportedCurrent = nil
                        exportStatus = "Controller state changed; read and export a fresh backup"
                    }
                case .failure:
                    exportedCurrent = nil
                    exportStatus = "Backup export failed"
                }
                pendingBackup = nil
            }
            if let exportStatus { Text(exportStatus) }
        }
    }

    @ViewBuilder
    private func notchSettings(_ snapshot: HojaUSBReadSnapshot) -> some View {
        HojaUSBNotchSettingsView(
            snapshot: snapshot, preferRightStick: studioSelection == .cStick,
            canPrepare: canPrepareEdit(snapshot),
            onTarget: { name, target in
                pendingEditName = name
                pendingEditTarget = target
                confirmingSettingsEdit = true
            })
            .id(snapshot.privateBackup)
    }

    var body: some View {
        Form {
            Section("Connected controller") {
                Text("Read the controller through its manufacturer USB configuration interface. Reading and live monitoring do not change persistent settings. A separate, confirmed restore action is available below.")
                    .foregroundStyle(.secondary)
                Button("Read Leviathan over USB") { client.capture() }
                    .disabled(client.busy || client.monitoring || client.restoring || client.calibratingIMU || client.testingHaptic || client.guidingCalibration || client.readingHardware)
                if client.busy { ProgressView("Reading two complete settings passes") }
                Text(client.status)
                if let snapshot = client.snapshot {
                    LabeledContent("RP2040", value: String(snapshot.firmware.rp2040))
                    LabeledContent("ESP32", value: "0x\(String(snapshot.firmware.esp32, radix: 16, uppercase: true))")
                    LabeledContent("Fitted trigger choices", value: snapshot.device.mechanicalTriggers ? "Supported" : "Unavailable")
                    LabeledContent("Stick axis inversion", value: snapshot.analog.invertAllowed ? "Supported" : "Unavailable")
                }
            }
            if let snapshot = client.snapshot {
                if controllerAction == .controls || controllerAction == .sticks {
                    privateBackupSection
                }
                if controllerAction == .controls {
                    if let hardware = client.hardwareDetails {
                        perModeMapping(snapshot, hardware: hardware)
                    } else {
                        Section("Selected control mapping") {
                            Text("Read installed hardware capabilities to edit this control's per-mode mapping.")
                            Button("Read installed hardware capabilities") {
                                client.readHardwareDetails()
                            }.disabled(client.busy || client.monitoring || client.restoring ||
                                       client.readingHardware)
                        }
                    }
                } else if controllerAction == .sticks {
                    guidedCalibrationSection
                    HojaUSBQuickSettings(
                        snapshot: snapshot, hardware: client.hardwareDetails,
                        canPrepare: canPrepareEdit(snapshot),
                        onTarget: { name, target in
                            pendingEditName = name
                            pendingEditTarget = target
                            confirmingSettingsEdit = true
                        })
                        .id(snapshot.privateBackup)
                    if studioSelection == nil || studioSelection == .leftStick ||
                       studioSelection == .cStick {
                        notchSettings(snapshot)
                    }
                }
            }
            Section("Hardware inventory") {
                Button("Read installed hardware capabilities") {
                    client.readHardwareDetails()
                }.disabled(client.busy || client.monitoring || client.restoring || client.calibratingIMU || client.testingHaptic || client.guidingCalibration || client.readingHardware)
                if client.readingHardware { ProgressView("Reading hardware blocks") }
                if let details = client.hardwareDetails {
                    LabeledContent("Battery pack", value:
                        "\(details.batteryCapacityMAh) mAh · \(details.batteryPart)")
                    LabeledContent("Power management", value:
                        "\(details.pmicPart) · \(details.pmicDescription)")
                    LabeledContent("Fuel gauge", value:
                        "\(details.fuelGaugePart) · \(details.fuelGaugeDescription)")
                    LabeledContent("Motion", value:
                        "Gyro \(details.gyro ? "yes" : "no") · Accelerometer \(details.accelerometer ? "yes" : "no")")
                    LabeledContent("Vibration", value:
                        "HD \(details.hapticHD ? "yes" : "no") · standard \(details.hapticSD ? "yes" : "no")")
                    LabeledContent("Radio", value:
                        "Classic \(details.bluetoothClassic ? "yes" : "no") · BLE \(details.bluetoothLE ? "yes" : "no")")
                    LabeledContent("Radio module", value: details.wirelessPart)
                    LabeledContent("Radio status", value: details.wirelessStatusDescription)
                    if details.externalRadioUpdateSupported {
                        LabeledContent("Radio firmware", value:
                            details.radioVersion == 0 ? "Not reported" :
                                "0x\(String(details.radioVersion, radix: 16, uppercase: true))")
                    }
                    LabeledContent("Other links", value:
                        "Dongle \(details.dongle ? "yes" : "no") · Wii \(details.wii ? "yes" : "no")")
                    LabeledContent("RGB groups", value:
                        details.rgbGroups.joined(separator: ", "))
                    LabeledContent("Player indicator group", value:
                        details.playerLEDGroupName)
                    DisclosureGroup("\(details.inputs.count) detected input channels") {
                        ForEach(Array(details.inputs.enumerated()), id: \.offset) { _, input in
                            LabeledContent(input.name, value:
                                "\(input.typeDescription) · RGB group \(input.rgbGroup)")
                        }
                    }
                }
            }
            Section("On-controller profiles") {
                Button("Read profile names and active slot") { client.readProfileInfo() }
                    .disabled(client.busy || client.monitoring || client.restoring ||
                              client.calibratingIMU || client.testingHaptic ||
                              client.guidingCalibration || client.readingHardware)
                Button("Read all saved profiles") { client.exportSavedProfiles() }
                    .disabled(client.snapshot == nil || client.busy || client.monitoring ||
                              client.restoring || client.calibratingIMU ||
                              client.testingHaptic || client.guidingCalibration ||
                              client.readingHardware)
                if let archive = client.savedProfilesArchive {
                    Button("Export private four-profile backup") {
                        do {
                            profilesDocument = try HojaUSBProfilesDocument(contents: archive)
                            exportingProfiles = true
                            profilesExportStatus = nil
                        } catch {
                            profilesExportStatus = "Saved profile archive failed integrity validation"
                        }
                    }
                    .fileExporter(isPresented: $exportingProfiles,
                                  document: profilesDocument, contentType: .data,
                                  defaultFilename: "gcu-usb-private-profiles.hjpf") { outcome in
                        switch outcome {
                        case .success:
                            exportedCurrentProfiles = archive == client.savedProfilesArchive ? archive : nil
                            profilesExportStatus = exportedCurrentProfiles == nil ?
                                "Controller state changed; read profiles again" :
                                "Private profiles exported"
                        case .failure:
                            exportedCurrentProfiles = nil
                            profilesExportStatus = "Private profiles export failed"
                        }
                    }
                    Text("Owner-private file. Requires compatible optional firmware; no profile is switched or changed.")
                        .font(.caption).foregroundStyle(.secondary)
                    if let info = client.profileInfo,
                       exportedCurrentProfiles == archive,
                       exportedCurrent == client.snapshot?.privateBackup {
                        if let hardware = client.hardwareDetails {
                            Picker("Portable preset source", selection: $portableSourceChoice) {
                                ForEach(0..<4, id: \.self) { index in
                                    Text("Slot \(index + 1) · \(info.names[index])").tag(index)
                                }
                            }
                            Toggle("Include fitted control mappings", isOn: $portableIncludeMappings)
                                .disabled(client.busy)
                            Button("Export portable profile preset") {
                                do {
                                    guard let device = client.snapshot?.device else {
                                        throw HojaProtocolError.invalidState
                                    }
                                    let data = try HojaPortableProfilePreset.export(
                                        current: archive, source: UInt8(portableSourceChoice),
                                        hardware: hardware, device: device,
                                        includeMappings: portableIncludeMappings)
                                    portableDocument = try HojaUSBPortableProfileDocument(contents: data)
                                    exportingPortablePreset = true
                                    profilesExportStatus = nil
                                } catch {
                                    profilesExportStatus = "Portable preset needs a supported saved-profile layout and values"
                                }
                            }.disabled(client.busy)
                            .fileExporter(isPresented: $exportingPortablePreset,
                                          document: portableDocument, contentType: .data,
                                          defaultFilename: portableIncludeMappings ?
                                              "leviathan-portable-profile-mappings.hjpp" :
                                              "leviathan-portable-appearance-feel.hjpp") { outcome in
                                if case .failure = outcome {
                                    profilesExportStatus = "Portable preset export failed"
                                }
                            }
                            Button("Choose portable preset from another compatible controller") {
                                importingPortablePreset = true
                            }.disabled(client.busy)
                            if let importedPortablePreset {
                                if let preset = try? HojaPortableProfilePreset.decode(importedPortablePreset) {
                                    Text(preset.includesMappings ?
                                         "Includes compatible fitted control mappings" :
                                         "Appearance and feel only; mappings stay local")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Picker("Inactive preset destination", selection: $portableDestinationChoice) {
                                    ForEach((0..<4).filter { $0 != info.active }, id: \.self) { index in
                                        Text("Slot \(index + 1) · \(info.names[index])").tag(index)
                                    }
                                }
                                .onChange(of: portableDestinationChoice) { _, _ in
                                    preparedProfileTarget = nil
                                    preparedProfileDestination = nil
                                }
                                Button("Prepare portable preset restore") {
                                    do {
                                        guard portableDestinationChoice != info.active else {
                                            throw HojaProtocolError.invalidState
                                        }
                                        preparedProfileTarget = try HojaPortableProfilePreset
                                            .decode(importedPortablePreset).targetArchive(
                                                current: archive,
                                                destination: UInt8(portableDestinationChoice),
                                                hardware: hardware,
                                                device: client.snapshot?.device)
                                        profileRestoreChoice = portableDestinationChoice
                                        preparedProfileDestination = portableDestinationChoice
                                        profilesExportStatus = "Portable preset ready for inactive-slot review"
                                    } catch {
                                        preparedProfileTarget = nil
                                        preparedProfileDestination = nil
                                        profilesExportStatus = "Preset is incompatible, invalid, or makes no change"
                                    }
                                }.disabled(client.busy)
                                if preparedProfileTarget != nil {
                                    Button("Restore prepared inactive preset") {
                                        confirmingProfileRestore = true
                                    }.disabled(client.busy)
                                }
                            }
                        } else {
                            Text("Read hardware blocks before portable preset exchange")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Text("Portable presets copy tuning, motion, vibration and six RGB colors. The optional mapping file also copies fitted controls on matching hardware and firmware, preserving recovery controls. Calibration, pairing and slot names stay on the destination. The full private backup stays device-bound.")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Choose previous four-profile backup") {
                            importingProfiles = true
                        }.disabled(client.busy)
                        Button("Use current profiles as copy source") {
                            importedProfiles = archive
                            preparedProfileTarget = nil
                            profilesExportStatus = "Current exported profiles selected; choose a source and inactive destination"
                        }.disabled(client.busy)
                        if importedProfiles != nil {
                            Picker("Source slot", selection: $profileSourceChoice) {
                                ForEach(0..<4, id: \.self) { index in
                                    Text("Slot \(index + 1)").tag(index)
                                }
                            }
                            .onChange(of: profileSourceChoice) { _, _ in
                                preparedProfileTarget = nil
                                preparedProfileDestination = nil
                            }
                            Picker("Inactive destination slot", selection: $profileRestoreChoice) {
                                ForEach((0..<4).filter { $0 != info.active }, id: \.self) { index in
                                    Text("Slot \(index + 1) · \(info.names[index])").tag(index)
                                }
                            }
                            .onChange(of: profileRestoreChoice) { _, _ in
                                preparedProfileTarget = nil
                                preparedProfileDestination = nil
                            }
                            Button("Prepare inactive profile copy or restore") {
                                do {
                                    guard let importedProfiles else {
                                        throw HojaProtocolError.invalidState
                                    }
                                    preparedProfileTarget = try HojaPrivateProfilesBackup.importTarget(
                                        imported: importedProfiles, current: archive,
                                        source: UInt8(profileSourceChoice),
                                        destination: UInt8(profileRestoreChoice))
                                    preparedProfileDestination = profileRestoreChoice
                                    profilesExportStatus = "One inactive slot is ready for review"
                                } catch {
                                    preparedProfileTarget = nil
                                    preparedProfileDestination = nil
                                    profilesExportStatus = "No valid change for this inactive slot"
                                }
                            }.disabled(client.busy)
                            if preparedProfileTarget != nil {
                                Button("Restore selected inactive profile") {
                                    confirmingProfileRestore = true
                                }.disabled(client.busy)
                            }
                        }
                        Text("A lost restore reply has an uncertain result. Read fresh backups before any retry.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let profilesExportStatus { Text(profilesExportStatus) }
                if let profiles = client.profileInfo {
                    ForEach(Array(profiles.names.enumerated()), id: \.offset) { index, name in
                        LabeledContent("Slot \(index + 1)", value:
                            "\(name.isEmpty ? "Unnamed" : name)\(index == profiles.active ? " · active" : "")")
                    }
                    Picker("Activate profile", selection: $profileSwitchTarget) {
                        ForEach(0..<profiles.names.count, id: \.self) { index in
                            Text("\(index + 1) · \(profiles.names[index])").tag(index)
                        }
                    }
                    Button("Switch to selected profile") { confirmingProfileSwitch = true }
                        .disabled(exportedCurrent != client.snapshot?.privateBackup ||
                                  profileSwitchTarget == profiles.active || client.busy ||
                                  client.monitoring || client.restoring || client.guidingCalibration)
                    Picker("Rename profile", selection: $profileRenameTarget) {
                        ForEach(0..<profiles.names.count, id: \.self) { index in
                            Text("\(index + 1) · \(profiles.names[index])").tag(index)
                        }
                    }
                    .onChange(of: profileRenameTarget) { _, index in
                        if profiles.names.indices.contains(index) {
                            profileRenameName = profiles.names[index]
                        }
                    }
                    TextField("Profile name", text: $profileRenameName)
                        .textFieldStyle(.roundedBorder)
                    Button("Rename selected profile") { confirmingProfileRename = true }
                        .disabled(exportedCurrent != client.snapshot?.privateBackup ||
                                  client.busy || client.monitoring || client.restoring ||
                                  client.guidingCalibration ||
                                  (try? HojaUSBProfileRenameWorkflow.request(
                                    target: profileRenameTarget,
                                    name: profileRenameName)) == nil ||
                                  profiles.names[profileRenameTarget] == profileRenameName)
                    Picker("Copy from", selection: $profileCopySource) {
                        ForEach(0..<profiles.names.count, id: \.self) { index in
                            Text("\(index + 1) · \(profiles.names[index])").tag(index)
                        }
                    }
                    Button("Copy into active profile") { confirmingProfileCopy = true }
                        .disabled(exportedCurrent != client.snapshot?.privateBackup ||
                                  profileCopySource == profiles.active || client.busy ||
                                  client.monitoring || client.restoring ||
                                  client.guidingCalibration)
                }
                Text("Export the current private backup before switching, renaming or copying. The manufacturer USB copy command replaces only the active backed-up slot. Compatible optional firmware can copy into an inactive slot through guarded profile restore.")
                    .foregroundStyle(.secondary)
            }
            startupShortcutSection
            Section("Face sequences") {
                Button("Read optional face sequences") { client.readFaceSequences() }
                    .disabled(client.snapshot == nil || client.busy || client.monitoring ||
                              client.restoring || client.calibratingIMU || client.testingHaptic ||
                              client.guidingCalibration || client.readingHardware)
                if let archive = client.faceSequenceArchive,
                   let saved = try? HojaFaceSequenceBackup.decode(archive) {
                    ForEach(0..<saved.replies.count, id: \.self) { index in
                        let value = saved.replies[index].value
                        LabeledContent("Profile \(index + 1)", value: value.steps.isEmpty ?
                            "Ordinary input" : "\(value.steps.count) timed steps · \(value.steps.reduce(0) { $0 + Int($1.durationMs) }) ms")
                    }
                    Button("Export private face-sequence backup") {
                        do {
                            faceSequenceDocument = try HojaUSBFaceSequenceDocument(contents: archive)
                            faceSequenceExportStatus = nil
                            exportingFaceSequences = true
                        } catch {
                            faceSequenceExportStatus = "Face-sequence archive failed integrity validation"
                        }
                    }
                    .fileExporter(isPresented: $exportingFaceSequences,
                                  document: faceSequenceDocument, contentType: .data,
                                  defaultFilename: "gcu-usb-face-sequences.gcsq") { outcome in
                        switch outcome {
                        case .success:
                            exportedCurrentFaces = archive == client.faceSequenceArchive ? archive : nil
                            faceSequenceExportStatus = exportedCurrentFaces == nil ?
                                "Controller state changed; read sequences again" :
                                "Private face sequences exported"
                        case .failure:
                            exportedCurrentFaces = nil
                            faceSequenceExportStatus = "Face-sequence export failed"
                        }
                    }
                    Button("Check first V5 migration (read only)") {
                        guard let settings = exportedCurrent,
                              let legacy = exportedCurrentFaces else { return }
                        client.probeFaceSequenceV5Migration(
                            exportedSettings: settings,
                            exportedLegacyArchive: legacy)
                    }
                    .disabled(exportedCurrentFaces != archive ||
                              exportedCurrent != client.snapshot?.privateBackup ||
                              supportedV5Modes.isEmpty || client.busy ||
                              client.monitoring || client.restoring)
                    if client.faceSequenceV5MigrationReady,
                       let initial = try? HojaV5MacroRecord(
                           legacy: saved.replies.map(\.value), assignments: []) {
                        DisclosureGroup("Create first mode-specific macro") {
                            HojaV5MacroEditor(current: initial,
                                modes: HojaV5Mode.allCases.filter {
                                    supportedV5Modes.contains($0)
                                },
                                canSave: exportedCurrentFaces == archive &&
                                    exportedCurrent == client.snapshot?.privateBackup &&
                                    !client.busy && !client.monitoring && !client.restoring,
                                onSave: { candidate in
                                    guard !candidate.assignments.isEmpty else { return }
                                    pendingV5MigrationRecord = candidate
                                    confirmingV5Migration = true
                                })
                            .id(archive)
                        }
                        .confirmationDialog("Migrate saved macros to V5?",
                                            isPresented: $confirmingV5Migration) {
                            Button("Write once and verify") {
                                guard let candidate = pendingV5MigrationRecord,
                                      let settings = exportedCurrent,
                                      let legacy = exportedCurrentFaces,
                                      legacy == client.faceSequenceArchive else { return }
                                client.migrateFaceSequenceV5(target: candidate,
                                    exportedSettings: settings,
                                    exportedLegacyArchive: legacy)
                                pendingV5MigrationRecord = nil
                            }
                        } message: {
                            Text("The app rechecks the firmware, private settings and all four existing macros before one whole-record write. It verifies the new record twice. A lost reply is uncertain; reconnect and read before retrying. Restart to activate the result.")
                        }
                    }
                    Picker("Edit saved profile", selection: $faceProfile) {
                        ForEach(1..<4, id: \.self) { index in
                            Text("Profile \(index + 1)").tag(index)
                        }
                    }
                    .onChange(of: faceProfile) { _, _ in loadedFaceProfile = nil }
                    Button("Load face sequence into editor") {
                        let value = saved.replies[faceProfile].value
                        faceEnabled = !value.steps.isEmpty
                        faceExtended = value.extended
                        faceSingleTrigger = value.singleTrigger
                        faceButtonTrigger = value.buttonTrigger
                        faceTriggerMask = value.steps.isEmpty ? 3 : Int(value.triggerMask)
                        faceDraftSteps = value.steps.isEmpty ?
                            [HojaUSBFaceDraftStep(faceMask: 1, durationMs: 100)] :
                            value.steps.map { HojaUSBFaceDraftStep(
                                faceMask: Int($0.outputMask), durationMs: Int($0.durationMs)) }
                        loadedFaceProfile = faceProfile
                    }
                    if loadedFaceProfile == faceProfile {
                        Toggle("Enable face sequence", isOn: $faceEnabled)
                        if faceEnabled {
                            if saved.replies[faceProfile].protocolVersion >= 2 {
                                Toggle("Switch buttons and D-pad", isOn: $faceExtended)
                                    .onChange(of: faceExtended) { _, enabled in
                                        if !enabled {
                                            faceSingleTrigger = false
                                            faceButtonTrigger = false
                                            faceTriggerMask = 3
                                            for index in faceDraftSteps.indices {
                                                faceDraftSteps[index].faceMask &= 0x0f
                                            }
                                        }
                                    }
                                Text(faceModeHelp)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            if saved.replies[faceProfile].protocolVersion >= 3 {
                                Toggle("Assign to one face button", isOn: $faceSingleTrigger)
                                    .onChange(of: faceSingleTrigger) { _, enabled in
                                        if enabled {
                                            faceExtended = true
                                            faceButtonTrigger = false
                                            faceTriggerMask = 1
                                        } else {
                                            faceTriggerMask = 3
                                        }
                                    }
                            }
                            if saved.replies[faceProfile].protocolVersion >= 4 {
                                Toggle("Assign to one mapped button", isOn: $faceButtonTrigger)
                                    .onChange(of: faceButtonTrigger) { _, enabled in
                                        if enabled {
                                            faceExtended = true
                                            faceSingleTrigger = false
                                            faceTriggerMask = 0
                                        } else {
                                            faceTriggerMask = 3
                                        }
                                    }
                                Text(client.snapshot?.device.dpadMacrosOtherModes == true ?
                                     "A/B/X/Y and D-pad triggers work in the five compatible modes; L/R triggers remain Switch-only. Analog trigger stages and system buttons remain unassigned." :
                                     "A/B/X/Y, D-pad and L/R are Switch button triggers on this firmware. Analog trigger stages and system buttons remain unassigned.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Picker(faceButtonTrigger ? "Hold mapped button" :
                                   faceSingleTrigger ? "Hold face button" : "Hold two face buttons",
                                   selection: $faceTriggerMask) {
                                ForEach(faceButtonTrigger ? Array(0..<10) :
                                        faceSingleTrigger ? [1, 2, 4, 8] : [3, 5, 6, 9, 10, 12],
                                        id: \.self) { mask in
                                    Text(faceButtonTrigger ?
                                         ["A", "B", "X", "Y", "↑", "↓", "←", "→", "L", "R"][mask] :
                                         faceChordName(mask)).tag(mask)
                                }
                            }
                            ForEach($faceDraftSteps) { $step in
                                let number = (faceDraftSteps.firstIndex { $0.id == step.id } ?? 0) + 1
                                HojaFaceStepEditor(number: number,
                                                   faceMask: $step.faceMask,
                                                   durationMs: $step.durationMs,
                                                   extended: faceExtended,
                                                   canRemove: faceDraftSteps.count > 1,
                                                   canMoveUp: number > 1,
                                                   canMoveDown: number < faceDraftSteps.count,
                                                   onRemove: {
                                                       faceDraftSteps.removeAll { $0.id == step.id }
                                                   }, onMoveUp: {
                                                       guard let index = faceDraftSteps.firstIndex(where: { $0.id == step.id }),
                                                             index > 0 else { return }
                                                       faceDraftSteps.swapAt(index, index - 1)
                                                   }, onMoveDown: {
                                                       guard let index = faceDraftSteps.firstIndex(where: { $0.id == step.id }),
                                                             index + 1 < faceDraftSteps.count else { return }
                                                       faceDraftSteps.swapAt(index, index + 1)
                                                   })
                            }
                            HojaFaceSequenceTimeline(steps: faceDraftSteps.map {
                                (mask: $0.faceMask, durationMs: $0.durationMs)
                            })
                            Button("Add pause step") {
                                faceDraftSteps.append(HojaUSBFaceDraftStep(faceMask: 0,
                                                                           durationMs: 100))
                            }.disabled(faceDraftSteps.count >= HojaFaceSequence.maximumSteps)
                            Text("\(faceDraftSteps.reduce(0) { $0 + $1.durationMs }) / 2000 ms")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        let candidate = faceDraftValue()
                        Button("Save and verify face sequence") {
                            confirmingFaceSequenceEdit = true
                        }
                        .disabled(candidate == nil ||
                                  candidate == saved.replies[faceProfile].value ||
                                  exportedCurrentFaces != archive ||
                                  exportedCurrent != client.snapshot?.privateBackup ||
                                  client.busy || client.monitoring || client.restoring)
                        .confirmationDialog("Save face sequence on the controller?",
                                            isPresented: $confirmingFaceSequenceEdit) {
                            Button("Write once and verify") {
                                guard let candidate = faceDraftValue(),
                                      let settings = exportedCurrent,
                                      let faces = exportedCurrentFaces else { return }
                                client.updateFaceSequence(profile: UInt8(faceProfile),
                                    value: candidate, exportedSettings: settings,
                                    exportedFaceArchive: faces)
                            }
                        } message: {
                            Text("This changes persistent automation in one saved profile. The app rechecks both private backups, writes once and requires two matching readbacks. An uncertain result must be read before retrying.")
                        }
                    }
                }
                if let faceSequenceExportStatus { Text(faceSequenceExportStatus) }
                Button("Read V5 mode-specific macros") { client.readFaceSequencesV5() }
                    .disabled(client.snapshot == nil || client.busy || client.monitoring ||
                              client.restoring || client.calibratingIMU || client.testingHaptic ||
                              client.guidingCalibration || client.readingHardware)
                if let archive = client.faceSequenceV5Archive,
                   let saved = try? HojaFaceSequenceV5Backup.decode(archive) {
                    LabeledContent("V5 assignments", value: "\(saved.record[152]) saved")
                    Button("Export private V5 backup") {
                        do {
                            faceSequenceV5Document = try .init(contents: archive)
                            faceSequenceV5ExportStatus = nil
                            exportingFaceSequencesV5 = true
                        } catch {
                            faceSequenceV5ExportStatus = "V5 archive failed integrity validation"
                        }
                    }
                    .fileExporter(isPresented: $exportingFaceSequencesV5,
                                  document: faceSequenceV5Document, contentType: .data,
                                  defaultFilename: "leviathan-mode-macros.h5sq") { outcome in
                        switch outcome {
                        case .success:
                            exportedCurrentV5 = archive == client.faceSequenceV5Archive ? archive : nil
                            faceSequenceV5ExportStatus = exportedCurrentV5 == nil ?
                                "Controller state changed; read the V5 record again" :
                                "Private V5 macro archive exported"
                        case .failure:
                            exportedCurrentV5 = nil
                            faceSequenceV5ExportStatus = "V5 export failed"
                        }
                    }
                    if let record = try? HojaV5MacroRecord.decode(saved.record) {
                        let availableModes = HojaV5Mode.allCases.filter {
                            supportedV5Modes.contains($0)
                        }
                        HojaV5MacroEditor(current: record,
                            modes: availableModes,
                            canSave: !availableModes.isEmpty &&
                                exportedCurrentV5 == archive &&
                                exportedCurrent == client.snapshot?.privateBackup &&
                                record.assignments.allSatisfy {
                                    availableModes.contains($0.mode)
                                } &&
                                !client.busy && !client.monitoring && !client.restoring,
                            onSave: { candidate in
                                pendingV5Record = candidate
                                pendingV5RestoreArchive = nil
                                confirmingV5Edit = true
                            })
                        .id(archive)
                        .confirmationDialog("Save mode-specific macro record?",
                                            isPresented: $confirmingV5Edit) {
                            Button("Write once and verify") {
                                guard let settings = exportedCurrent,
                                      let exported = exportedCurrentV5,
                                      exported == client.faceSequenceV5Archive else { return }
                                if let prior = pendingV5RestoreArchive,
                                   prior == importedV5Archive {
                                    client.restoreFaceSequenceV5(importedArchive: prior,
                                        exportedSettings: settings,
                                        exportedV5Archive: exported)
                                } else if let candidate = pendingV5Record {
                                    client.updateFaceSequenceV5(target: candidate,
                                        exportedSettings: settings,
                                        exportedV5Archive: exported)
                                }
                                pendingV5Record = nil
                                pendingV5RestoreArchive = nil
                            }
                        } message: {
                            Text("This replaces the whole persistent macro record, including legacy face sequences if restoring an archive. Fresh device-bound settings and V5 exports are required. The app writes once, verifies twice and never retries an uncertain result. Restart to activate the change.")
                        }
                        if !record.assignments.allSatisfy({ availableModes.contains($0.mode) }) {
                            Text("A stored macro uses a mode unavailable on this hardware. Editing is disabled; the private export remains available.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Button("Import previous V5 backup for review") {
                            importingFaceSequencesV5 = true
                        }
                        .disabled(exportedCurrentV5 != archive ||
                                  exportedCurrent != client.snapshot?.privateBackup ||
                                  availableModes.isEmpty ||
                                  client.busy || client.restoring)
                        if let importedV5Record {
                            Text("Imported record: \(importedV5Record.assignments.count) mode-specific assignments. The four legacy sequences will also be replaced.")
                                .font(.caption).foregroundStyle(.secondary)
                            Button("Review whole-record restore") {
                                pendingV5Record = nil
                                pendingV5RestoreArchive = importedV5Archive
                                confirmingV5Edit = true
                            }
                            .disabled(exportedCurrentV5 != archive ||
                                      exportedCurrent != client.snapshot?.privateBackup ||
                                      availableModes.isEmpty ||
                                      client.busy || client.restoring)
                            Text("Restoring replaces all mode-specific assignments and the four legacy face sequences. Review the saved changes before confirming.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if let faceSequenceV5ExportStatus { Text(faceSequenceV5ExportStatus) }
                Text("V5 mode-specific macros require opt-in firmware. Older firmware is read-only; V5 changes require both private exports and explicit confirmation.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Optional firmware only. Export both private backups before a saved edit. Profile 1 remains ordinary input; system buttons cannot be automated.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Saved consoles") {
                if let backup = client.snapshot?.privateBackup,
                   let legacy = try? HojaLegacyHostStatus(archive: backup) {
                    LabeledContent("Switch legacy address", value:
                        legacy.switchAddressSaved ? "Saved · bond unverified" : "Not saved")
                    LabeledContent("Steam address", value:
                        legacy.steamAddressSaved ? "Saved · bond unverified" : "Not saved")
                    if client.hardwareDetails?.wii == true {
                        LabeledContent("Wii address", value:
                            legacy.wiiAddressSaved ? "Saved · bond unverified" : "Not saved")
                    }
                    if client.hardwareDetails?.dongle == true {
                        LabeledContent("Dongle address", value:
                            client.hardwareDetails?.dongleAddressSaved == true ?
                                "Saved · link unverified" : "Not saved")
                    }
                    Text("The nine-block settings export does not back up radio bonds or the separate Switch pairing key. Use the independent private recovery kit for full pairing preservation.")
                        .font(.caption).foregroundStyle(.secondary)
                    if client.hardwareDetails?.hostForget == true {
                        ForEach(HojaLegacyHost.allCases, id: \.rawValue) { host in
                            let saved = host == .switchPro ? legacy.switchAddressSaved :
                                host == .steam ? legacy.steamAddressSaved :
                                host == .wii ? legacy.wiiAddressSaved :
                                client.hardwareDetails?.dongleAddressSaved == true
                            if saved && (host != .wii || client.hardwareDetails?.wii == true) &&
                               (host != .dongle || client.hardwareDetails?.dongle == true) {
                                Button("Forget \(host.title) host…") {
                                    pendingLegacyForget = host
                                    confirmingLegacyForget = true
                                }
                                .disabled(client.busy || client.monitoring || client.restoring ||
                                          exportedCurrent != backup)
                            }
                        }
                    }
                }
                Button("Read saved console metadata") { client.readSavedHosts() }
                    .disabled(client.busy || client.monitoring || client.restoring ||
                              client.calibratingIMU || client.testingHaptic ||
                              client.guidingCalibration || client.readingHardware)
                if let hosts = client.savedHosts {
                    if hosts.isEmpty { Text("No saved console slots") }
                    ForEach(hosts, id: \.index) { host in
                        LabeledContent("Slot \(Int(host.index) + 1)", value:
                            "\(host.consoleType == 2 ? "Switch 2" : host.consoleType == 1 ? "Switch 1" : "Unconfirmed") · wake \(host.wake == 2 ? "Switch 2" : host.wake == 1 ? "Switch 1 setting" : "off") · profile \(Int(host.profile ?? 0) + 1) · priority \(host.priority ?? 0)")
                    }
                    if !hosts.isEmpty {
                        Picker("Next wireless connection", selection: $selectedHostChoice) {
                            Text("Automatic").tag(-1)
                            ForEach(hosts, id: \.index) { host in
                                Text("Saved slot \(Int(host.index) + 1)").tag(Int(host.index))
                            }
                        }
                        Button("Save next-connection choice") {
                            confirmingHostSelection = true
                        }
                        .disabled(client.busy || exportedCurrent != client.snapshot?.privateBackup ||
                                  selectedHostChoice == Int(hosts[0].selected) ||
                                  (selectedHostChoice < 0 && hosts[0].selected == 0xFF))
                        Text("Only the next-connection choice changes. The pairing bond, console identity and wake strategy stay as read.")
                            .font(.caption).foregroundStyle(.secondary)
                        if client.hostMetadataSupported {
                            Picker("Console slot", selection: $hostEditSlot) {
                                ForEach(hosts, id: \.index) { host in
                                    Text("Saved slot \(Int(host.index) + 1)").tag(Int(host.index))
                                }
                            }
                            Picker("Console", selection: $hostTypeChoice) {
                                Text("Unconfirmed").tag(0)
                                Text("Switch 1").tag(1)
                                Text("Switch 2").tag(2)
                            }
                            Picker("Wake", selection: $hostWakeChoice) {
                                Text("Off").tag(0)
                                if hostTypeChoice == 2 { Text("Switch 2").tag(2) }
                            }
                            .disabled(hostTypeChoice != 2)
                            Button("Save console and wake choice") {
                                pendingHostMetadata = .classification(
                                    index: UInt8(hostEditSlot), consoleType: UInt8(hostTypeChoice),
                                    wake: UInt8(hostTypeChoice == 2 ? hostWakeChoice : 0))
                                confirmingHostMetadata = true
                            }
                            .disabled(client.busy || exportedCurrent != client.snapshot?.privateBackup ||
                                      !hosts.indices.contains(hostEditSlot) ||
                                      (hosts[hostEditSlot].consoleType == UInt8(hostTypeChoice) &&
                                       hosts[hostEditSlot].wake == UInt8(hostTypeChoice == 2 ? hostWakeChoice : 0)))
                            Picker("Associated profile", selection: $hostProfileChoice) {
                                ForEach(0..<4) { profile in
                                    Text("Profile \(profile + 1)").tag(profile)
                                }
                            }
                            Button("Save profile association") {
                                pendingHostMetadata = .profile(index: UInt8(hostEditSlot),
                                                               profile: UInt8(hostProfileChoice))
                                confirmingHostMetadata = true
                            }
                            .disabled(client.busy || exportedCurrent != client.snapshot?.privateBackup ||
                                      !hosts.indices.contains(hostEditSlot) ||
                                      hosts[hostEditSlot].profile == UInt8(hostProfileChoice))
                            Picker("Connection priority", selection: $hostPriorityChoice) {
                                ForEach(0..<4) { priority in
                                    Text("Priority \(priority)").tag(priority)
                                }
                            }
                            Button("Save connection priority") {
                                pendingHostMetadata = .priority(index: UInt8(hostEditSlot),
                                                                priority: UInt8(hostPriorityChoice))
                                confirmingHostMetadata = true
                            }
                            .disabled(client.busy || exportedCurrent != client.snapshot?.privateBackup ||
                                      !hosts.indices.contains(hostEditSlot) ||
                                      hosts[hostEditSlot].priority == UInt8(hostPriorityChoice))
                            Text("Owner-set console type is not proof of native pairing. Switch 1 wake is unavailable in this firmware. Clearing a conflicting verified console type requires a separate confirmed save.")
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text("This firmware does not expose the optional USB console editor. Saved consoles are read-only here.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Text("Console addresses and pairing keys are hidden from this view and exports.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Live input") {
                if let snapshot = client.snapshot,
                   let hardware = client.hardwareDetails {
                    Picker("Mapping preview", selection: $previewModeChoice) {
                        Text("Physical input").tag(-1)
                        ForEach(HojaRemapMode.allCases.filter {
                            $0.isSupported(device: snapshot.device, hardware: hardware)
                        }) { mode in
                            Text(mode.title).tag(mode.rawValue)
                        }
                    }.disabled(client.monitoring)
                    Text("Mode preview needs newer firmware with a confirmed stop command. Older firmware keeps the physical input test; no settings are saved by a preview.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let hardware = client.hardwareDetails {
                    let analogInputs = hardware.inputs.filter { $0.type == 2 || $0.type == 3 }
                    if !analogInputs.isEmpty {
                        Picker("Precise analog input", selection: $selectedFocusedInput) {
                            Text("None").tag(-1)
                            ForEach(analogInputs, id: \.code) { input in
                                Text(input.name.isEmpty ? "Input \(input.code)" : input.name)
                                    .tag(input.code)
                            }
                        }.disabled(client.monitoring || previewModeChoice >= 0)
                    }
                }
                Button("Start USB input test") {
                    let fitted = client.hardwareDetails?.inputs.contains {
                        $0.code == selectedFocusedInput && ($0.type == 2 || $0.type == 3)
                    } ?? false
                    let preview = HojaRemapMode.allCases.first {
                        $0.rawValue == previewModeChoice
                    }
                    client.monitorInputs(
                        focusedInputCode: preview == nil && fitted ? selectedFocusedInput : nil,
                        previewMode: preview)
                }
                .disabled(client.busy || client.monitoring || client.restoring || client.calibratingIMU || client.testingHaptic || client.guidingCalibration || client.readingHardware)
                if client.monitoring {
                    ProgressView("Listening to controller inputs")
                    Button("Stop input test") { client.stopInputMonitor() }
                }
                if let mode = client.monitoredPreviewMode {
                    Text("Temporary \(mode.title) output preview. Physical button highlights are paused; stopping restores physical input reporting.")
                        .font(.caption).foregroundStyle(.orange)
                }
                if let report = client.liveInput {
                    let pressed = client.monitoredPreviewMode.map { mode in
                        mode.previewOutputNames(in: client.liveRawInput)
                    } ?? client.liveRawInput?.pressedInputs ?? []
                    LabeledContent(client.monitoredPreviewMode == nil ? "Pressed controls" : "Mapped outputs", value:
                        pressed.isEmpty ? "None" : pressed.joined(separator: ", "))
                    if client.monitoredPreviewMode == nil {
                    LabeledContent("L / R travel", value:
                        client.liveRawInput?.triggerTravel.map(String.init).joined(separator: " / ") ?? "Unavailable")
                    if let focusedCode = client.monitoredFocusCode,
                       let focused = client.liveRawInput?.focusedValue,
                       let input = client.hardwareDetails?.inputs.first(where: { $0.code == focusedCode }) {
                        LabeledContent("\(input.name) precise travel", value:
                            "\(focused) / 4095\(client.liveRawInput?.focusedPressed == true ? " · pressed" : "")")
                    }
                    }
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
                if let timing = client.streamTiming {
                    HojaUSBStreamTimingView(timing: timing)
                }
                if let sticks = client.liveStickInput {
                    HojaStickTravelPlot(report: sticks)
                }
            }
            Section("Controller runtime status") {
                Button("Read manufacturer runtime status") { client.readGamepadRuntime() }
                    .disabled(client.busy || client.monitoring || client.restoring ||
                              client.calibratingIMU || client.testingHaptic ||
                              client.guidingCalibration || client.readingHardware)
                if let runtime = client.gamepadRuntime {
                    LabeledContent("Transport", value: runtime.transportName)
                    LabeledContent("Mode", value: runtime.modeName)
                    LabeledContent("Inputs held", value: runtime.inputsHeld ? "Yes" : "No")
                    LabeledContent("Tournament lock", value:
                        runtime.tournamentLock ? "On" : "Off")
                    LabeledContent("Reports sent", value:
                        "\(runtime.reportsPerSecond)/s since previous status read")
                    if runtime.transport == 3,
                       HojaUSBManageableMode(rawValue: UInt8(bitPattern: runtime.mode)) != nil {
                        Picker("Temporary USB identity", selection: $requestedUSBMode) {
                            ForEach(HojaUSBManageableMode.allCases, id: \.self) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        Button("Switch USB mode") { confirmingUSBModeSwitch = true }
                            .disabled(client.busy || client.monitoring || client.restoring ||
                                      client.calibratingIMU || client.testingHaptic ||
                                      client.guidingCalibration || client.readingHardware ||
                                      runtime.mode == Int8(requestedUSBMode.rawValue))
                        Text("Temporary until unplugged. The app checks the same controller and settings after USB reconnects; pairing and saved defaults are unchanged.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text("Read twice at least one second apart for a useful rate. This counts reports in the current USB-accessible mode; it does not measure radio gameplay delivery or input-to-display latency.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Volatile wake and disconnect trace") {
                Button("Read diagnostic RAM trace") { client.readGripTrace() }
                    .disabled(client.busy || client.monitoring || client.restoring ||
                              client.calibratingIMU || client.testingHaptic ||
                              client.guidingCalibration || client.readingHardware)
                if let trace = client.gripTrace {
                    LabeledContent("Retained events", value: "\(trace.events.count) of 16")
                    ForEach(Array(trace.events.enumerated()), id: \.offset) { _, event in
                        LabeledContent(event.label, value:
                            "\(event.timeMicroseconds) µs · detail \(event.detail) · status \(event.aux)")
                    }
                    Button("Export redacted trace") {
                        do {
                            traceDocument = try HojaGripTraceDocument(trace: trace)
                            exportingTrace = true
                            traceExportStatus = nil
                        } catch {
                            traceExportStatus = "Trace export could not be prepared"
                        }
                    }
                    .fileExporter(isPresented: $exportingTrace, document: traceDocument,
                                  contentType: .json,
                                  defaultFilename: "gcu-volatile-wake-trace.json") { outcome in
                        switch outcome {
                        case .success: traceExportStatus = "Trace exported"
                        case .failure: traceExportStatus = "Trace export failed"
                        }
                    }
                }
                if let traceExportStatus { Text(traceExportStatus) }
                Text("Available only on diagnostic firmware. This short RAM history can survive a software reset but is cleared by a full battery shutdown. It is not a persistent reset log.")
                    .foregroundStyle(.secondary)
            }
            Section("Vibration test") {
                Button("Pulse installed motor once") { client.testHaptic() }
                    .disabled(client.hardwareDetails?.hapticHD != true &&
                              client.hardwareDetails?.hapticSD != true ||
                              client.busy || client.monitoring || client.restoring ||
                              client.calibratingIMU || client.testingHaptic || client.guidingCalibration || client.readingHardware)
                if client.testingHaptic { ProgressView("Waiting for motor test acknowledgement") }
                Text("One short manufacturer test pulse; no configuration is saved.")
                    .foregroundStyle(.secondary)
            }
            if controllerAction != .controls && controllerAction != .sticks {
                privateBackupSection
            }
            Section("Motion calibration") {
                Text("Place the controller still on a table. Export the current private backup first. The firmware measures gyro offsets; the app checks the changed bytes and saves once.")
                    .foregroundStyle(.secondary)
                Button("Calibrate stationary motion sensors") {
                    confirmingIMUCalibration = true
                }
                .disabled(exportedCurrent == nil ||
                          exportedCurrent != client.snapshot?.privateBackup ||
                          client.hardwareDetails?.gyro != true ||
                          client.busy || client.monitoring || client.restoring ||
                          client.calibratingIMU || client.testingHaptic || client.guidingCalibration || client.readingHardware)
                if client.calibratingIMU { ProgressView("Calibrating and checking motion offsets") }
            }
            if controllerAction != .sticks || studioSelection == nil {
                guidedCalibrationSection
            }
            Section("Restore saved settings") {
                Text("Choose a prior backup from this same controller and firmware pair. The app rechecks every current settings block, stages only changed manufacturer blocks, saves once, then reads everything twice. A disconnect during the write has an uncertain outcome; read current settings before any retry.")
                    .foregroundStyle(.secondary)
                Button("Choose previous private backup") { importing = true }
                    .disabled(exportedCurrent == nil || client.restoring || client.calibratingIMU || client.testingHaptic || client.guidingCalibration || client.busy)
                if !changedBlocks.isEmpty {
                    Text("Changed blocks: \(changedBlocks.map { String(describing: $0) }.joined(separator: ", "))")
                    Button("Restore selected settings backup") { confirmingRestore = true }
                        .disabled(client.restoring || client.calibratingIMU || client.testingHaptic || client.guidingCalibration || client.busy ||
                                  exportedCurrent != client.snapshot?.privateBackup ||
                                  importedTarget == nil)
                }
                if client.restoring { ProgressView("Restoring and verifying settings") }
                Text("This restores configuration and calibration. It does not install firmware or replace the standalone recovery kit.")
                    .foregroundStyle(.secondary)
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
                    Text("Values read from the controller. Use Vibration below to prepare a guarded change, then confirm and verify it before saving.")
                        .foregroundStyle(.secondary)
                }
                if controllerAction != .sticks {
                    HojaUSBQuickSettings(
                        snapshot: snapshot, hardware: client.hardwareDetails,
                        canPrepare: canPrepareEdit(snapshot),
                        onTarget: { name, target in
                            pendingEditName = name
                            pendingEditTarget = target
                            confirmingSettingsEdit = true
                        })
                        .id(snapshot.privateBackup)
                    notchSettings(snapshot)
                }
                HojaUSBSwitchMappingView(
                    snapshot: snapshot,
                    canPrepare: exportedCurrent == snapshot.privateBackup &&
                                !client.restoring && !client.monitoring && !client.calibratingIMU && !client.testingHaptic && !client.guidingCalibration && !client.busy,
                    onTarget: { name, target in
                        pendingEditName = name
                        pendingEditTarget = target
                        confirmingSettingsEdit = true
                    })
                    .id(snapshot.privateBackup)
                HojaUSBMotionSettingsView(
                    snapshot: snapshot,
                    canPrepare: exportedCurrent == snapshot.privateBackup &&
                                !client.restoring && !client.monitoring && !client.calibratingIMU && !client.testingHaptic && !client.guidingCalibration && !client.busy,
                    onTarget: { name, target in
                        pendingEditName = name
                        pendingEditTarget = target
                        confirmingSettingsEdit = true
                    })
                    .id(snapshot.privateBackup)
                if let hardware = client.hardwareDetails,
                   controllerAction != .controls {
                    perModeMapping(snapshot, hardware: hardware)
                }
            }
        }
        .formStyle(.grouped)
        .onReceive(client.$snapshot) { _ in
            exportedCurrent = nil
            importedTarget = nil
            changedBlocks = []
            pendingEditTarget = nil
            exportedCurrentProfiles = nil
            exportedStartupShortcut = nil
            importedProfiles = nil
            preparedProfileTarget = nil
        }
        .onReceive(client.$startupProfiles) { value in
            exportedStartupShortcut = nil
            guard let value else { return }
            startupShortcutChoices = (0..<4).map {
                (value.target(for: $0) ?? -1) + 1
            } + [(value.captureOnlyTarget ?? -1) + 1]
        }
        .onChange(of: studioSelection) { _, control in
            guard let code = control?.gcuConfigurationInputCode,
                  client.hardwareDetails?.inputs.contains(where: {
                      $0.code == code && ($0.type == 2 || $0.type == 3)
                  }) == true else {
                selectedFocusedInput = -1
                return
            }
            selectedFocusedInput = code
        }
        .onReceive(client.$hardwareDetails) { hardware in
            guard let code = studioSelection?.gcuConfigurationInputCode,
                  hardware?.inputs.contains(where: {
                      $0.code == code && ($0.type == 2 || $0.type == 3)
                  }) == true else {
                selectedFocusedInput = -1
                return
            }
            selectedFocusedInput = code
        }
        .onReceive(client.$savedProfilesArchive) { _ in
            exportedCurrentProfiles = nil
            importedProfiles = nil
            preparedProfileTarget = nil
        }
        .onReceive(client.$faceSequenceArchive) { _ in
            faceSequenceDocument = nil
            faceSequenceExportStatus = nil
            exportedCurrentFaces = nil
            loadedFaceProfile = nil
            pendingV5MigrationRecord = nil
        }
        .onReceive(client.$faceSequenceV5Archive) { _ in
            faceSequenceV5Document = nil
            faceSequenceV5ExportStatus = nil
            exportedCurrentV5 = nil
            pendingV5Record = nil
            pendingV5RestoreArchive = nil
            importedV5Record = nil
            importedV5Archive = nil
        }
        .onReceive(client.$profileInfo) { info in
            if let info {
                profileSwitchTarget = info.active
                profileRenameTarget = info.active
                profileRenameName = info.names[info.active]
                profileCopySource = (info.active + 1) % info.names.count
                profileRestoreChoice = (info.active + 1) % info.names.count
            }
        }
        .onReceive(client.$savedHosts) { hosts in
            if let current = hosts?.first?.selected {
                selectedHostChoice = current == 0xFF ? -1 : Int(current)
                loadHostEdit(hosts, slot: hostEditSlot)
            }
        }
        .onChange(of: hostEditSlot) { _, slot in
            loadHostEdit(client.savedHosts, slot: slot)
        }
        .onChange(of: hostTypeChoice) { _, type in
            if type != 2 { hostWakeChoice = 0 }
        }
        .confirmationDialog("Save saved-console metadata?",
                            isPresented: $confirmingHostMetadata) {
            Button("Recheck, save once and verify") {
                guard let change = pendingHostMetadata,
                      let settings = exportedCurrent,
                      settings == client.snapshot?.privateBackup,
                      client.hostMetadataSupported else { return }
                client.editSavedHost(change, exportedSettings: settings)
                pendingHostMetadata = nil
            }
        } message: {
            Text("The app rechecks firmware, the private settings backup and saved hosts before one address-guarded metadata write. If acknowledgement is lost, reconnect and read again before retrying. Pairing keys are unchanged.")
        }
        .confirmationDialog("Forget this saved wireless host?",
                            isPresented: $confirmingLegacyForget) {
            Button("Forget \(pendingLegacyForget?.title ?? "host") and verify", role: .destructive) {
                guard let host = pendingLegacyForget,
                      let current = exportedCurrent,
                      current == client.snapshot?.privateBackup else { return }
                client.forgetLegacyHost(host, exportedCurrentArchive: current)
                pendingLegacyForget = nil
            }
        } message: {
            if pendingLegacyForget == .dongle {
                Text("This removes the remembered dongle preference. The nine-block app backup cannot restore its address. Pair with the dongle again to save it. The app sends one command and verifies the public status; an uncertain result is never retried automatically.")
            } else {
                Text("This removes the selected saved host and may delete its radio bond and Switch pairing key. The nine-block app backup cannot restore those secrets. Pair with that host again to use it. The app sends one command and verifies the stored address; an uncertain result is never retried automatically.")
            }
        }
        .confirmationDialog("Change next wireless connection?",
                            isPresented: $confirmingHostSelection) {
            Button("Recheck, save once and verify") {
                guard let settings = exportedCurrent,
                      settings == client.snapshot?.privateBackup,
                      selectedHostChoice >= -1,
                      selectedHostChoice < 4 else { return }
                client.selectSavedHost(selectedHostChoice < 0 ? 0xFF :
                    UInt8(selectedHostChoice), exportedSettings: settings)
            }
        } message: {
            Text("The app rechecks the exact firmware, private settings backup and saved-host list before writing one selection preference. A lost acknowledgement has an uncertain outcome; read the host list again before any retry.")
        }
        .confirmationDialog("Activate profile \(profileSwitchTarget + 1)?",
                            isPresented: $confirmingProfileSwitch) {
            Button("Recheck, switch once and verify") {
                guard let exportedCurrent,
                      exportedCurrent == client.snapshot?.privateBackup else { return }
                client.switchProfile(to: profileSwitchTarget,
                                     exportedCurrentArchive: exportedCurrent)
            }
        } message: {
            Text("The manufacturer saves the profile you leave. A lost acknowledgement has an uncertain result; the app will not retry automatically. Keep your exported private backup and read the controller again before another edit.")
        }
        .confirmationDialog("Save startup profile shortcuts?",
                            isPresented: $confirmingStartupShortcutEdit) {
            Button("Recheck, save once and verify") {
                guard let current = client.startupProfiles,
                      let desired = startupShortcutDraft(current),
                      let exportedCurrent, let exportedStartupShortcut,
                      exportedCurrent == client.snapshot?.privateBackup else { return }
                client.updateStartupProfiles(desired, exportedSettings: exportedCurrent,
                                             exportedShortcut: exportedStartupShortcut)
            }
        } message: {
            Text("The app requires matching private settings and shortcut exports, then checks firmware, writes once and verifies multiple readbacks. A lost acknowledgement has an uncertain result; reconnect and read before retrying.")
        }
        .confirmationDialog("Use \(requestedUSBMode.title) USB mode?",
                            isPresented: $confirmingUSBModeSwitch) {
            Button("Switch once and verify") { client.switchUSBMode(to: requestedUSBMode) }
        } message: {
            Text("This changes only the current USB connection. The app sends one manufacturer command and verifies the firmware and settings after reconnecting. If USB disappears, reconnect and read the controller; no automatic retry is sent.")
        }
        .confirmationDialog("Rename profile \(profileRenameTarget + 1)?",
                            isPresented: $confirmingProfileRename) {
            Button("Recheck, rename once and verify") {
                guard let exportedCurrent,
                      exportedCurrent == client.snapshot?.privateBackup else { return }
                client.renameProfile(at: profileRenameTarget, to: profileRenameName,
                                     exportedCurrentArchive: exportedCurrent)
            }
        } message: {
            Text("The name is stored in the controller profile record. A lost acknowledgement has an uncertain result; the app will not retry automatically. Keep your exported private backup.")
        }
        .confirmationDialog("Replace active profile from slot \(profileCopySource + 1)?",
                            isPresented: $confirmingProfileCopy) {
            Button("Recheck, copy once and verify") {
                guard let exportedCurrent,
                      exportedCurrent == client.snapshot?.privateBackup else { return }
                client.copyProfile(from: profileCopySource,
                                   intoActiveWith: exportedCurrent)
            }
        } message: {
            Text("This overwrites the active profile settings with the source profile while keeping the active name. Preserve the exported private backup. A lost acknowledgement has an uncertain result and will not be retried automatically.")
        }
        .fileImporter(isPresented: $importingFaceSequencesV5,
                      allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first,
                      let current = exportedCurrentV5,
                      current == client.faceSequenceV5Archive,
                      exportedCurrent == client.snapshot?.privateBackup,
                      !supportedV5Modes.isEmpty else {
                    throw HojaProtocolError.invalidState
                }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                guard values.isRegularFile == true,
                      let size = values.fileSize, (215...1_079).contains(size) else {
                    throw HojaProtocolError.invalidLength
                }
                let data = try Data(contentsOf: url)
                importedV5Record = try HojaFaceSequenceV5Restore.target(
                    importedArchive: data, currentArchive: current,
                    allowedModes: supportedV5Modes)
                importedV5Archive = data
                faceSequenceV5ExportStatus = "Previous V5 archive verified for this device and firmware; review before restoring"
            } catch {
                importedV5Record = nil
                importedV5Archive = nil
                faceSequenceV5ExportStatus = "Previous V5 archive is invalid, unchanged, or belongs to another controller or firmware pair"
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data],
                      allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first,
                      let current = exportedCurrent,
                      current == client.snapshot?.privateBackup else {
                    throw HojaProtocolError.invalidState
                }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                guard values.isRegularFile == true,
                      values.fileSize == HojaBoundConfigurationBackup.archiveLength else {
                    throw HojaProtocolError.invalidLength
                }
                let data = try Data(contentsOf: url)
                let restore = try HojaConfigurationRestore(
                    targetArchive: data, currentArchive: current)
                importedTarget = data
                changedBlocks = restore.changedBlocks
                exportStatus = changedBlocks.isEmpty ?
                    "This backup already matches the controller" :
                    "Previous backup verified for this controller and firmware pair"
            } catch {
                importedTarget = nil
                changedBlocks = []
                exportStatus = "Previous backup is invalid or belongs to another firmware pair or controller"
            }
        }
        .fileImporter(isPresented: $importingStartupShortcut,
                      allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first,
                      let current = client.startupProfiles,
                      let snapshot = client.snapshot,
                      exportedCurrent == snapshot.privateBackup,
                      exportedStartupShortcut != nil else {
                    throw HojaProtocolError.invalidState
                }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                guard values.isRegularFile == true, values.fileSize == 51 else {
                    throw HojaProtocolError.invalidLength
                }
                let bound = try HojaBoundConfigurationBackup.decode(snapshot.privateBackup)
                let prior = try HojaStartupProfilesBackup.decode(
                    Data(contentsOf: url), bound: bound, active: current.active,
                    wireVersion: current.wireVersion)
                startupShortcutChoices = (0..<4).map {
                    (prior.target(for: $0) ?? -1) + 1
                } + [(prior.captureOnlyTarget ?? -1) + 1]
                startupShortcutStatus = "Previous shortcuts loaded for review; no device write sent"
            } catch {
                startupShortcutStatus = "Shortcut backup is invalid or belongs to another controller, firmware, or protocol version"
            }
        }
        .fileImporter(isPresented: $importingProfiles, allowedContentTypes: [.data],
                      allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first,
                      let current = exportedCurrentProfiles,
                      current == client.savedProfilesArchive else {
                    throw HojaProtocolError.invalidState
                }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                guard values.isRegularFile == true,
                      let size = values.fileSize, size > 100 && size <= 17_000 else {
                    throw HojaProtocolError.invalidLength
                }
                let data = try Data(contentsOf: url)
                _ = try HojaPrivateProfilesBackup.changedProfiles(
                    imported: data, current: current)
                importedProfiles = data
                preparedProfileTarget = nil
                preparedProfileDestination = nil
                profilesExportStatus = "Previous profiles verified for this controller and firmware pair"
            } catch {
                importedProfiles = nil
                preparedProfileTarget = nil
                preparedProfileDestination = nil
                profilesExportStatus = "Previous profiles are invalid or belong to another controller or firmware pair"
            }
        }
        .fileImporter(isPresented: $importingPortablePreset,
                      allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first,
                      exportedCurrentProfiles == client.savedProfilesArchive,
                      exportedCurrent == client.snapshot?.privateBackup,
                      client.hardwareDetails != nil else {
                    throw HojaProtocolError.invalidState
                }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                guard values.isRegularFile == true,
                      let size = values.fileSize, (136...1_759).contains(size) else {
                    throw HojaProtocolError.invalidLength
                }
                let bytes = try Data(contentsOf: url)
                _ = try HojaPortableProfilePreset.decode(bytes)
                importedPortablePreset = bytes
                preparedProfileTarget = nil
                preparedProfileDestination = nil
                profilesExportStatus = "Portable preset loaded; choose an inactive destination"
            } catch {
                importedPortablePreset = nil
                preparedProfileTarget = nil
                preparedProfileDestination = nil
                profilesExportStatus = "Portable preset is invalid or unavailable"
            }
        }
        .confirmationDialog("Restore inactive slot \(profileRestoreChoice + 1)?",
                            isPresented: $confirmingProfileRestore) {
            Button("Recheck, restore once and verify") {
                guard let target = preparedProfileTarget,
                      let settings = exportedCurrent,
                      let profiles = exportedCurrentProfiles,
                      preparedProfileDestination == profileRestoreChoice,
                      settings == client.snapshot?.privateBackup,
                      profiles == client.savedProfilesArchive else { return }
                client.restoreSavedProfile(targetArchive: target,
                    exportedSettings: settings, exportedProfiles: profiles,
                    profile: UInt8(profileRestoreChoice))
            }
        } message: {
            Text("This overwrites one inactive saved profile. The app rechecks both private backups and the active slot before BEGIN, then verifies durable record readback. Keep both exported backups. A lost reply requires a fresh read before another action.")
        }
        .confirmationDialog("Restore \(changedBlocks.count) settings blocks?",
                            isPresented: $confirmingRestore) {
            Button("Recheck, restore once and verify") {
                guard let current = exportedCurrent, let target = importedTarget,
                      current == client.snapshot?.privateBackup else { return }
                client.restore(targetArchive: target, exportedCurrentArchive: current)
            }
        } message: {
            Text("Your freshly exported backup stays available for recovery. The app writes only changed manufacturer settings blocks. A failed or interrupted save must be inspected before retrying.")
        }
        .alert("Save \(pendingEditName) settings?",
               isPresented: $confirmingSettingsEdit) {
            Button("Recheck, save once and verify") {
                guard let current = exportedCurrent, let target = pendingEditTarget,
                      current == client.snapshot?.privateBackup else { return }
                client.restore(targetArchive: target, exportedCurrentArchive: current)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The app rechecks the private backup, writes only the changed manufacturer block, saves once, then reads every settings block twice. A failed save needs a new read before retrying.")
        }
        .confirmationDialog("Reset \(mapperResetMode.title) mapping?",
                            isPresented: $confirmingMapperReset) {
            Button("Reset this mode and verify", role: .destructive) {
                guard let current = exportedCurrent,
                      current == client.snapshot?.privateBackup else { return }
                client.resetMapping(mode: mapperResetMode,
                                    exportedCurrentArchive: current)
            }
        } message: {
            Text("Only this mode's input layout returns to the controller's defaults. The app requires your exported private backup, checks the changed bytes, saves once, and reads all settings twice. A failed save requires a fresh read before retrying.")
        }
        .confirmationDialog("Calibrate stationary motion sensors?",
                            isPresented: $confirmingIMUCalibration) {
            Button("Calibrate, save once and verify") {
                guard let current = exportedCurrent,
                      current == client.snapshot?.privateBackup else { return }
                client.calibrateIMU(exportedCurrentArchive: current)
            }
        } message: {
            Text("Keep the controller still and connected for up to 100 seconds. A disconnect or uncertain save needs a fresh settings read before any retry.")
        }
        .confirmationDialog("Start both-stick calibration?",
                            isPresented: $confirmingStickCalibration) {
            Button("Start sampling") {
                guard canStartStickCalibration, let current = exportedCurrent else { return }
                client.startGuidedCalibration(kind: .sticks,
                                              exportedCurrentArchive: current)
            }
        } message: {
            Text("Keep USB connected, then roll both sticks around their outer edges. Select Finish after three full rotations.")
        }
        .confirmationDialog("Start both-trigger calibration?",
                            isPresented: $confirmingTriggerCalibration) {
            Button("Start sampling") {
                guard canStartTriggerCalibration, let current = exportedCurrent else { return }
                client.startGuidedCalibration(kind: .triggers,
                                              exportedCurrentArchive: current)
            }
        } message: {
            Text("Keep USB connected, then fully squeeze and release both analog triggers three times. Select Finish afterward.")
        }
    }
}
