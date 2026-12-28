import Foundation

// Two complete, identical host-list passes are required before the diagnostic
// publishes address-bearing metadata. A mid-read host change fails closed.
public struct HojaSecureHostRead: Sendable {
    public enum Failure: Error, Equatable { case changedOrIncomplete }

    private var firstPass: [HojaConsoleHostInfo]?
    private var current: [HojaConsoleHostInfo] = []
    private var header: HojaConsoleHostInfo?
    public private(set) var verified: [HojaConsoleHostInfo]?

    public init() {}

    public var nextIndex: UInt8? {
        guard verified == nil else { return nil }
        guard let header else { return HojaConsoleHosts.headerOnly }
        return current.count < Int(header.count) ? UInt8(current.count) : nil
    }

    public mutating func accept(_ packet: Data) throws {
        guard let index = nextIndex else { throw Failure.changedOrIncomplete }
        let info = try HojaConsoleHostInfo.decode(packet, requestedIndex: index)
        if index == HojaConsoleHosts.headerOnly {
            guard info.available else { throw Failure.changedOrIncomplete }
            if let firstPass, firstPass.first != info {
                throw Failure.changedOrIncomplete
            }
            header = info
        } else {
            guard let header, info.available, info.count == header.count,
                  info.selected == header.selected else {
                throw Failure.changedOrIncomplete
            }
            if let firstPass, firstPass[Int(index) + 1] != info {
                throw Failure.changedOrIncomplete
            }
            current.append(info)
        }
        guard let header, current.count == Int(header.count) else { return }
        let snapshot = [header] + current
        if let firstPass {
            guard firstPass == snapshot else { throw Failure.changedOrIncomplete }
            verified = current
        } else {
            firstPass = snapshot
            self.header = nil
            current = []
        }
    }
}
