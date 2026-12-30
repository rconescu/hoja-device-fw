import Foundation
import XCTest
@testable import HojaConfigCore

final class InstallerPlanTests: XCTestCase {
    #if os(macOS)
    func testGuidedExecutionIsNotAdvertisedWhileInstallerRejectsExecute() {
        XCTAssertFalse(HojaInstallerPlanRunner.guidedExecutionAvailable)
    }

    func testPlanStatusKeepsRecoveryGateDistinctFromPackageFailure() {
        let hostGate = HojaInstallerPlanRunner.Result(
            exitCode: 1, timedOut: false,
            output: "Host database backup/restore is not qualified; no firmware transition is allowed")
        XCTAssertEqual(hostGate.status.summary,
                       "Installation blocked: full private host-record restoration needs physical qualification.")
        let executionGate = HojaInstallerPlanRunner.Result(
            exitCode: 1, timedOut: false,
            output: "Unified execution is disabled pending physical closed-case resume and mixed-pair recovery qualification")
        XCTAssertEqual(executionGate.status.summary,
                       "Installation blocked: closed-case resume and mixed-pair recovery need physical qualification.")
        let failed = HojaInstallerPlanRunner.Result(
            exitCode: 1, timedOut: false, output: "Invalid checksum")
        XCTAssertEqual(failed.status.summary,
                       "Package check failed. Inspect the details before another attempt.")
        let misleading = HojaInstallerPlanRunner.Result(
            exitCode: 1, timedOut: false,
            output: "Plan only. No controller operation requested.")
        XCTAssertEqual(misleading.status.summary, failed.status.summary)
    }
    #endif
    func testOnlyNamedReadOnlyPairArguments() throws {
        let manifest = Data(#"{"hardware":"GCU-R4K","pairs":[{"name":"installed-1798120004-b005"},{"name":"original-1752900969-a02c"}]}"#.utf8)
        let names = try HojaInstallerPlan.availablePairs(in: manifest)
        let plan = try HojaInstallerPlan(source: names[0], target: names[1], available: names)
        XCTAssertEqual(plan.arguments, ["--from-pair", names[0], "--to-pair", names[1]])
        XCTAssertTrue(plan.requestsFirmwareChange)
        let samePair = try HojaInstallerPlan(source: names[0], target: names[0], available: names)
        XCTAssertFalse(samePair.requestsFirmwareChange)
        let reinstall = try HojaInstallerPlan(source: names[0], target: names[0],
                                              available: names, reinstall: true)
        XCTAssertTrue(reinstall.requestsFirmwareChange)
        XCTAssertEqual(reinstall.arguments,
                       ["--from-pair", names[0], "--to-pair", names[0], "--reinstall"])
        XCTAssertThrowsError(try HojaInstallerPlan(source: names[0], target: names[1],
                                                    available: names, reinstall: true))
        XCTAssertFalse(plan.arguments.contains("--execute"))
        XCTAssertThrowsError(try HojaInstallerPlan(source: "unlisted", target: names[1],
                                                   available: names))
    }

    func testRejectsWrongHardwareDuplicateAndUnsafeNames() {
        for json in [
            #"{"hardware":"OTHER","pairs":[{"name":"a"}]}"#,
            #"{"hardware":"GCU-R4K","pairs":[{"name":"a"},{"name":"a"}]}"#,
            #"{"hardware":"GCU-R4K","pairs":[{"name":"../../other"}]}"#,
            #"{"hardware":"GCU-R4K","pairs":[]}"#,
        ] {
            XCTAssertThrowsError(try HojaInstallerPlan.availablePairs(in: Data(json.utf8)))
        }
    }

    func testVersionedPairMatchRejectsMalformedVersions() throws {
        let valid = Data(#"{"hardware":"GCU-R4K","pairs":[{"name":"stock","rp2040":{"version":1752900969},"esp32":{"version":"0xA02C"}},{"name":"candidate","rp2040":{"version":1798534803},"esp32":{"version":"0xB005"}}]}"#.utf8)
        let pairs = try HojaInstallerPlan.versionedPairs(in: valid)
        XCTAssertEqual(pairs["candidate"], HojaFirmwarePair(rp2040: 1798534803,
                                                               esp32: 0xB005))
        XCTAssertTrue(HojaInstallerPlan.sourceMatchesConnected(
            "candidate", versions: pairs,
            connected: .init(rp2040: 1798534803, esp32: 0xB005)))
        XCTAssertFalse(HojaInstallerPlan.sourceMatchesConnected(
            "stock", versions: pairs,
            connected: .init(rp2040: 1798534803, esp32: 0xB005)))
        XCTAssertFalse(HojaInstallerPlan.sourceMatchesConnected(
            "missing", versions: pairs,
            connected: .init(rp2040: 1798534803, esp32: 0xB005)))
        XCTAssertEqual(HojaInstallerPlan.suggestedSource(
            ["stock", "candidate"], versions: pairs,
            connected: .init(rp2040: 1798534803, esp32: 0xB005)), "candidate")
        XCTAssertNil(HojaInstallerPlan.suggestedSource(
            ["stock", "candidate"], versions: pairs,
            connected: .init(rp2040: 1798534804, esp32: 0xB005)))
        XCTAssertEqual(HojaInstallerPlan.suggestedSource(
            ["stock", "candidate"], versions: pairs,
            connected: nil), "stock")
        let malformed = Data(#"{"hardware":"GCU-R4K","pairs":[{"name":"bad","rp2040":{"version":0},"esp32":{"version":"0xB005"}}]}"#.utf8)
        XCTAssertThrowsError(try HojaInstallerPlan.versionedPairs(in: malformed))
    }

    #if os(macOS)
    func testPlanRunnerRetainsFinalResultAfterNoisyChecks() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("gcu-plan-runner-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let script = directory.appendingPathComponent("Installer.command")
        try Data("#!/bin/zsh\npython3 -c 'print(\"x\" * 80000)'\nprint -r -- \"Plan only. No controller operation requested. $*\"\n".utf8)
            .write(to: script)
        let plan = try HojaInstallerPlan(source: "installed", target: "original",
                                         available: ["installed", "original"])
        let result = try HojaInstallerPlanRunner.run(package: directory, plan: plan,
                                                      timeout: 10)
        XCTAssertEqual(result.exitCode, 0)
        XCTAssertEqual(result.status.summary,
                       "Read-only compatibility plan verified. No controller operation occurred.")
        XCTAssertFalse(result.timedOut)
        XCTAssertTrue(result.output.hasPrefix("[Earlier checksum output omitted]"))
        XCTAssertTrue(result.output.contains("Plan only. No controller operation requested."))
        XCTAssertTrue(result.output.contains("--from-pair installed --to-pair original"))
        XCTAssertFalse(result.output.contains("--execute"))
    }

    func testPlanRunnerTerminatesStalledCheck() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("gcu-plan-runner-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let script = directory.appendingPathComponent("Installer.command")
        try Data("#!/bin/zsh\nexec sleep 10\n".utf8).write(to: script)
        let plan = try HojaInstallerPlan(source: "installed", target: "original",
                                         available: ["installed", "original"])
        let start = Date()
        let result = try HojaInstallerPlanRunner.run(package: directory, plan: plan,
                                                      timeout: 0.2)
        XCTAssertTrue(result.timedOut)
        XCTAssertEqual(result.status.summary,
                       "Package check timed out. No installation was requested.")
        XCTAssertLessThan(Date().timeIntervalSince(start), 4)
    }

    func testTrustedRunnerRejectsOtherLaunchersBeforeExecution() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("gcu-untrusted-plan-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let script = directory.appendingPathComponent("Installer.command")
        try Data("#!/bin/zsh\nprint -r -- unexpected\n".utf8).write(to: script)
        let plan = try HojaInstallerPlan(source: "installed", target: "original",
                                         available: ["installed", "original"])
        XCTAssertThrowsError(try HojaInstallerPlanRunner.runTrusted(package: directory,
                                                                     plan: plan))
        XCTAssertFalse(HojaInstallerPlanRunner.isTrustedGuidedLauncher(package: directory))
        XCTAssertFalse(HojaInstallerPlanRunner.isTrustedRecoveryLauncher(kit: directory))
    }

    func testOwnerLocalPackagePlanWhenAvailable() throws {
        guard let path = ProcessInfo.processInfo.environment["GCU_OWNER_PLAN_PACKAGE"] else {
            throw XCTSkip("Set GCU_OWNER_PLAN_PACKAGE to exercise the owner-local kit")
        }
        let package = URL(fileURLWithPath: path, isDirectory: true)
        let manifest = try Data(contentsOf: package.appendingPathComponent("compatibility.json"))
        let names = try HojaInstallerPlan.availablePairs(in: manifest)
        let versions = try HojaInstallerPlan.versionedPairs(in: manifest)
        let source = names.contains("wake-grip-diagnostic-1798534805-b005") ?
            "wake-grip-diagnostic-1798534805-b005" : "installed-1798120004-b005"
        if let rehearsal = names.first(where: { $0.hasPrefix("leviathan-rehearsal-") }),
           let candidate = versions[rehearsal] {
            XCTAssertEqual(HojaInstallerPlan.suggestedSource(
                names, versions: versions, connected: candidate), rehearsal)
            XCTAssertEqual(candidate.esp32, 0xB005)
        }
        let plan = try HojaInstallerPlan(source: source,
                                         target: "original-1752900969-a02c", available: names)
        let result = try HojaInstallerPlanRunner.runTrusted(package: package, plan: plan)
        XCTAssertFalse(result.timedOut)
        XCTAssertEqual(result.exitCode, 0, result.output)
        XCTAssertTrue(result.output.contains("Plan only. No controller operation requested."))
        if let rehearsal = names.first(where: { $0.hasPrefix("leviathan-rehearsal-") }) {
            let blocked = try HojaInstallerPlan(
                source: source, target: rehearsal,
                available: names)
            let verdict = try HojaInstallerPlanRunner.runTrusted(package: package,
                                                                 plan: blocked)
            XCTAssertFalse(verdict.timedOut)
            XCTAssertNotEqual(verdict.exitCode, 0)
            XCTAssertEqual(verdict.status.summary,
                           "Installation blocked: full private host-record restoration needs physical qualification.")
            XCTAssertTrue(verdict.output.contains("Host database backup/restore is not qualified"),
                          verdict.output)
        }
        XCTAssertTrue(HojaInstallerPlanRunner.isTrustedGuidedLauncher(package: package))
        let kit = package.deletingLastPathComponent()
            .appendingPathComponent("GCU-R4K-Recovery", isDirectory: true)
        XCTAssertTrue(HojaInstallerPlanRunner.isTrustedRecoveryLauncher(kit: kit))
        let linked = FileManager.default.temporaryDirectory
            .appendingPathComponent("gcu-linked-plan-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: linked, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: linked) }
        try FileManager.default.createSymbolicLink(
            at: linked.appendingPathComponent("Installer.command"),
            withDestinationURL: package.appendingPathComponent("Installer.command"))
        try FileManager.default.createSymbolicLink(
            at: linked.appendingPathComponent("GuidedUpdate.command"),
            withDestinationURL: package.appendingPathComponent("GuidedUpdate.command"))
        XCTAssertThrowsError(try HojaInstallerPlanRunner.runTrusted(package: linked,
                                                                     plan: plan))
        XCTAssertFalse(HojaInstallerPlanRunner.isTrustedGuidedLauncher(package: linked))
        let linkedRecovery = linked.appendingPathComponent("GCU-R4K-Recovery",
                                                          isDirectory: true)
        try FileManager.default.createDirectory(at: linkedRecovery,
                                                withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: linkedRecovery.appendingPathComponent("Recover.command"),
            withDestinationURL: kit.appendingPathComponent("Recover.command"))
        XCTAssertFalse(HojaInstallerPlanRunner.isTrustedRecoveryLauncher(kit: linkedRecovery))
        let tamperedRecovery = linked.appendingPathComponent("GCU-R4K-Tampered-Recovery",
                                                            isDirectory: true)
        try FileManager.default.createDirectory(at: tamperedRecovery,
                                                withIntermediateDirectories: true)
        var altered = try Data(contentsOf: kit.appendingPathComponent("Recover.command"))
        altered[altered.startIndex] ^= 1
        try altered.write(to: tamperedRecovery.appendingPathComponent("Recover.command"))
        XCTAssertFalse(HojaInstallerPlanRunner.isTrustedRecoveryLauncher(kit: tamperedRecovery))
    }

    func testOwnerLocalSamePairReinstallPlanWhenAvailable() throws {
        guard let path = ProcessInfo.processInfo.environment["GCU_OWNER_REINSTALL_PACKAGE"] else {
            throw XCTSkip("Set GCU_OWNER_REINSTALL_PACKAGE for the new read-only reinstall planner")
        }
        let package = URL(fileURLWithPath: path, isDirectory: true)
        let manifest = try Data(contentsOf: package.appendingPathComponent("compatibility.json"))
        let names = try HojaInstallerPlan.availablePairs(in: manifest)
        let installed = "wake-grip-diagnostic-1798534805-b005"
        let ordinary = try HojaInstallerPlan(source: installed, target: installed, available: names)
        let ordinaryResult = try HojaInstallerPlanRunner.runTrusted(package: package, plan: ordinary)
        XCTAssertEqual(ordinaryResult.exitCode, 0, ordinaryResult.output)
        XCTAssertTrue(ordinaryResult.output.contains("\"reinstall_requested\": false"))
        XCTAssertTrue(ordinaryResult.output.contains("\"rp2040_write_required\": false"))
        let reinstall = try HojaInstallerPlan(source: installed, target: installed,
                                              available: names, reinstall: true)
        let reinstallResult = try HojaInstallerPlanRunner.runTrusted(package: package,
                                                                     plan: reinstall)
        XCTAssertEqual(reinstallResult.exitCode, 0, reinstallResult.output)
        XCTAssertTrue(reinstallResult.output.contains("\"reinstall_requested\": true"))
        XCTAssertTrue(reinstallResult.output.contains("\"rp2040_write_required\": true"))
        XCTAssertTrue(reinstallResult.output.contains("\"radio_write_required\": true"))
        XCTAssertTrue(reinstallResult.output.contains("Plan only. No controller operation requested."))
    }
    #endif
}
