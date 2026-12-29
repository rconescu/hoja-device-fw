import CryptoKit
import Foundation

// Optional GCU extension. The app intentionally does not send SET until its
// private backup and readback workflow is qualified on a physical controller.
public enum HojaTurbo {
    public static let id: UInt8 = 0xB3
    public static let version: UInt8 = 1
    public static let toggleMode: UInt8 = 0x10

    public static func read() -> Data { Data([id, version, 0]) }
    public static func capabilities() -> Data { Data([id, version, 2]) }

    public static func supportsToggle(_ packet: Data) -> Bool {
        packet == Data([id, version, 2, 0, toggleMode])
    }

    public static func set(profile: UInt8, setting: HojaTurboSetting) throws -> Data {
        guard profile < 4, setting.isValid(for: profile) else {
            throw HojaProtocolError.invalidLength
        }
        return Data([id, version, 1, profile, setting.faceMask,
                     setting.dutyPercent, UInt8(setting.periodMs & 0xff),
                     UInt8(setting.periodMs >> 8)])
    }
}

public struct HojaTurboSetting: Equatable, Sendable {
    public let faceMask: UInt8
    public let dutyPercent: UInt8
    public let periodMs: UInt16
    public var toggle: Bool { faceMask & HojaTurbo.toggleMode != 0 }
    public var selectedFaces: UInt8 { faceMask & 0x0F }

    public init(faceMask: UInt8, dutyPercent: UInt8, periodMs: UInt16) {
        self.faceMask = faceMask
        self.dutyPercent = dutyPercent
        self.periodMs = periodMs
    }

    public func isValid(for profile: UInt8) -> Bool {
        guard profile < 4, faceMask & 0xe0 == 0, profile != 0 || faceMask == 0,
              !toggle || selectedFaces != 0 else {
            return false
        }
        if faceMask == 0 { return dutyPercent == 0 && periodMs == 0 }
        return (40...250).contains(periodMs) && (25...75).contains(dutyPercent)
    }
}

public struct HojaTurboSnapshot: Equatable, Sendable {
    public let settings: [HojaTurboSetting]

    public static func encode(_ settings: [HojaTurboSetting]) throws -> Data {
        guard settings.count == 4 else { throw HojaProtocolError.invalidLength }
        var packet = Data([HojaTurbo.id, HojaTurbo.version, 0, 0])
        for (profile, setting) in settings.enumerated() {
            guard setting.isValid(for: UInt8(profile)) else {
                throw HojaProtocolError.invalidLength
            }
            packet.append(contentsOf: [setting.faceMask, setting.dutyPercent,
                                       UInt8(truncatingIfNeeded: setting.periodMs),
                                       UInt8(truncatingIfNeeded: setting.periodMs >> 8)])
        }
        return packet
    }

    public static func decode(_ packet: Data) throws -> Self {
        guard packet.count == 20, packet[0] == HojaTurbo.id,
              packet[1] == HojaTurbo.version, packet[2] == 0,
              packet[3] == 0 else { throw HojaProtocolError.invalidLength }
        var settings: [HojaTurboSetting] = []
        for profile in 0..<4 {
            let at = 4 + 4 * profile
            let setting = HojaTurboSetting(faceMask: packet[at],
                                            dutyPercent: packet[at + 1],
                                            periodMs: UInt16(packet[at + 2]) |
                                                UInt16(packet[at + 3]) << 8)
            guard setting.isValid(for: UInt8(profile)) else {
                throw HojaProtocolError.invalidLength
            }
            settings.append(setting)
        }
        return Self(settings: settings)
    }
}

// Same .gctb format as the independent owner-local Mac restore helper.
public enum HojaTurboBackup {
    private static let magic = Data([0x47, 0x43, 0x54, 0x42, 1])

    public static func encode(rp2040: UInt32, esp32: UInt16,
                              settings: [HojaTurboSetting]) throws -> Data {
        var body = magic
        for shift in stride(from: 0, through: 24, by: 8) {
            body.append(UInt8(truncatingIfNeeded: rp2040 >> shift))
        }
        body.append(UInt8(truncatingIfNeeded: esp32))
        body.append(UInt8(truncatingIfNeeded: esp32 >> 8))
        body.append(try HojaTurboSnapshot.encode(settings))
        return body + Data(SHA256.hash(data: body))
    }

    public static func decode(_ data: Data) throws -> (rp2040: UInt32, esp32: UInt16,
                                                      settings: [HojaTurboSetting]) {
        guard data.count == 63, data.prefix(5) == magic else {
            throw HojaProtocolError.invalidLength
        }
        let body = data.dropLast(32)
        guard Data(SHA256.hash(data: body)) == data.suffix(32) else {
            throw HojaProtocolError.invalidState
        }
        let rp = UInt32(data[5]) | UInt32(data[6]) << 8 |
                 UInt32(data[7]) << 16 | UInt32(data[8]) << 24
        let radio = UInt16(data[9]) | UInt16(data[10]) << 8
        let settings = try HojaTurboSnapshot.decode(Data(data[11..<31])).settings
        return (rp, radio, settings)
    }
}

public struct HojaTurboResult: Equatable, Sendable {
    public let status: UInt8
    public let profile: UInt8

    public static func decode(_ packet: Data, profile: UInt8) throws -> Self {
        guard packet.count == 5, packet[0] == HojaTurbo.id,
              packet[1] == HojaTurbo.version, packet[2] == 1,
              packet[3] <= 3, packet[4] == profile else {
            throw HojaProtocolError.invalidLength
        }
        return Self(status: packet[3], profile: profile)
    }
}

// One bounded settings edit. The caller must retain the exported private
// backup and provide the exact twice-read snapshot before starting. An ACK
// alone never establishes success: two matching readbacks are required.
public struct HojaTurboEdit {
    public enum Phase: Equatable { case awaitingAck, firstRead, secondRead, complete }

    public private(set) var phase: Phase = .awaitingAck
    public let profile: UInt8
    public let expected: [HojaTurboSetting]
    private var firstRead: [HojaTurboSetting]?

    public init(profile: UInt8, setting: HojaTurboSetting,
                current: [HojaTurboSetting], backup: Data,
                rp2040: UInt32, esp32: UInt16) throws {
        let saved = try HojaTurboBackup.decode(backup)
        guard profile < 4, saved.rp2040 == rp2040, saved.esp32 == esp32,
              saved.settings == current, current.count == 4,
              setting.isValid(for: profile) else { throw HojaProtocolError.invalidState }
        self.profile = profile
        var target = current
        target[Int(profile)] = setting
        guard target != current else { throw HojaProtocolError.invalidState }
        expected = target
    }

    public func writeRequest() throws -> Data {
        guard phase == .awaitingAck else { throw HojaProtocolError.invalidState }
        return try HojaTurbo.set(profile: profile, setting: expected[Int(profile)])
    }

    public mutating func acceptAck(_ packet: Data) throws -> Data {
        guard phase == .awaitingAck,
              try HojaTurboResult.decode(packet, profile: profile).status == 0 else {
            throw HojaProtocolError.invalidState
        }
        phase = .firstRead
        return HojaTurbo.read()
    }

    public mutating func acceptRead(_ packet: Data) throws -> Data? {
        let received = try HojaTurboSnapshot.decode(packet).settings
        switch phase {
        case .firstRead:
            firstRead = received
            phase = .secondRead
            return HojaTurbo.read()
        case .secondRead:
            guard received == firstRead, received == expected else {
                throw HojaProtocolError.invalidState
            }
            firstRead = nil
            phase = .complete
            return nil
        default:
            throw HojaProtocolError.invalidState
        }
    }
}
