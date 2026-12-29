import Foundation

public protocol HojaUSBHostMetadataTransport: HojaUSBReadTransport {
    func sendHostMetadataRequest(_ request: Data) throws
}

public enum HojaUSBHostMetadataChange: Equatable, Sendable {
    case classification(index: UInt8, consoleType: UInt8, wake: UInt8)
    case profile(index: UInt8, profile: UInt8)
    case priority(index: UInt8, priority: UInt8)

    public var index: UInt8 {
        switch self {
        case .classification(let index, _, _), .profile(let index, _),
             .priority(let index, _): index
        }
    }
}

public enum HojaUSBHostMetadataError: Error, Equatable {
    case preflight
    case uncertain
}

/// B1 host reads can exist without the separately compiled B2 editor. Only
/// the exact B2 operation-zero probe enables metadata controls in the Mac app.
public enum HojaUSBHostControlCapability {
    public static let request = Data([0xB2, 1, 0, 0xFF])

    public static func probe(on transport: HojaUSBReadTransport) throws {
        try transport.sendReadRequest(request)
        let deadline = Date().addingTimeInterval(1.5)
        while Date() < deadline {
            guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
            if packet.first == 254 || packet.first == 255 { continue }
            guard packet.first == 0xB2 else { continue }
            guard packet.count == 5 || packet.count == 64 else {
                throw HojaProtocolError.invalidLength
            }
            if packet.count == 64 && !packet.dropFirst(5).allSatisfy({ $0 == 0 }) {
                throw HojaProtocolError.invalidLength
            }
            guard packet.prefix(5) == Data([0xB2, 1, 0, 0, 0xFF]) else {
                throw HojaProtocolError.invalidState
            }
            return
        }
        throw HojaProtocolError.invalidState
    }
}

private enum HostEdit {
    case classification(HojaHostClassificationEdit)
    case profile(HojaHostProfileEdit)
    case priority(HojaHostPriorityEdit)

    init(change: HojaUSBHostMetadataChange, hosts: [HojaConsoleHostInfo]) throws {
        let selected = hosts.first?.selected
        switch change {
        case .classification(let index, let consoleType, let wake):
            self = .classification(try HojaHostClassificationEdit(
                index: index, consoleType: consoleType, wake: wake,
                selected: selected, hosts: hosts))
        case .profile(let index, let profile):
            self = .profile(try HojaHostProfileEdit(
                index: index, profile: profile, selected: selected, hosts: hosts))
        case .priority(let index, let priority):
            self = .priority(try HojaHostPriorityEdit(
                index: index, priority: priority, selected: selected, hosts: hosts))
        }
    }

    func writeRequest() throws -> Data {
        switch self {
        case .classification(let edit): try edit.writeRequest()
        case .profile(let edit): try edit.writeRequest()
        case .priority(let edit): try edit.writeRequest()
        }
    }

    mutating func acceptAck(_ packet: Data) throws -> Data {
        switch self {
        case .classification(var edit):
            let request = try edit.acceptAck(packet)
            self = .classification(edit)
            return request
        case .profile(var edit):
            let request = try edit.acceptAck(packet)
            self = .profile(edit)
            return request
        case .priority(var edit):
            let request = try edit.acceptAck(packet)
            self = .priority(edit)
            return request
        }
    }

    mutating func acceptRow(_ packet: Data) throws -> Data? {
        switch self {
        case .classification(var edit):
            let next = try edit.acceptRow(packet)
            self = .classification(edit)
            return next
        case .profile(var edit):
            let next = try edit.acceptRow(packet)
            self = .profile(edit)
            return next
        case .priority(var edit):
            let next = try edit.acceptRow(packet)
            self = .priority(edit)
            return next
        }
    }
}

/// B2 changes one saved host's non-secret metadata. No pairing identity,
/// address or Classic key is modified. Failed acknowledgements are uncertain.
public enum HojaUSBHostMetadataWorkflow {
    public static func perform(on transport: HojaUSBHostMetadataTransport,
                               expectedFirmware: HojaFirmwarePair,
                               expectedSettings: Data,
                               expectedHosts: [HojaConsoleHostInfo],
                               change: HojaUSBHostMetadataChange) throws -> [HojaConsoleHostInfo] {
        var edit: HostEdit
        do {
            let fresh = try HojaUSBReadWorkflow.capture(from: transport)
            let hosts = try HojaUSBHostReadWorkflow.capture(from: transport)
            guard fresh.firmware == expectedFirmware,
                  fresh.privateBackup == expectedSettings,
                  hosts == expectedHosts else { throw HojaProtocolError.invalidState }
            edit = try HostEdit(change: change, hosts: hosts)
        } catch { throw HojaUSBHostMetadataError.preflight }

        do {
            let write = try edit.writeRequest()
            try transport.sendHostMetadataRequest(write)
            var request = try edit.acceptAck(receive(command: 0xB2,
                index: change.index, length: 5, from: transport))
            var lastRow: HojaConsoleHostInfo?
            for _ in 0..<2 {
                try transport.sendReadRequest(request)
                let packet = try receive(command: 0xB1, index: change.index,
                                         length: 17, from: transport)
                lastRow = try HojaConsoleHostInfo.decode(packet,
                                                         requestedIndex: change.index)
                if let next = try edit.acceptRow(packet) { request = next }
            }
            let after = try HojaUSBHostReadWorkflow.capture(from: transport)
            guard after.count == expectedHosts.count,
                  Int(change.index) < after.count,
                  after[Int(change.index)] == lastRow,
                  zip(after, expectedHosts).allSatisfy({ later, old in
                      later.index == change.index || later == old
                  }),
                  try HojaUSBReadWorkflow.capture(from: transport).privateBackup == expectedSettings else {
                throw HojaProtocolError.invalidState
            }
            return after
        } catch { throw HojaUSBHostMetadataError.uncertain }
    }

    private static func receive(command: UInt8, index: UInt8, length: Int,
                                from transport: HojaUSBReadTransport) throws -> Data {
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
            if packet.first == 254 || packet.first == 255 { continue }
            guard packet.first == command else { continue }
            guard packet.count >= length, packet[1] == 1,
                  packet[command == 0xB1 ? 5 : 4] == index else {
                throw HojaProtocolError.invalidState
            }
            if packet.count == 64 {
                guard packet.dropFirst(length).allSatisfy({ $0 == 0 }) else {
                    throw HojaProtocolError.invalidLength
                }
                return Data(packet.prefix(length))
            }
            guard packet.count == length else { throw HojaProtocolError.invalidLength }
            return packet
        }
        throw HojaProtocolError.invalidState
    }
}
