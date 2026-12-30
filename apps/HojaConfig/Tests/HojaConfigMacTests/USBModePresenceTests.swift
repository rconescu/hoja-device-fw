import XCTest
@testable import HojaConfigMac

final class USBModePresenceTests: XCTestCase {
    func testExactNormalAndUpdaterClassification() {
        XCTAssertEqual(HojaUSBModePresence.classify(scanResult: 0, normal: 1, updater: 0), .normal)
        XCTAssertEqual(HojaUSBModePresence.classify(scanResult: 0, normal: 0, updater: 1), .updater)
        XCTAssertEqual(HojaUSBModePresence.classify(scanResult: 0, normal: 0, updater: 0), .absent)
    }

    func testUncertainAndMultipleDevicesCannotImplySafeRecovery() {
        for (result, normal, updater) in [(Int32(-1), Int32(0), Int32(0)), (0, -1, 0)] {
            XCTAssertEqual(HojaUSBModePresence.classify(scanResult: result, normal: normal,
                                                      updater: updater), .inconclusive)
        }
        for (normal, updater) in [(2, 0), (0, 2), (1, 1)] {
            XCTAssertEqual(HojaUSBModePresence.classify(scanResult: 0, normal: Int32(normal),
                                                      updater: Int32(updater)), .ambiguous)
        }
        XCTAssertTrue(HojaUSBModePresence.updater.guidance.contains("may be"))
        XCTAssertTrue(HojaUSBModePresence.updater.guidance.contains("will not write"))
    }

    func testAutomaticReadOnlyDiscoveryRequiresNewUniqueNormalAttach() {
        var discovery = HojaUSBAutoDiscovery()
        XCTAssertFalse(discovery.observe(.absent))
        XCTAssertTrue(discovery.observe(.normal))
        XCTAssertFalse(discovery.observe(.normal))
        XCTAssertFalse(discovery.observe(.inconclusive))
        XCTAssertEqual(discovery.last, .normal)
        XCTAssertFalse(discovery.observe(.updater))
        XCTAssertTrue(discovery.observe(.normal))
        XCTAssertFalse(discovery.observe(.ambiguous))
        XCTAssertTrue(discovery.observe(.normal))
    }
}
