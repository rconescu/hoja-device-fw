import Foundation

public protocol HojaUSBReadTransport {
    func sendReadRequest(_ request: Data) throws
    func receivePacket(timeoutMs: Int) throws -> Data?
}

public protocol HojaUSBSettingsTransport: HojaUSBReadTransport {
    func sendSettingsRequest(_ request: Data) throws
}

public protocol HojaUSBStartupProfilesTransport: HojaUSBReadTransport {
    func sendStartupProfilesEditRequest(_ request: Data) throws
}

public protocol HojaUSBIMUCalibrationTransport: HojaUSBSettingsTransport {
    func sendIMUCalibrationRequest(_ request: Data) throws
}

public protocol HojaUSBHapticTestTransport: HojaUSBReadTransport {
    func sendHapticTestRequest(_ request: Data) throws
}

public protocol HojaUSBGuidedCalibrationTransport: HojaUSBSettingsTransport {
    func sendGuidedCalibrationRequest(_ request: Data) throws
}

public protocol HojaUSBMapperResetTransport: HojaUSBSettingsTransport {
    func sendMapperResetRequest(_ request: Data) throws
}

public struct HojaUSBReadSnapshot: Sendable {
    public let firmware: HojaFirmwarePair
    public let device: HojaDeviceCapabilities
    public let analog: HojaAnalogHardwareCapabilities
    public let privateBackup: Data
}

// The same manufacturer block readers as BLE, used through a hard read-only
// USB bridge. The first and second full passes must agree before export.
public enum HojaUSBReadWorkflow {
    public static func readStatic(_ block: HojaStaticBlock,
                                  from transport: HojaUSBReadTransport) throws -> Data {
        try read(block, from: transport)
    }
    public static func readBlock(_ block: HojaConfigBlock,
                                 from transport: HojaUSBReadTransport) throws -> Data {
        try read(block, from: transport)
    }
    public static func capture(from transport: HojaUSBReadTransport) throws -> HojaUSBReadSnapshot {
        let deviceBytes = try read(.device, from: transport)
        let analogBytes = try read(HojaStaticBlock.analog, from: transport)
        let radioBytes = try read(.bluetooth, from: transport)
        let firmware = try HojaFirmwarePair.decode(device: deviceBytes, bluetooth: radioBytes)
        let device = try HojaDeviceCapabilities(device: deviceBytes)
        let analog = try HojaAnalogHardwareCapabilities(staticBlock: analogBytes)
        func pass() throws -> [HojaConfigBlock: Data] {
            var blocks: [HojaConfigBlock: Data] = [:]
            for block in HojaConfigBlock.allCases {
                blocks[block] = try read(block, from: transport)
            }
            return blocks
        }
        let first = try pass()
        let second = try pass()
        let backup = try HojaBoundConfigurationBackup.capture(
            first: first, second: second, firmware: firmware)
        return HojaUSBReadSnapshot(firmware: firmware, device: device,
                                   analog: analog, privateBackup: backup)
    }

    private static func read(_ block: HojaStaticBlock,
                             from transport: HojaUSBReadTransport) throws -> Data {
        var reader = HojaStaticBlockReader(block: block)
        try transport.sendReadRequest(block.readRequest)
        return try collect(command: 0x03, block: block.rawValue,
                           from: transport) { try reader.accept($0) }
    }

    private static func read(_ block: HojaConfigBlock,
                             from transport: HojaUSBReadTransport) throws -> Data {
        var reader = HojaBlockReader(block: block)
        try transport.sendReadRequest(block.readRequest)
        return try collect(command: 0x01, block: block.rawValue,
                           from: transport) { try reader.accept($0) }
    }

    private static func collect(command: UInt8, block: UInt8,
                                from transport: HojaUSBReadTransport,
                                accept: (Data) throws -> Data?) throws -> Data {
        let deadline = Date().addingTimeInterval(8)
        var received = 0
        while Date() < deadline && received < 1500 {
            guard let packet = try transport.receivePacket(timeoutMs: 250) else { continue }
            received += 1
            if packet.first == 254 || packet.first == 255 { continue }
            guard packet.count >= 2, packet[0] == command,
                  packet[1] == block else { continue }
            // TinyUSB's vendor endpoint always sends a zero-filled 64-byte
            // transfer, even when the logical HHL chunk is only 4–36 bytes.
            // BLE transports carry the exact logical size and stay strict.
            let logical: Data
            if packet.count == 64, packet.count >= 4 {
                let length = Int(packet[2])
                let expected = length + 4
                guard length <= 32, expected <= packet.count,
                      packet.dropFirst(expected).allSatisfy({ $0 == 0 }) else {
                    throw HojaProtocolError.invalidLength
                }
                logical = Data(packet.prefix(expected))
            } else {
                logical = packet
            }
            if let complete = try accept(logical) { return complete }
        }
        throw HojaProtocolError.invalidState
    }
}
