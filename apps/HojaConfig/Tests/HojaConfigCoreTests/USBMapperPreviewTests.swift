import Foundation
import XCTest
@testable import HojaConfigCore

private final class PreviewTransport: HojaUSBMapperPreviewTransport {
    var requests: [Data] = []
    var replies: [Data] = []
    var rejectEnd = false
    var rejectMode = false

    func sendReadRequest(_ request: Data) throws {}

    func sendMapperPreviewRequest(_ request: Data) throws {
        requests.append(request)
        let accepted = request[2] == 20 ? !rejectEnd : !rejectMode
        replies.append(Data([4, 8, request[2], accepted ? 1 : 0]))
    }

    func receivePacket(timeoutMs: Int) throws -> Data? {
        replies.isEmpty ? nil : replies.removeFirst()
    }
}

final class USBMapperPreviewTests: XCTestCase {
    func testEveryModeIsBracketedByConfirmedStop() throws {
        for (mode, command) in zip(HojaRemapMode.allCases,
                                   [8, 9, 10, 11, 12, 13, 17, 18, 19]) {
            let transport = PreviewTransport()
            try HojaUSBMapperPreview.begin(mode, using: transport)
            try HojaUSBMapperPreview.end(using: transport)
            XCTAssertEqual(transport.requests,
                           [Data([4, 8, 20, 255]), Data([4, 8, UInt8(command), 255]),
                            Data([4, 8, 20, 255])])
        }
    }

    func testOldFirmwareNeverReceivesPreviewMode() {
        let transport = PreviewTransport()
        transport.rejectEnd = true
        XCTAssertThrowsError(try HojaUSBMapperPreview.begin(.switchPro,
                                                            using: transport)) {
            XCTAssertEqual($0 as? HojaUSBMapperPreviewError, .unsupported)
        }
        XCTAssertEqual(transport.requests, [Data([4, 8, 20, 255])])
    }

    func testRejectedPreviewModeReportsFailure() {
        let transport = PreviewTransport()
        transport.rejectMode = true
        XCTAssertThrowsError(try HojaUSBMapperPreview.begin(.gamecube,
                                                            using: transport)) {
            XCTAssertEqual($0 as? HojaUSBMapperPreviewError, .startUnconfirmed)
        }
        XCTAssertEqual(transport.requests.count, 2)
    }
}
