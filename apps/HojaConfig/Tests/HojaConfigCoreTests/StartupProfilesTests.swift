import Foundation
import XCTest
@testable import HojaConfigCore

final class StartupProfilesTests: XCTestCase {
    func testDirectionSelectionAndProtocol() throws {
        let base = try HojaStartupProfiles(enabled: 0, targets: 0, active: 1)
        let up = try base.replacing(direction: 0, target: 3)
        let left = try up.replacing(direction: 3, target: 2)
        XCTAssertEqual(left.enabled, 0x09)
        XCTAssertEqual(left.targets, 0x83)
        XCTAssertEqual(left.target(for: 0), 3)
        XCTAssertNil(left.target(for: 1))
        XCTAssertEqual(left.target(for: 3), 2)
        XCTAssertEqual(try HojaStartupProfiles.decode(Data([0xBA, 1, 0, 0, 9, 0x83, 1]),
                                                      operation: 0), left)
        XCTAssertThrowsError(try HojaStartupProfiles.decode(Data([0xBA, 1, 0, 2, 9, 0x83, 1]),
                                                           operation: 0))
        XCTAssertThrowsError(try base.replacing(direction: 4, target: 1))
        XCTAssertThrowsError(try HojaStartupProfiles(enabled: 0x20, targets: 0, active: 1))
        XCTAssertThrowsError(try HojaStartupProfiles(enabled: 0x80, targets: 0, active: 1))
        XCTAssertThrowsError(try left.replacingCaptureOnly(target: 2))
        let captureBase = try HojaStartupProfiles(enabled: left.enabled, targets: left.targets,
                                                 active: left.active, wireVersion: 2)
        let capture = try captureBase.replacingCaptureOnly(target: 2)
        XCTAssertEqual(capture.captureOnlyTarget, 2)
        XCTAssertEqual(capture.target(for: 3), 2)
        XCTAssertEqual(try capture.replacingCaptureOnly(target: nil), captureBase)
        XCTAssertThrowsError(try capture.replacingCaptureOnly(target: 4))
        XCTAssertEqual(try HojaStartupProfiles.decode(
            Data([0xBA, 2, 0, 0, capture.enabled, capture.targets, 1]),
            operation: 0), capture)
        var captureEdit = try HojaStartupProfilesEdit(current: captureBase,
                                                      desired: capture)
        XCTAssertEqual(captureEdit.request,
                       Data([0xBA, 2, 1, left.enabled, left.targets,
                             capture.enabled, capture.targets]))
        XCTAssertEqual(try captureEdit.accept(Data([0xBA, 2, 1, 0,
                                                     capture.enabled, capture.targets, 1])),
                       HojaStartupProfiles.readCapture)
    }

    func testEditRequiresAckAndTwoReadbacks() throws {
        let current = try HojaStartupProfiles(enabled: 0, targets: 0, active: 1)
        let desired = try current.replacing(direction: 2, target: 2)
        var edit = try HojaStartupProfilesEdit(current: current, desired: desired)
        XCTAssertEqual(edit.request, Data([0xBA, 1, 1, 0, 0,
                                           desired.enabled, desired.targets]))
        XCTAssertEqual(try edit.accept(Data([0xBA, 1, 1, 0, desired.enabled,
                                             desired.targets, 1])), HojaStartupProfiles.read)
        XCTAssertEqual(try edit.accept(Data([0xBA, 1, 0, 0, desired.enabled,
                                             desired.targets, 1])), HojaStartupProfiles.read)
        XCTAssertNil(try edit.accept(Data([0xBA, 1, 0, 0, desired.enabled,
                                           desired.targets, 1])))
        XCTAssertEqual(edit.verified, desired)
        XCTAssertThrowsError(try edit.accept(Data([0xBA, 1, 0, 0, 0, 0, 1])))
        var rejected = try HojaStartupProfilesEdit(current: current, desired: desired)
        XCTAssertThrowsError(try rejected.accept(Data([0xBA, 1, 1, 2,
                                                       desired.enabled, desired.targets, 1])))
        var switched = try HojaStartupProfilesEdit(current: current, desired: desired)
        XCTAssertThrowsError(try switched.accept(Data([0xBA, 1, 1, 0,
                                                       desired.enabled, desired.targets, 2])))
    }

    func testBackupBindsControllerAndFirmwareAndDetectsCorruption() throws {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: $0.rawValue, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        let bound = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534804, esp32: 0xB005), blocks: blocks)
        let setting = try HojaStartupProfiles(enabled: 3, targets: 0x0e, active: 1)
        let archive = HojaStartupProfilesBackup.encode(settings: setting, bound: bound)
        XCTAssertEqual(archive.count, 51)
        XCTAssertEqual(try HojaStartupProfilesBackup.decode(archive, bound: bound,
                                                             active: 1), setting)
        let enhanced = try HojaStartupProfiles(enabled: 0x50, targets: 0,
                                               active: 1, wireVersion: 2)
        let enhancedArchive = HojaStartupProfilesBackup.encode(settings: enhanced, bound: bound)
        XCTAssertEqual(try HojaStartupProfilesBackup.decode(enhancedArchive, bound: bound,
                                                             active: 1, wireVersion: 2), enhanced)
        XCTAssertThrowsError(try HojaStartupProfilesBackup.decode(enhancedArchive, bound: bound,
                                                                  active: 1))
        var corrupt = archive
        corrupt[18] ^= 1
        XCTAssertThrowsError(try HojaStartupProfilesBackup.decode(corrupt, bound: bound,
                                                                   active: 1))
        let other = try HojaBoundConfigurationBackup(
            firmware: .init(rp2040: 1798534805, esp32: 0xB005), blocks: blocks)
        XCTAssertThrowsError(try HojaStartupProfilesBackup.decode(archive, bound: other,
                                                                   active: 1))
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 8]))
        let differentDevice = try HojaBoundConfigurationBackup(
            firmware: bound.firmware, blocks: blocks)
        XCTAssertThrowsError(try HojaStartupProfilesBackup.decode(archive,
                                                                   bound: differentDevice,
                                                                   active: 1))
    }
}
