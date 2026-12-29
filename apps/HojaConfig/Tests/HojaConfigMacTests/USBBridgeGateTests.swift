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

    func testSeparateSettingsGateRejectsOtherCommandsAndOversizedChunks() {
        func allowedSettings(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_settings_request_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        XCTAssertTrue(allowedSettings([2, 0, 2, 0, 12, 34]))
        XCTAssertTrue(allowedSettings([2, 8, 0, 255]))
        XCTAssertTrue(allowedSettings([4, 0, 255, 255]))
        for packet: [UInt8] in [[4, 0, 1, 255], [0xB1, 0, 0, 0],
                                [2, 9, 0, 255], [2, 6, 32, 0] + [0, 0],
                                [2, 6, 9, 0] + Array(repeating: 0, count: 9),
                                [2, 0, 1, 2, 0]] {
            XCTAssertFalse(allowedSettings(packet))
        }
    }
}
