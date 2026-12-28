import CoreBluetooth
import XCTest
@testable import HojaConfigApple

final class SecureEnrollmentProbeTests: XCTestCase {
    func testOnlyPendingResultIsRetriedWithinBound() {
        let pending = NSError(domain: CBATTErrorDomain,
                              code: CBATTError.Code.insufficientResources.rawValue)
        XCTAssertTrue(HojaSecureEnrollmentProbe.shouldRetryPendingRGBResult(pending, attempts: 0))
        XCTAssertTrue(HojaSecureEnrollmentProbe.shouldRetryPendingRGBResult(pending, attempts: 29))
        XCTAssertFalse(HojaSecureEnrollmentProbe.shouldRetryPendingRGBResult(pending, attempts: 30))
        let permission = NSError(domain: CBATTErrorDomain,
                                 code: CBATTError.Code.readNotPermitted.rawValue)
        XCTAssertFalse(HojaSecureEnrollmentProbe.shouldRetryPendingRGBResult(permission, attempts: 0))
        let unrelated = NSError(domain: "Network", code: pending.code)
        XCTAssertFalse(HojaSecureEnrollmentProbe.shouldRetryPendingRGBResult(unrelated, attempts: 0))
    }
}
