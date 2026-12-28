import CoreBluetooth
import XCTest
@testable import HojaConfigApple

final class SecureEnrollmentProbeTests: XCTestCase {
    func testOnlyPendingResultIsRetriedWithinBound() {
        let pending = NSError(domain: CBATTErrorDomain,
                              code: CBATTError.Code.insufficientResources.rawValue)
        XCTAssertTrue(HojaSecureEnrollmentProbe.shouldRetryPendingWebResult(pending, attempts: 0))
        XCTAssertTrue(HojaSecureEnrollmentProbe.shouldRetryPendingWebResult(pending, attempts: 29))
        XCTAssertFalse(HojaSecureEnrollmentProbe.shouldRetryPendingWebResult(pending, attempts: 30))
        let permission = NSError(domain: CBATTErrorDomain,
                                 code: CBATTError.Code.readNotPermitted.rawValue)
        XCTAssertFalse(HojaSecureEnrollmentProbe.shouldRetryPendingWebResult(permission, attempts: 0))
        let unrelated = NSError(domain: "Network", code: pending.code)
        XCTAssertFalse(HojaSecureEnrollmentProbe.shouldRetryPendingWebResult(unrelated, attempts: 0))
    }
}
