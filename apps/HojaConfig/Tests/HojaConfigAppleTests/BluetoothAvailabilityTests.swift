import CoreBluetooth
import XCTest
@testable import HojaConfigApple

final class BluetoothAvailabilityTests: XCTestCase {
    func testBluetoothStatesGiveSpecificRecoveryGuidance() {
        let message: (CBManagerState, CBManagerAuthorization) -> String? = {
            HojaBluetoothClient.availabilityMessage(for: $0, authorization: $1)
        }
        XCTAssertNil(message(.poweredOn, .allowedAlways))
        XCTAssertTrue(message(.poweredOff, .allowedAlways)!.contains("Turn it on"))
        XCTAssertTrue(message(.unauthorized, .denied)!.contains("Privacy & Security"))
        XCTAssertTrue(message(.unauthorized, .restricted)!.contains("restricted"))
        XCTAssertTrue(message(.unauthorized, .notDetermined)!.contains("permission"))
        XCTAssertTrue(message(.unsupported, .allowedAlways)!.contains("USB"))
        XCTAssertTrue(message(.resetting, .allowedAlways)!.contains("restarting"))
        XCTAssertTrue(message(.unknown, .notDetermined)!.contains("Checking"))
    }
}
