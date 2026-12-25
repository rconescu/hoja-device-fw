import AppKit
import HojaConfigCore
import SwiftUI
import UniformTypeIdentifiers

// The standalone kit remains usable without this app. This view runs its
// checksum-verified launcher in plan-only mode; it never supplies --execute.
struct HojaInstallerPlanView: View {
    @State private var choosingPackage = false
    @State private var package: URL?
    @State private var pairs: [String] = []
    @State private var source = ""
    @State private var target = ""
    @State private var running = false
    @State private var result = "Choose the offline enhancement package."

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
                    Button("Verify package and show read-only plan") { runPlan() }
                        .disabled(running)
                }
                Text("The packaged installer checks image and recovery-kit integrity and shows a plan. This screen cannot write either processor or enter recovery mode.")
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
                Text("Use the kit's owner guide and launcher for recovery. The Mac app is never required to restore the original firmware.")
            }
        }
        .frame(minWidth: 640, minHeight: 460)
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
                pairs = names
                source = names[0]
                target = names.count > 1 ? names[1] : names[0]
                result = "Package selected. Run the read-only verification plan."
            } catch {
                package = nil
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

    private func runPlan() {
        guard let package, let plan = try? HojaInstallerPlan(
            source: source, target: target, available: pairs),
              isDirectory(package),
              isRegularFile(package.appendingPathComponent("Installer.command")) else {
            result = "Read-only plan could not start; choose the package again"
            return
        }
        running = true
        result = "Checking package files and compatibility..."
        DispatchQueue.global(qos: .userInitiated).async {
            let scoped = package.startAccessingSecurityScopedResource()
            defer { if scoped { package.stopAccessingSecurityScopedResource() } }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/zsh")
            process.arguments = [package.appendingPathComponent("Installer.command").path]
                + plan.arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            do {
                try process.run()
                var output = Data()
                while let part = try pipe.fileHandleForReading.read(upToCount: 4096), !part.isEmpty {
                    if output.count < 64 * 1024 {
                        output.append(part.prefix(64 * 1024 - output.count))
                    }
                }
                process.waitUntilExit()
                let message = String(data: output, encoding: .utf8) ?? "Invalid installer output"
                DispatchQueue.main.async {
                    running = false
                    result = process.terminationStatus == 0 ? message :
                        "Package check failed (exit \(process.terminationStatus)).\n\(message)"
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
