import Foundation

public protocol HojaUSBProfileRenameTransport: HojaUSBReadTransport {
    func sendProfileRenameRequest(_ request: Data) throws
}

/// Manufacturer PROFILE RENAME on the existing WebUSB interface. The caller
/// must bind a fresh exported private settings backup before invoking this.
/// A dropped reply can mean the name was saved; never retry automatically.
public enum HojaUSBProfileRenameWorkflow {
    public static func request(target: Int, name: String) throws -> Data {
        let bytes = Array(name.utf8)
        guard (0..<4).contains(target), !bytes.isEmpty, bytes.count <= 24,
              name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false,
              !bytes.contains(where: { $0 < 0x20 || $0 == 0x7f }) else {
            throw HojaUSBProfileSwitchError.preflight
        }
        return Data([7, 2, UInt8(target), 0] + bytes +
                    [UInt8](repeating: 0, count: 24 - bytes.count))
    }

    public static func perform(on transport: HojaUSBProfileRenameTransport,
                               expected: HojaUSBProfileInfo,
                               target: Int, name: String) throws -> HojaUSBProfileInfo {
        let command = try request(target: target, name: name)
        guard expected.names.count == 4, expected.names[target] != name else {
            throw HojaUSBProfileSwitchError.preflight
        }
        let before: HojaUSBProfileInfo?
        do { before = try HojaUSBProfileInfoWorkflow.capture(from: transport) }
        catch { throw HojaUSBProfileSwitchError.preflight }
        guard before == expected else { throw HojaUSBProfileSwitchError.preflight }

        do { try transport.sendProfileRenameRequest(command) }
        catch { throw HojaUSBProfileSwitchError.uncertain }
        let deadline = Date().addingTimeInterval(3)
        var acknowledged = false
        do { while Date() < deadline {
            guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
            guard packet.count >= 2, packet[0] == 7, packet[1] == 2 else { continue }
            let returned = packet.count >= 30 ?
                String(data: Data(packet[6..<30].prefix { $0 != 0 }), encoding: .utf8) : nil
            guard packet.count == 64, packet[2] == 1, packet[3] == 4,
                  packet[4] == UInt8(expected.active), packet[5] == UInt8(target),
                  packet[30...].allSatisfy({ $0 == 0 }), returned == name else {
                throw HojaUSBProfileSwitchError.uncertain
            }
            acknowledged = true
            break
        } } catch { throw HojaUSBProfileSwitchError.uncertain }
        var names = expected.names
        names[target] = name
        guard acknowledged,
              let after = try? HojaUSBProfileInfoWorkflow.capture(from: transport),
              after.active == expected.active, after.names == names else {
            throw HojaUSBProfileSwitchError.uncertain
        }
        return after
    }
}
