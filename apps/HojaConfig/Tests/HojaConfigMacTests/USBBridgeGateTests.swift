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
        XCTAssertTrue(allowed([4, 0, 8, 0xFF]))
        XCTAssertTrue(allowed([0xB2, 1, 0, 0xFF]))
        XCTAssertTrue(allowed([0xBA, 1, 0]))
        XCTAssertTrue(allowed([0xBA, 2, 0]))
        for block in UInt8(0)...8 { XCTAssertTrue(allowed([1, block])) }
        for block in UInt8(0)...7 { XCTAssertTrue(allowed([3, block])) }
        for profile in UInt8(0)...3 { XCTAssertTrue(allowed([7, 0, profile])) }
        for profile in UInt8(0)...3 {
            XCTAssertTrue(allowed([0xB5, 1, 0, profile]))
            XCTAssertTrue(allowed([0xB5, 2, 0, profile]))
        }
        for host in UInt8(0)...3 { XCTAssertTrue(allowed([0xB1, 1, host])) }
        XCTAssertTrue(allowed([0xB1, 1, 0xFF]))
        XCTAssertTrue(allowed([0xB1, 1, 0xFE]))
        for profile in UInt8(0)...3 {
            XCTAssertTrue(allowed([0xB6, 1, profile, 0xFF]))
            XCTAssertTrue(allowed([0xB6, 1, profile, 0]))
        }
        XCTAssertTrue(allowed([5, 0, 254]))
        XCTAssertTrue(allowed([5, 0, 255]))
        XCTAssertTrue(allowed([5, 1, 0]))
        XCTAssertTrue(allowed([5, 1, 35]))
        XCTAssertTrue(allowed([0xB9, 1, 0]))
        XCTAssertTrue(allowed([0xB5, 3, 0, 1]))
        XCTAssertTrue(allowed([0xB5, 4, 0, 1]))
        XCTAssertTrue(allowed([0xB5, 5, 2]))
        XCTAssertTrue(allowed([0xB5, 5, 3, 31]))
        for page: UInt8 in 0...2 { XCTAssertTrue(allowed([0xB8, page])) }
        let forbidden: [[UInt8]] = [[2, 0], [4, 0], [5, 0], [15, 0],
                                    [3, 8], [1, 9], [1], [1, 0, 0],
                                    [4, 0, 8, 0], [4, 0, 8], [4, 0, 8, 0xFF, 0],
                                    [7, 1, 0], [7, 2, 0], [7, 3, 0],
                                    [7, 0, 4], [7, 0, 0, 0],
                                    [5, 1, 36], [5, 1, 254], [5, 1, 11, 0],
                                    [5, 2, 11], [5, 0, 0], [5, 0, 253],
                                    [0xB1, 1, 4], [0xB1, 2, 0xFF],
                                    [0xB1, 1, 0xFD], [0xB1, 1, 0, 0],
                                    [0xB2, 1, 1, 0xFF], [0xB2, 1, 0, 0],
                                    [0xB2, 1, 0, 0xFF, 0],
                                    [0xB5, 1, 1, 1], [0xB5, 5, 1, 1],
                                    [0xB5, 5, 2, 0], [0xB5, 5, 3, 32],
                                    [0xB5, 1, 0, 4], [0xB5, 1, 0],
                                    [0xB6, 2, 0, 0], [0xB6, 1, 4, 0],
                                    [0xB6, 1, 0], [0xB6, 1, 0, 0, 0],
                                    [0xB9, 0, 0], [0xB9, 1, 1], [0xB9, 1],
                                    [0xBA, 1, 1], [0xBA, 2, 0, 0],
                                    [0xBA, 3, 0], [0xBA, 2],
                                    [0xB9, 1, 0, 0], [0xB8, 3], [0xB8, 0, 0]]
        for packet in forbidden {
            XCTAssertFalse(allowed(packet))
        }
    }

    func testStartupShortcutWriteUsesItsOwnBoundedGate() {
        func permitted(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_startup_profiles_set_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        let legacy: [UInt8] = [0xBA, 1, 1, 0x01, 0x00, 0x03, 0x06]
        let capture: [UInt8] = [0xBA, 2, 1, 0x01, 0x00, 0x50, 0x06]
        XCTAssertTrue(permitted(legacy))
        XCTAssertTrue(permitted(capture))
        XCTAssertFalse(allowed(legacy))
        XCTAssertFalse(allowed(capture))
        for invalid: [UInt8] in [[0xBA, 1, 1, 0x10, 0, 0, 0],
                                 [0xBA, 2, 1, 0, 0, 0x80, 0],
                                 [0xBA, 2, 1, 0, 0, 0x20, 0],
                                 [0xBA, 2, 0, 0, 0, 0, 0],
                                 [0xBA, 2, 1, 0, 0, 0],
                                 [0xBA, 3, 1, 0, 0, 0, 0]] {
            XCTAssertFalse(permitted(invalid))
        }
    }

    func testVolatileUSBModeHasSeparateExactGate() {
        func permitted(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_mode_switch_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        for mode: UInt8 in [0, 6] {
            let request: [UInt8] = [4, 0, 5, mode]
            XCTAssertTrue(permitted(request))
            XCTAssertFalse(allowed(request))
        }
        for request: [UInt8] in [[4, 0, 5, 1], [4, 0, 5, 2], [4, 0, 5, 7],
                                 [4, 0, 5, 0, 0], [4, 0, 5], [4, 0, 1, 0],
                                 [4, 1, 5, 0], [4, 0, 10, 0]] {
            XCTAssertFalse(permitted(request))
        }
    }

    func testManufacturerForgetHasSeparateExactCommandGate() {
        func permitted(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_forget_host_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        for mode: UInt8 in [0, 6, 7, 0xFF] {
            XCTAssertTrue(permitted([4, 0, 9, mode]))
            XCTAssertFalse(allowed([4, 0, 9, mode]))
        }
        for packet: [UInt8] in [[4, 0, 9, 1], [4, 0, 9, 8],
                                [4, 0, 9], [4, 0, 9, 0, 0],
                                [4, 0, 8, 0], [4, 1, 9, 0]] {
            XCTAssertFalse(permitted(packet))
        }
    }

    func testFaceSequenceMutationHasSeparateBoundedGate() {
        func permitted(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_face_sequence_set_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        var value = [UInt8](repeating: 0, count: 40)
        value[0...5] = [0xB5, 1, 1, 1, 3, 1]
        value[8] = 1
        value[10] = 100
        XCTAssertTrue(permitted(value))
        XCTAssertFalse(allowed(value))
        var extended = value
        extended[1] = 2
        extended[6] = 2
        extended[8] = 0
        extended[9] = 1 // Switch L output.
        XCTAssertTrue(permitted(extended))
        XCTAssertFalse(allowed(extended))
        extended[9] = 0x10 // System output is forbidden.
        XCTAssertFalse(permitted(extended))
        extended[9] = 0
        extended[8] = 0x30 // Opposing D-pad directions.
        XCTAssertFalse(permitted(extended))
        extended[1] = 1 // Legacy protocol never accepts extended marker.
        XCTAssertFalse(permitted(extended))
        var single = value
        single[1] = 3
        single[4] = 1 // One face trigger.
        single[6] = 3
        single[8] = 0
        single[9] = 1 // Switch L output.
        XCTAssertTrue(permitted(single))
        single[1] = 2 // V2 cannot write a V3 record.
        XCTAssertFalse(permitted(single))
        single[1] = 3
        single[4] = 3 // V3 requires exactly one trigger.
        XCTAssertFalse(permitted(single))
        var button = single
        button[1] = 4
        button[4] = 8 // Mapped Switch L, not a face-bit mask.
        button[6] = 4
        XCTAssertTrue(permitted(button))
        button[1] = 3
        XCTAssertFalse(permitted(button))
        button[1] = 4
        button[4] = 10 // Outside the V4 safe trigger code set.
        XCTAssertFalse(permitted(button))
        var disabled = value
        disabled[4] = 0
        disabled[5] = 0
        disabled[8] = 0
        disabled[10] = 0
        XCTAssertTrue(permitted(disabled))
        for index in [0, 1, 2, 3, 4, 5, 6, 8, 9, 10, 12, 39] {
            var invalid = value
            invalid[index] = index == 10 ? 1 : 0xFF
            XCTAssertFalse(permitted(invalid), "Invalid byte at \(index) must be rejected")
        }
        XCTAssertFalse(permitted(Array(value.dropLast())))
    }

    func testV5MacroTransactionHasSeparateBoundedGate() {
        func permitted(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_face_sequence_v5_write_allowed($0.baseAddress,
                                                       Int32($0.count)) != 0
            }
        }
        let begin: [UInt8] = [0xB5, 5, 4, 1, 0, 0, 0,
                              156, 0, 0, 0, 0, 0,
                              8, 1, 0, 0, 0, 0] // 264-byte target.
        let part: [UInt8] = [0xB5, 5, 5, 1, 0, 0, 0, 0, 2, 1, 2]
        let commit: [UInt8] = [0xB5, 5, 6, 1, 0, 0, 0]
        let cancel: [UInt8] = [0xB5, 5, 7, 1, 0, 0, 0]
        for packet in [begin, part, commit, cancel] {
            XCTAssertTrue(permitted(packet))
            XCTAssertFalse(allowed(packet))
        }
        var legacyBegin = begin
        legacyBegin[7] = 152
        legacyBegin[8] = 0
        XCTAssertTrue(permitted(legacyBegin))
        var emptyBegin = begin
        emptyBegin[7] = 0
        emptyBegin[8] = 0
        XCTAssertTrue(permitted(emptyBegin))
        emptyBegin[9] = 1
        XCTAssertFalse(permitted(emptyBegin))
        var zeroToken = begin
        zeroToken[3] = 0
        XCTAssertFalse(permitted(zeroToken))
        var badLength = begin
        badLength[13] = 157
        badLength[14] = 0
        XCTAssertFalse(permitted(badLength))
        var badPart = part
        badPart[8] = 3
        XCTAssertFalse(permitted(badPart))
        badPart = part
        badPart[7] = 32
        XCTAssertFalse(permitted(badPart))
        XCTAssertFalse(permitted([0xB5, 5, 3, 1, 0, 0, 0]))
        XCTAssertFalse(permitted(commit + [0]))
    }

    func testSavedHostMetadataHasAddressGuardedGate() {
        func permitted(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_host_metadata_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        let address: [UInt8] = [1, 2, 3, 4, 5, 6]
        let valid: [[UInt8]] = [
            [0xB2, 1, 2, 0, 2, 2] + address,
            [0xB2, 1, 3, 0, 3] + address,
            [0xB2, 1, 4, 0] + address,
            [0xB2, 1, 5, 0, 0] + address,
        ]
        for packet in valid {
            XCTAssertTrue(permitted(packet))
            XCTAssertFalse(allowed(packet))
        }
        for packet in [[0xB2, 1, 2, 0, 1, 2] + address,
                       [0xB2, 1, 2, 0, 2, 1] + address,
                       [0xB2, 1, 3, 0, 4] + address,
                       [0xB2, 1, 5, 0, 4] + address,
                       [0xB2, 1, 4, 4] + address,
                       [0xB2, 1, 1, 0] + address,
                       [0xB2, 1, 4, 0] + address + [0]] {
            XCTAssertFalse(permitted(packet))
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

    func testMapperResetGateOnlyPermitsOneManufacturerMode() {
        func permitted(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_mapper_reset_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        for mode: UInt8 in [2, 3, 4, 5, 6, 7, 14, 15, 16] {
            XCTAssertTrue(permitted([4, 8, mode, 255]))
        }
        for packet: [UInt8] in [[4, 8, 1, 255], [4, 8, 0, 255],
                                [4, 8, 8, 255], [4, 8, 17, 255],
                                [4, 8, 2, 0], [4, 7, 2, 255],
                                [4, 8, 2], [4, 8, 2, 255, 0]] {
            XCTAssertFalse(permitted(packet))
            XCTAssertFalse(allowed(packet))
        }
    }

    func testMapperPreviewGateCannotResetOrSaveSettings() {
        func permitted(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_mapper_preview_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        for mode: UInt8 in [8, 9, 10, 11, 12, 13, 17, 18, 19, 20] {
            XCTAssertTrue(permitted([4, 8, mode, 255]))
        }
        for packet: [UInt8] in [[4, 8, 2, 255], [4, 8, 16, 255],
                                [4, 8, 21, 255], [4, 0, 255, 255],
                                [2, 8, 0, 255], [4, 8, 20, 0],
                                [4, 8, 20], [4, 8, 20, 255, 0]] {
            XCTAssertFalse(permitted(packet))
        }
    }

    func testProfileSwitchHasItsOwnExactMutationGate() {
        func allowedSwitch(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_profile_switch_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        for slot: UInt8 in 0...3 { XCTAssertTrue(allowedSwitch([7, 1, slot])) }
        for packet: [UInt8] in [[7, 0, 0], [7, 2, 0], [7, 3, 0],
                                [7, 1, 4], [7, 1], [7, 1, 0, 0],
                                [4, 0, 255, 255], [0xB9, 1, 0]] {
            XCTAssertFalse(allowedSwitch(packet))
        }
        XCTAssertFalse(allowed([7, 1, 0]))
    }

    func testProfileRenameHasItsOwnExactMutationGate() {
        func allowedRename(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_profile_rename_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        let valid: [UInt8] = [7, 2, 1, 0, 65] + [UInt8](repeating: 0, count: 23)
        XCTAssertTrue(allowedRename(valid))
        XCTAssertFalse(allowed(valid))
        XCTAssertFalse(allowedRename([7, 2, 1]))
        for packet: [UInt8] in [[7, 2, 4, 0, 65] + [UInt8](repeating: 0, count: 23),
                                [7, 2, 1, 1, 65] + [UInt8](repeating: 0, count: 23),
                                [7, 2, 1, 0, 0] + [UInt8](repeating: 0, count: 23),
                                [7, 2, 1, 0, 65, 0, 66] +
                                    [UInt8](repeating: 0, count: 21),
                                [7, 2, 1, 0, 10] + [UInt8](repeating: 0, count: 23)] {
            XCTAssertFalse(allowedRename(packet))
        }
    }

    func testProfileCopyHasItsOwnExactMutationGate() {
        func allowedCopy(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_profile_copy_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        XCTAssertTrue(allowedCopy([7, 3, 0, 1]))
        XCTAssertFalse(allowed([7, 3, 0, 1]))
        for packet: [UInt8] in [[7, 3, 0, 0], [7, 3, 4, 1],
                                [7, 3, 0, 4], [7, 3, 0],
                                [7, 3, 0, 1, 0], [7, 2, 0, 1]] {
            XCTAssertFalse(allowedCopy(packet))
        }
    }

    func testInactiveProfileRestoreHasSeparateExactPacketGate() {
        func restoreAllowed(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_profile_restore_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        let fixed: [UInt8] = [0xB7, 1, 0, 2, 7, 0, 0, 0]
        XCTAssertTrue(restoreAllowed(fixed + [65, 0] + [UInt8](repeating: 0, count: 8)))
        XCTAssertTrue(restoreAllowed([0xB7, 1, 1, 2, 7, 0, 0, 0, 0, 1, 42]))
        XCTAssertTrue(restoreAllowed([0xB7, 1, 2, 2, 7, 0, 0, 0]))
        XCTAssertTrue(restoreAllowed([0xB7, 1, 3, 2, 7, 0, 0, 0]))
        for packet in [fixed, [0xB7, 2, 2, 2, 7, 0, 0, 0],
                       [0xB7, 1, 2, 4, 7, 0, 0, 0],
                       [0xB7, 1, 2, 2, 0, 0, 0, 0],
                       [0xB7, 1, 1, 2, 7, 0, 0, 0, 0, 0],
                       [0xB7, 1, 4, 2, 7, 0, 0, 0]] {
            XCTAssertFalse(restoreAllowed(packet))
            XCTAssertFalse(allowed(packet))
        }
    }

    func testSavedHostSelectionGateCannotEditPairingOrWakePolicy() {
        func hostAllowed(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_host_selection_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        XCTAssertTrue(hostAllowed([0xB2, 1, 1, 0xFF]))
        XCTAssertTrue(hostAllowed([0xB2, 1, 1, 2, 1, 2, 3, 4, 5, 6]))
        for packet: [UInt8] in [[0xB2, 1, 1], [0xB2, 1, 1, 4],
                                [0xB2, 1, 1, 2], [0xB2, 1, 1, 0xFF, 0],
                                [0xB2, 1, 2, 2, 2, 2, 1, 2, 3, 4, 5, 6],
                                [0xB2, 1, 3, 2, 1, 1, 2, 3, 4, 5, 6],
                                [0xB2, 1, 4, 2, 1, 2, 3, 4, 5, 6]] {
            XCTAssertFalse(hostAllowed(packet))
            XCTAssertFalse(allowed(packet))
        }
    }

    func testIMUCalibrationHasItsOwnExactCommandGate() {
        func allowed(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_imu_calibration_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        XCTAssertTrue(allowed([4, 5, 1, 255]))
        for packet: [UInt8] in [[4, 5, 2, 255], [4, 2, 1, 255],
                                [4, 5, 1, 0], [4, 5, 1], [4, 5, 1, 255, 0],
                                [4, 0, 255, 255], [2, 5, 1, 255, 0]] {
            XCTAssertFalse(allowed(packet))
        }
    }

    func testHapticPulseHasItsOwnExactCommandGate() {
        func allowed(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_haptic_test_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        XCTAssertTrue(allowed([4, 6, 1, 255]))
        for packet: [UInt8] in [[4, 6, 0, 255], [4, 5, 1, 255],
                                [4, 6, 1, 0], [4, 6, 1], [4, 6, 1, 255, 0],
                                [4, 0, 255, 255]] {
            XCTAssertFalse(allowed(packet))
        }
    }

    func testGuidedCalibrationGateAllowsOnlyStartAndFinish() {
        func allowed(_ bytes: [UInt8]) -> Bool {
            bytes.withUnsafeBufferPointer {
                gcu_usb_guided_calibration_allowed($0.baseAddress, Int32($0.count)) != 0
            }
        }
        for packet: [UInt8] in [[4, 2, 1, 255], [4, 2, 2, 255],
                                [4, 1, 127, 255], [4, 1, 0, 255]] {
            XCTAssertTrue(allowed(packet))
        }
        for packet: [UInt8] in [[4, 2, 3, 255], [4, 1, 1, 255],
                                [4, 2, 1, 0], [4, 5, 1, 255],
                                [4, 2, 1], [4, 2, 1, 255, 0]] {
            XCTAssertFalse(allowed(packet))
        }
    }
}
