import Foundation
import GCUUSBBridge
import XCTest

final class USBBridgeGateTests: XCTestCase {
    private func allowed(_ bytes: [UInt8]) -> Bool {
        bytes.withUnsafeBufferPointer {
            gcu_usb_request_allowed($0.baseAddress, Int32($0.count)) != 0
        }
    }

    func testOnlyReadRequestsCanReachUSBDevice() {
        for block in UInt8(0)...8 { XCTAssertTrue(allowed([1, block])) }
        for block in [UInt8(0), 2, 6] { XCTAssertTrue(allowed([3, block])) }
        let forbidden: [[UInt8]] = [[2, 0], [4, 0], [5, 0], [15, 0],
                                    [3, 1], [3, 7], [1, 9], [1], [1, 0, 0]]
        for packet in forbidden {
            XCTAssertFalse(allowed(packet))
        }
    }
}
