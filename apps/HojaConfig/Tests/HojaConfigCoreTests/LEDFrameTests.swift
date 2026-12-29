import Foundation
import HojaConfigCore
import XCTest

final class LEDFrameTests: XCTestCase {
    func testRequestedFrameMapsPhysicalLEDs() {
        var bytes = [UInt8](repeating: 0, count: 64)
        bytes[0...5] = [0xB9, 1, 1, 12, 0x34, 0x12]
        for index in 0..<12 {
            bytes[6 + index * 3] = UInt8(index + 1)
            bytes[7 + index * 3] = UInt8(index + 2)
            bytes[8 + index * 3] = UInt8(index + 3)
        }
        let frame = HojaLEDFrame(Data(bytes))
        XCTAssertEqual(frame?.sequence, 0x1234)
        XCTAssertEqual(frame?.physicalColors.count, 12)
        XCTAssertEqual(frame?.color(for: .a), 0x08090A)
        XCTAssertEqual(frame?.color(for: .power), 0x050607)
        XCTAssertEqual(frame?.color(for: .leftStick), 0x020304)
        XCTAssertEqual(HojaLEDFrame.request, Data([0xB9, 1, 0]))
    }

    func testOnlyCurrentValidProtocolIsAccepted() {
        var bytes = [UInt8](repeating: 0, count: 42)
        bytes[0...3] = [0xB9, 1, 1, 12]
        XCTAssertNotNil(HojaLEDFrame(Data(bytes)))
        for (index, value) in [(0, 0xB8), (1, 2), (2, 0), (3, 11)] {
            var invalid = bytes
            invalid[index] = UInt8(value)
            XCTAssertNil(HojaLEDFrame(Data(invalid)))
        }
        XCTAssertNil(HojaLEDFrame(Data(bytes.dropLast())))
        XCTAssertNil(HojaLEDFrame(Data(bytes + [1])))
        XCTAssertNil(HojaLEDFrame(Data(bytes + Array(repeating: 0, count: 23))))
    }
}
