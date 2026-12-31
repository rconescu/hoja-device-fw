import Foundation
import XCTest
@testable import HojaConfigCore

private final class SimulatedUSB: HojaUSBIMUCalibrationTransport,
                                   HojaUSBHapticTestTransport,
                                   HojaUSBGuidedCalibrationTransport,
                                   HojaUSBMapperResetTransport,
                                   HojaUSBProfileRestoreTransport,
                                   HojaUSBForgetHostTransport,
                                   HojaUSBStartupProfilesTransport,
                                   HojaUSBFaceSequenceWriteTransport,
                                   HojaUSBFaceSequenceV5WriteTransport {
    var requests: [Data] = []
    var replies: [Data] = []
    var corruptSecondPass = false
    var rejectRequest = false
    var rejectSave = false
    var rejectSettingsAfter: Int?
    var corruptStagedHapticRead = false
    var wrongSaveReply = false
    var rejectIMUCalibration = false
    var wrongIMUCalibrationReply = false
    var imuCalibrationWrites: [Data] = []
    var wrongHapticReply = false
    var hapticWrites: [Data] = []
    var guidedWrites: [Data] = []
    var mapperResetWrites: [Data] = []
    var wrongMapperResetReply = false
    var corruptMapperResetOtherMode = false
    var wrongGuidedReply = false
    var poorStickTravel = false
    var settingsWrites: [Data] = []
    var padToUSBReport = false
    var profileSnapshotEnabled = true
    var mutateSecondProfilePass = false
    var corruptProfilePadding = false
    var changeSettingsDuringProfileRead = false
    var profileSnapshotRequests = 0
    var faceSequenceEnabled = true
    var faceSequenceV2Enabled = false
    var faceSequenceV3Enabled = false
    var faceSequenceV4Enabled = false
    var faceSequenceV5Enabled = false
    var tearSecondV5Snapshot = false
    var faceSequenceV5MetaReads = 0
    var faceSequenceV5Writes: [Data] = []
    var loseV5CommitAck = false
    var rejectV5Commit = false
    var corruptV5AfterCommit = false
    var changeSettingsOnV5Commit = false
    private var v5LostReply = false
    private var v5Token = Data()
    private var v5Staged = Data()
    private var v5ExpectedLength = 0
    private var v5ExpectedCRC: UInt32 = 0
    var faceSequenceV5Record: Data = {
        var bytes = Data(repeating: 0, count: 156)
        bytes.replaceSubrange(0..<6, with: [0x46, 0x45, 0x53, 0x51, 5, 0])
        return bytes
    }()
    var faceSequenceRequests = 0
    var mutateSecondFacePass = false
    var corruptFacePadding = false
    var changeSettingsDuringFaceRead = false
    var faceSequenceWrites: [Data] = []
    var loseFaceAck = false
    var startupWireVersion: UInt8 = 2
    var startupEnabled: UInt8 = 0
    var startupTargets: UInt8 = 0
    var startupWrites: [Data] = []
    var loseStartupAck = false
    var tearStartupRead = false
    var corruptStartupPadding = false
    private var startupReadCount = 0
    var alterOtherFaceOnWrite = false
    var faceSequences = (0..<4).map { index in
        index == 1 ? HojaFaceSequenceValue(triggerMask: 3,
            steps: [.init(faceMask: 1, durationMs: 100)]) :
            HojaFaceSequenceValue(triggerMask: 0, steps: [])
    }
    var profileRecords = (0..<4).map { index -> Data in
        let name = Data("Slot \(index + 1)".utf8)
        return name + Data(repeating: 0, count: 24 - name.count) +
               Data(repeating: UInt8(index + 1), count: 41)
    }
    var activeProfile = 0
    var profileRestoreWrites: [Data] = []
    var loseProfileCommitAck = false
    var forgetWrites: [Data] = []
    var loseForgetAck = false
    var corruptForgetOtherBlock = false
    private var stagedProfile: Data?
    private var stagedSlot = 0
    private var stagedToken = Data()
    var blocks: [HojaConfigBlock: Data]
    var statics: [HojaStaticBlock: Data]
    private var readCount: [UInt8: Int] = [:]

    init() {
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: UInt8($0.rawValue + 1), count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        blocks[.gamepad]![0] = 0x14
        blocks[.haptic] = Data([0x11, 128, 1, 0, 0, 0, 0, 0])
        blocks[.imu]![0] = 0x14
        blocks[.hover]![0] = 0x15
        blocks[.hover]![1] = 1
        blocks[.hover]![146] = 1
        blocks[.hover]![147] = 1
        blocks[.hover]![148] = 1
        blocks[.analog]![0] = 0x13
        blocks[.analog]![1] = 1
        blocks[.analog]![696] = 61
        blocks[.analog]![697] = 71
        for base in [10, 346] {
            for slot in 0..<16 {
                let offset = base + slot * 21
                blocks[.analog]![offset + 20] = 1
                let bits = Float(1000).bitPattern
                for byte in 0..<4 {
                    blocks[.analog]![offset + 12 + byte] =
                        UInt8(truncatingIfNeeded: bits >> (byte * 8))
                }
            }
        }
        self.blocks = blocks
        var device = Data(repeating: 0, count: 802)
        device.replaceSubrange(0..<5, with: Data("GCU 1".utf8))
        device.replaceSubrange(704..<708, with: Data([0xD3, 0x2C, 0x35, 0x6B]))
        device[708] = 7
        var radio = Data(repeating: 0, count: 63)
        radio.replaceSubrange(0..<5, with: Data("ESP32".utf8))
        radio[25] = 5
        radio[26] = 0xB0
        radio[27] = 1
        radio[28] = 1
        radio[24] = 1
        radio[29] = 2
        radio[56] = 1
        radio[54] = 1
        radio.replaceSubrange(57..<63, with: Data([3, 4, 5, 6, 7, 8]))
        var input = Data(repeating: 0, count: 360)
        input[0] = 1
        input.replaceSubrange(1..<6, with: Data("South".utf8))
        var battery = Data(repeating: 0, count: 76)
        battery[0] = 0xB0
        battery[1] = 0x04
        battery[26] = 2
        var rgb = Data(repeating: 0, count: 258)
        rgb[0] = 1
        rgb.replaceSubrange(1..<5, with: Data("Face".utf8))
        statics = [.device: device, .input: input, .analog: Data([0x4F]),
                   .haptic: Data([3]), .imu: Data([15]), .battery: battery,
                   .bluetooth: radio, .rgb: rgb]
    }

    func sendReadRequest(_ request: Data) throws {
        requests.append(request)
        if request.count >= 3 && request[0] == 0xB5 && request[1] == 5 {
            guard faceSequenceV5Enabled else { return }
            let crc = HojaProfileSnapshotReader.crc32(faceSequenceV5Record)
            let recordStatus: UInt8 = faceSequenceV5Record.isEmpty ? 2 :
                faceSequenceV5Record[4] == 5 ? 0 : 1
            func u32(_ value: UInt32) -> [UInt8] {
                (0..<4).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) }
            }
            var reply: Data
            if request.count == 3 && request[2] == 2 {
                faceSequenceV5MetaReads += 1
                let reported = tearSecondV5Snapshot && faceSequenceV5MetaReads == 2 ? crc ^ 1 : crc
                reply = Data([0xB5, 5, 2, recordStatus,
                              UInt8(truncatingIfNeeded: faceSequenceV5Record.count),
                              UInt8(truncatingIfNeeded: faceSequenceV5Record.count >> 8)] +
                             u32(reported))
            } else if request.count == 4 && request[2] == 3 {
                guard recordStatus == 0 else { return }
                let offset = Int(request[3]) * 32
                guard offset < faceSequenceV5Record.count else { return }
                let count = min(32, faceSequenceV5Record.count - offset)
                reply = Data([0xB5, 5, 3, 0, request[3], UInt8(count)] + u32(crc))
                reply.append(faceSequenceV5Record[offset..<(offset + count)])
            } else { return }
            if padToUSBReport {
                reply.append(Data(repeating: 0, count: 64 - reply.count))
            }
            replies.append(reply)
            return
        }
        if request.count == 3 && request[0] == 0xBA && request[2] == 0 {
            guard startupWireVersion != 0 && request[1] == startupWireVersion else { return }
            startupReadCount += 1
            let mask = tearStartupRead && startupReadCount == 2 ?
                startupEnabled ^ 1 : startupEnabled
            let packet = Data([0xBA, startupWireVersion, 0, 0,
                               mask, startupTargets, UInt8(activeProfile)])
            var reply = padToUSBReport ?
                packet + Data(repeating: 0, count: 57) : packet
            if corruptStartupPadding && padToUSBReport { reply[63] = 1 }
            replies.append(reply)
            return
        }
        if request.count == 4 && request[0] == 0xB5 {
            if request[1] == 4 && request[2] == 0 && request[3] == 0 &&
                !faceSequenceV4Enabled {
                replies.append(Data([0xB5, 4, 0, 1, 0]) +
                               Data(repeating: 0, count: 59))
                return
            }
            if request[1] == 3 && request[2] == 0 && request[3] == 0 &&
                !faceSequenceV3Enabled {
                replies.append(Data([0xB5, 3, 0, 1, 0]) +
                               Data(repeating: 0, count: 59))
                return
            }
            if request[1] == 2 && request[2] == 0 && request[3] == 0 {
                if !faceSequenceV2Enabled {
                    replies.append(Data([0xB5, 2, 0, 1, 0]) +
                                   Data(repeating: 0, count: 59))
                    return
                }
            }
            guard faceSequenceEnabled, (request[1] == 1 ||
                  (request[1] == 2 && faceSequenceV2Enabled) ||
                  (request[1] == 3 && faceSequenceV3Enabled) ||
                  (request[1] == 4 && faceSequenceV4Enabled)), request[2] == 0,
                  request[3] < 4 else { throw HojaProtocolError.invalidState }
            faceSequenceRequests += 1
            let profile = request[3]
            let firstMask: UInt8 = mutateSecondFacePass && faceSequenceRequests > 4 &&
                profile == 1 ? 2 : 1
            var value = faceSequences[Int(profile)]
            if mutateSecondFacePass && faceSequenceRequests > 4 && profile == 1 {
                value = HojaFaceSequenceValue(triggerMask: 3,
                    steps: [.init(faceMask: firstMask, durationMs: 100)])
            }
            let packet = try HojaFaceSequenceReply(profile: profile, value: value,
                                                    protocolVersion: request[1]).encode()
            var reply = padToUSBReport ?
                packet + Data(repeating: 0, count: 64 - packet.count) : packet
            if corruptFacePadding && padToUSBReport { reply[63] = 1 }
            replies.append(reply)
            if changeSettingsDuringFaceRead && faceSequenceRequests == 8 {
                blocks[.haptic]![1] ^= 1
            }
            return
        }
        if request.count == 3 && request[0] == 7 && request[1] == 0 && request[2] < 4 {
            replies.append(Data([7, 0, 1, 4, UInt8(activeProfile), request[2]]) +
                           profileRecords[Int(request[2])].prefix(24) +
                           Data(repeating: 0, count: 34))
            return
        }
        if request.count == 4 && request[0] == 0xB6 {
            guard profileSnapshotEnabled, request[1] == 1, request[2] < 4 else {
                throw HojaProtocolError.invalidState
            }
            profileSnapshotRequests += 1
            if changeSettingsDuringProfileRead && profileSnapshotRequests == 32 {
                blocks[.haptic]![1] ^= 1
            }
            var record = profileRecords[Int(request[2])]
            if mutateSecondProfilePass && profileSnapshotRequests > 16 &&
                request[2] == 0 { record[0] ^= 1 }
            let crc = HojaProfileSnapshotReader.crc32(record)
            let crcBytes = (0..<4).map { UInt8(truncatingIfNeeded: crc >> ($0 * 8)) }
            let packet: Data
            if request[3] == 0xFF {
                packet = Data([0xB6, 1, request[2], 0xFF, 0,
                               UInt8(truncatingIfNeeded: record.count),
                               UInt8(truncatingIfNeeded: record.count >> 8)] + crcBytes)
            } else {
                let start = Int(request[3]) * 32
                guard start < record.count else { throw HojaProtocolError.invalidState }
                let count = min(32, record.count - start)
                packet = Data([0xB6, 1, request[2], request[3], 0,
                               UInt8(count)] + crcBytes) + record[start..<(start + count)]
            }
            if padToUSBReport {
                var padded = packet + Data(repeating: 0, count: 64 - packet.count)
                if corruptProfilePadding { padded[63] = 1 }
                replies.append(padded)
            } else {
                replies.append(packet)
            }
            return
        }
        guard !rejectRequest, request.count == 2 else {
            throw HojaProtocolError.invalidState
        }
        let key = request[0] << 4 | request[1]
        readCount[key, default: 0] += 1
        var bytes: Data
        if request[0] == 3, let block = HojaStaticBlock(rawValue: request[1]),
           let available = statics[block] { bytes = available }
        else if request[0] == 1, let block = HojaConfigBlock(rawValue: request[1]),
                let available = blocks[block] { bytes = available }
        else { throw HojaProtocolError.invalidState }
        if corruptSecondPass && request == HojaConfigBlock.hover.readRequest &&
            readCount[key] == 2 { bytes[10] ^= 1 }
        if corruptStagedHapticRead && request == HojaConfigBlock.haptic.readRequest &&
            readCount[key] == 3 { bytes[1] ^= 1 }
        replies.append(Data([255]) + Data(repeating: 0, count: 63)) // live input interleave
        for offset in stride(from: 0, to: bytes.count, by: 32) {
            let length = min(32, bytes.count - offset)
            let chunk = Data([request[0], request[1], UInt8(length), UInt8(offset / 32)]) +
                        bytes.subdata(in: offset..<(offset + length))
            replies.append(padToUSBReport ? chunk + Data(repeating: 0, count: 64 - chunk.count) : chunk)
        }
        let terminal = Data([request[0], request[1], 0, 255])
        replies.append(padToUSBReport ? terminal + Data(repeating: 0, count: 60) : terminal)
    }

    func receivePacket(timeoutMs: Int) throws -> Data? {
        if v5LostReply {
            v5LostReply = false
            throw HojaProtocolError.invalidState
        }
        return replies.isEmpty ? nil : replies.removeFirst()
    }

    func sendFaceSequenceV5Request(_ request: Data) throws {
        guard faceSequenceV5Enabled, request.count >= 7,
              request.prefix(2) == Data([0xB5, 5]),
              request[3..<7].contains(where: { $0 != 0 }) else {
            throw HojaProtocolError.invalidState
        }
        faceSequenceV5Writes.append(request)
        let op = request[2]
        var next: UInt8 = 0
        var response: UInt8 = 0
        if op == 4 {
            guard request.count == 19 else { throw HojaProtocolError.invalidLength }
            let oldLength = Int(request[7]) | Int(request[8]) << 8
            let oldCRC = (0..<4).reduce(UInt32(0)) {
                $0 | UInt32(request[9 + $1]) << ($1 * 8)
            }
            if oldLength != faceSequenceV5Record.count ||
                oldCRC != HojaProfileSnapshotReader.crc32(faceSequenceV5Record) {
                response = 3
            } else {
                v5Token = Data(request[3..<7])
                v5ExpectedLength = Int(request[13]) | Int(request[14]) << 8
                v5ExpectedCRC = (0..<4).reduce(UInt32(0)) {
                    $0 | UInt32(request[15 + $1]) << ($1 * 8)
                }
                v5Staged = Data()
            }
        } else if op == 5 {
            guard request.count >= 10, Data(request[3..<7]) == v5Token,
                  request[7] == UInt8(v5Staged.count / 32),
                  request.count == 9 + Int(request[8]) else {
                throw HojaProtocolError.invalidState
            }
            v5Staged.append(request.dropFirst(9))
            next = request[7] + 1
        } else if op == 6 {
            guard request.count == 7, Data(request[3..<7]) == v5Token,
                  v5Staged.count == v5ExpectedLength,
                  HojaProfileSnapshotReader.crc32(v5Staged) == v5ExpectedCRC else {
                throw HojaProtocolError.invalidState
            }
            response = rejectV5Commit ? 1 : 0
            if !rejectV5Commit {
                faceSequenceV5Record = v5Staged
                if corruptV5AfterCommit { faceSequenceV5Record[160] ^= 1 }
                if changeSettingsOnV5Commit { blocks[.haptic]![1] ^= 1 }
            }
            if loseV5CommitAck {
                v5LostReply = true
                return
            }
        } else { throw HojaProtocolError.invalidState }
        let reply = Data([0xB5, 5, op, response, next]) + Data(request[3..<7])
        replies.append(padToUSBReport ? reply + Data(repeating: 0, count: 55) : reply)
    }

    func sendStartupProfilesEditRequest(_ request: Data) throws {
        guard request.count == 7, request[0] == 0xBA,
              request[1] == startupWireVersion, request[2] == 1,
              request[3] == startupEnabled, request[4] == startupTargets else {
            throw HojaProtocolError.invalidState
        }
        startupWrites.append(request)
        startupEnabled = request[5]
        startupTargets = request[6]
        if !loseStartupAck {
            let ack = Data([0xBA, startupWireVersion, 1, 0,
                            startupEnabled, startupTargets, UInt8(activeProfile)])
            replies.append(padToUSBReport ?
                           ack + Data(repeating: 0, count: 57) : ack)
        }
    }

    func sendFaceSequenceRequest(_ request: Data) throws {
        guard request.count == 40, request[0] == 0xB5, request[2] == 1,
              (request[1] == 1 || (request[1] == 2 && faceSequenceV2Enabled) ||
               (request[1] == 3 && faceSequenceV3Enabled) ||
               (request[1] == 4 && faceSequenceV4Enabled)),
              (1...3).contains(request[3]) else { throw HojaProtocolError.invalidState }
        let profile = request[3]
        let value = try HojaFaceSequenceValue.decode(Data(request[4..<40]), profile: profile)
        faceSequenceWrites.append(request)
        faceSequences[Int(profile)] = value
        if alterOtherFaceOnWrite {
            faceSequences[2] = HojaFaceSequenceValue(triggerMask: 3,
                steps: [.init(faceMask: 4, durationMs: 100)])
        }
        if !loseFaceAck {
            let ack = Data([0xB5, request[1], 1, 0, profile])
            replies.append(padToUSBReport ?
                           ack + Data(repeating: 0, count: 59) : ack)
        }
    }

    func sendProfileRestoreRequest(_ request: Data) throws {
        guard request.count >= 8, request[0] == 0xB7, request[1] == 1,
              request[3] < 4 else { throw HojaProtocolError.invalidState }
        profileRestoreWrites.append(request)
        let op = request[2]
        let slot = Int(request[3])
        var nextPart: UInt8 = 0
        if op == 0 {
            guard request.count == 18, slot != activeProfile,
                  Int(request[8]) | Int(request[9]) << 8 ==
                      profileRecords[slot].count else {
                throw HojaProtocolError.invalidState
            }
            stagedProfile = Data()
            stagedSlot = slot
            stagedToken = Data(request[4..<8])
        } else if op == 1 {
            guard request.count >= 11, slot == stagedSlot,
                  stagedToken == request[4..<8],
                  var staged = stagedProfile, request[8] == staged.count / 32,
                  request.count == 10 + Int(request[9]) else {
                throw HojaProtocolError.invalidState
            }
            staged.append(request.dropFirst(10))
            stagedProfile = staged
            nextPart = request[8] + 1
        } else if op == 2 {
            guard request.count == 8, slot == stagedSlot,
                  stagedToken == request[4..<8],
                  let staged = stagedProfile,
                  staged.count == profileRecords[slot].count else {
                throw HojaProtocolError.invalidState
            }
            profileRecords[slot] = staged
            stagedProfile = nil
            if loseProfileCommitAck { return }
        } else { throw HojaProtocolError.invalidState }
        let reply = Data([0xB7, 1, op, 0, UInt8(slot), nextPart]) + request[4..<8]
        replies.append(padToUSBReport ?
                       reply + Data(repeating: 0, count: 54) : reply)
    }

    func sendForgetHostRequest(_ request: Data) throws {
        guard request.count == 4, request.prefix(3) == Data([4, 0, 9]),
              ([0, 6, 7, 0xFF] as [UInt8]).contains(request[3]) else {
            throw HojaProtocolError.invalidState
        }
        forgetWrites.append(request)
        if request[3] == 0xFF {
            statics[.bluetooth]!.replaceSubrange(57..<63,
                with: Data(repeating: 0, count: 6))
            if corruptForgetOtherBlock { blocks[.haptic]![1] ^= 1 }
            if !loseForgetAck {
                let ack = Data([4, 0, 9, 1])
                replies.append(padToUSBReport ?
                    ack + Data(repeating: 0, count: 60) : ack)
            }
            return
        }
        let offset = request[3] == 0 ? 24 : request[3] == 6 ? 30 : 39
        blocks[.gamepad]!.replaceSubrange(offset..<(offset + 6),
                                          with: Data(repeating: 0, count: 6))
        if corruptForgetOtherBlock { blocks[.haptic]![1] ^= 1 }
        if !loseForgetAck {
            let ack = Data([4, 0, 9, 1])
            replies.append(padToUSBReport ? ack + Data(repeating: 0, count: 60) : ack)
        }
    }

    func sendSettingsRequest(_ request: Data) throws {
        if let limit = rejectSettingsAfter, settingsWrites.count >= limit {
            throw HojaProtocolError.invalidState
        }
        settingsWrites.append(request)
        guard request.count >= 4 else { throw HojaProtocolError.invalidLength }
        if request == HojaBlockWriter.saveAll {
            if rejectSave { throw HojaProtocolError.invalidState }
            let ack = Data([4, 0, 255, wrongSaveReply ? 0 : 1])
            replies.append(padToUSBReport ? ack + Data(repeating: 0, count: 60) : ack)
            return
        }
        guard request[0] == 2, let block = HojaConfigBlock(rawValue: request[1]),
              var bytes = blocks[block] else { throw HojaProtocolError.invalidState }
        if request[3] != 255 {
            let offset = Int(request[3]) * 32
            let length = Int(request[2])
            guard request.count == length + 4, length > 0,
                  offset + length <= bytes.count else { throw HojaProtocolError.invalidLength }
            bytes.replaceSubrange(offset..<(offset + length), with: request.dropFirst(4))
            blocks[block] = bytes
        }
    }

    func sendMapperResetRequest(_ request: Data) throws {
        guard request.count == 4, request[0] == 4, request[1] == 8,
              request[3] == 255, ([2, 3, 4, 5, 6, 7, 14, 15, 16] as [UInt8]).contains(request[2]) else {
            throw HojaProtocolError.invalidState
        }
        mapperResetWrites.append(request)
        let modeIndex: Int
        switch request[2] {
        case 14: modeIndex = 6
        case 15: modeIndex = 7
        case 16: modeIndex = 8
        default: modeIndex = Int(request[2]) - 2
        }
        blocks[.input]![1 + modeIndex * 180] = 0
        if request[2] >= 14 { blocks[.input]![1621] = 3 }
        if corruptMapperResetOtherMode { blocks[.input]![2010] ^= 1 }
        replies.append(Data([4, 8, request[2], wrongMapperResetReply ? 0 : 1]))
    }

    func sendIMUCalibrationRequest(_ request: Data) throws {
        guard !rejectIMUCalibration, request == Data([4, 5, 1, 255]) else {
            throw HojaProtocolError.invalidState
        }
        imuCalibrationWrites.append(request)
        blocks[.imu]![1] = 31
        blocks[.imu]![7] = 42
        let ack = Data([4, 5, 1, wrongIMUCalibrationReply ? 0 : 1])
        replies.append(padToUSBReport ? ack + Data(repeating: 0, count: 60) : ack)
    }

    func sendHapticTestRequest(_ request: Data) throws {
        guard request == HojaHapticTest.request else {
            throw HojaProtocolError.invalidState
        }
        hapticWrites.append(request)
        let ack = Data([4, 6, 1, wrongHapticReply ? 0 : 1])
        replies.append(padToUSBReport ? ack + Data(repeating: 0, count: 60) : ack)
    }

    func sendGuidedCalibrationRequest(_ request: Data) throws {
        guard request.count == 4, request[0] == 4, request[3] == 255,
              (request[1] == 2 && (request[2] == 1 || request[2] == 2)) ||
              (request[1] == 1 && (request[2] == 127 || request[2] == 0)) else {
            throw HojaProtocolError.invalidState
        }
        guidedWrites.append(request)
        if request == Data([4, 2, 2, 255]) {
            blocks[.analog]![696] = 51
            blocks[.analog]![697] = 51
            for base in [10, 346] {
                for slot in 0..<16 {
                    let offset = base + slot * 21 + 12
                    let bits = Float(poorStickTravel ? 300 : 1800).bitPattern
                    for byte in 0..<4 {
                        blocks[.analog]![offset + byte] =
                            UInt8(truncatingIfNeeded: bits >> (byte * 8))
                    }
                }
            }
        }
        if request == Data([4, 1, 0, 255]) {
            for slot in [11, 13] {
                let offset = 2 + slot * 4
                blocks[.hover]![offset] = 200
                blocks[.hover]![offset + 1] = 0
                blocks[.hover]![offset + 2] = 216
                blocks[.hover]![offset + 3] = 14
            }
        }
        let ack = Data([4, request[1], request[2], wrongGuidedReply ? 0 : 1])
        replies.append(padToUSBReport ? ack + Data(repeating: 0, count: 60) : ack)
    }
}

final class USBReadWorkflowTests: XCTestCase {
    func testStartupShortcutFallbackAndTornReply() throws {
        let usb = SimulatedUSB()
        usb.startupWireVersion = 1
        usb.startupEnabled = 1
        usb.startupTargets = 2
        usb.padToUSBReport = true
        let value = try XCTUnwrap(HojaUSBStartupProfilesWorkflow.capture(
            from: usb, timeout: 0.001))
        XCTAssertEqual(value.wireVersion, 1)
        XCTAssertEqual(value.target(for: 0), 2)
        XCTAssertTrue(usb.requests.contains(HojaStartupProfiles.readCapture))
        XCTAssertTrue(usb.requests.contains(HojaStartupProfiles.read))
        let unsupported = SimulatedUSB()
        unsupported.startupWireVersion = 0
        XCTAssertNil(try HojaUSBStartupProfilesWorkflow.capture(
            from: unsupported, timeout: 0.001))
        let torn = SimulatedUSB()
        torn.tearStartupRead = true
        XCTAssertThrowsError(try HojaUSBStartupProfilesWorkflow.capture(
            from: torn, timeout: 0.001))
        let padded = SimulatedUSB()
        padded.padToUSBReport = true
        padded.corruptStartupPadding = true
        XCTAssertThrowsError(try HojaUSBStartupProfilesWorkflow.capture(
            from: padded, timeout: 0.001))
    }

    func testStartupShortcutRequiresBoundBackupAndVerifiesPersistence() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        let snapshot = try HojaUSBReadWorkflow.capture(from: usb)
        let current = try XCTUnwrap(HojaUSBStartupProfilesWorkflow.capture(from: usb))
        let bound = try HojaBoundConfigurationBackup.decode(snapshot.privateBackup)
        let shortcut = HojaStartupProfilesBackup.encode(settings: current, bound: bound)
        let desired = try current.replacingCaptureOnly(target: 2)
        let saved = try HojaUSBStartupProfilesWorkflow.perform(
            on: usb, expectedFirmware: snapshot.firmware,
            exportedSettings: snapshot.privateBackup,
            exportedShortcut: shortcut, desired: desired)
        XCTAssertEqual(saved, desired)
        XCTAssertEqual(usb.startupWrites.count, 1)
        XCTAssertTrue(usb.settingsWrites.isEmpty)

        let stale = SimulatedUSB()
        let staleSnapshot = try HojaUSBReadWorkflow.capture(from: stale)
        stale.blocks[.gamepad]![2] ^= 1 // A changed device identity invalidates the export.
        XCTAssertThrowsError(try HojaUSBStartupProfilesWorkflow.perform(
            on: stale, expectedFirmware: staleSnapshot.firmware,
            exportedSettings: staleSnapshot.privateBackup,
            exportedShortcut: shortcut, desired: desired))
        XCTAssertTrue(stale.startupWrites.isEmpty)
    }

    func testStartupShortcutLostAckIsUncertainAndNeverRetried() throws {
        let usb = SimulatedUSB()
        let snapshot = try HojaUSBReadWorkflow.capture(from: usb)
        let current = try XCTUnwrap(HojaUSBStartupProfilesWorkflow.capture(from: usb))
        let bound = try HojaBoundConfigurationBackup.decode(snapshot.privateBackup)
        let shortcut = HojaStartupProfilesBackup.encode(settings: current, bound: bound)
        usb.loseStartupAck = true
        let desired = try current.replacing(direction: 1, target: 3)
        XCTAssertThrowsError(try HojaUSBStartupProfilesWorkflow.perform(
            on: usb, expectedFirmware: snapshot.firmware,
            exportedSettings: snapshot.privateBackup,
            exportedShortcut: shortcut, desired: desired))
        XCTAssertEqual(usb.startupWrites.count, 1)
        XCTAssertEqual(usb.startupEnabled, desired.enabled)
    }
    func testGCU1RGBPaletteRequiresExactHardwareGroupOrder() throws {
        let usb = SimulatedUSB()
        let input = usb.statics[.input]!
        let haptic = usb.statics[.haptic]!
        let imu = usb.statics[.imu]!
        let battery = usb.statics[.battery]!
        let bluetooth = usb.statics[.bluetooth]!
        var rgb = Data(repeating: 0, count: 258)
        rgb[0] = 6
        for (index, name) in ["L Stick", "A", "B", "X", "Y", "Power"].enumerated() {
            rgb.replaceSubrange((1 + index * 8)..<(1 + index * 8 + name.utf8.count),
                                with: name.utf8)
        }
        func details(_ rgb: Data) throws -> HojaUSBHardwareDetails {
            try HojaUSBHardwareDetails(input: input, haptic: haptic, imu: imu,
                                       battery: battery, bluetooth: bluetooth, rgb: rgb)
        }
        XCTAssertTrue(try details(rgb).hasGCU1PaletteOrder)
        var extra = rgb
        extra[0] = 7
        XCTAssertFalse(try details(extra).hasGCU1PaletteOrder)
        rgb[17] = UInt8(ascii: "Z")
        XCTAssertFalse(try details(rgb).hasGCU1PaletteOrder)
    }
    func testPerModeDefaultResetChecksScopeSaveAndReadback() throws {
        for mode in HojaRemapMode.allCases {
            let usb = SimulatedUSB()
            usb.statics[.bluetooth]![55] = 1
            let before = try HojaUSBReadWorkflow.capture(from: usb).privateBackup
            let hardware = try HojaUSBHardwareDetails(
                input: usb.statics[.input]!, haptic: usb.statics[.haptic]!,
                imu: usb.statics[.imu]!, battery: usb.statics[.battery]!,
                bluetooth: usb.statics[.bluetooth]!, rgb: usb.statics[.rgb]!)
            let result = try HojaUSBMapperResetWorkflow.reset(
                mode: mode, exportedCurrentArchive: before,
                hardware: hardware, using: usb)
            XCTAssertEqual(usb.mapperResetWrites.count, 1, mode.title)
            XCTAssertEqual(usb.settingsWrites, [Data([4, 0, 255, 255])], mode.title)
            XCTAssertNotEqual(result.privateBackup, before, mode.title)
        }
    }

    func testMapperResetRejectsStaleBackupUnexpectedMutationAndBadAck() throws {
        let source = SimulatedUSB()
        let backup = try HojaUSBReadWorkflow.capture(from: source).privateBackup
        let hardware = try HojaUSBHardwareDetails(
            input: source.statics[.input]!, haptic: source.statics[.haptic]!,
            imu: source.statics[.imu]!, battery: source.statics[.battery]!,
            bluetooth: source.statics[.bluetooth]!, rgb: source.statics[.rgb]!)
        let stale = SimulatedUSB()
        stale.blocks[.input]![4] ^= 1
        XCTAssertThrowsError(try HojaUSBMapperResetWorkflow.reset(
            mode: .switchPro, exportedCurrentArchive: backup,
            hardware: hardware, using: stale))
        XCTAssertTrue(stale.mapperResetWrites.isEmpty)
        let wrongScope = SimulatedUSB()
        wrongScope.corruptMapperResetOtherMode = true
        XCTAssertThrowsError(try HojaUSBMapperResetWorkflow.reset(
            mode: .switchPro, exportedCurrentArchive: backup,
            hardware: hardware, using: wrongScope))
        XCTAssertTrue(wrongScope.settingsWrites.isEmpty)
        let badAck = SimulatedUSB()
        badAck.wrongMapperResetReply = true
        XCTAssertThrowsError(try HojaUSBMapperResetWorkflow.reset(
            mode: .switchPro, exportedCurrentArchive: backup,
            hardware: hardware, using: badAck))
        XCTAssertTrue(badAck.settingsWrites.isEmpty)

        let alreadyDefault = SimulatedUSB()
        alreadyDefault.blocks[.input]![1] = 0
        let current = try HojaUSBReadWorkflow.capture(from: alreadyDefault).privateBackup
        let unchanged = try HojaUSBMapperResetWorkflow.reset(
            mode: .switchPro, exportedCurrentArchive: current,
            hardware: hardware, using: alreadyDefault)
        XCTAssertEqual(unchanged.privateBackup, current)
        XCTAssertTrue(alreadyDefault.settingsWrites.isEmpty)
    }
    func testGuardedInactiveProfileRestoreAndUncertainCommit() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        let settings = try HojaUSBReadWorkflow.capture(from: usb).privateBackup
        let current = try HojaUSBProfileSnapshotWorkflow.capture(
            from: usb, expectedSettings: settings)
        let info = try XCTUnwrap(HojaUSBProfileInfoWorkflow.capture(from: usb))
        var targetRecords = try HojaPrivateProfilesBackup.decode(current).records
        targetRecords[2][30] ^= 0x5A
        let bound = try HojaPrivateProfilesBackup.decode(current)
        let target = try HojaPrivateProfilesBackup(
            firmware: bound.firmware, deviceMAC: bound.deviceMAC,
            records: targetRecords).encode()
        let saved = try HojaUSBProfileRestoreWorkflow.perform(
            on: usb, expectedSettings: settings,
            exportedCurrentProfiles: current, targetArchive: target,
            profile: 2, expectedInfo: info)
        XCTAssertEqual(try HojaPrivateProfilesBackup.decode(saved).records[2], targetRecords[2])
        XCTAssertEqual(usb.activeProfile, 0)
        XCTAssertTrue(usb.settingsWrites.isEmpty)
        XCTAssertEqual(usb.profileRestoreWrites.last?[2], 2)

        let stale = SimulatedUSB()
        stale.profileRecords[2][30] ^= 1
        XCTAssertThrowsError(try HojaUSBProfileRestoreWorkflow.perform(
            on: stale, expectedSettings: settings,
            exportedCurrentProfiles: current, targetArchive: target,
            profile: 2, expectedInfo: info))
        XCTAssertTrue(stale.profileRestoreWrites.isEmpty)
        XCTAssertThrowsError(try HojaUSBProfileRestoreWorkflow.perform(
            on: usb, expectedSettings: settings,
            exportedCurrentProfiles: saved, targetArchive: current,
            profile: 0, expectedInfo: info))
        let lost = SimulatedUSB()
        let lostSettings = try HojaUSBReadWorkflow.capture(from: lost).privateBackup
        let lostCurrent = try HojaUSBProfileSnapshotWorkflow.capture(
            from: lost, expectedSettings: lostSettings)
        let lostInfo = try XCTUnwrap(HojaUSBProfileInfoWorkflow.capture(from: lost))
        lost.loseProfileCommitAck = true
        XCTAssertThrowsError(try HojaUSBProfileRestoreWorkflow.perform(
            on: lost, expectedSettings: lostSettings,
            exportedCurrentProfiles: lostCurrent, targetArchive: target,
            profile: 2, expectedInfo: lostInfo))
        XCTAssertEqual(lost.profileRecords[2], targetRecords[2])
    }
    func testPortablePresetUsesGuardedInactiveRestoreTransport() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        var rgb = Data(repeating: 0, count: 258)
        rgb[0] = 6
        for (index, name) in ["L Stick", "A", "B", "X", "Y", "Power"].enumerated() {
            rgb.replaceSubrange((1 + index * 8)..<(1 + index * 8 + name.utf8.count),
                                with: name.utf8)
        }
        usb.statics[.rgb] = rgb
        var record = Data(repeating: 0, count: 3_027)
        record.replaceSubrange(0..<7, with: Data("Default".utf8))
        for offset in [696, 698, 702, 704] { record[offset] = 100 }
        for offset in [706, 708] {
            record[offset] = 88
            record[offset + 1] = 2
        }
        record[710] = 51
        record[711] = 51
        for offset in 713..<719 { record[offset] = 100 }
        record[722] = 1
        record[723] = 0x12
        record[724] = 1
        record[725] = 44
        record[726] = 1
        record[855] = 0
        record[856] = 8
        let inputBase = 24 + 688 + 9 + 2 + 256
        record[inputBase] = 0x14
        record[inputBase + 1 + 9 * 36 * 5] = 1
        record[inputBase + 2 + 9 * 36 * 5] = 1
        for mode in 0..<9 {
            let slot = inputBase + 1 + mode * 180
            record.replaceSubrange(slot..<(slot + 5), with: [0, 0, 0, 0, 0xFF])
        }
        usb.profileRecords = Array(repeating: record, count: 4)
        let snapshot = try HojaUSBReadWorkflow.capture(from: usb)
        let settings = snapshot.privateBackup
        let current = try HojaUSBProfileSnapshotWorkflow.capture(
            from: usb, expectedSettings: settings)
        let info = try XCTUnwrap(HojaUSBProfileInfoWorkflow.capture(from: usb))
        let hardware = try HojaUSBHardwareWorkflow.capture(from: usb)
        var foreignRecord = record
        foreignRecord[727] = 0x5A
        foreignRecord[100] = 0xA5 // Source calibration cannot cross.
        foreignRecord[1000] = 0xA5 // Source mapping cannot cross.
        foreignRecord[inputBase + 5] = 1 // A to B in the optional mapping preset.
        let bound = try HojaPrivateProfilesBackup.decode(current)
        let foreign = try HojaPrivateProfilesBackup(
            firmware: bound.firmware,
            deviceMAC: Data([9, 8, 7, 6, 5, 4]),
            records: Array(repeating: foreignRecord, count: 4)).encode()
        let preset = try HojaPortableProfilePreset.export(
            current: foreign, source: 1, hardware: hardware)
        let target = try HojaPortableProfilePreset.decode(preset).targetArchive(
            current: current, destination: 2, hardware: hardware)
        let saved = try HojaUSBProfileRestoreWorkflow.perform(
            on: usb, expectedSettings: settings,
            exportedCurrentProfiles: current, targetArchive: target,
            profile: 2, expectedInfo: info)
        let result = try HojaPrivateProfilesBackup.decode(saved)
        XCTAssertEqual(result.records[2][727], 0x5A)
        XCTAssertEqual(result.records[2][100], record[100])
        XCTAssertEqual(result.records[2][1000], record[1000])
        XCTAssertEqual(result.records[1], record)
        XCTAssertTrue(usb.settingsWrites.isEmpty)

        let afterAppearance = try HojaUSBProfileSnapshotWorkflow.capture(
            from: usb, expectedSettings: settings)
        let mappingPreset = try HojaPortableProfilePreset.export(
            current: foreign, source: 1, hardware: hardware,
            device: snapshot.device, includeMappings: true)
        let mappingTarget = try HojaPortableProfilePreset.decode(mappingPreset).targetArchive(
            current: afterAppearance, destination: 3, hardware: hardware,
            device: snapshot.device)
        let afterMapping = try HojaUSBProfileRestoreWorkflow.perform(
            on: usb, expectedSettings: settings,
            exportedCurrentProfiles: afterAppearance, targetArchive: mappingTarget,
            profile: 3, expectedInfo: info)
        let verified = try HojaPrivateProfilesBackup.decode(afterMapping)
        XCTAssertEqual(verified.records[3][inputBase + 5], 1)
        XCTAssertEqual(verified.records[3][100], record[100])
        XCTAssertEqual(verified.records[2], result.records[2])
        XCTAssertEqual(verified.records[1], record)
        XCTAssertTrue(usb.settingsWrites.isEmpty)
    }
    func testReadOnlyUSBProfileExportMatchesTwoPassesAndSettingsEpoch() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        let expected = try HojaUSBReadWorkflow.capture(from: usb).privateBackup
        let archive = try HojaUSBProfileSnapshotWorkflow.capture(
            from: usb, expectedSettings: expected)
        let decoded = try HojaPrivateProfilesBackup.decode(archive)
        XCTAssertEqual(decoded.records, usb.profileRecords)
        XCTAssertEqual(decoded.deviceMAC, Data([2, 3, 4, 5, 6, 7]))
        XCTAssertEqual(usb.profileSnapshotRequests, 32)
        XCTAssertTrue(usb.settingsWrites.isEmpty)
    }

    func testReadOnlyV5MacroExportBindsTwoSnapshotsToUnchangedSettings() throws {
        let usb = SimulatedUSB()
        usb.faceSequenceV5Enabled = true
        usb.padToUSBReport = true
        let expected = try HojaUSBReadWorkflow.capture(from: usb).privateBackup
        let archive = try HojaUSBFaceSequenceV5ReadWorkflow.capture(
            from: usb, expectedSettings: expected)
        let decoded = try HojaFaceSequenceV5Backup.decode(archive)
        XCTAssertEqual(decoded.record, usb.faceSequenceV5Record)
        XCTAssertEqual(decoded.deviceMAC, Data([2, 3, 4, 5, 6, 7]))
        XCTAssertEqual(usb.faceSequenceV5MetaReads, 2)
        XCTAssertTrue(usb.settingsWrites.isEmpty)

        let torn = SimulatedUSB()
        torn.faceSequenceV5Enabled = true
        torn.tearSecondV5Snapshot = true
        let tornExpected = try HojaUSBReadWorkflow.capture(from: torn).privateBackup
        XCTAssertThrowsError(try HojaUSBFaceSequenceV5ReadWorkflow.capture(
            from: torn, expectedSettings: tornExpected))
        XCTAssertTrue(torn.settingsWrites.isEmpty)
        XCTAssertThrowsError(try HojaUSBFaceSequenceV5ReadWorkflow.capture(
            from: usb, expectedSettings: Data([1, 2, 3])))
    }

    func testV5MacroWriteStagesWholeRecordAndVerifiesDurableReadback() throws {
        let usb = SimulatedUSB()
        usb.faceSequenceV5Enabled = true
        usb.padToUSBReport = true
        let settings = try HojaUSBReadWorkflow.capture(from: usb)
        let archive = try HojaUSBFaceSequenceV5ReadWorkflow.capture(
            from: usb, expectedSettings: settings.privateBackup)
        let original = try HojaV5MacroRecord.decode(usb.faceSequenceV5Record)
        let assignment = HojaV5MacroAssignment(profile: 1, mode: .wiiNunchuk,
            triggerCode: 0, steps: [.init(digitalMask: 1 << 1, durationMs: 100)])
        let desired = try HojaV5MacroRecord(legacy: original.legacy,
                                            assignments: [assignment])
        let saved = try HojaUSBFaceSequenceV5WriteWorkflow.perform(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup,
            exportedV5Archive: archive, targetRecord: desired)
        XCTAssertEqual(try HojaFaceSequenceV5Backup.decode(saved).record,
                       try desired.encode())
        XCTAssertEqual(usb.faceSequenceV5Writes.first?[2], 4)
        XCTAssertEqual(usb.faceSequenceV5Writes.last?[2], 6)
        XCTAssertEqual(usb.faceSequenceV5Writes.filter { $0[2] == 5 }.count, 9)
        XCTAssertTrue(usb.settingsWrites.isEmpty)

        let stale = SimulatedUSB()
        stale.faceSequenceV5Enabled = true
        let oldSettings = try HojaUSBReadWorkflow.capture(from: stale)
        let oldArchive = try HojaUSBFaceSequenceV5ReadWorkflow.capture(
            from: stale, expectedSettings: oldSettings.privateBackup)
        stale.faceSequenceV5Record = try desired.encode()
        XCTAssertThrowsError(try HojaUSBFaceSequenceV5WriteWorkflow.perform(
            on: stale, expectedFirmware: oldSettings.firmware,
            expectedSettings: oldSettings.privateBackup,
            exportedV5Archive: oldArchive, targetRecord: desired))
        XCTAssertTrue(stale.faceSequenceV5Writes.isEmpty)
    }

    func testV5MacroMaximumRecordCompletesAllPartsAndTwoReadbacks() throws {
        let usb = SimulatedUSB()
        usb.faceSequenceV5Enabled = true
        let settings = try HojaUSBReadWorkflow.capture(from: usb)
        let archive = try HojaUSBFaceSequenceV5ReadWorkflow.capture(
            from: usb, expectedSettings: settings.privateBackup)
        let legacy = try HojaV5MacroRecord.decode(usb.faceSequenceV5Record).legacy
        let assignments = (0..<8).map { trigger in
            HojaV5MacroAssignment(profile: 1, mode: .wiiNunchuk,
                triggerCode: UInt8(trigger),
                steps: [.init(digitalMask: 1 << 1, durationMs: 100)])
        }
        let desired = try HojaV5MacroRecord(legacy: legacy, assignments: assignments)
        XCTAssertEqual(try desired.encode().count, 1020)
        let saved = try HojaUSBFaceSequenceV5WriteWorkflow.perform(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup,
            exportedV5Archive: archive, targetRecord: desired)
        XCTAssertEqual(try HojaFaceSequenceV5Backup.decode(saved).record,
                       try desired.encode())
        XCTAssertEqual(usb.faceSequenceV5Writes.filter { $0[2] == 5 }.count, 32)
    }

    func testV5ArchiveRestoreChangesLegacyOnlyThroughBoundRestorePath() throws {
        let usb = SimulatedUSB()
        usb.faceSequenceV5Enabled = true
        let settings = try HojaUSBReadWorkflow.capture(from: usb)
        let current = try HojaUSBFaceSequenceV5ReadWorkflow.capture(
            from: usb, expectedSettings: settings.privateBackup)
        let bound = try HojaFaceSequenceV5Backup.decode(current)
        var legacy = try HojaV5MacroRecord.decode(bound.record).legacy
        legacy[2] = HojaFaceSequenceValue(triggerMask: 3,
            steps: [.init(faceMask: 1, durationMs: 100)])
        let desired = try HojaV5MacroRecord(legacy: legacy, assignments: [
            .init(profile: 1, mode: .wiiNunchuk, triggerCode: 0,
                  steps: [.init(digitalMask: 1 << 1, durationMs: 100)])
        ])
        let prior = try HojaFaceSequenceV5Backup(
            firmware: settings.firmware, deviceMAC: bound.deviceMAC,
            record: desired.encode()).encode()
        XCTAssertThrowsError(try HojaUSBFaceSequenceV5WriteWorkflow.perform(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup,
            exportedV5Archive: current, targetRecord: desired)) { error in
            XCTAssertEqual(error as? HojaUSBFaceSequenceV5WriteError, .preflight)
        }
        XCTAssertTrue(usb.faceSequenceV5Writes.isEmpty)
        let restored = try HojaUSBFaceSequenceV5RestoreWorkflow.perform(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup,
            exportedV5Archive: current, importedV5Archive: prior,
            allowedModes: [.wiiNunchuk])
        XCTAssertEqual(try HojaFaceSequenceV5Backup.decode(restored).record,
                       try desired.encode())
        XCTAssertEqual(usb.faceSequenceV5Writes.filter { $0[2] == 6 }.count, 1)
        XCTAssertTrue(usb.settingsWrites.isEmpty)

        let other = SimulatedUSB()
        other.faceSequenceV5Enabled = true
        let otherSettings = try HojaUSBReadWorkflow.capture(from: other)
        let otherCurrent = try HojaUSBFaceSequenceV5ReadWorkflow.capture(
            from: other, expectedSettings: otherSettings.privateBackup)
        let wrongMAC = try HojaFaceSequenceV5Backup(
            firmware: otherSettings.firmware,
            deviceMAC: Data([9, 8, 7, 6, 5, 4]),
            record: desired.encode()).encode()
        XCTAssertThrowsError(try HojaUSBFaceSequenceV5RestoreWorkflow.perform(
            on: other, expectedFirmware: otherSettings.firmware,
            expectedSettings: otherSettings.privateBackup,
            exportedV5Archive: otherCurrent, importedV5Archive: wrongMAC,
            allowedModes: [.wiiNunchuk])) { error in
            XCTAssertEqual(error as? HojaUSBFaceSequenceV5WriteError, .preflight)
        }
        XCTAssertThrowsError(try HojaUSBFaceSequenceV5RestoreWorkflow.perform(
            on: other, expectedFirmware: otherSettings.firmware,
            expectedSettings: otherSettings.privateBackup,
            exportedV5Archive: otherCurrent, importedV5Archive: prior,
            allowedModes: [.switchPro])) { error in
            XCTAssertEqual(error as? HojaUSBFaceSequenceV5WriteError, .preflight)
        }
        XCTAssertTrue(other.faceSequenceV5Writes.isEmpty)
    }

    func testV5MigrationPreservesLegacyRecordAndChecksDurableCRC() throws {
        let usb = SimulatedUSB()
        usb.faceSequenceV5Enabled = true
        usb.faceSequenceV4Enabled = true
        usb.padToUSBReport = true
        usb.faceSequences[1] = HojaFaceSequenceValue(triggerMask: 8,
            steps: [.init(outputMask: 1 << 9, durationMs: 100)],
            extended: true, buttonTrigger: true)
        var legacyBytes = Data([0x46, 0x45, 0x53, 0x51, 4, 0, 0, 0])
        for index in 0..<4 {
            legacyBytes.append(try usb.faceSequences[index].encode(profile: UInt8(index)))
        }
        XCTAssertEqual(legacyBytes.count, 152)
        usb.faceSequenceV5Record = legacyBytes
        let settings = try HojaUSBReadWorkflow.capture(from: usb)
        let archive = try HojaUSBFaceSequenceReadWorkflow.capture(
            from: usb, expectedSettings: settings.privateBackup)
        let old = try HojaFaceSequenceBackup.decode(archive)
        let desired = try HojaV5MacroRecord(legacy: old.replies.map(\.value),
            assignments: [.init(profile: 1, mode: .wiiNunchuk, triggerCode: 0,
                                steps: [.init(digitalMask: 1 << 1, durationMs: 100)])])
        let probed = try HojaUSBFaceSequenceV5MigrationWorkflow.probe(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup,
            exportedLegacyArchive: archive)
        XCTAssertEqual(probed.length, 152)
        XCTAssertTrue(usb.faceSequenceV5Writes.isEmpty)
        let saved = try HojaUSBFaceSequenceV5MigrationWorkflow.perform(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup,
            exportedLegacyArchive: archive, targetRecord: desired)
        XCTAssertEqual(try HojaV5MacroRecord.decode(
            HojaFaceSequenceV5Backup.decode(saved).record).legacy,
            old.replies.map(\.value))
        XCTAssertEqual(usb.faceSequenceV5Writes.first?[2], 4)
        XCTAssertEqual(Int(usb.faceSequenceV5Writes.first![7]) |
                       Int(usb.faceSequenceV5Writes.first![8]) << 8, 152)
        XCTAssertEqual(usb.faceSequenceV5Writes.last?[2], 6)
        XCTAssertTrue(usb.settingsWrites.isEmpty)

        let stale = SimulatedUSB()
        stale.faceSequenceV5Enabled = true
        stale.faceSequenceV4Enabled = true
        stale.faceSequences[1] = usb.faceSequences[1]
        stale.faceSequenceV5Record = legacyBytes
        let staleSettings = try HojaUSBReadWorkflow.capture(from: stale)
        let staleArchive = try HojaUSBFaceSequenceReadWorkflow.capture(
            from: stale, expectedSettings: staleSettings.privateBackup)
        stale.tearSecondV5Snapshot = true
        XCTAssertThrowsError(try HojaUSBFaceSequenceV5MigrationWorkflow.probe(
            on: stale, expectedFirmware: staleSettings.firmware,
            expectedSettings: staleSettings.privateBackup,
            exportedLegacyArchive: staleArchive))
        XCTAssertTrue(stale.faceSequenceV5Writes.isEmpty)
        stale.faceSequenceV5MetaReads = 0
        stale.tearSecondV5Snapshot = true
        XCTAssertThrowsError(try HojaUSBFaceSequenceV5MigrationWorkflow.perform(
            on: stale, expectedFirmware: staleSettings.firmware,
            expectedSettings: staleSettings.privateBackup,
            exportedLegacyArchive: staleArchive, targetRecord: desired))
        XCTAssertTrue(stale.faceSequenceV5Writes.isEmpty)
    }

    func testV5MigrationFromEmptyRecordNeedsMatchingEmptyLegacyBackup() throws {
        let usb = SimulatedUSB()
        usb.faceSequenceV5Enabled = true
        usb.faceSequenceV4Enabled = true
        usb.faceSequenceV5Record = Data()
        usb.faceSequences = (0..<4).map { _ in
            HojaFaceSequenceValue(triggerMask: 0, steps: [])
        }
        let settings = try HojaUSBReadWorkflow.capture(from: usb)
        let archive = try HojaUSBFaceSequenceReadWorkflow.capture(
            from: usb, expectedSettings: settings.privateBackup)
        let old = try HojaFaceSequenceBackup.decode(archive)
        let desired = try HojaV5MacroRecord(legacy: old.replies.map(\.value),
            assignments: [.init(profile: 1, mode: .n64, triggerCode: 0,
                                steps: [.init(digitalMask: 1 << 1, durationMs: 100)])])
        let saved = try HojaUSBFaceSequenceV5MigrationWorkflow.perform(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup,
            exportedLegacyArchive: archive, targetRecord: desired)
        XCTAssertEqual(try HojaFaceSequenceV5Backup.decode(saved).record,
                       try desired.encode())
        XCTAssertEqual(usb.faceSequenceV5Writes.first?[7], 0)
        XCTAssertEqual(usb.faceSequenceV5Writes.first?[8], 0)
        XCTAssertTrue(usb.settingsWrites.isEmpty)
    }

    func testV5MacroLostCommitAckIsUncertainAndNeverRetried() throws {
        let usb = SimulatedUSB()
        usb.faceSequenceV5Enabled = true
        let settings = try HojaUSBReadWorkflow.capture(from: usb)
        let archive = try HojaUSBFaceSequenceV5ReadWorkflow.capture(
            from: usb, expectedSettings: settings.privateBackup)
        let legacy = try HojaV5MacroRecord.decode(usb.faceSequenceV5Record).legacy
        let desired = try HojaV5MacroRecord(legacy: legacy,
            assignments: [.init(profile: 1, mode: .n64, triggerCode: 0,
                                steps: [.init(digitalMask: 1 << 1, durationMs: 100)])])
        usb.loseV5CommitAck = true
        XCTAssertThrowsError(try HojaUSBFaceSequenceV5WriteWorkflow.perform(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup,
            exportedV5Archive: archive, targetRecord: desired)) { error in
            XCTAssertEqual(error as? HojaUSBFaceSequenceV5WriteError, .uncertain)
        }
        XCTAssertEqual(usb.faceSequenceV5Writes.filter { $0[2] == 6 }.count, 1)
        XCTAssertEqual(usb.faceSequenceV5Record, try desired.encode())
        XCTAssertTrue(usb.settingsWrites.isEmpty)
    }

    func testV5MacroRejectedCommitAndNoOpFailClosed() throws {
        let usb = SimulatedUSB()
        usb.faceSequenceV5Enabled = true
        let settings = try HojaUSBReadWorkflow.capture(from: usb)
        let archive = try HojaUSBFaceSequenceV5ReadWorkflow.capture(
            from: usb, expectedSettings: settings.privateBackup)
        let original = try HojaV5MacroRecord.decode(usb.faceSequenceV5Record)
        XCTAssertThrowsError(try HojaUSBFaceSequenceV5WriteWorkflow.perform(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup,
            exportedV5Archive: archive, targetRecord: original)) { error in
            XCTAssertEqual(error as? HojaUSBFaceSequenceV5WriteError, .preflight)
        }
        XCTAssertTrue(usb.faceSequenceV5Writes.isEmpty)
        let desired = try HojaV5MacroRecord(legacy: original.legacy,
            assignments: [.init(profile: 1, mode: .wiiSideways, triggerCode: 0,
                                steps: [.init(digitalMask: 1 << 1, durationMs: 100)])])
        usb.rejectV5Commit = true
        XCTAssertThrowsError(try HojaUSBFaceSequenceV5WriteWorkflow.perform(
            on: usb, expectedFirmware: settings.firmware,
            expectedSettings: settings.privateBackup,
            exportedV5Archive: archive, targetRecord: desired)) { error in
            XCTAssertEqual(error as? HojaUSBFaceSequenceV5WriteError, .uncertain)
        }
        XCTAssertEqual(usb.faceSequenceV5Record,
                       try HojaFaceSequenceV5Backup.decode(archive).record)
        XCTAssertEqual(usb.faceSequenceV5Writes.filter { $0[2] == 6 }.count, 1)
    }

    func testV5MacroDetectsPostCommitRecordAndSettingsDrift() throws {
        for mutateSettings in [false, true] {
            let usb = SimulatedUSB()
            usb.faceSequenceV5Enabled = true
            let settings = try HojaUSBReadWorkflow.capture(from: usb)
            let archive = try HojaUSBFaceSequenceV5ReadWorkflow.capture(
                from: usb, expectedSettings: settings.privateBackup)
            let legacy = try HojaV5MacroRecord.decode(usb.faceSequenceV5Record).legacy
            let desired = try HojaV5MacroRecord(legacy: legacy,
                assignments: [.init(profile: 1, mode: .n64, triggerCode: 0,
                                    steps: [.init(digitalMask: 1 << 1, durationMs: 100)])])
            usb.corruptV5AfterCommit = !mutateSettings
            usb.changeSettingsOnV5Commit = mutateSettings
            XCTAssertThrowsError(try HojaUSBFaceSequenceV5WriteWorkflow.perform(
                on: usb, expectedFirmware: settings.firmware,
                expectedSettings: settings.privateBackup,
                exportedV5Archive: archive, targetRecord: desired)) { error in
                XCTAssertEqual(error as? HojaUSBFaceSequenceV5WriteError, .uncertain)
            }
            XCTAssertEqual(usb.faceSequenceV5Writes.filter { $0[2] == 6 }.count, 1)
        }
    }

    func testReadOnlyUSBProfileExportFailsClosedOnChangedRecordsAndPadding() throws {
        let changed = SimulatedUSB()
        let expected = try HojaUSBReadWorkflow.capture(from: changed).privateBackup
        changed.mutateSecondProfilePass = true
        XCTAssertThrowsError(try HojaUSBProfileSnapshotWorkflow.capture(
            from: changed, expectedSettings: expected))
        let padded = SimulatedUSB()
        padded.padToUSBReport = true
        let paddedExpected = try HojaUSBReadWorkflow.capture(from: padded).privateBackup
        padded.corruptProfilePadding = true
        XCTAssertThrowsError(try HojaUSBProfileSnapshotWorkflow.capture(
            from: padded, expectedSettings: paddedExpected))
        let stale = SimulatedUSB()
        XCTAssertThrowsError(try HojaUSBProfileSnapshotWorkflow.capture(
            from: stale, expectedSettings: Data([1, 2, 3])))
        XCTAssertTrue(changed.settingsWrites.isEmpty)
        XCTAssertTrue(padded.settingsWrites.isEmpty)
        XCTAssertTrue(stale.settingsWrites.isEmpty)
        let changingSettings = SimulatedUSB()
        let current = try HojaUSBReadWorkflow.capture(from: changingSettings).privateBackup
        changingSettings.changeSettingsDuringProfileRead = true
        XCTAssertThrowsError(try HojaUSBProfileSnapshotWorkflow.capture(
            from: changingSettings, expectedSettings: current))
        XCTAssertTrue(changingSettings.settingsWrites.isEmpty)
    }
    func testPerModeMappingReadEditSaveRebootAndReadback() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        usb.blocks[.input]![0] = 0x14
        usb.blocks[.input]![1] = 0 // Digital South output mode
        var inventory = usb.statics[.input]!
        inventory[10] = 1
        inventory[110] = 2
        usb.statics[.input] = inventory
        let hardware = try HojaUSBHardwareWorkflow.capture(from: usb)
        let initial = try HojaUSBReadWorkflow.capture(from: usb)
        var exported = initial.privateBackup
        let original = try HojaBoundConfigurationBackup.decode(exported)
        let mode = HojaRemapMode.switchPro

        let digitalAnalog = try HojaPerModeDigitalAnalogRemapSnapshot(
            archive: exported, device: initial.device, hardware: hardware,
            mode: mode, physicalCode: 0)
        var target = try digitalAnalog.targetArchive(output: 18, staticOutput: 3000)
        exported = try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: exported, using: usb).privateBackup
        XCTAssertEqual(exported, target)

        let digital = try HojaPerModeDigitalRemapSnapshot(
            archive: exported, device: initial.device, hardware: hardware,
            mode: mode, physicalCode: 0)
        XCTAssertEqual(digital.currentOutput, 18)
        target = try digital.targetArchive(output: 0)
        exported = try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: exported, using: usb).privateBackup
        XCTAssertEqual(exported, target)

        let analogOutput = try HojaPerModeAnalogOutputRemapSnapshot(
            archive: exported, device: initial.device, hardware: hardware,
            mode: mode, physicalCode: 11)
        target = try analogOutput.targetArchive(
            output: 18, behavior: .passthrough, threshold: 2048, staticOutput: 4096)
        exported = try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: exported, using: usb).privateBackup
        XCTAssertEqual(exported, target)

        let analogButton = try HojaPerModeAnalogButtonRemapSnapshot(
            archive: exported, device: initial.device, hardware: hardware,
            mode: mode, physicalCode: 11)
        target = try analogButton.targetArchive(
            output: 0, behavior: .threshold, threshold: 1024)
        exported = try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: exported, using: usb).privateBackup
        XCTAssertEqual(exported, target)
        XCTAssertEqual(usb.settingsWrites.filter { $0 == HojaBlockWriter.saveAll }.count, 4)

        let restarted = SimulatedUSB()
        restarted.blocks = usb.blocks
        let afterRestart = try HojaUSBReadWorkflow.capture(from: restarted)
        XCTAssertEqual(afterRestart.privateBackup, exported)
        let final = try HojaBoundConfigurationBackup.decode(exported)
        for block in HojaConfigBlock.allCases where block != .input {
            XCTAssertEqual(final.blocks[block], original.blocks[block])
        }
    }

    func testStatefulReadOnlySnapshotAndInterleavedInput() throws {
        let usb = SimulatedUSB()
        let snapshot = try HojaUSBReadWorkflow.capture(from: usb)
        XCTAssertEqual(snapshot.firmware.esp32, 0xB005)
        XCTAssertTrue(snapshot.device.mechanicalTriggers)
        XCTAssertTrue(snapshot.analog.invertAllowed)
        XCTAssertEqual(try HojaBoundConfigurationBackup.decode(snapshot.privateBackup).blocks,
                       usb.blocks)
        XCTAssertEqual(usb.requests.count, 3 + 2 * HojaConfigBlock.allCases.count)
        XCTAssertTrue(usb.requests.allSatisfy { $0.count == 2 && ($0[0] == 1 || $0[0] == 3) })
    }

    func testInstalledAndCandidateVersionsUseAdvertisedCapabilities() throws {
        func simulated(_ version: UInt32, markers: [Int: String]) -> SimulatedUSB {
            let usb = SimulatedUSB()
            usb.padToUSBReport = true
            for byte in 0..<4 {
                usb.statics[.device]![704 + byte] =
                    UInt8(truncatingIfNeeded: version >> (byte * 8))
            }
            for (offset, marker) in markers {
                usb.statics[.device]!.replaceSubrange(offset..<(offset + 4),
                                                       with: Data(marker.utf8))
            }
            return usb
        }

        let installed = simulated(1798534805, markers: [
            713: "AUC1", 717: "AOR1"
        ])
        let old = try HojaUSBReadWorkflow.capture(from: installed)
        XCTAssertEqual(old.firmware, .init(rp2040: 1798534805, esp32: 0xB005))
        XCTAssertFalse(old.device.disconnectedShutdown)
        XCTAssertTrue(old.device.autoUSBComputer)
        XCTAssertTrue(old.device.autoHostOrder)
        XCTAssertFalse(old.device.outputReactiveRGB)
        XCTAssertFalse(old.device.dpadMacrosOtherModes)
        XCTAssertEqual(try HojaBoundConfigurationBackup.decode(old.privateBackup).blocks,
                       installed.blocks)

        let original = try HojaUSBReadWorkflow.capture(from: simulated(1752900969, markers: [:]))
        XCTAssertFalse(original.device.autoUSBComputer)
        XCTAssertFalse(original.device.autoHostOrder)

        let candidate = simulated(1798534808, markers: [
            709: "GID2", 713: "AUC1", 717: "AOR1", 721: "GOR1", 725: "GFM2"
        ])
        let new = try HojaUSBReadWorkflow.capture(from: candidate)
        XCTAssertEqual(new.firmware, .init(rp2040: 1798534808, esp32: 0xB005))
        XCTAssertTrue(new.device.disconnectedShutdown)
        XCTAssertTrue(new.device.autoUSBComputer)
        XCTAssertTrue(new.device.autoHostOrder)
        XCTAssertTrue(new.device.outputReactiveRGB)
        XCTAssertTrue(new.device.dpadMacrosOtherModes)
        XCTAssertEqual(try HojaBoundConfigurationBackup.decode(new.privateBackup).blocks,
                       candidate.blocks)

        // A newer version number alone cannot enable an optional editor.
        let unknown = try HojaUSBReadWorkflow.capture(from: simulated(1798534809, markers: [:]))
        XCTAssertFalse(unknown.device.outputReactiveRGB)
        XCTAssertFalse(unknown.device.dpadMacrosOtherModes)
        XCTAssertTrue(installed.settingsWrites.isEmpty)
        XCTAssertTrue(candidate.settingsWrites.isEmpty)
    }

    func testSecondPassCorruptionAndRequestFailureFailClosed() {
        let corrupted = SimulatedUSB()
        corrupted.corruptSecondPass = true
        XCTAssertThrowsError(try HojaUSBReadWorkflow.capture(from: corrupted))
        let rejected = SimulatedUSB()
        rejected.rejectRequest = true
        XCTAssertThrowsError(try HojaUSBReadWorkflow.capture(from: rejected))
    }

    func testPaddedTinyUSBReportsAndNonzeroPadding() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        XCTAssertNoThrow(try HojaUSBReadWorkflow.capture(from: usb))
        let bad = SimulatedUSB()
        bad.padToUSBReport = true
        try bad.sendReadRequest(HojaStaticBlock.device.readRequest)
        bad.replies[1][63] = 1
        XCTAssertThrowsError(try HojaUSBReadWorkflow.capture(from: bad))
    }

    func testHardwareInventoryUsesOnlyPublicStaticBlocks() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        let hardware = try HojaUSBHardwareWorkflow.capture(from: usb)
        XCTAssertEqual(hardware.inputs.first?.name, "South")
        XCTAssertEqual(hardware.batteryCapacityMAh, 1200)
        XCTAssertEqual(hardware.pmicStatus, 2)
        XCTAssertEqual(hardware.pmicDescription, "PMIC and battery pack detected")
        XCTAssertTrue(hardware.bluetoothLE)
        XCTAssertEqual(hardware.wirelessPart, "ESP32")
        XCTAssertEqual(hardware.wirelessStatusDescription, "Module responded at startup")
        XCTAssertTrue(hardware.externalRadioUpdateSupported)
        XCTAssertEqual(hardware.radioVersion, 0xB005)
        XCTAssertTrue(hardware.dongle)
        XCTAssertTrue(hardware.dongleAddressSaved)
        XCTAssertEqual(hardware.rgbGroups, ["Face"])
        XCTAssertEqual(usb.requests.map { $0[1] }, [1, 3, 4, 5, 6, 7])
        var bad = usb.statics[.rgb]!
        bad[0] = 33
        XCTAssertThrowsError(try HojaUSBHardwareDetails(
            input: usb.statics[.input]!, haptic: usb.statics[.haptic]!,
            imu: usb.statics[.imu]!, battery: usb.statics[.battery]!,
            bluetooth: usb.statics[.bluetooth]!, rgb: bad))
    }

    func testGuardedSettingsRestoreAndUnknownSaveOutcome() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        let before = try HojaUSBReadWorkflow.capture(from: usb).privateBackup
        let original = try HojaBoundConfigurationBackup.decode(before)
        var targetBlocks = original.blocks
        targetBlocks[.haptic]![1] = 90
        let target = try HojaBoundConfigurationBackup(
            firmware: original.firmware, blocks: targetBlocks).encode()
        let after = try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: before, using: usb)
        XCTAssertEqual(after.privateBackup, target)
        XCTAssertEqual(usb.settingsWrites.last, HojaBlockWriter.saveAll)
        XCTAssertTrue(usb.settingsWrites.allSatisfy { $0.first == 2 || $0 == HojaBlockWriter.saveAll })

        let stale = SimulatedUSB()
        stale.blocks[.haptic]![1] = 77
        XCTAssertThrowsError(try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: before, using: stale))
        XCTAssertTrue(stale.settingsWrites.isEmpty)

        let failedSave = SimulatedUSB()
        failedSave.rejectSave = true
        XCTAssertThrowsError(try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: before, using: failedSave))
        XCTAssertEqual(failedSave.settingsWrites.filter { $0 == HojaBlockWriter.saveAll }.count, 1)

        let stagedMismatch = SimulatedUSB()
        stagedMismatch.corruptStagedHapticRead = true
        XCTAssertThrowsError(try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: before, using: stagedMismatch))
        XCTAssertFalse(stagedMismatch.settingsWrites.contains(HojaBlockWriter.saveAll))

        let interrupted = SimulatedUSB()
        interrupted.rejectSettingsAfter = 1
        XCTAssertThrowsError(try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: before, using: interrupted))
        XCTAssertEqual(interrupted.settingsWrites.count, 1)
        XCTAssertFalse(interrupted.settingsWrites.contains(HojaBlockWriter.saveAll))

        let badAck = SimulatedUSB()
        badAck.wrongSaveReply = true
        XCTAssertThrowsError(try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: before, using: badAck))
        XCTAssertEqual(badAck.settingsWrites.filter { $0 == HojaBlockWriter.saveAll }.count, 1)
    }

    func testLightingIdleExtensionUsesExistingGuardedUSBSave() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        usb.blocks[.gamepad]!.replaceSubrange(53..<64,
            with: Data("GID1".utf8) + Data([44, 1, 211, 254, 0, 0, 0]))
        let before = try HojaUSBReadWorkflow.capture(from: usb)
        let editor = try HojaLightingIdleSnapshot(archive: before.privateBackup)
        let target = try editor.targetArchive(minutes: 2)
        let after = try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: before.privateBackup, using: usb)
        XCTAssertEqual(after.privateBackup, target)
        XCTAssertEqual(usb.settingsWrites.last, HojaBlockWriter.saveAll)
        XCTAssertEqual(try HojaLightingIdleSnapshot(archive: after.privateBackup).minutes, 2)
    }

    func testDisconnectedTimeoutUsesGuardedUSBSaveAndRestartReadback() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        usb.blocks[.gamepad]!.replaceSubrange(53..<64,
            with: Data("GID1".utf8) + Data([44, 1, 211, 254, 0, 0, 0]))
        let before = try HojaUSBReadWorkflow.capture(from: usb)
        let editor = try HojaLightingIdleSnapshot(archive: before.privateBackup)
        let target = try editor.targetArchive(minutes: 5, disconnectedShutdownMinutes: 10)
        let after = try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: before.privateBackup, using: usb)
        XCTAssertEqual(after.privateBackup, target)
        XCTAssertEqual(usb.settingsWrites.last, HojaBlockWriter.saveAll)
        let restarted = try HojaUSBReadWorkflow.capture(from: usb)
        XCTAssertEqual(try HojaLightingIdleSnapshot(
            archive: restarted.privateBackup).disconnectedShutdownMinutes, 10)
    }

    func testWebUSBPromptUsesManufacturerGuardedSaveAndReadback() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        usb.blocks[.gamepad]![36] = 1
        let before = try HojaUSBReadWorkflow.capture(from: usb)
        let editor = try HojaWebUSBPromptSnapshot(archive: before.privateBackup)
        let target = try editor.targetArchive(enabled: false)
        let after = try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: before.privateBackup, using: usb)
        XCTAssertEqual(after.privateBackup, target)
        XCTAssertEqual(usb.settingsWrites.last, HojaBlockWriter.saveAll)
        XCTAssertFalse(try HojaWebUSBPromptSnapshot(archive: after.privateBackup).enabled)

        let stale = SimulatedUSB()
        stale.blocks[.gamepad]![36] = 0
        XCTAssertThrowsError(try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: before.privateBackup, using: stale))
        XCTAssertTrue(stale.settingsWrites.isEmpty)
    }

    func testAutoUSBComputerModeUsesGuardedSaveWhenAdvertised() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        usb.statics[.device]!.replaceSubrange(713..<717,
                                               with: Data("AUC1".utf8))
        usb.blocks[.gamepad]![47] = 1
        usb.blocks[.gamepad]![52] = HojaDefaultMode.steamInput.rawValue
        let before = try HojaUSBReadWorkflow.capture(from: usb)
        let editor = try HojaAutoUSBComputerSnapshot(
            archive: before.privateBackup, capabilities: before.device)
        let target = try editor.targetArchive(mode: .switchPro)
        let after = try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: before.privateBackup, using: usb)
        XCTAssertEqual(after.privateBackup, target)
        XCTAssertEqual(usb.settingsWrites.last, HojaBlockWriter.saveAll)
        XCTAssertEqual(try HojaAutoUSBComputerSnapshot(
            archive: after.privateBackup, capabilities: after.device).mode, .switchPro)
    }

    func testAutoHostOrderGuardedSaveAndReadback() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        usb.statics[.device]!.replaceSubrange(717..<721,
                                               with: Data("AOR1".utf8))
        usb.blocks[.gamepad]![47] = 1
        usb.blocks[.gamepad]!.replaceSubrange(48..<52, with: Data([0, 1, 2, 3]))
        let before = try HojaUSBReadWorkflow.capture(from: usb)
        let editor = try HojaAutoHostOrderSnapshot(
            archive: before.privateBackup, capabilities: before.device)
        let target = try editor.targetArchive(entries: [
            .init(host: .switchConsole, enabled: true),
            .init(host: .dongle, enabled: false),
            .init(host: .wii, enabled: true),
            .init(host: .steam, enabled: true)
        ])
        let after = try HojaUSBSettingsWorkflow.restore(
            targetArchive: target, exportedCurrentArchive: before.privateBackup, using: usb)
        XCTAssertEqual(after.privateBackup, target)
        XCTAssertEqual(usb.settingsWrites.last, HojaBlockWriter.saveAll)
        XCTAssertEqual(try HojaAutoHostOrderSnapshot(
            archive: after.privateBackup, capabilities: after.device).entries[0].host,
            .switchConsole)
    }

    func testGuardedIMUCalibrationChecksSaveAndAllFinalBlocks() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        let before = try HojaUSBReadWorkflow.capture(from: usb).privateBackup
        let result = try HojaUSBIMUCalibrationWorkflow.calibrate(
            exportedCurrentArchive: before, using: usb)
        let old = try HojaBoundConfigurationBackup.decode(before)
        let updated = try HojaBoundConfigurationBackup.decode(result.privateBackup)
        XCTAssertEqual(usb.imuCalibrationWrites, [Data([4, 5, 1, 255])])
        XCTAssertEqual(usb.settingsWrites, [HojaBlockWriter.saveAll])
        for block in HojaConfigBlock.allCases where block != .imu {
            XCTAssertEqual(old.blocks[block], updated.blocks[block])
        }
        XCTAssertEqual(updated.blocks[.imu]?[1], 31)
        XCTAssertEqual(updated.blocks[.imu]?[7], 42)

        let stale = SimulatedUSB()
        let staleArchive = try HojaUSBReadWorkflow.capture(from: stale).privateBackup
        stale.blocks[.haptic]![1] = 77
        XCTAssertThrowsError(try HojaUSBIMUCalibrationWorkflow.calibrate(
            exportedCurrentArchive: staleArchive, using: stale))
        XCTAssertTrue(stale.imuCalibrationWrites.isEmpty)

        let badReply = SimulatedUSB()
        badReply.wrongIMUCalibrationReply = true
        let backup = try HojaUSBReadWorkflow.capture(from: badReply).privateBackup
        XCTAssertThrowsError(try HojaUSBIMUCalibrationWorkflow.calibrate(
            exportedCurrentArchive: backup, using: badReply))
        XCTAssertTrue(badReply.settingsWrites.isEmpty)

        let failedSave = SimulatedUSB()
        failedSave.rejectSave = true
        let saveBackup = try HojaUSBReadWorkflow.capture(from: failedSave).privateBackup
        XCTAssertThrowsError(try HojaUSBIMUCalibrationWorkflow.calibrate(
            exportedCurrentArchive: saveBackup, using: failedSave))
        XCTAssertEqual(failedSave.settingsWrites, [HojaBlockWriter.saveAll])

        let oldLayout = SimulatedUSB()
        oldLayout.blocks[.imu]![0] = 0x13
        let oldBackup = try HojaUSBReadWorkflow.capture(from: oldLayout).privateBackup
        XCTAssertThrowsError(try HojaUSBIMUCalibrationWorkflow.calibrate(
            exportedCurrentArchive: oldBackup, using: oldLayout))
        XCTAssertTrue(oldLayout.imuCalibrationWrites.isEmpty)
    }

    func testNonpersistentHapticTestChecksExactAcknowledgement() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        let prior = usb.blocks
        try HojaUSBHapticTestWorkflow.run(using: usb)
        XCTAssertEqual(usb.hapticWrites, [HojaHapticTest.request])
        XCTAssertEqual(usb.blocks, prior)
        XCTAssertTrue(usb.settingsWrites.isEmpty)
        let bad = SimulatedUSB()
        bad.wrongHapticReply = true
        XCTAssertThrowsError(try HojaUSBHapticTestWorkflow.run(using: bad))
    }

    func testGuidedStickAndTriggerCalibrationUseOneSessionAndOneSave() throws {
        for kind in [HojaUSBGuidedCalibrationKind.sticks, .triggers] {
            let usb = SimulatedUSB()
            usb.padToUSBReport = true
            let before = try HojaUSBReadWorkflow.capture(from: usb).privateBackup
            let session = try HojaUSBGuidedCalibrationSession.start(
                kind: kind, exportedCurrentArchive: before, using: usb)
            XCTAssertEqual(usb.guidedWrites.count, 1)
            XCTAssertTrue(usb.settingsWrites.isEmpty)
            let result = try session.finish()
            XCTAssertEqual(usb.guidedWrites.count, 2)
            XCTAssertEqual(usb.settingsWrites.filter { $0 == HojaBlockWriter.saveAll }.count, 1)
            let old = try HojaBoundConfigurationBackup.decode(before)
            let updated = try HojaBoundConfigurationBackup.decode(result.privateBackup)
            for block in HojaConfigBlock.allCases where
                block != (kind == .sticks ? .analog : .hover) {
                XCTAssertEqual(old.blocks[block], updated.blocks[block])
            }
        }
    }

    func testGuidedCalibrationRejectsStaleOrInsufficientSamplesBeforeSave() throws {
        let stale = SimulatedUSB()
        let archive = try HojaUSBReadWorkflow.capture(from: stale).privateBackup
        stale.blocks[.haptic]![1] = 77
        XCTAssertThrowsError(try HojaUSBGuidedCalibrationSession.start(
            kind: .sticks, exportedCurrentArchive: archive, using: stale))
        XCTAssertTrue(stale.guidedWrites.isEmpty)

        let poor = SimulatedUSB()
        poor.poorStickTravel = true
        let current = try HojaUSBReadWorkflow.capture(from: poor).privateBackup
        let session = try HojaUSBGuidedCalibrationSession.start(
            kind: .sticks, exportedCurrentArchive: current, using: poor)
        XCTAssertThrowsError(try session.finish())
        XCTAssertFalse(poor.settingsWrites.contains(HojaBlockWriter.saveAll))

        let bad = SimulatedUSB()
        bad.wrongGuidedReply = true
        let backup = try HojaUSBReadWorkflow.capture(from: bad).privateBackup
        XCTAssertThrowsError(try HojaUSBGuidedCalibrationSession.start(
            kind: .triggers, exportedCurrentArchive: backup, using: bad))
        XCTAssertTrue(bad.settingsWrites.isEmpty)
    }

    func testOptionalFaceSequencesReadTwiceAndBindToCurrentSettings() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        let current = try HojaUSBReadWorkflow.capture(from: usb).privateBackup
        let archive = try HojaUSBFaceSequenceReadWorkflow.capture(
            from: usb, expectedSettings: current)
        let decoded = try HojaFaceSequenceBackup.decode(archive)
        XCTAssertEqual(decoded.replies.count, 4)
        XCTAssertEqual(decoded.replies[1].value.steps[0].faceMask, 1)
        XCTAssertEqual(usb.faceSequenceRequests, 8)
        XCTAssertEqual(usb.requests.filter { $0.first == 0xB5 }.count, 11)
        XCTAssertTrue(usb.settingsWrites.isEmpty)
    }

    func testExtendedMacroReadUsesV2AndKeepsPrivateBackupBound() throws {
        let usb = SimulatedUSB()
        usb.faceSequenceV2Enabled = true
        usb.padToUSBReport = true
        usb.faceSequences[1] = HojaFaceSequenceValue(triggerMask: 9,
            steps: [.init(outputMask: 1 << 8, durationMs: 80)], extended: true)
        let current = try HojaUSBReadWorkflow.capture(from: usb).privateBackup
        let archive = try HojaUSBFaceSequenceReadWorkflow.capture(
            from: usb, expectedSettings: current)
        let saved = try HojaFaceSequenceBackup.decode(archive)
        XCTAssertEqual(archive[4], 2)
        XCTAssertEqual(saved.replies[1].value.steps[0].outputMask, 1 << 8)
        XCTAssertEqual(saved.replies[1].protocolVersion, 2)
        XCTAssertTrue(usb.settingsWrites.isEmpty)
    }

    func testSingleButtonMacroReadUsesV3WithoutSettingsWrite() throws {
        let usb = SimulatedUSB()
        usb.faceSequenceV2Enabled = true
        usb.faceSequenceV3Enabled = true
        usb.padToUSBReport = true
        usb.faceSequences[1] = HojaFaceSequenceValue(triggerMask: 1,
            steps: [.init(outputMask: 1 << 8, durationMs: 80)],
            extended: true, singleTrigger: true)
        let current = try HojaUSBReadWorkflow.capture(from: usb).privateBackup
        let archive = try HojaUSBFaceSequenceReadWorkflow.capture(
            from: usb, expectedSettings: current)
        let saved = try HojaFaceSequenceBackup.decode(archive)
        XCTAssertEqual(archive[4], 3)
        XCTAssertEqual(saved.replies[1].value.triggerMask, 1)
        XCTAssertTrue(saved.replies[1].value.singleTrigger)
        XCTAssertTrue(usb.settingsWrites.isEmpty)
    }

    func testGuardedV4ShoulderMacroSaveAndDurableReadback() throws {
        let usb = SimulatedUSB()
        usb.faceSequenceV2Enabled = true
        usb.faceSequenceV3Enabled = true
        usb.faceSequenceV4Enabled = true
        usb.padToUSBReport = true
        let snapshot = try HojaUSBReadWorkflow.capture(from: usb)
        let before = try HojaUSBFaceSequenceReadWorkflow.capture(
            from: usb, expectedSettings: snapshot.privateBackup)
        XCTAssertEqual(try HojaFaceSequenceBackup.decode(before).replies[1].protocolVersion, 4)
        let next = HojaFaceSequenceValue(triggerMask: 8,
            steps: [.init(outputMask: 1 << 1, durationMs: 80)],
            extended: true, buttonTrigger: true)
        let after = try HojaUSBFaceSequenceWriteWorkflow.perform(
            on: usb, expectedFirmware: snapshot.firmware,
            expectedSettings: snapshot.privateBackup, exportedFaceArchive: before,
            profile: 1, value: next)
        XCTAssertEqual(try HojaFaceSequenceBackup.decode(after).replies[1].value, next)
        XCTAssertEqual(usb.faceSequenceWrites.count, 1)
        XCTAssertTrue(usb.settingsWrites.isEmpty)
    }

    func testOptionalFaceReadRejectsChangedRecordPaddingAndSettings() throws {
        for fault in 0..<4 {
            let usb = SimulatedUSB()
            usb.padToUSBReport = true
            let current = try HojaUSBReadWorkflow.capture(from: usb).privateBackup
            switch fault {
            case 0: usb.mutateSecondFacePass = true
            case 1: usb.corruptFacePadding = true
            case 2: usb.changeSettingsDuringFaceRead = true
            default: usb.faceSequenceEnabled = false
            }
            XCTAssertThrowsError(try HojaUSBFaceSequenceReadWorkflow.capture(
                from: usb, expectedSettings: current))
            XCTAssertTrue(usb.settingsWrites.isEmpty)
        }
    }

    func testGuardedUSBFaceSequenceSaveAndDurableReadback() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        let snapshot = try HojaUSBReadWorkflow.capture(from: usb)
        let before = try HojaUSBFaceSequenceReadWorkflow.capture(
            from: usb, expectedSettings: snapshot.privateBackup)
        let next = HojaFaceSequenceValue(triggerMask: 5,
            steps: [.init(faceMask: 4, durationMs: 120),
                    .init(faceMask: 0, durationMs: 60)])
        let after = try HojaUSBFaceSequenceWriteWorkflow.perform(
            on: usb, expectedFirmware: snapshot.firmware,
            expectedSettings: snapshot.privateBackup, exportedFaceArchive: before,
            profile: 1, value: next)
        let decoded = try HojaFaceSequenceBackup.decode(after)
        XCTAssertEqual(decoded.replies[1].value, next)
        XCTAssertEqual(decoded.replies[2].value,
                       try HojaFaceSequenceBackup.decode(before).replies[2].value)
        XCTAssertEqual(usb.faceSequenceWrites.count, 1)
        XCTAssertTrue(usb.settingsWrites.isEmpty)
    }

    func testGuardedSingleButtonV3SaveAndReadback() throws {
        let usb = SimulatedUSB()
        usb.faceSequenceV2Enabled = true
        usb.faceSequenceV3Enabled = true
        usb.padToUSBReport = true
        let snapshot = try HojaUSBReadWorkflow.capture(from: usb)
        let before = try HojaUSBFaceSequenceReadWorkflow.capture(
            from: usb, expectedSettings: snapshot.privateBackup)
        let macro = HojaFaceSequenceValue(triggerMask: 1,
            steps: [.init(outputMask: 1 << 8, durationMs: 80),
                    .init(outputMask: 1 << 2, durationMs: 100)],
            extended: true, singleTrigger: true)
        let after = try HojaUSBFaceSequenceWriteWorkflow.perform(
            on: usb, expectedFirmware: snapshot.firmware,
            expectedSettings: snapshot.privateBackup, exportedFaceArchive: before,
            profile: 1, value: macro)
        XCTAssertEqual(usb.faceSequenceWrites.count, 1)
        XCTAssertEqual(usb.faceSequenceWrites[0][1], 3)
        XCTAssertEqual(try HojaFaceSequenceBackup.decode(after).replies[1].value, macro)
        XCTAssertTrue(usb.settingsWrites.isEmpty)
    }

    func testGuardedUSBFaceSequencePreflightAndUncertainSave() throws {
        let stale = SimulatedUSB()
        let snapshot = try HojaUSBReadWorkflow.capture(from: stale)
        let before = try HojaUSBFaceSequenceReadWorkflow.capture(
            from: stale, expectedSettings: snapshot.privateBackup)
        let next = HojaFaceSequenceValue(triggerMask: 5,
            steps: [.init(faceMask: 4, durationMs: 120)])
        stale.blocks[.haptic]![1] ^= 1
        XCTAssertThrowsError(try HojaUSBFaceSequenceWriteWorkflow.perform(
            on: stale, expectedFirmware: snapshot.firmware,
            expectedSettings: snapshot.privateBackup, exportedFaceArchive: before,
            profile: 1, value: next)) { error in
            XCTAssertEqual(error as? HojaUSBFaceSequenceWriteError, .preflight)
        }
        XCTAssertTrue(stale.faceSequenceWrites.isEmpty)

        for fault in 0..<2 {
            let usb = SimulatedUSB()
            let current = try HojaUSBReadWorkflow.capture(from: usb)
            let backup = try HojaUSBFaceSequenceReadWorkflow.capture(
                from: usb, expectedSettings: current.privateBackup)
            usb.loseFaceAck = fault == 0
            usb.alterOtherFaceOnWrite = fault == 1
            XCTAssertThrowsError(try HojaUSBFaceSequenceWriteWorkflow.perform(
                on: usb, expectedFirmware: current.firmware,
                expectedSettings: current.privateBackup, exportedFaceArchive: backup,
                profile: 1, value: next)) { error in
                XCTAssertEqual(error as? HojaUSBFaceSequenceWriteError, .uncertain)
            }
            XCTAssertEqual(usb.faceSequenceWrites.count, 1)
        }
    }

    func testForgetLegacyHostOneCommandAndExactSettingsReadback() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        let current = try HojaUSBReadWorkflow.capture(from: usb)
        let result = try HojaUSBForgetHostWorkflow.perform(
            host: .switchPro, exportedCurrentArchive: current.privateBackup, on: usb)
        XCTAssertEqual(usb.forgetWrites, [Data([4, 0, 9, 0])])
        let status = try HojaLegacyHostStatus(archive: result.privateBackup)
        XCTAssertFalse(status.switchAddressSaved)
        XCTAssertTrue(status.steamAddressSaved)
        XCTAssertTrue(usb.settingsWrites.isEmpty)
    }

    func testForgetLegacyHostStaleBackupAndUncertainOutcomes() throws {
        let stale = SimulatedUSB()
        let old = try HojaUSBReadWorkflow.capture(from: stale)
        stale.blocks[.haptic]![1] ^= 1
        XCTAssertThrowsError(try HojaUSBForgetHostWorkflow.perform(
            host: .switchPro, exportedCurrentArchive: old.privateBackup, on: stale)) {
            XCTAssertEqual($0 as? HojaUSBForgetHostError, .preflight)
        }
        XCTAssertTrue(stale.forgetWrites.isEmpty)

        for fault in 0..<2 {
            let usb = SimulatedUSB()
            let current = try HojaUSBReadWorkflow.capture(from: usb)
            usb.loseForgetAck = fault == 0
            usb.corruptForgetOtherBlock = fault == 1
            XCTAssertThrowsError(try HojaUSBForgetHostWorkflow.perform(
                host: .switchPro, exportedCurrentArchive: current.privateBackup, on: usb)) {
                XCTAssertEqual($0 as? HojaUSBForgetHostError, .uncertain)
            }
            XCTAssertEqual(usb.forgetWrites.count, 1)
        }
    }

    func testForgetDongleVerifiesPublicStaticAndPreservesNineBlocks() throws {
        let usb = SimulatedUSB()
        usb.padToUSBReport = true
        let current = try HojaUSBReadWorkflow.capture(from: usb)
        let after = try HojaUSBForgetHostWorkflow.perform(
            host: .dongle, exportedCurrentArchive: current.privateBackup, on: usb)
        XCTAssertEqual(usb.forgetWrites, [Data([4, 0, 9, 0xFF])])
        XCTAssertEqual(after.privateBackup, current.privateBackup)
        XCTAssertFalse(try HojaUSBHardwareWorkflow.capture(from: usb).dongleAddressSaved)
    }
}
