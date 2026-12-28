import Foundation

// Reassembles one authenticated, read-only manufacturer configuration block.
// The wire protocol returns indexed 32-byte slices of the live block. No
// settings write or device-specific data persistence occurs here.
public struct HojaSecureConfigBlockReader: Sendable {
    public enum Failure: Error, Equatable {
        case outOfOrder
        case changedDuringRead
        case invalidChecksum
    }

    public let block: UInt8
    private var nextPart: Int = 0
    private var expectedLength: Int?
    private var expectedChecksum: UInt32?
    private var bytes = Data()

    public init(block: UInt8) {
        self.block = block
    }

    public var nextChunkIndex: UInt8? {
        if let expectedLength, bytes.count >= expectedLength { return nil }
        return UInt8(exactly: nextPart)
    }

    public mutating func append(_ chunk: HojaSecureConfigChunk) throws -> Data? {
        guard chunk.block == block, Int(chunk.part) == nextPart,
              nextChunkIndex != nil,
              chunk.totalLength > 0, chunk.totalLength <= 4096,
              chunk.bytes.count == min(32, max(0, chunk.totalLength - nextPart * 32))
        else { throw Failure.outOfOrder }
        if let expectedLength, let expectedChecksum {
            guard expectedLength == chunk.totalLength,
                  expectedChecksum == chunk.checksum else { throw Failure.changedDuringRead }
        } else {
            expectedLength = chunk.totalLength
            expectedChecksum = chunk.checksum
            bytes.reserveCapacity(chunk.totalLength)
        }
        guard !chunk.bytes.isEmpty, bytes.count + chunk.bytes.count <= chunk.totalLength else {
            throw Failure.outOfOrder
        }
        bytes.append(chunk.bytes)
        nextPart += 1
        guard bytes.count == chunk.totalLength else { return nil }
        guard HojaProfileSnapshotReader.crc32(bytes) == chunk.checksum else {
            throw Failure.invalidChecksum
        }
        return bytes
    }
}
