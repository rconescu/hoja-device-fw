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
}
