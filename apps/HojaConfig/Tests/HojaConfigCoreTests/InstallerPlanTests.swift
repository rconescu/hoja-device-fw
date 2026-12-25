import Foundation
import XCTest
@testable import HojaConfigCore

final class InstallerPlanTests: XCTestCase {
    func testOnlyNamedReadOnlyPairArguments() throws {
        let manifest = Data(#"{"hardware":"GCU-R4K","pairs":[{"name":"installed-1798120004-b005"},{"name":"original-1752900969-a02c"}]}"#.utf8)
        let names = try HojaInstallerPlan.availablePairs(in: manifest)
        let plan = try HojaInstallerPlan(source: names[0], target: names[1], available: names)
        XCTAssertEqual(plan.arguments, ["--from-pair", names[0], "--to-pair", names[1]])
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
        XCTAssertLessThan(Date().timeIntervalSince(start), 4)
    }

    func testOwnerLocalPackagePlanWhenAvailable() throws {
        guard let path = ProcessInfo.processInfo.environment["GCU_OWNER_PLAN_PACKAGE"] else {
            throw XCTSkip("Set GCU_OWNER_PLAN_PACKAGE to exercise the owner-local kit")
        }
        let package = URL(fileURLWithPath: path, isDirectory: true)
        let manifest = try Data(contentsOf: package.appendingPathComponent("compatibility.json"))
        let names = try HojaInstallerPlan.availablePairs(in: manifest)
        let plan = try HojaInstallerPlan(source: "installed-1798120004-b005",
                                         target: "original-1752900969-a02c", available: names)
        let result = try HojaInstallerPlanRunner.run(package: package, plan: plan)
        XCTAssertFalse(result.timedOut)
        XCTAssertEqual(result.exitCode, 0, result.output)
        XCTAssertTrue(result.output.contains("Plan only. No controller operation requested."))
    }
    #endif
}
