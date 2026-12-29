import Foundation

public protocol HojaUSBProfileSwitchTransport: HojaUSBReadTransport {
    func sendProfileSwitchRequest(_ request: Data) throws
}

public enum HojaUSBProfileSwitchError: Error, Equatable {
    case preflight
    case uncertain
}

/// Manufacturer PROFILE SWITCH on USB. The caller must bind a fresh exported
/// private settings backup to this connection before invoking the command.
/// A lost acknowledgement has an unknown result; never retry automatically.
public enum HojaUSBProfileSwitchWorkflow {
    public static func perform(on transport: HojaUSBProfileSwitchTransport,
                               expected: HojaUSBProfileInfo,
                               target: Int) throws -> HojaUSBProfileInfo {
        guard (0..<4).contains(target), target != expected.active,
              expected.names.count == 4 else { throw HojaUSBProfileSwitchError.preflight }
        let before: HojaUSBProfileInfo?
        do { before = try HojaUSBProfileInfoWorkflow.capture(from: transport) }
        catch { throw HojaUSBProfileSwitchError.preflight }
        guard before == expected else { throw HojaUSBProfileSwitchError.preflight }

        // From this point an interrupted command may already have persisted.
        do { try transport.sendProfileSwitchRequest(Data([7, 1, UInt8(target)])) }
        catch { throw HojaUSBProfileSwitchError.uncertain }
        let deadline = Date().addingTimeInterval(3)
        var acknowledged = false
        do { while Date() < deadline {
            guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
            guard packet.count >= 2, packet[0] == 7, packet[1] == 1 else { continue }
            guard packet.count == 64, packet[2] == 1, packet[3] == 4,
                  packet[4] == UInt8(target), packet[5] == UInt8(target),
                  packet[30...].allSatisfy({ $0 == 0 }),
                  String(data: Data(packet[6..<30].prefix { $0 != 0 }),
                         encoding: .utf8) == expected.names[target] else {
                throw HojaUSBProfileSwitchError.uncertain
            }
            acknowledged = true
            break
        } } catch { throw HojaUSBProfileSwitchError.uncertain }
        guard acknowledged,
              let after = try? HojaUSBProfileInfoWorkflow.capture(from: transport),
              after.active == target, after.names == expected.names else {
            throw HojaUSBProfileSwitchError.uncertain
        }
        return after
    }
}
