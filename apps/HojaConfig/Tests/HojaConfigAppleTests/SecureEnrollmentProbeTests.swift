import CoreBluetooth
import HojaConfigCore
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

    func testOptionalWritesRequireNegotiatedATTCapacityBeforeDispatch() throws {
        var frame = try HojaSecureBLEFrame(authenticatedNonce:
            Data([1, 2, 3, 4, 5, 6, 7, 8]))
        let turbo = try frame.encode(.webPacket(HojaTurbo.set(profile: 1,
            setting: HojaTurboSetting(faceMask: 1, dutyPercent: 50, periodMs: 100))))
        XCTAssertEqual(turbo.count, 22)
        XCTAssertFalse(HojaSecureEnrollmentProbe.canWrite(turbo, maximum: 20))
        XCTAssertTrue(HojaSecureEnrollmentProbe.canWrite(turbo, maximum: 22))
        let rgb = try frame.encode(.webPacket(HojaRGBRules.setThreshold(25)))
        XCTAssertEqual(rgb.count, 18)
        XCTAssertFalse(HojaSecureEnrollmentProbe.canWrite(rgb, maximum: 17))
        XCTAssertTrue(HojaSecureEnrollmentProbe.canWrite(rgb, maximum: 18))
        let face = try frame.encode(.webPacket(HojaFaceSequence.set(profile: 2,
            value: HojaFaceSequenceValue(triggerMask: 3,
                steps: [HojaFaceSequenceStep(faceMask: 4, durationMs: 100)]))))
        XCTAssertEqual(face.count, 54)
        XCTAssertFalse(HojaSecureEnrollmentProbe.canWrite(face, maximum: 53))
        XCTAssertTrue(HojaSecureEnrollmentProbe.canWrite(face, maximum: 54))
        let profileChunk = try frame.encode(.webPacket(
            Data([0xB7, 1, 1, 2, 1, 0, 0, 0, 0, 32]) + Data(repeating: 0x5A, count: 32)))
        XCTAssertEqual(profileChunk.count, 56)
        XCTAssertFalse(HojaSecureEnrollmentProbe.canWrite(profileChunk, maximum: 55))
        XCTAssertTrue(HojaSecureEnrollmentProbe.canWrite(profileChunk, maximum: 56))
        XCTAssertFalse(HojaSecureEnrollmentProbe.canWrite(face, maximum: 0))
    }
}
