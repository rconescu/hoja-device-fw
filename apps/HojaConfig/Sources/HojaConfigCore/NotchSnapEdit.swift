import Foundation

// Edit one HHL analog v0x13 notch snap zone without moving its calibration
// point or output angle. Accept only maps whose enabled slots are already
// contiguous and sorted under both the installed and corrected sort rules.
public struct HojaNotchSnapSnapshot: Sendable {
    private let source: HojaBoundConfigurationBackup
    public let rightStick: Bool
    public let index: Int
    public let inputAngle: Double
    public let outputAngle: Double
    public let snapTenths: Int

    public init(archive: Data, rightStick: Bool, index: Int) throws {
        let source = try HojaBoundConfigurationBackup.decode(archive)
        guard let analog = source.blocks[.analog], analog.count == 1024,
              analog[0] == 0x13, analog[1] == 1,
              (0..<16).contains(index) else {
            throw HojaProtocolError.invalidState
        }
        let leftCount = try Self.validateMap(analog, base: 10)
        let rightCount = try Self.validateMap(analog, base: 346)
        let base = rightStick ? 346 : 10
        guard index < (rightStick ? rightCount : leftCount) else {
            throw HojaProtocolError.invalidState
        }
        let offset = base + index * 21
        self.source = source
        self.rightStick = rightStick
        self.index = index
        inputAngle = Self.readFloat(analog, offset)
        outputAngle = Self.readFloat(analog, offset + 4)
        snapTenths = Int((Self.readFloat(analog, offset + 8) * 10).rounded())
    }

    private static func validateMap(_ analog: Data, base: Int) throws -> Int {
        var enabledCount = 0
        var priorInput = -1.0
        var priorOutput = -1.0
        for slot in 0..<16 {
            let offset = base + slot * 21
            guard analog[offset + 20] <= 1 else { throw HojaProtocolError.invalidState }
            let enabled = analog[offset + 20] == 1
            if !enabled { continue }
            guard slot == enabledCount else { throw HojaProtocolError.invalidState }
            let input = Self.readFloat(analog, offset)
            let output = Self.readFloat(analog, offset + 4)
            let snap = Self.readFloat(analog, offset + 8)
            guard input.isFinite, output.isFinite, snap.isFinite,
                  (0..<360).contains(input), (0..<360).contains(output),
                  (0...45).contains(snap),
                  input > priorInput, output > priorOutput else {
                throw HojaProtocolError.invalidState
            }
            priorInput = input
            priorOutput = output
            enabledCount += 1
        }
        guard enabledCount >= 8 else {
            throw HojaProtocolError.invalidState
        }
        return enabledCount
    }

    public func targetArchive(snapTenths desired: Int) throws -> Data {
        guard (0...450).contains(desired), var analog = source.blocks[.analog] else {
            throw HojaProtocolError.invalidState
        }
        if desired != snapTenths {
            let offset = (rightStick ? 346 : 10) + index * 21 + 8
            let bits = (Float(desired) / 10).bitPattern.littleEndian
            withUnsafeBytes(of: bits) { analog.replaceSubrange(offset..<offset + 4, with: $0) }
        }
        var blocks = source.blocks
        blocks[.analog] = analog
        return try HojaBoundConfigurationBackup(firmware: source.firmware,
                                                 blocks: blocks).encode()
    }

    private static func readFloat(_ bytes: Data, _ offset: Int) -> Double {
        let bits = UInt32(bytes[offset]) | UInt32(bytes[offset + 1]) << 8 |
                   UInt32(bytes[offset + 2]) << 16 | UInt32(bytes[offset + 3]) << 24
        return Double(Float(bitPattern: bits))
    }
}
