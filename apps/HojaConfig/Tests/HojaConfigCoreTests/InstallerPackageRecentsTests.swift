import Foundation
import XCTest
@testable import HojaConfigCore

final class InstallerPackageRecentsTests: XCTestCase {
    func testRecentLocationsAreBoundedDeduplicatedAndLocalOnly() throws {
        let suite = "gcu-recents-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let recents = HojaInstallerPackageRecents(defaults: defaults)
        XCTAssertEqual(recents.paths, [])
        for index in 0..<7 {
            try recents.rememberVerified(URL(fileURLWithPath: "/tmp/gcu-package-\(index)"))
        }
        XCTAssertEqual(recents.paths.count, 5)
        XCTAssertEqual(recents.paths.first, "/tmp/gcu-package-6")
        try recents.rememberVerified(URL(fileURLWithPath: "/tmp/gcu-package-4"))
        XCTAssertEqual(recents.paths.first, "/tmp/gcu-package-4")
        XCTAssertEqual(Set(recents.paths).count, 5)
        XCTAssertThrowsError(try recents.rememberVerified(URL(string: "https://example.com/firmware")!))
        XCTAssertEqual(recents.paths.count, 5)
    }
}
