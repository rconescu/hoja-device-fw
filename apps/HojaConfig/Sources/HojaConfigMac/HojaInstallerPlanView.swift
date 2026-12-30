import AppKit
import HojaConfigCore
import SwiftUI
import UniformTypeIdentifiers

// The standalone kit remains usable without this app. Package plans and USB
// mode presence checks here are read-only. The guided write launcher stays
// disabled until its separate recovery gate is qualified.
struct HojaInstallerPlanView: View {
    @State private var choosingPackage = false
    @State private var package: URL?
    @State private var recentPackagePaths = HojaInstallerPackageRecents().paths
    @State private var recentPackagePath = ""
    @State private var observedVersions: [HojaObservedFirmwareHistory.Entry] = []
    @State private var pairs: [String] = []
    @State private var versionedPairs: [String: HojaFirmwarePair] = [:]
    @StateObject private var usbClient: HojaUSBReadClient
    @State private var source = ""
    @State private var target = ""
    @State private var reinstall = false
    @State private var running = false
    @State private var result = "Choose the offline enhancement package."
    @State private var verifiedPlan: HojaInstallerPlan?
    @State private var verifiedPackage: URL?
    @State private var confirmingGuidedUpdate = false
    @State private var backupDocument: HojaUSBBackupDocument?
    @State private var exportingBackup = false
    @State private var pendingBackup: Data?
    @State private var exportedCurrent: Data?
    @State private var backupStatus: String?
    @State private var awaitingPostInstall: HojaPostInstallVerification?
    @State private var verifyingPostInstall = false
    @State private var scanningUSBMode = false
    @State private var usbModePresence: HojaUSBModePresence?

    init(client: HojaUSBReadClient? = nil) {
        _usbClient = StateObject(wrappedValue: client ?? HojaUSBReadClient())
    }

    var body: some View {
        Form {
            Section("Leviathan Firmware package") {
                Button("Read connected firmware over USB") { usbClient.capture() }
                    .disabled(running || usbClient.busy)
                if usbClient.busy { ProgressView("Checking connected firmware and settings") }
                if let installed = usbClient.snapshot?.firmware {
                    LabeledContent("Leviathan Core (RP2040)", value: String(installed.rp2040))
                    LabeledContent("Leviathan Wireless (ESP32)", value:
                        "0x\(String(installed.esp32, radix: 16, uppercase: true))")
                    if !versionedPairs.isEmpty {
                        let matches = pairs.filter { versionedPairs[$0] == installed }
                        Text(matches.isEmpty ?
                             "This exact firmware pair is absent from the selected package. Choose a matching package before an update." :
                             "Matching package pair: \(matches.joined(separator: ", "))")
                            .foregroundStyle(matches.isEmpty ? .red : .secondary)
                    }
                } else {
                    Text("Connect the controller over USB to check the installed pair and export a private backup before a guided update.")
                        .foregroundStyle(.secondary)
                }
                Button("Export current nine-block settings backup") {
                    guard let snapshot = usbClient.snapshot else { return }
                    do {
                        backupDocument = try HojaUSBBackupDocument(
                            contents: snapshot.privateBackup)
                        pendingBackup = snapshot.privateBackup
                        exportingBackup = true
                        backupStatus = nil
                    } catch {
                        backupStatus = "The current settings backup did not pass integrity checks"
                    }
                }.disabled(usbClient.snapshot == nil || usbClient.busy || running)
                .fileExporter(isPresented: $exportingBackup,
                              document: backupDocument, contentType: .data,
                              defaultFilename: "gcu-firmware-preinstall-settings.hjb2") { outcome in
                    switch outcome {
                    case .success:
                        if let pendingBackup,
                           pendingBackup == usbClient.snapshot?.privateBackup {
                            exportedCurrent = pendingBackup
                            backupStatus = "Nine-block settings backup exported for this exact current state. Pairing keys and private radio records need the separate recovery kit."
                        } else {
                            exportedCurrent = nil
                            backupStatus = "Controller state changed; read and export a fresh backup"
                        }
                    case .failure:
                        exportedCurrent = nil
                        backupStatus = "Backup export failed; guided update remains unavailable"
                    }
                    pendingBackup = nil
                }
                if let backupStatus { Text(backupStatus).foregroundStyle(.secondary) }
                if let awaitingPostInstall {
                    LabeledContent("Expected after update", value:
                        "RP2040 \(awaitingPostInstall.target.rp2040) · ESP32 0x\(String(awaitingPostInstall.target.esp32, radix: 16, uppercase: true))")
                    Button("Read USB and verify firmware and private settings") {
                        verifyingPostInstall = true
                        usbClient.capture()
                    }
                        .disabled(usbClient.busy || running)
                }
                Button("Choose offline enhancement package") { choosingPackage = true }
                    .disabled(running)
                if !HojaInstallerPlanRunner.guidedExecutionAvailable {
                    Text("Package checks are read-only. The unified installer's write path is not yet qualified, so guided installation is unavailable in this app.")
                        .foregroundStyle(.orange)
                }
                if !recentPackagePaths.isEmpty {
                    Picker("Recent verified package", selection: $recentPackagePath) {
                        Text("Choose a package").tag("")
                        ForEach(recentPackagePaths, id: \.self) { path in
                            Text(URL(fileURLWithPath: path).lastPathComponent).tag(path)
                        }
                    }
                    Button("Reopen recent package") {
                        do {
                            try selectPackage(URL(fileURLWithPath: recentPackagePath))
                            result = "Recent package selected. Reverify all checksums before an update."
                        } catch {
                            verifiedPlan = nil
                            verifiedPackage = nil
                            package = nil
                            pairs = []
                            versionedPairs = [:]
                            result = "Recent package is missing or changed; choose a valid offline folder"
                        }
                    }.disabled(running || recentPackagePath.isEmpty)
                }
                if !observedVersions.isEmpty {
                    DisclosureGroup("Firmware pairs previously read from this controller") {
                        ForEach(observedVersions.indices, id: \.self) { index in
                            let entry = observedVersions[index]
                            let available = pairs.first(where: {
                                versionedPairs[$0] == entry.pair
                            })
                            HStack {
                                VStack(alignment: .leading) {
                                    Text("RP2040 \(entry.rp2040) · ESP32 0x\(String(entry.esp32, radix: 16, uppercase: true))")
                                    Text("Read over USB \(entry.observedAt.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let available {
                                    Button("Select package pair") { target = available }
                                        .disabled(running)
                                } else {
                                    Text("Not in this package")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        Text("This is local readback history, not an installation receipt. Reverify the package and current controller before any update.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let package { Text(package.lastPathComponent) }
                if !pairs.isEmpty {
                    Picker("Current firmware pair", selection: $source) {
                        if source.isEmpty {
                            Text("Connected pair is not in this package").tag("")
                        }
                        ForEach(pairs, id: \.self) { Text($0).tag($0) }
                    }
                    .disabled(usbClient.snapshot != nil && source.isEmpty)
                    Picker("Requested firmware pair", selection: $target) {
                        ForEach(pairs, id: \.self) { Text($0).tag($0) }
                    }
                    if source.isEmpty {
                        Text("Choose a package containing the connected RP2040 and ESP32 versions before planning an update.")
                            .foregroundStyle(.red)
                    } else if source == target {
                        Toggle("Plan reinstall of both processors", isOn: $reinstall)
                        Text(reinstall ?
                             "A newly packaged updater will show deliberate writes of both verified images and recovery stages. Older packages reject this request. Installation remains blocked until independent recovery is qualified and separately authorized." :
                             "This selects the installed pair for a read-only check. No image rewrite is planned.")
                            .foregroundStyle(reinstall ? .orange : .secondary)
                    }
                    Text("Confirm the current firmware pair before continuing.")
                        .foregroundStyle(.secondary)
                    Button("Verify package and show read-only plan") { runPlan() }
                        .disabled(running || source.isEmpty)
                    Button("Open Leviathan Updater in Terminal") {
                        confirmingGuidedUpdate = true
                    }.disabled(!guidedUpdateReady)
                }
                DisclosureGroup("How the guided update works") {
                    Text("Read the connected pair and export its nine-block settings backup. Pairing keys and private radio records require the separate recovery kit. Verify the package without writing. The guided launcher remains unavailable while the unified installer's execution gate is closed. A separately qualified owner package may provide an authorized installation route. A nonbooting application may still require physical ROM access; the app cannot guarantee closed-case recovery.")
                        .foregroundStyle(.secondary)
                }
            }
            Section("Plan result") {
                if running { ProgressView("Checking offline package") }
                Text(result).textSelection(.enabled)
                    .font(.system(.body, design: .monospaced))
            }
            Section("Leviathan Recovery") {
                Button("Check USB operating or update mode (read only)") { scanUSBMode() }
                    .disabled(scanningUSBMode || running || usbClient.busy)
                if scanningUSBMode { ProgressView("Checking USB device names") }
                if let usbModePresence {
                    Text(usbModePresence.guidance)
                        .foregroundStyle(usbModePresence == .updater ? .orange : .secondary)
                }
                Button("Show Leviathan Recovery kit in Finder") {
                    guard let kit = package?.deletingLastPathComponent()
                        .appendingPathComponent("GCU-R4K-Recovery", isDirectory: true),
                          isDirectory(kit) else {
                        result = "Recovery kit is missing beside the enhancement package"
                        return
                    }
                    NSWorkspace.shared.open(kit)
                }.disabled(package == nil || running)
                Button("Open Leviathan Recovery in Terminal") { openRecoveryMenu() }
                    .disabled(package == nil || running)
                Text("The recovery kit works without this app.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 640, minHeight: 460)
        .alert("Open guided firmware update?", isPresented: $confirmingGuidedUpdate) {
            Button("Open Terminal") { openGuidedUpdate() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Terminal will rerun package checks and show a read-only plan first. Firmware writes require UPDATE and later processor-specific confirmations in the standalone installer.")
        }
        .fileImporter(isPresented: $choosingPackage, allowedContentTypes: [.folder],
                      allowsMultipleSelection: false) { selection in
            do {
                guard let url = try selection.get().first else {
                    throw HojaProtocolError.invalidState
                }
                try selectPackage(url)
                result = "Package selected. Run the read-only verification plan."
            } catch {
                package = nil
                verifiedPackage = nil
                verifiedPlan = nil
                pairs = []
                versionedPairs = [:]
                result = "Package selection failed; choose the standalone GCU-R4K enhancement folder"
            }
        }
        .onReceive(usbClient.$snapshot) { snapshot in
            if let snapshot {
                observedVersions = (try? HojaObservedFirmwareHistory()
                    .record(privateBackup: snapshot.privateBackup)) ?? []
            } else {
                observedVersions = []
            }
            exportedCurrent = nil
            backupStatus = nil
            if verifyingPostInstall, let expected = awaitingPostInstall,
               let snapshot {
                do {
                    switch try expected.verify(postInstallBackup: snapshot.privateBackup) {
                    case .verified:
                        result = "Post-install USB readback matches both processors, this controller, and all nine private settings blocks."
                        awaitingPostInstall = nil
                    case .firmwareMismatch(let observed):
                        result = "Requested firmware pair is not installed (found RP2040 \(observed.rp2040), ESP32 0x\(String(observed.esp32, radix: 16, uppercase: true))). Inspect Terminal before another attempt."
                    case .differentController:
                        result = "A different controller is connected. Reconnect the original controller before verifying the update."
                    case .settingsChanged(let blocks):
                        result = "Firmware matches, but private settings changed in: \(blocks.map { String(describing: $0) }.joined(separator: ", ")). Preserve the pre-install backup and investigate before using restore."
                    }
                } catch {
                    result = "Post-install readback could not be verified. Preserve the private backup and inspect the controller before another update."
                }
                verifyingPostInstall = false
            }
            guard let pair = snapshot?.firmware, !pairs.isEmpty else { return }
            source = HojaInstallerPlan.suggestedSource(
                pairs, versions: versionedPairs, connected: pair) ?? ""
            verifiedPlan = nil
            verifiedPackage = nil
        }
        .onReceive(usbClient.$status) { status in
            if verifyingPostInstall && !usbClient.busy && usbClient.snapshot == nil {
                verifyingPostInstall = false
                result = "Post-install USB verification did not complete: \(status)"
            }
        }
    }

    private func selectPackage(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard isDirectory(url),
              isRegularFile(url.appendingPathComponent("Installer.command")),
              isRegularFile(url.appendingPathComponent("compatibility.json")) else {
            throw HojaProtocolError.invalidState
        }
        let manifest = try Data(contentsOf: url.appendingPathComponent("compatibility.json"))
        let names = try HojaInstallerPlan.availablePairs(in: manifest)
        let versions = try HojaInstallerPlan.versionedPairs(in: manifest)
        package = url
        verifiedPackage = nil
        verifiedPlan = nil
        pairs = names
        versionedPairs = versions
        let installed = usbClient.snapshot?.firmware
        source = HojaInstallerPlan.suggestedSource(
            names, versions: versions, connected: installed) ?? ""
        target = names.first(where: { $0 != source }) ?? names[0]
        reinstall = false
    }

    private func isDirectory(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else {
            return false
        }
        return values.isDirectory == true && values.isSymbolicLink != true
    }

    private func isRegularFile(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else {
            return false
        }
        return values.isRegularFile == true && values.isSymbolicLink != true
    }

    private var guidedUpdateReady: Bool {
        guard HojaInstallerPlanRunner.guidedExecutionAvailable,
              !running, let package, package == verifiedPackage,
              let verifiedPlan, verifiedPlan.source == source,
              verifiedPlan.target == target,
              verifiedPlan.reinstall == (source == target && reinstall),
              verifiedPlan.requestsFirmwareChange else { return false }
        guard HojaInstallerPlan.sourceMatchesConnected(
            source, versions: versionedPairs,
            connected: usbClient.snapshot?.firmware) else { return false }
        guard let exportedCurrent, let snapshot = usbClient.snapshot,
              exportedCurrent == snapshot.privateBackup else { return false }
        return HojaInstallerPlanRunner.isTrustedGuidedLauncher(package: package)
    }

    private func openGuidedUpdate() {
        guard guidedUpdateReady, let package else {
            result = "Reverify the selected package and pair before opening the update"
            return
        }
        let scoped = package.startAccessingSecurityScopedResource()
        defer { if scoped { package.stopAccessingSecurityScopedResource() } }
        let launcher = package.appendingPathComponent("GuidedUpdate.command")
        if NSWorkspace.shared.open(launcher) {
            if let snapshot = usbClient.snapshot, let pair = versionedPairs[target] {
                awaitingPostInstall = try? HojaPostInstallVerification(
                    sourceBackup: snapshot.privateBackup, target: pair)
            }
            result = "Guided update opened in Terminal. Follow its checks there, then return for USB version readback."
        } else {
            result = "Terminal did not open the guided update; use the package's GuidedUpdate.command directly."
        }
    }

    private func openRecoveryMenu() {
        guard let package else { return }
        let kit = package.deletingLastPathComponent()
            .appendingPathComponent("GCU-R4K-Recovery", isDirectory: true)
        guard isDirectory(kit),
              HojaInstallerPlanRunner.isTrustedRecoveryLauncher(kit: kit),
              isRegularFile(kit.appendingPathComponent("SHA256SUMS")) else {
            result = "The recovery launcher is missing or differs from the verified owner kit"
            return
        }
        let scoped = package.startAccessingSecurityScopedResource()
        defer { if scoped { package.stopAccessingSecurityScopedResource() } }
        result = NSWorkspace.shared.open(kit.appendingPathComponent("Recover.command")) ?
            "Recovery menu requested in Terminal. It verifies its kit before showing choices." :
            "Terminal did not open recovery; use the kit's Recover.command directly."
    }

    private func scanUSBMode() {
        guard !scanningUSBMode && !running && !usbClient.busy else { return }
        scanningUSBMode = true
        DispatchQueue.global(qos: .userInitiated).async {
            let presence = HojaUSBModePresence.scan()
            DispatchQueue.main.async {
                usbModePresence = presence
                scanningUSBMode = false
            }
        }
    }

    private func runPlan() {
        guard let package, let plan = try? HojaInstallerPlan(
            source: source, target: target, available: pairs,
            reinstall: source == target && reinstall),
              HojaInstallerPlan.sourceMatchesConnected(
                source, versions: versionedPairs,
                connected: usbClient.snapshot?.firmware),
              isDirectory(package),
              isRegularFile(package.appendingPathComponent("Installer.command")) else {
            result = "Read-only plan could not start; choose the package again"
            return
        }
        running = true
        verifiedPlan = nil
        verifiedPackage = nil
        result = "Checking package files and compatibility..."
        DispatchQueue.global(qos: .userInitiated).async {
            let scoped = package.startAccessingSecurityScopedResource()
            defer { if scoped { package.stopAccessingSecurityScopedResource() } }
            do {
                let check = try HojaInstallerPlanRunner.runTrusted(package: package, plan: plan)
                DispatchQueue.main.async {
                    running = false
                    if case .readOnlyPlan = check.status {
                        verifiedPlan = plan
                        verifiedPackage = package
                        try? HojaInstallerPackageRecents().rememberVerified(package)
                        recentPackagePaths = HojaInstallerPackageRecents().paths
                        recentPackagePath = package.standardizedFileURL.path
                    }
                    result = "\(check.status.summary)\n\(check.output)"
                }
            } catch {
                DispatchQueue.main.async {
                    running = false
                    result = "The offline installer could not start: \(error.localizedDescription)"
                }
            }
        }
    }
}
