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
                    Text("Pair names come from this package, not from the connected controller. Read the actual firmware versions before choosing Current firmware pair. The standalone updater rejects a mismatched source pair before any write.")
                    Button("Verify package and show read-only plan") { runPlan() }
                        .disabled(running)
                    Button("Open guided firmware update in Terminal") {
                        confirmingGuidedUpdate = true
                    }.disabled(!guidedUpdateReady)
                }
                Text("First verify the package and plan. The guided update then asks you to select the pair again, checks both ROM recovery routes, and requires separate typed authorization before writing each processor. Keep the standalone recovery kit available.")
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
                Text("Use the kit's owner guide and launcher for recovery. The Mac app is never required to restore the original firmware.")
            }
        }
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
                package = url
                verifiedPackage = nil
                verifiedPlan = nil
                pairs = names
                source = names[0]
                target = names.count > 1 ? names[1] : names[0]
                result = "Package selected. Run the read-only verification plan."
            } catch {
                package = nil
                verifiedPackage = nil
                verifiedPlan = nil
                pairs = []
                result = "Package selection failed; choose the standalone GCU-R4K enhancement folder"
            }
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
