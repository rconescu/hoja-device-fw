import Foundation
import XCTest
@testable import HojaConfigCore

final class SecureBLEFrameTests: XCTestCase {
    func testServiceUUIDsAreDistinctFromManufacturerService() {
        XCTAssertNotEqual(HojaSecureBLE.service, HojaBLE.service)
        XCTAssertNotEqual(HojaSecureBLE.nonce, HojaSecureBLE.command)
        XCTAssertNotEqual(HojaSecureBLE.command, HojaSecureBLE.result)
        XCTAssertEqual(HojaSecureBLE.service.uuidString,
                       "B4C1F0A0-3E6D-4C5A-9F2E-6D1A7C8B9E20")
    }

    func testPingReplyRequiresExactNonceAndSequence() throws {
        let nonce = Data([1, 2, 3, 4, 5, 6, 7, 8])
        var codec = try HojaSecureBLEFrame(authenticatedNonce: nonce)
        let request = try codec.encode(.ping)
        XCTAssertNoThrow(try HojaSecureBLEFrame.verifyPingReply(request, matches: request))
        var wrongSequence = request
        wrongSequence[10] = 2
        XCTAssertThrowsError(try HojaSecureBLEFrame.verifyPingReply(wrongSequence, matches: request))
        XCTAssertThrowsError(try HojaSecureBLEFrame.verifyPingReply(Data(request.dropLast()),
                                                                    matches: request))
    }

    func testWireFormatAndMonotonicSequence() throws {
        let nonce = Data([0x81, 0xc3, 0x74, 0xf0, 0x1a, 0x2d, 0x65, 0x9d])
        var codec = try HojaSecureBLEFrame(authenticatedNonce: nonce)
        XCTAssertEqual(try codec.encode(.ping), Data([1, 1]) + nonce + Data([1, 0, 0, 0]))
        XCTAssertEqual(try codec.encode(.webPacket(Data([0xb4, 1, 2]))),
                       Data([1, 2]) + nonce + Data([2, 0, 0, 0, 0xb4, 1, 2]))
        XCTAssertEqual(try codec.encode(.acknowledge(1)),
                       Data([1, 3]) + nonce + Data([3, 0, 0, 0, 1, 0, 0, 0]))
    }

    func testAcknowledgementUsesExactRequestAndSession() throws {
        let nonce = Data([1, 2, 3, 4, 5, 6, 7, 8])
        var codec = try HojaSecureBLEFrame(authenticatedNonce: nonce)
        let ping = try codec.encode(.ping)
        XCTAssertEqual(try codec.acknowledge(ping),
                       Data([1, 3]) + nonce + Data([2, 0, 0, 0, 1, 0, 0, 0]))
        let status = try codec.encode(.status)
        XCTAssertThrowsError(try codec.acknowledge(ping))
        XCTAssertEqual(try codec.acknowledge(status),
                       Data([1, 3]) + nonce + Data([4, 0, 0, 0, 3, 0, 0, 0]))
        var otherSession = status
        otherSession[2] ^= 0xff
        XCTAssertThrowsError(try codec.acknowledge(otherSession))
        XCTAssertThrowsError(try codec.acknowledge(Data(status.dropLast())))
        var wrongOperation = status
        wrongOperation[1] = 3
        XCTAssertThrowsError(try codec.acknowledge(wrongOperation))
        var future = status
        future[10] = 5
        XCTAssertThrowsError(try codec.acknowledge(future))
        XCTAssertEqual(try codec.encode(.ping),
                       Data([1, 1]) + nonce + Data([5, 0, 0, 0]))
    }

    func testBadValuesDoNotAdvanceSequence() throws {
        XCTAssertThrowsError(try HojaSecureBLEFrame(authenticatedNonce: Data()))
        XCTAssertThrowsError(try HojaSecureBLEFrame(authenticatedNonce: Data(repeating: 0, count: 8)))
        XCTAssertThrowsError(try HojaSecureBLEFrame(authenticatedNonce: Data(repeating: 1, count: 9)))
        let nonce = Data([1, 0, 0, 0, 0, 0, 0, 0])
        var codec = try HojaSecureBLEFrame(authenticatedNonce: nonce)
        XCTAssertThrowsError(try codec.encode(.webPacket(Data())))
        XCTAssertThrowsError(try codec.encode(.webPacket(Data([0x02, 1, 2]))))
        XCTAssertThrowsError(try codec.encode(.webPacket(Data(repeating: 1, count: 65))))
        XCTAssertThrowsError(try codec.encode(.acknowledge(0)))
        XCTAssertThrowsError(try codec.encode(.acknowledge(1)))
        XCTAssertEqual(try codec.encode(.webPacket(Data([0xb4, 1, 2]) +
                                                     Data(repeating: 7, count: 61))).count, 78)
        XCTAssertThrowsError(try codec.encode(.acknowledge(2)))
        XCTAssertEqual(try codec.encode(.ping), Data([1, 1]) + nonce + Data([2, 0, 0, 0]))
        XCTAssertEqual(try codec.encode(.acknowledge(1)),
                       Data([1, 3]) + nonce + Data([3, 0, 0, 0, 1, 0, 0, 0]))
    }

    func testAuthenticatedHostMetadataReadKeepsHostWritesRejected() throws {
        var codec = try HojaSecureBLEFrame(authenticatedNonce: Data([1, 2, 3, 4, 5, 6, 7, 8]))
        let request = try codec.encode(.webPacket(HojaConsoleHosts.request()))
        let header = Data([0xb1, 1, 0, 0, 0xff, 0xff] + Array(repeating: 0, count: 11))
        let wrapped = Data(request.prefix(14)) + Data([0, 17]) + header
        let payload = try HojaSecureBLEFrame.parseWebPacketReply(wrapped, matches: request)
        let host = try HojaConsoleHostInfo.decode(payload,
                                                   requestedIndex: HojaConsoleHosts.headerOnly)
        XCTAssertTrue(host.available)
        XCTAssertEqual(host.count, 0)
        XCTAssertThrowsError(try codec.encode(.webPacket(Data([0xb1, 2, 0xff]))))
        XCTAssertThrowsError(try codec.encode(.webPacket(Data([0xb1, 1, 0xff, 0]))))
        XCTAssertThrowsError(try codec.encode(.webPacket(Data([0xb2, 1, 0]))))
        let address = Data([1, 2, 3, 4, 5, 6])
        for packet in [try HojaHostControl.select(0xff),
                       try HojaHostControl.guardedSelect(index: 0, address: address),
                       try HojaHostControl.guardedConfirm(index: 0, consoleType: 2,
                                                          wake: 2, address: address),
                       try HojaHostControl.guardedProfile(index: 0, profile: 2,
                                                          address: address),
                       try HojaHostControl.clearConfirmation(index: 0, address: address),
                       try HojaHostControl.priority(index: 0, priority: 3,
                                                    address: address)] {
            XCTAssertNoThrow(try codec.encode(.webPacket(packet)))
        }
        XCTAssertThrowsError(try codec.encode(.webPacket(
            try HojaHostControl.confirm(index: 0, consoleType: 2, wake: 2))))
        XCTAssertThrowsError(try codec.encode(.webPacket(
            try HojaHostControl.profile(index: 0, profile: 2))))
        XCTAssertThrowsError(try codec.encode(.webPacket(Data([0xb2, 1, 1, 0xff]) + address)))
        XCTAssertThrowsError(try codec.encode(.webPacket(Data([0xb2, 1, 5, 0, 4]) + address)))
        var stale = wrapped
        stale[10] = 9
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseWebPacketReply(stale, matches: request))
    }

    func testAuthenticatedWebPacketReplyAndFailureAreSessionBound() throws {
        var codec = try HojaSecureBLEFrame(authenticatedNonce: Data([1, 2, 3, 4, 5, 6, 7, 8]))
        let request = try codec.encode(.webPacket(Data([0xb4, 1, 2])))
        let response = Data([0xb4, 1, 2])
        XCTAssertEqual(try HojaSecureBLEFrame.parseWebPacketReply(
            Data(request.prefix(14)) + Data([0, 3]) + response, matches: request), response)
        let maximumResponse = Data([0xb4]) + Data(repeating: 0x5a, count: 63)
        XCTAssertEqual(try HojaSecureBLEFrame.parseWebPacketReply(
            Data(request.prefix(14)) + Data([0, 64]) + maximumResponse,
            matches: request), maximumResponse)
        for status: UInt8 in [1, 2] {
            XCTAssertThrowsError(try HojaSecureBLEFrame.parseWebPacketReply(
                Data(request.prefix(14)) + Data([status, 0]), matches: request)) { error in
                XCTAssertEqual(error as? HojaSecureBLEFrame.Failure, .webPacketFailed(status))
            }
        }
        var stale = Data(request.prefix(14)) + Data([0, 3]) + response
        stale[10] = 9
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseWebPacketReply(stale, matches: request))
        stale = Data(request.prefix(14)) + Data([0, 4]) + response
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseWebPacketReply(stale, matches: request))
        stale = Data(request.prefix(14)) + Data([0, 3, 0xb2, 1, 2])
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseWebPacketReply(stale, matches: request))
    }

    func testAuthenticatedIdentityRequiresMatchingRequestAndNonzeroPair() throws {
        var codec = try HojaSecureBLEFrame(authenticatedNonce: Data([1, 2, 3, 4, 5, 6, 7, 8]))
        let request = try codec.encode(.identity)
        let reply = request + Data([0x2a, 0, 0, 0, 0x05, 0xb0])
        let pair = try HojaSecureBLEFrame.parseIdentityReply(reply, matches: request)
        XCTAssertEqual(pair.rp2040, 42)
        XCTAssertEqual(pair.esp32, 0xb005)
        var stale = reply
        stale[10] = 9
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseIdentityReply(stale, matches: request))
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseIdentityReply(request + Data(repeating: 0, count: 6),
                                                                       matches: request))
    }

    func testAuthenticatedTurboReadBindsCheckedBackupToFirmwarePair() throws {
        var codec = try HojaSecureBLEFrame(authenticatedNonce: Data([1, 2, 3, 4, 5, 6, 7, 8]))
        let request = try codec.encode(.webPacket(HojaTurbo.read()))
        let disabled = HojaTurboSetting(faceMask: 0, dutyPercent: 0, periodMs: 0)
        let payload = try HojaTurboSnapshot.encode(Array(repeating: disabled, count: 4))
        let reply = Data(request.prefix(14)) + Data([0, UInt8(payload.count)]) + payload
        let decoded = try HojaSecureBLEFrame.parseWebPacketReply(reply, matches: request)
        let first = try HojaTurboSnapshot.decode(decoded)
        let second = try HojaTurboSnapshot.decode(decoded)
        XCTAssertEqual(first, second)
        let backup = try HojaTurboBackup.encode(rp2040: 1798412810, esp32: 0xB005,
                                                settings: first.settings)
        let restored = try HojaTurboBackup.decode(backup)
        XCTAssertEqual(restored.rp2040, 1798412810)
        XCTAssertEqual(restored.esp32, 0xB005)
        XCTAssertEqual(restored.settings, first.settings)
        var stale = reply
        stale[10] = 2
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseWebPacketReply(stale, matches: request))
    }

    func testReadOnlyStatusReplyRequiresExactRequestAndValidFields() throws {
        let nonce = Data([1, 2, 3, 4, 5, 6, 7, 8])
        var codec = try HojaSecureBLEFrame(authenticatedNonce: nonce)
        let request = try codec.encode(.status)
        XCTAssertEqual(request, Data([1, 4]) + nonce + Data([1, 0, 0, 0]))
        let reply = request + Data([23, 64, 61])
        let status = try HojaSecureBLEFrame.parseStatusReply(reply, matches: request)
        XCTAssertTrue(status.batteryPresent && status.externalPower && status.charging)
        XCTAssertTrue(status.gaugePresent)
        XCTAssertEqual(status.displayPercent, 64)
        XCTAssertEqual(status.rawPercent, 61)
        let missing = try HojaSecureBLEFrame.parseStatusReply(request + Data([0, 0xff, 0xff]),
                                                               matches: request)
        XCTAssertNil(missing.displayPercent)
        XCTAssertNil(missing.rawPercent)
        var bad = reply
        bad[14] = 0x80
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseStatusReply(bad, matches: request))
        bad = reply
        bad[15] = 101
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseStatusReply(bad, matches: request))
        bad = reply
        bad[10] = 2
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseStatusReply(bad, matches: request))
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseStatusReply(reply.dropLast(), matches: request))
        XCTAssertThrowsError(try HojaSecureBLEFrame.parseStatusReply(reply, matches: Data()))
    }

    func testAuthenticatedConfigurationChunksReuseBlockBytesAndChecksum() throws {
        let nonce = Data([1, 2, 3, 4, 5, 6, 7, 8])
        let source = Data((0..<65).map { UInt8($0 ^ 0x5a) })
        let crc = HojaProfileSnapshotReader.crc32(source)
        var codec = try HojaSecureBLEFrame(authenticatedNonce: nonce)
        var reader = HojaSecureConfigBlockReader(block: 0)
        for part in 0..<3 {
            let request = try codec.encode(.configChunk(block: 0, part: UInt8(part)))
            let chunkBytes = Data(source.dropFirst(part * 32).prefix(32))
            let crcBytes = Data((0..<4).map { UInt8(truncatingIfNeeded: crc >> ($0 * 8)) })
            let reply = request + Data([0, 65, 0]) + crcBytes + Data([UInt8(chunkBytes.count)]) + chunkBytes
            let chunk = try HojaSecureBLEFrame.parseConfigChunk(reply, matches: request)
            XCTAssertEqual(reader.nextChunkIndex, UInt8(part))
            let assembled = try reader.append(chunk)
            if part == 2 { XCTAssertEqual(assembled, source) }
            else { XCTAssertNil(assembled) }
            if part == 0 {
                var malformed = reply
                malformed[16] = 1
                XCTAssertThrowsError(try HojaSecureBLEFrame.parseConfigChunk(malformed, matches: request))
                malformed = reply
                malformed[23] = 31
                XCTAssertThrowsError(try HojaSecureBLEFrame.parseConfigChunk(malformed, matches: request))
                var wrongRequest = request
                wrongRequest[10] = 9
                XCTAssertThrowsError(try HojaSecureBLEFrame.parseConfigChunk(reply, matches: wrongRequest))
            }
        }
        XCTAssertNil(reader.nextChunkIndex)
        let first = try codec.encode(.configChunk(block: 0, part: 0))
        let badReply = first + Data([0, 65, 0, 0, 0, 0, 0, 32]) + Data(repeating: 0, count: 32)
        var alteredReader = HojaSecureConfigBlockReader(block: 0)
        let badChunk = try HojaSecureBLEFrame.parseConfigChunk(badReply, matches: first)
        XCTAssertNoThrow(try alteredReader.append(badChunk))
        XCTAssertThrowsError(try reader.append(badChunk))
        let second = try codec.encode(.configChunk(block: 0, part: 1))
        let changedReply = second + Data([0, 65, 0, 1, 0, 0, 0, 32]) + Data(repeating: 0, count: 32)
        let changedChunk = try HojaSecureBLEFrame.parseConfigChunk(changedReply, matches: second)
        XCTAssertThrowsError(try alteredReader.append(changedChunk))
        let short = try codec.encode(.configChunk(block: 0, part: 0))
        let corrupt = short + Data([0, 1, 0, 0, 0, 0, 0, 1, 0x5a])
        var shortReader = HojaSecureConfigBlockReader(block: 0)
        let corruptChunk = try HojaSecureBLEFrame.parseConfigChunk(corrupt, matches: short)
        XCTAssertThrowsError(try shortReader.append(corruptChunk))
    }

    func testFullInputBlockBoundary() throws {
        let source = Data((0..<2048).map { UInt8(truncatingIfNeeded: $0) })
        let crc = HojaProfileSnapshotReader.crc32(source)
        let crcBytes = Data((0..<4).map { UInt8(truncatingIfNeeded: crc >> ($0 * 8)) })
        var codec = try HojaSecureBLEFrame(authenticatedNonce: Data([1, 0, 0, 0, 0, 0, 0, 0]))
        var reader = HojaSecureConfigBlockReader(block: 8)
        for part in 0..<64 {
            let request = try codec.encode(.configChunk(block: 8, part: UInt8(part)))
            let reply = request + Data([0, 0, 8]) + crcBytes + Data([32]) +
                        Data(source.dropFirst(part * 32).prefix(32))
            let chunk = try HojaSecureBLEFrame.parseConfigChunk(reply, matches: request)
            let complete = try reader.append(chunk)
            if part == 63 { XCTAssertEqual(complete, source) }
            else { XCTAssertNil(complete) }
        }
        XCTAssertNil(reader.nextChunkIndex)
    }

    func testAuthenticatedSavedProfileSnapshotKeepsTwoPassDeviceBinding() throws {
        let pair = HojaFirmwarePair(rp2040: 1798360006, esp32: 0xB005)
        var blocks = Dictionary(uniqueKeysWithValues: HojaConfigBlock.allCases.map {
            ($0, Data(repeating: $0.rawValue, count: $0.byteCount))
        })
        blocks[.gamepad]!.replaceSubrange(2..<8, with: Data([2, 3, 4, 5, 6, 7]))
        let bound = try HojaBoundConfigurationBackup(firmware: pair, blocks: blocks)
        let records = (0..<4).map { index in Data(repeating: UInt8(index + 1), count: 65) }
        var transaction = try HojaProfileSnapshotTransaction(boundSettings: bound)
        var codec = try HojaSecureBLEFrame(authenticatedNonce: Data([1, 2, 3, 4, 5, 6, 7, 8]))
        var archive: Data?
        var requests = 0
        while let packet = transaction.request {
            let request = try codec.encode(.webPacket(packet))
            let record = records[Int(packet[2])]
            let crc = HojaProfileSnapshotReader.crc32(record)
            let crcBytes = Data((0..<4).map { UInt8(truncatingIfNeeded: crc >> ($0 * 8)) })
            let response: Data
            if packet[3] == 0xFF {
                response = Data([0xB6, 1, packet[2], 0xFF, 0, 65, 0]) + crcBytes
            } else {
                let part = Int(packet[3])
                let bytes = Data(record.dropFirst(part * 32).prefix(32))
                response = Data([0xB6, 1, packet[2], packet[3], 0, UInt8(bytes.count)]) +
                           crcBytes + bytes
            }
            let wrapped = Data(request.prefix(14)) + Data([0, UInt8(response.count)]) + response
            let decoded = try HojaSecureBLEFrame.parseWebPacketReply(wrapped, matches: request)
            if requests == 0 {
                var stale = wrapped
                stale[10] &+= 1
                XCTAssertThrowsError(try HojaSecureBLEFrame.parseWebPacketReply(stale, matches: request))
            }
            archive = try transaction.accept(decoded) ?? archive
            _ = try codec.acknowledge(request)
            requests += 1
        }
        XCTAssertEqual(requests, 32)
        let saved = try HojaPrivateProfilesBackup.decode(XCTUnwrap(archive))
        XCTAssertEqual(saved.firmware, pair)
        XCTAssertEqual(saved.deviceMAC, bound.deviceMAC)
        XCTAssertEqual(saved.records, records)
    }

    func testSecureProfileRestoreFramesMatchFirmwareAllowlist() throws {
        var codec = try HojaSecureBLEFrame(authenticatedNonce: Data([1, 2, 3, 4, 5, 6, 7, 8]))
        let begin = Data([0xB7, 1, 0, 2, 1, 0, 0, 0, 65, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        let chunk = Data([0xB7, 1, 1, 2, 1, 0, 0, 0, 0, 1, 0xA5])
        let commit = Data([0xB7, 1, 2, 2, 1, 0, 0, 0])
        for packet in [begin, chunk, commit] {
            XCTAssertEqual(try codec.encode(.webPacket(packet)).suffix(packet.count), packet)
        }
        for packet in [Data([0xB6, 1, 4, 0xFF]),
                       Data([0xB7, 1, 0, 2, 0, 0, 0, 0, 65, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
                       Data([0xB7, 1, 1, 2, 1, 0, 0, 0, 0, 2, 0xA5]),
                       Data([0xB7, 1, 2, 4, 1, 0, 0, 0])] {
            XCTAssertThrowsError(try codec.encode(.webPacket(packet)))
        }
        let ping = try codec.encode(.ping)
        XCTAssertEqual(ping[10], 4)
    }

    func testSecureProfileRestoreTransactionRejectsStaleReplyAndVerifiesDurableReadback() throws {
        let pair = HojaFirmwarePair(rp2040: 1798360006, esp32: 0xB005)
        let mac = Data([2, 3, 4, 5, 6, 7])
        let original = (0..<4).map { Data(repeating: UInt8($0 + 1), count: 65) }
        var changed = original
        changed[2][24] = 0xA5
        let current = try HojaPrivateProfilesBackup(firmware: pair, deviceMAC: mac,
                                                     records: original).encode()
        let target = try HojaPrivateProfilesBackup(firmware: pair, deviceMAC: mac,
                                                    records: changed).encode()
        var transaction = try HojaProfileRestoreTransaction(
            targetArchive: target, currentArchive: current,
            exportedCurrentArchive: current, firmware: pair,
            activeProfile: 0, profile: 2, token: 0x12345678)
        var codec = try HojaSecureBLEFrame(authenticatedNonce: Data([1, 2, 3, 4, 5, 6, 7, 8]))
        let record = changed[2]
        let crc = HojaProfileSnapshotReader.crc32(record)
        let crcBytes = Data((0..<4).map { UInt8(truncatingIfNeeded: crc >> ($0 * 8)) })
        var requests = 0
        var completed = false
        while let packet = transaction.request {
            let request = try codec.encode(.webPacket(packet))
            let response: Data
            if packet[0] == 0xB7 {
                let next: UInt8 = packet[2] == 1 ? packet[8] + 1 : 0
                response = Data([0xB7, 1, packet[2], 0, 2, next]) + packet[4..<8]
            } else if packet[3] == 0xFF {
                response = Data([0xB6, 1, 2, 0xFF, 0, 65, 0]) + crcBytes
            } else {
                let bytes = Data(record.dropFirst(Int(packet[3]) * 32).prefix(32))
                response = Data([0xB6, 1, 2, packet[3], 0, UInt8(bytes.count)]) +
                           crcBytes + bytes
            }
            let wrapped = Data(request.prefix(14)) + Data([0, UInt8(response.count)]) + response
            if requests == 1 {
                var stale = wrapped
                stale[10] &+= 1
                XCTAssertThrowsError(try HojaSecureBLEFrame.parseWebPacketReply(
                    stale, matches: request))
                XCTAssertEqual(transaction.phase, .sendingPart)
            }
            let decoded = try HojaSecureBLEFrame.parseWebPacketReply(wrapped, matches: request)
            completed = try transaction.accept(decoded)
            _ = try codec.acknowledge(request)
            requests += 1
            XCTAssertLessThanOrEqual(requests, 13)
        }
        XCTAssertEqual(requests, 13)
        XCTAssertTrue(completed)
        XCTAssertEqual(transaction.phase, .complete)
    }

    func testSecureManufacturerInfoReportsActiveProfileTwiceWithoutAdmittingEdits() throws {
        var codec = try HojaSecureBLEFrame(authenticatedNonce: Data([1, 2, 3, 4, 5, 6, 7, 8]))
        var reader = HojaSecureActiveProfileRead()
        var verified: HojaProfileInfo?
        for pass in 0..<2 {
            let packet = try XCTUnwrap(reader.request)
            let request = try codec.encode(.webPacket(packet))
            let info = Data([HojaProfiles.id, 0, 1, 4, 2, 0]) +
                       Data("Arcade".utf8) + Data(repeating: 0, count: 18)
            let wrapped = Data(request.prefix(14)) + Data([0, 30]) + info
            if pass == 0 {
                var stale = wrapped
                stale[10] &+= 1
                XCTAssertThrowsError(try HojaSecureBLEFrame.parseWebPacketReply(stale,
                                                                                   matches: request))
            }
            verified = try reader.accept(HojaSecureBLEFrame.parseWebPacketReply(
                wrapped, matches: request))
            _ = try codec.acknowledge(request)
        }
        XCTAssertEqual(verified?.activeIndex, 2)
        XCTAssertNil(reader.request)
        XCTAssertThrowsError(try codec.encode(.webPacket(Data([HojaProfiles.id, 1, 0]))))
        XCTAssertThrowsError(try codec.encode(.webPacket(Data([HojaProfiles.id, 0, 1]))))
        XCTAssertThrowsError(try codec.encode(.webPacket(Data([HojaProfiles.id, 0, 0, 0]))))

        var changed = HojaSecureActiveProfileRead()
        let first = Data([HojaProfiles.id, 0, 1, 4, 2, 0]) +
                    Data("Arcade".utf8) + Data(repeating: 0, count: 18)
        var second = first
        second[4] = 3
        XCTAssertNil(try changed.accept(first))
        XCTAssertThrowsError(try changed.accept(second))
        XCTAssertNil(changed.verified)
    }
}
