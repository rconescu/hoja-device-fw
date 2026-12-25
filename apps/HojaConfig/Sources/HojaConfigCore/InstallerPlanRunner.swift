#if os(macOS)
import Darwin
import Foundation

// Runs only the standalone launcher's plan arguments. Output is spooled to a
// private temporary file so a noisy checksum pass cannot block the process or
// hide the final plan. The file is removed before returning.
public enum HojaInstallerPlanRunner {
    public struct Result {
        public let exitCode: Int32
        public let timedOut: Bool
        public let output: String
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
