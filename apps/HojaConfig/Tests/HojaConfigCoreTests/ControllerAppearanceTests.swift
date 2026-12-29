import XCTest
@testable import HojaConfigCore

final class ControllerAppearanceTests: XCTestCase {
    func testOfficialShellsAndCustomAreDistinct() {
        XCTAssertEqual(GCUHousing.allCases.filter(\.isOfficial).map(\.title), [
            "Emerald Blue", "Fire Red", "Spice Orange", "Indigo", "Bone White",
            "Symphonic Green", "Charcoal Black",
        ])
        XCTAssertFalse(GCUHousing.custom.isOfficial)
        XCTAssertEqual(Set(GCUHousing.allCases.map(\.approximateHex)).count, 8)
    }

    func testRGBGroupsMatchBoardLayoutAndDoNotClaimOtherLights() {
        XCTAssertEqual(GCULEDGroup.allCases.flatMap(\.physicalIndices).sorted(),
                       Array(0...8))
        XCTAssertEqual(GCUVisualControl.cStick.ledGroup, nil)
        XCTAssertEqual(GCUVisualControl.dPadUp.ledGroup, nil)
        XCTAssertEqual(GCUVisualControl.leftTrigger.ledGroup, nil)
        XCTAssertEqual(GCUVisualControl.power.ledGroup, .power)
        XCTAssertTrue(GCUVisualControl.a.canAutomate)
        XCTAssertFalse(GCUVisualControl.home.canAutomate)
        XCTAssertEqual(GCUVisualControl.dPadLeft.digitalInput, .left)
        XCTAssertEqual(GCUVisualControl.zl.digitalInput, .leftShoulder)
        XCTAssertEqual(GCUVisualControl.zr.digitalInput, .rightShoulder)
        XCTAssertTrue(GCUVisualControl.a.canMapInApp)
        XCTAssertFalse(GCUVisualControl.home.canMapInApp)
    }

    func testLocalColorsAndPreviewBounds() {
        XCTAssertEqual(GCUAppearanceColor.parse("#06FE23"), 0x06FE23)
        XCTAssertEqual(GCUAppearanceColor.hex(0x123456), "123456")
        XCTAssertNil(GCUAppearanceColor.parse("transparent"))
        XCTAssertNil(GCUAppearanceColor.parse("12345"))
        XCTAssertEqual(GCULightingPreview.intensity(brightness: 4096,
                       speedMs: 650, breathing: false, elapsedSeconds: 0), 1)
        let dim = GCULightingPreview.intensity(brightness: 2048,
                                              speedMs: 650, breathing: true, elapsedSeconds: 0)
        let bright = GCULightingPreview.intensity(brightness: 2048,
                                                 speedMs: 650, breathing: true, elapsedSeconds: 0.325)
        XCTAssertGreaterThan(bright, dim)
        XCTAssertLessThanOrEqual(bright, 0.5)
    }

    func testStatusPreviewMatchesFirmwarePriorityAndProfileRules() {
        let base = GCULEDGroup.allCases.map(\.defaultHex)
        let broad = HojaRGBRule(whenAll: 2, whenNone: 4, rgb: 0x123456,
                                group: 0xFF, priority: 3, profileMask: 1)
        let specific = HojaRGBRule(whenAll: 2, whenNone: 0, rgb: 0x445566,
                                   group: UInt8(GCULEDGroup.a.rawValue), priority: 4,
                                   profileMask: 1)
        let samePriority = HojaRGBRule(whenAll: 2, whenNone: 0, rgb: 0x778899,
                                       group: UInt8(GCULEDGroup.a.rawValue), priority: 4,
                                       profileMask: 1)
        let rules = [broad, specific, samePriority]
        let wireless = GCULightingPreview.colors(base: base, rules: rules,
                                                  profile: 0, context: 2)
        XCTAssertEqual(wireless[GCULEDGroup.a.rawValue], 0x445566)
        XCTAssertEqual(wireless[GCULEDGroup.b.rawValue], 0x123456)
        XCTAssertEqual(GCULightingPreview.colors(base: base, rules: rules,
                        profile: 0, context: 2 | 4)[GCULEDGroup.b.rawValue],
                       base[GCULEDGroup.b.rawValue])
        XCTAssertEqual(GCULightingPreview.colors(base: base, rules: rules,
                                                 profile: 1, context: 2), base)
        XCTAssertEqual(GCULightingPreview.colors(base: base, rules: rules,
                                                 profile: 4, context: 2), base)
    }

    func testRawInputHighlightsUsePhysicalChannelsNotRGB() throws {
        var bytes = [UInt8](repeating: 0, count: 64)
        bytes[0] = HojaLiveInputReport.Mode.raw.rawValue
        bytes[2] = 80
        bytes[17] = 0x80 // South / A
        bytes[17 + 1] = 0x80 // East / physical X on this board
        bytes[17 + 4] = 0x80 // D-pad Up
        bytes[17 + 8] = 0x80 // ZL
        bytes[17 + 18] = 0x80 // Plus
        let report = try HojaLiveInputReport(Data(bytes))
        for control in [GCUVisualControl.a, .x, .dPadUp, .zl, .plus] {
            XCTAssertTrue(control.isPressed(in: report))
        }
        for control in [GCUVisualControl.b, .dPadDown, .power, .leftTrigger] {
            XCTAssertFalse(control.isPressed(in: report))
        }
    }

    func testPhotographicSelectionUsesGCUPhysicalSlotsAndProtectsSystemControls() {
        XCTAssertEqual(GCUVisualControl.a.gcuConfigurationInputCode, 0)
        XCTAssertEqual(GCUVisualControl.x.gcuConfigurationInputCode, 1)
        XCTAssertEqual(GCUVisualControl.b.gcuConfigurationInputCode, 2)
        XCTAssertEqual(GCUVisualControl.y.gcuConfigurationInputCode, 3)
        XCTAssertEqual(GCUVisualControl.leftTrigger.gcuConfigurationInputCode, 11)
        XCTAssertEqual(GCUVisualControl.rightTrigger.gcuConfigurationInputCode, 13)
        XCTAssertEqual(GCUVisualControl.leftStick.gcuConfigurationInputCode, 27)
        XCTAssertEqual(GCUVisualControl.cStick.gcuConfigurationInputCode, 32)
        XCTAssertNil(GCUVisualControl.home.gcuConfigurationInputCode)
        XCTAssertNil(GCUVisualControl.power.gcuConfigurationInputCode)
    }
}
