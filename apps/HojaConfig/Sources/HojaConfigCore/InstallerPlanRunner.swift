#if os(macOS)
import CryptoKit
import Darwin
import Foundation

// Runs only the standalone launcher's plan arguments. Output is spooled to a
// private temporary file so a noisy checksum pass cannot block the process or
// hide the final plan. The file is removed before returning.
public enum HojaInstallerPlanRunner {
    // scripts/gcu-unified-installer.py rejects --execute before it reaches any
    // recovery or write stage. The Mac UI must not present its Terminal handoff
    // as an available installation route until that gate is qualified.
    public static let guidedExecutionAvailable = false
    public struct Result: Sendable {
        public let exitCode: Int32
        public let timedOut: Bool
        public let output: String
    }

    // The app executes only the exact source-packaged, plan-only launcher.
    // Its Python preflight checks package and recovery hashes before planning.
    public static let trustedLauncherSHA256 =
        "95e9a77ffa0a826dce24455fbc9f1c4c68c7b0bba41fae91ace12581a7ed020f"
    public static let trustedGuidedLauncherSHA256 =
        "a47b3b2df5c178af5b992a5e3fb77ed4a33711604c6208918e9735704d96545b"
    public static let trustedRecoveryLauncherSHA256 =
        "4a7396b5e184eacfe10f169a4fe49e919449b5f4ad3e4d2f057e004b1975f698"

    public static func isTrustedGuidedLauncher(package: URL) -> Bool {
        (try? checkLauncher(package.appendingPathComponent("GuidedUpdate.command"),
                            digest: trustedGuidedLauncherSHA256)) != nil
    }

    public static func isTrustedRecoveryLauncher(kit: URL) -> Bool {
        (try? checkLauncher(kit.appendingPathComponent("Recover.command"),
                            digest: trustedRecoveryLauncherSHA256)) != nil
    }

    public static func runTrusted(package: URL, plan: HojaInstallerPlan,
                                  timeout: TimeInterval = 120) throws -> Result {
        try checkLauncher(package.appendingPathComponent("Installer.command"),
                          digest: trustedLauncherSHA256)
        return try run(package: package, plan: plan, timeout: timeout)
    }

    private static func checkLauncher(_ launcher: URL, digest expected: String) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: launcher.path)
        let resource = try launcher.resourceValues(forKeys: [.isSymbolicLinkKey])
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? NSNumber, size.intValue <= 4096,
              resource.isSymbolicLink == false else {
            throw HojaProtocolError.invalidState
        }
        let data = try Data(contentsOf: launcher)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == expected else { throw HojaProtocolError.invalidState }
    }

    public static func run(package: URL, plan: HojaInstallerPlan,
                           timeout: TimeInterval = 120) throws -> Result {
        guard timeout > 0 else { throw HojaProtocolError.invalidLength }
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("gcu-installer-plan-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: outputURL.path, contents: nil,
                                             attributes: [.posixPermissions: 0o600]) else {
            throw HojaProtocolError.invalidState
        }
        defer { try? FileManager.default.removeItem(at: outputURL) }
        let writer = try FileHandle(forWritingTo: outputURL)
        defer { try? writer.close() }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = [package.appendingPathComponent("Installer.command").path]
            + plan.arguments
        process.standardOutput = writer
        process.standardError = writer
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()

        let deadline = DispatchTime.now() + timeout
        let timedOut = finished.wait(timeout: deadline) == .timedOut
        if timedOut {
            if process.isRunning { process.terminate() }
            if finished.wait(timeout: .now() + 2) == .timedOut {
                if process.isRunning { _ = Darwin.kill(process.processIdentifier, SIGKILL) }
                finished.wait()
            }
        }
        process.waitUntilExit()
        try writer.synchronize()

        let reader = try FileHandle(forReadingFrom: outputURL)
        defer { try? reader.close() }
        let size = try reader.seekToEnd()
        let start = size > 64 * 1024 ? size - 64 * 1024 : 0
        try reader.seek(toOffset: start)
        let bytes = try reader.read(upToCount: 64 * 1024) ?? Data()
        let prefix = start > 0 ? "[Earlier checksum output omitted]\n" : ""
        return Result(exitCode: process.terminationStatus, timedOut: timedOut,
                      output: prefix + String(decoding: bytes, as: UTF8.self))
    }
}
#endif
