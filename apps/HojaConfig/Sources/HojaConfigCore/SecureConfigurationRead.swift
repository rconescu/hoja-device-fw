import Foundation

// Collects two ordered reads of every manufacturer block. The controller's
// per-block CRC protects each transfer; the second pass detects changes across
// the complete snapshot before a private, device-bound archive can be made.
public struct HojaSecureConfigurationRead: Sendable {
    public enum Failure: Error, Equatable {
        case unexpectedBlock
        case invalidLength
        case changedBetweenPasses
        case incomplete
    }

    private var index = 0
    private var first: [HojaConfigBlock: Data] = [:]
    private var second: [HojaConfigBlock: Data] = [:]

    public init() {}

    public var nextBlock: HojaConfigBlock? {
        let blocks = HojaConfigBlock.allCases
        guard index < blocks.count * 2 else { return nil }
        return blocks[index % blocks.count]
    }

    public var complete: Bool { nextBlock == nil }
    public var completedBlocks: Int { index }
    public static var totalBlocks: Int { HojaConfigBlock.allCases.count * 2 }

    public mutating func accept(block: HojaConfigBlock, bytes: Data) throws {
        guard nextBlock == block else { throw Failure.unexpectedBlock }
        guard bytes.count == block.byteCount else { throw Failure.invalidLength }
        if index < HojaConfigBlock.allCases.count {
            first[block] = bytes
        } else {
            guard first[block] == bytes else { throw Failure.changedBetweenPasses }
            second[block] = bytes
        }
        index += 1
    }

    public func archive(firmware: HojaFirmwarePair) throws -> Data {
        guard complete else { throw Failure.incomplete }
        return try HojaBoundConfigurationBackup.capture(first: first, second: second,
                                                        firmware: firmware)
    }
}
