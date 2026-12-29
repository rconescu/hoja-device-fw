import Combine
import Foundation
import GCUUSBBridge
import HojaConfigCore

private enum HojaUSBError: LocalizedError {
    case open(String)
    case disconnected
    case request

    var errorDescription: String? {
        switch self {
        case .open(let message): message
        case .disconnected: "GCU 1 USB read stopped; reconnect and try again"
        case .request: "GCU 1 rejected a read-only settings request"
        }
    }
}

final class HojaUSBConnection: HojaUSBReadTransport {
    private let handle: OpaquePointer

    init() throws {
        var selected: OpaquePointer?
        var error = [CChar](repeating: 0, count: 256)
        let result = error.withUnsafeMutableBufferPointer {
            gcu_usb_open(&selected, $0.baseAddress, $0.count)
        }
        guard result == 0, let selected else {
            let message = String(decoding: error.prefix { $0 != 0 }.map {
                UInt8(bitPattern: $0)
            }, as: UTF8.self)
            throw HojaUSBError.open(message.isEmpty ? "GCU 1 USB interface unavailable" : message)
        }
        handle = selected
    }

    deinit { gcu_usb_close(handle) }

    func sendReadRequest(_ request: Data) throws {
        let result = request.withUnsafeBytes { raw in
            gcu_usb_write(handle, raw.bindMemory(to: UInt8.self).baseAddress,
                          Int32(request.count))
        }
        guard result == 0 else { throw HojaUSBError.request }
    }

    func receivePacket(timeoutMs: Int) throws -> Data? {
        var buffer = [UInt8](repeating: 0, count: 64)
        let result = buffer.withUnsafeMutableBufferPointer {
            gcu_usb_read(handle, $0.baseAddress, Int32($0.count), Int32(timeoutMs))
        }
        guard result >= 0 else { throw HojaUSBError.disconnected }
        return result == 0 ? nil : Data(buffer.prefix(Int(result)))
    }
}

@MainActor
final class HojaUSBReadClient: ObservableObject {
    @Published private(set) var busy = false
    @Published private(set) var status = "Connect one GCU 1 to this Mac by USB in normal mode."
    @Published private(set) var snapshot: HojaUSBReadSnapshot?
    @Published private(set) var monitoring = false
    @Published private(set) var liveInput: HojaLiveInputReport?
    @Published private(set) var reportRate: Int?

    func capture() {
        guard !busy && !monitoring else { return }
        busy = true
        snapshot = nil
        status = "Reading firmware, hardware and all nine settings blocks twice…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<HojaUSBReadSnapshot, Error> = Result {
                try HojaUSBReadWorkflow.capture(from: HojaUSBConnection())
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                switch outcome {
                case .success(let snapshot):
                    self.snapshot = snapshot
                    self.status = "GCU 1 USB read complete. Settings matched on both passes; export the private backup before editing."
                case .failure(let error):
                    self.status = error.localizedDescription
                }
            }
        }
    }

    func monitorForTwentySeconds() {
        guard !busy && !monitoring else { return }
        monitoring = true
        liveInput = nil
        reportRate = nil
        status = "Listening to live USB input for 20 seconds…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let outcome: Result<Void, Error> = Result {
                let connection = try HojaUSBConnection()
                // An ordinary static read starts the manufacturer's USB stream.
                // The C bridge allows no configuration or firmware write command.
                try connection.sendReadRequest(HojaStaticBlock.device.readRequest)
                let stop = Date().addingTimeInterval(20)
                var lastPublish = Date()
                var reportCount = 0
                var validCount = 0
                while Date() < stop {
                    guard let packet = try connection.receivePacket(timeoutMs: 250),
                          packet.count == 64,
                          let report = try? HojaLiveInputReport(packet) else { continue }
                    validCount += 1
                    reportCount += 1
                    let elapsed = Date().timeIntervalSince(lastPublish)
                    if elapsed >= 0.15 {
                        let rate = Int((Double(reportCount) / elapsed).rounded())
                        DispatchQueue.main.async { [weak self] in
                            self?.liveInput = report
                            self?.reportRate = rate
                        }
                        lastPublish = Date()
                        reportCount = 0
                    }
                }
                guard validCount > 0 else { throw HojaUSBError.disconnected }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.monitoring = false
                switch outcome {
                case .success:
                    self.status = "Live USB input capture finished. The displayed rate is the configuration stream, not gameplay latency."
                case .failure(let error): self.status = error.localizedDescription
                }
            }
        }
    }
}
