import Foundation

public struct HojaPhysicalInput: Equatable, Sendable {
    public let code: Int
    public let name: String
    public let type: UInt8
    public let rgbGroup: Int8

    public var typeDescription: String {
        switch type {
        case 1: "Digital"
        case 2: "Analog travel"
        case 3: "Stick direction"
        default: "Unknown"
        }
    }
}

// This is the public manufacturer static inventory. No dongle address, device
// MAC, pairing key or calibration bytes enter the reportable value.
public struct HojaUSBHardwareDetails: Sendable {
    public let inputs: [HojaPhysicalInput]
    public let hapticHD: Bool
    public let hapticSD: Bool
    public let gyro: Bool
    public let accelerometer: Bool
    public let batteryCapacityMAh: UInt16
    public let batteryPart: String
    public let pmicStatus: UInt8
    public let pmicPart: String
    public let fuelGaugeStatus: UInt8
    public let fuelGaugePart: String
    public let bluetoothClassic: Bool
    public let bluetoothLE: Bool
    public let wirelessPart: String
    public let wirelessStatus: UInt8
    public let externalRadioUpdateSupported: Bool
    public let radioVersion: UInt16
    public let dongle: Bool
    public let wii: Bool
    public let hostForget: Bool
    public let dongleAddressSaved: Bool
    public let rgbGroups: [String]
    public let playerLEDGroup: Int8

    /// The six palette indices in the GCU-R4K board definition. The native
    /// editor must not label another board's palette with these controls.
    public var hasGCU1PaletteOrder: Bool {
        rgbGroups == ["L Stick", "A", "B", "X", "Y", "Power"]
    }

    public var playerLEDGroupName: String {
        let index = Int(playerLEDGroup)
        return rgbGroups.indices.contains(index) ? rgbGroups[index] : "None"
    }

    public var pmicDescription: String {
        switch pmicStatus {
        case 0: "No PMIC driver"
        case 1: "PMIC not responding"
        case 2: "PMIC and battery pack detected"
        case 3: "PMIC detected; battery pack absent"
        case 4: "PMIC detected; pack status uncertain"
        default: "Unknown PMIC status \(pmicStatus)"
        }
    }

    public var fuelGaugeDescription: String {
        switch fuelGaugeStatus {
        case 0: "No fuel-gauge driver"
        case 1: "Fuel gauge not responding"
        case 2: "Fuel gauge responding"
        default: "Unknown fuel-gauge status \(fuelGaugeStatus)"
        }
    }

    public var wirelessStatusDescription: String {
        switch wirelessStatus {
        case 0: "Not probed or unavailable"
        case 1: "Module did not respond"
        case 2: "Module responded at startup"
        default: "Unknown wireless status \(wirelessStatus)"
        }
    }

    public init(input: Data, haptic: Data, imu: Data, battery: Data,
                bluetooth: Data, rgb: Data) throws {
        guard input.count == 360, haptic.count == 1, imu.count == 1,
              battery.count == 76, bluetooth.count == 63, rgb.count == 258,
              rgb[0] <= 32 else { throw HojaProtocolError.invalidLength }
        func label(_ bytes: Data) -> String {
            let end = bytes.firstIndex(of: 0) ?? bytes.endIndex
            return String(decoding: bytes[..<end], as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var found: [HojaPhysicalInput] = []
        for index in 0..<36 {
            let offset = index * 10
            let type = input[offset]
            guard type <= 3 else { throw HojaProtocolError.invalidState }
            if type == 0 { continue }
            found.append(HojaPhysicalInput(
                code: index,
                name: label(input.subdata(in: (offset + 1)..<(offset + 9))),
                type: type, rgbGroup: Int8(bitPattern: input[offset + 9])))
        }
        inputs = found
        hapticHD = haptic[0] & 1 != 0
        hapticSD = haptic[0] & 2 != 0
        gyro = imu[0] & 0x03 != 0
        accelerometer = imu[0] & 0x0C != 0
        batteryCapacityMAh = UInt16(battery[0]) | UInt16(battery[1]) << 8
        batteryPart = label(battery.subdata(in: 2..<26))
        pmicStatus = battery[26]
        pmicPart = label(battery.subdata(in: 27..<51))
        fuelGaugeStatus = battery[51]
        fuelGaugePart = label(battery.subdata(in: 52..<76))
        let part = label(bluetooth.subdata(in: 0..<24))
        wirelessPart = part == "N/A" || part == "~" || part.isEmpty ? "Unknown" : part
        externalRadioUpdateSupported = bluetooth[24] != 0
        radioVersion = UInt16(bluetooth[25]) | UInt16(bluetooth[26]) << 8
        bluetoothClassic = bluetooth[27] != 0
        bluetoothLE = bluetooth[28] != 0
        wirelessStatus = bluetooth[29]
        dongle = bluetooth[54] != 0
        wii = bluetooth[55] != 0
        hostForget = bluetooth[56] != 0
        dongleAddressSaved = !(bluetooth[57] == 0 && bluetooth[58] == 0) &&
                             !(bluetooth[57] == 0xFF && bluetooth[58] == 0xFF)
        rgbGroups = (0..<Int(rgb[0])).map { index in
            label(rgb.subdata(in: (1 + index * 8)..<(9 + index * 8)))
        }
        playerLEDGroup = Int8(bitPattern: rgb[257])
    }
}

public enum HojaUSBHardwareWorkflow {
    public static func capture(from transport: HojaUSBReadTransport) throws -> HojaUSBHardwareDetails {
        let input = try HojaUSBReadWorkflow.readStatic(.input, from: transport)
        let haptic = try HojaUSBReadWorkflow.readStatic(.haptic, from: transport)
        let imu = try HojaUSBReadWorkflow.readStatic(.imu, from: transport)
        let battery = try HojaUSBReadWorkflow.readStatic(.battery, from: transport)
        let bluetooth = try HojaUSBReadWorkflow.readStatic(.bluetooth, from: transport)
        let rgb = try HojaUSBReadWorkflow.readStatic(.rgb, from: transport)
        return try HojaUSBHardwareDetails(input: input, haptic: haptic, imu: imu,
                                          battery: battery, bluetooth: bluetooth, rgb: rgb)
    }
}
