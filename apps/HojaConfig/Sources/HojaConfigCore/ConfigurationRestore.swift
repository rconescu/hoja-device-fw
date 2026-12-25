import Foundation

// Manufacturer 0x02 block writes mutate live RAM as chunks arrive. The caller
// must serialize GATT writes, read each changed block back before SAVE_ALL,
// and stop on uncertainty. Nothing here starts an update or touches recovery.
public struct HojaConfigurationRestore {
    public enum Phase { case preflight, staging, awaitingSave, verifying, complete }
    public private(set) var phase: Phase
    public let target: HojaBoundConfigurationBackup
    public let changedBlocks: [HojaConfigBlock]
    private let currentArchive: Data
    private var verifiedCount = 0

    public init(targetArchive: Data, currentArchive: Data) throws {
        let target = try HojaBoundConfigurationBackup.decode(targetArchive)
        let current = try HojaBoundConfigurationBackup.decode(currentArchive)
        guard target.firmware == current.firmware,
              target.deviceMAC == current.deviceMAC else {
            throw HojaProtocolError.invalidState
        }
        self.target = target
        self.currentArchive = currentArchive
        changedBlocks = HojaConfigBlock.allCases.filter {
            target.blocks[$0] != current.blocks[$0]
        }
        phase = changedBlocks.isEmpty ? .complete : .preflight
    }

    public mutating func acceptPreflightReads(first: [HojaConfigBlock: Data],
                                              second: [HojaConfigBlock: Data]) throws {
        guard phase == .preflight,
              try HojaBoundConfigurationBackup.capture(first: first, second: second,
                                                        firmware: target.firmware) == currentArchive else {
            throw HojaProtocolError.invalidState
        }
        phase = .staging
    }

    public var nextBlock: HojaConfigBlock? {
        phase == .staging && verifiedCount < changedBlocks.count ?
            changedBlocks[verifiedCount] : nil
    }

    public func writePacketsForNextBlock() throws -> [Data] {
        guard let block = nextBlock, let bytes = target.blocks[block] else {
            throw HojaProtocolError.invalidState
        }
        return try HojaBlockWriter.packets(block: block, bytes: bytes)
    }

    public mutating func acceptStagedRead(block: HojaConfigBlock, bytes: Data) throws {
        guard phase == .staging, block == nextBlock,
              target.blocks[block] == bytes else {
            throw HojaProtocolError.invalidState
        }
        verifiedCount += 1
        if verifiedCount == changedBlocks.count { phase = .awaitingSave }
    }

    public var saveCommand: Data? {
        phase == .awaitingSave ? HojaBlockWriter.saveAll : nil
    }

    public mutating func acceptSaveReply(_ packet: Data) throws {
        guard phase == .awaitingSave,
              packet == Data([0x04, HojaConfigBlock.gamepad.rawValue, 0xff, 1]) else {
            throw HojaProtocolError.invalidState
        }
        phase = .verifying
    }

    public mutating func acceptFinalReads(first: [HojaConfigBlock: Data],
                                          second: [HojaConfigBlock: Data]) throws {
        guard phase == .verifying,
              try HojaConfigurationBackup.encode(first) ==
                  HojaConfigurationBackup.encode(second),
              first == target.blocks else {
            throw HojaProtocolError.invalidState
        }
        phase = .complete
    }
}
