import XCTest
@testable import HojaConfigCore

final class LiveControlPickerTests: XCTestCase {
    private func raw(_ inputs: Int...) throws -> HojaLiveInputReport {
        var bytes = [UInt8](repeating: 0, count: 64)
        bytes[0] = HojaLiveInputReport.Mode.raw.rawValue
        bytes[2] = 80
        for input in inputs { bytes[17 + input] = 0x80 }
        return try HojaLiveInputReport(Data(bytes))
    }

    func testRequiresNeutralThenOneNewPhysicalPress() throws {
        var picker = HojaLiveControlPicker()
        XCTAssertNil(picker.observe(try raw(0))) // held during startup
        XCTAssertNil(picker.observe(try raw()))
        XCTAssertEqual(picker.observe(try raw(0)), .a)
        XCTAssertNil(picker.observe(try raw(0))) // no repeated selection
        XCTAssertNil(picker.observe(try raw()))
        XCTAssertEqual(picker.observe(try raw(4)), .dPadUp)
    }

    func testChordAndProtectedInputsDoNotSelect() throws {
        var picker = HojaLiveControlPicker()
        XCTAssertNil(picker.observe(try raw()))
        XCTAssertNil(picker.observe(try raw(0, 1)))
        XCTAssertNil(picker.observe(try raw(0))) // release of a chord is not a new press
        XCTAssertNil(picker.observe(try raw()))
        XCTAssertNil(picker.observe(try raw(20))) // HOME is protected
        XCTAssertNil(picker.observe(try raw()))
        XCTAssertEqual(picker.observe(try raw(18)), .plus)
    }

    func testMechanicalTriggerClickSelectsFittedTrigger() throws {
        var picker = HojaLiveControlPicker()
        XCTAssertNil(picker.observe(try raw()))
        XCTAssertEqual(picker.observe(try raw(10)), .leftTrigger)
    }

    func testAnalogTriggerTravelSelectsOnlyAfterHalfTravel() throws {
        var picker = HojaLiveControlPicker()
        XCTAssertNil(picker.observe(try raw()))
        var bytes = [UInt8](repeating: 0, count: 64)
        bytes[0] = HojaLiveInputReport.Mode.raw.rawValue
        bytes[2] = 80
        bytes[17 + 11] = 63
        XCTAssertNil(picker.observe(try HojaLiveInputReport(Data(bytes))))
        bytes[17 + 11] = 80
        XCTAssertEqual(picker.observe(try HojaLiveInputReport(Data(bytes))), .leftTrigger)
    }
}
