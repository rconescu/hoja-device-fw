import AppKit
import HojaConfigCore
import SwiftUI
import UniformTypeIdentifiers

// The standalone kit remains usable without this app. Plan verification runs
// here; an explicitly chosen update opens the package's interactive launcher
// in Terminal for its own ROM checks and processor write confirmations.
struct HojaInstallerPlanView: View {
    @State private var choosingPackage = false
    @State private var package: URL?
    @State private var pairs: [String] = []
    @State private var versionedPairs: [String: HojaFirmwarePair] = [:]
    @StateObject private var usbClient = HojaUSBReadClient()
    @State private var source = ""
    @State private var target = ""
    @State private var running = false
    @State private var result = "Choose the offline enhancement package."
    @State private var verifiedPlan: HojaInstallerPlan?
    @State private var verifiedPackage: URL?
    @State private var confirmingGuidedUpdate = false

    var body: some View {
        Form {
            Section("Standalone firmware package") {
                Button("Read connected firmware over USB") { usbClient.capture() }
                    .disabled(running || usbClient.busy)
                if usbClient.busy { ProgressView("Checking connected firmware and settings") }
                if let installed = usbClient.snapshot?.firmware {
                    LabeledContent("Connected RP2040", value: String(installed.rp2040))
                    LabeledContent("Connected ESP32", value:
                        "0x\(String(installed.esp32, radix: 16, uppercase: true))")
                    if !versionedPairs.isEmpty {
                        let matches = pairs.filter { versionedPairs[$0] == installed }
                        Text(matches.isEmpty ?
                             "This exact firmware pair is absent from the selected package. Choose a matching package before an update." :
                             "Matching package pair: \(matches.joined(separator: ", "))")
                            .foregroundStyle(matches.isEmpty ? .red : .secondary)
                    }
                } else {
                    Text("Connected firmware has not been checked in this session. Confirm the source pair manually if USB is unavailable.")
                        .foregroundStyle(.secondary)
                }
                Button("Choose offline enhancement package") { choosingPackage = true }
                    .disabled(running)
                if let package { Text(package.lastPathComponent) }
                if !pairs.isEmpty {
                    Picker("Current firmware pair", selection: $source) {
                        ForEach(pairs, id: \.self) { Text($0).tag($0) }
                    }
                    Picker("Requested firmware pair", selection: $target) {
                        ForEach(pairs, id: \.self) { Text($0).tag($0) }
                    }
                    Text("Confirm the current firmware pair before continuing.")
                        .foregroundStyle(.secondary)
                    Button("Verify package and show read-only plan") { runPlan() }
                        .disabled(running)
                    Button("Open guided firmware update in Terminal") {
                        confirmingGuidedUpdate = true
                    }.disabled(!guidedUpdateReady)
                }
                DisclosureGroup("How the guided update works") {
                    Text("Verify the package first. The guided launcher repeats the pair and recovery checks and asks for separate typed confirmation before either processor is written. Keep the standalone recovery kit available.")
                        .foregroundStyle(.secondary)
                }
            }
            Section("Plan result") {
                if running { ProgressView("Checking offline package") }
                Text(result).textSelection(.enabled)
                    .font(.system(.body, design: .monospaced))
            }
            Section("Independent recovery") {
                Button("Show recovery kit in Finder") {
                    guard let kit = package?.deletingLastPathComponent()
                        .appendingPathComponent("GCU-R4K-Recovery", isDirectory: true),
                          isDirectory(kit) else {
                        result = "Recovery kit is missing beside the enhancement package"
                        return
                    }
                    NSWorkspace.shared.open(kit)
                }.disabled(package == nil || running)
                Button("Open recovery menu in Terminal") { openRecoveryMenu() }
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
                source = installed.flatMap { pair in
                    names.first(where: { versions[$0] == pair })
                } ?? names[0]
                target = names.count > 1 ? names[1] : names[0]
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
            guard let pair = snapshot?.firmware,
                  let match = pairs.first(where: { versionedPairs[$0] == pair }) else { return }
            source = match
            verifiedPlan = nil
            verifiedPackage = nil
        }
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
        guard !running, let package, package == verifiedPackage,
              let verifiedPlan, verifiedPlan.source == source,
              verifiedPlan.target == target else { return false }
        guard HojaInstallerPlan.sourceMatchesConnected(
            source, versions: versionedPairs,
            connected: usbClient.snapshot?.firmware) else { return false }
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
        result = NSWorkspace.shared.open(launcher) ?
            "Guided update requested in Terminal. Follow its checks and confirmations there." :
            "Terminal did not open the guided update; use the package's GuidedUpdate.command directly."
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

    private func runPlan() {
        guard let package, let plan = try? HojaInstallerPlan(
            source: source, target: target, available: pairs),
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
                    if !check.timedOut && check.exitCode == 0 {
                        verifiedPlan = plan
                        verifiedPackage = package
                    }
                    result = check.timedOut ? "Package check timed out.\n\(check.output)" :
                        check.exitCode == 0 ? check.output :
                        "Package check failed (exit \(check.exitCode)).\n\(check.output)"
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
