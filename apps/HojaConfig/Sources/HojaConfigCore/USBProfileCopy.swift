import Foundation

public protocol HojaUSBProfileCopyTransport: HojaUSBReadTransport {
    func sendProfileCopyRequest(_ request: Data) throws
}

/// The native USB editor only copies an inactive source into the currently
/// active, freshly backed-up destination. Overwriting an inactive destination
/// would require its own independent snapshot and restore path.
public enum HojaUSBProfileCopyWorkflow {
    public static func perform(on transport: HojaUSBProfileCopyTransport,
                               expected: HojaUSBProfileInfo,
                               source: Int, target: Int) throws -> HojaUSBProfileInfo {
        guard expected.names.count == 4, (0..<4).contains(source),
              target == expected.active, source != target else {
            throw HojaUSBProfileSwitchError.preflight
        }
        let before: HojaUSBProfileInfo?
        do { before = try HojaUSBProfileInfoWorkflow.capture(from: transport) }
        catch { throw HojaUSBProfileSwitchError.preflight }
        guard before == expected else { throw HojaUSBProfileSwitchError.preflight }

        do { try transport.sendProfileCopyRequest(Data([7, 3, UInt8(target), UInt8(source)])) }
        catch { throw HojaUSBProfileSwitchError.uncertain }
        let deadline = Date().addingTimeInterval(3)
        var acknowledged = false
        do { while Date() < deadline {
            guard let packet = try transport.receivePacket(timeoutMs: 150) else { continue }
            guard packet.count >= 2, packet[0] == 7, packet[1] == 3 else { continue }
            let returned = packet.count >= 30 ?
                String(data: Data(packet[6..<30].prefix { $0 != 0 }), encoding: .utf8) : nil
            guard packet.count == 64, packet[2] == 1, packet[3] == 4,
                  packet[4] == UInt8(target), packet[5] == UInt8(target),
                  packet[30...].allSatisfy({ $0 == 0 }),
                  returned == expected.names[target] else {
                throw HojaUSBProfileSwitchError.uncertain
            }
            acknowledged = true
            break
        } } catch { throw HojaUSBProfileSwitchError.uncertain }
        guard acknowledged,
              let after = try? HojaUSBProfileInfoWorkflow.capture(from: transport),
              after == expected else { throw HojaUSBProfileSwitchError.uncertain }
        return after
    }
}
