import Foundation
import XCTest
@testable import HojaConfigCore

final class PostInstallVerificationTests: XCTestCase {
    private let source = HojaFirmwarePair(rp2040: 1798534803, esp32: 0xB005)
    private let target = HojaFirmwarePair(rp2040: 1798534804, esp32: 0xB005)

    private func archive(pair: HojaFirmwarePair, mac: [UInt8] = [1, 2, 3, 4, 5, 6],
                         modified: HojaConfigBlock? = nil) throws -> Data {
        var blocks: [HojaConfigBlock: Data] = [:]
        for block in HojaConfigBlock.allCases {
            blocks[block] = Data(repeating: 0, count: block.byteCount)
        }
        blocks[.gamepad]!.replaceSubrange(2..<8, with: mac)
        if let modified { blocks[modified]![blockOffset(modified)] = 0x7A }
        return try HojaBoundConfigurationBackup(firmware: pair, blocks: blocks).encode()
    }

    private func blockOffset(_ block: HojaConfigBlock) -> Int {
        block == .gamepad ? 20 : 0
    }

    func testMatchingPairAndAllSettings() throws {
        let verifier = try HojaPostInstallVerification(sourceBackup: archive(pair: source),
                                                       target: target)
        XCTAssertEqual(try verifier.verify(postInstallBackup: archive(pair: target)), .verified)
    }

    func testWrongPairAndControllerAreNotSuccess() throws {
        let verifier = try HojaPostInstallVerification(sourceBackup: archive(pair: source),
                                                       target: target)
        XCTAssertEqual(try verifier.verify(postInstallBackup: archive(pair: source)),
                       .firmwareMismatch(observed: source))
        XCTAssertEqual(try verifier.verify(postInstallBackup:
            archive(pair: target, mac: [6, 5, 4, 3, 2, 1])), .differentController)
    }

    func testEveryChangedBlockIsReportedWithoutPublishingItsContents() throws {
        let verifier = try HojaPostInstallVerification(sourceBackup: archive(pair: source),
                                                       target: target)
        for block in HojaConfigBlock.allCases {
            XCTAssertEqual(try verifier.verify(postInstallBackup:
                archive(pair: target, modified: block)), .settingsChanged([block]))
        }
    }

    func testCorruptedReadbackCannotPass() throws {
        let verifier = try HojaPostInstallVerification(sourceBackup: archive(pair: source),
                                                       target: target)
        var corrupted = try archive(pair: target)
        corrupted[40] ^= 1
        XCTAssertThrowsError(try verifier.verify(postInstallBackup: corrupted))
        XCTAssertThrowsError(try HojaPostInstallVerification(sourceBackup: corrupted,
                                                              target: target))
    }
}
