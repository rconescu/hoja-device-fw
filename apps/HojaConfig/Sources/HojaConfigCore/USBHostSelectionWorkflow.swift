import Foundation

public protocol HojaUSBHostSelectionTransport: HojaUSBReadTransport {
    func sendHostSelectionRequest(_ request: Data) throws
}

public enum HojaUSBHostSelectionError: Error, Equatable {
    case preflight
    case uncertain
}

// Optional B2 manual/automatic host choice. Address-guarded when selecting a
// slot; the firmware saves it on the settings task and acknowledges durability.
public enum HojaUSBHostSelectionWorkflow {
    public static func perform(on transport: HojaUSBHostSelectionTransport,
                               expectedFirmware: HojaFirmwarePair,
                               expectedSettings: Data,
                               expectedHosts: [HojaConsoleHostInfo],
                               selected: UInt8) throws -> [HojaConsoleHostInfo] {
        var edit: HojaHostSelectionEdit
        do {
            let fresh = try HojaUSBReadWorkflow.capture(from: transport)
            let hosts = try HojaUSBHostReadWorkflow.capture(from: transport)
            guard fresh.firmware == expectedFirmware,
                  fresh.privateBackup == expectedSettings,
                  hosts == expectedHosts,
                  let current = hosts.first?.selected else {
                throw HojaProtocolError.invalidState
            }
            edit = try HojaHostSelectionEdit(selected: selected,
                                             current: current, hosts: hosts)
        } catch { throw HojaUSBHostSelectionError.preflight }
        do {
            try transport.sendHostSelectionRequest(edit.writeRequest())
            let ack = try receive(command: 0xB2, index: selected,
                                  from: transport, length: 5)
            var request = try edit.acceptAck(ack)
            while edit.phase != .complete {
                try transport.sendReadRequest(request)
                let packet = try receive(command: 0xB1, index: request[2],
                                         from: transport, length: 17)
                let next = request[2] == HojaConsoleHosts.headerOnly ?
                    try edit.acceptHeader(packet) : try edit.acceptRow(packet)
                guard let next else { break }
                request = next
            }
            guard edit.phase == .complete else { throw HojaProtocolError.invalidState }
            let after = try HojaUSBHostReadWorkflow.capture(from: transport)
            guard after.count == expectedHosts.count,
                  zip(after, expectedHosts).allSatisfy({ live, old in
                      live.index == old.index && live.count == old.count &&
                      live.selected == selected && live.address == old.address &&
                      live.consoleType == old.consoleType && live.wake == old.wake &&
                      live.profile == old.profile && live.priority == old.priority &&
                      live.confirmation == old.confirmation
                  }),
                  try HojaUSBReadWorkflow.capture(from: transport).privateBackup == expectedSettings else {
                throw HojaProtocolError.invalidState
            }
            return after
        } catch { throw HojaUSBHostSelectionError.uncertain }
    }

    private static func receive(command: UInt8, index: UInt8,
                                from transport: HojaUSBReadTransport,
                                length: Int) throws -> Data {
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
