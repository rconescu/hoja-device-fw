import Foundation
import XCTest
@testable import HojaConfigCore

private final class ProfileInfoUSB: HojaUSBReadTransport {
    var active = 2
    var count: UInt8 = 4
    var corrupt = false
    var changeOnSecondPass = false
    private var requestCount = 0
    private var pending: Data?

    func sendReadRequest(_ request: Data) throws {
        XCTAssertEqual(request.count, 3)
        XCTAssertEqual(request[0], 7)
        XCTAssertEqual(request[1], 0)
        requestCount += 1
        var bytes = [UInt8](repeating: 0, count: 64)
        bytes[0] = 7
        bytes[2] = count == 0 ? 0 : 1
        bytes[3] = count
        bytes[4] = UInt8(changeOnSecondPass && requestCount > 4 ? 1 : active)
        bytes[5] = request[2]
        let name = Array("Profile \(Int(request[2]) + 1)".utf8)
        for (offset, byte) in name.enumerated() { bytes[6 + offset] = byte }
        if corrupt { bytes[31] = 1 }
        pending = Data(bytes)
    }

    func receivePacket(timeoutMs: Int) throws -> Data? {
        defer { pending = nil }
        return pending
    }
}

final class USBProfileInfoTests: XCTestCase {
    func testDoubleReadActiveProfileAndNames() throws {
        let profile = try XCTUnwrap(HojaUSBProfileInfoWorkflow.capture(from: ProfileInfoUSB()))
        XCTAssertEqual(profile.active, 2)
        XCTAssertEqual(profile.names, ["Profile 1", "Profile 2", "Profile 3", "Profile 4"])
    }

    func testUninitializedProfilesAreUnavailable() throws {
        let usb = ProfileInfoUSB()
        usb.count = 0
        XCTAssertNil(try HojaUSBProfileInfoWorkflow.capture(from: usb))
    }

    func testTornOrMalformedRepliesFailClosed() {
        let changed = ProfileInfoUSB()
        changed.changeOnSecondPass = true
        XCTAssertThrowsError(try HojaUSBProfileInfoWorkflow.capture(from: changed))
        let corrupt = ProfileInfoUSB()
        corrupt.corrupt = true
        XCTAssertThrowsError(try HojaUSBProfileInfoWorkflow.capture(from: corrupt))
    }
}
