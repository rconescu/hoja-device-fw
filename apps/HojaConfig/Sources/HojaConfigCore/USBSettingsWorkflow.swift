import Foundation

// Executes the existing HHL block-restore state machine over the separate
// guarded USB settings path. The caller must export the exact current archive
// first. A lost acknowledgement is an unknown result: stop, do not retry.
public enum HojaUSBSettingsWorkflow {
    public static func restore(targetArchive: Data, exportedCurrentArchive: Data,
                               using transport: HojaUSBSettingsTransport) throws -> HojaUSBReadSnapshot {
        var transaction = try HojaConfigurationRestore(
            targetArchive: targetArchive, currentArchive: exportedCurrentArchive)
        let preflight = try HojaUSBReadWorkflow.capture(from: transport)
        guard preflight.privateBackup == exportedCurrentArchive else {
            throw HojaProtocolError.invalidState
        }
        if transaction.changedBlocks.isEmpty { return preflight }
        let blocks = try HojaBoundConfigurationBackup.decode(preflight.privateBackup).blocks
        try transaction.acceptPreflightReads(first: blocks, second: blocks)
        while let block = transaction.nextBlock {
            for packet in try transaction.writePacketsForNextBlock() {
                try transport.sendSettingsRequest(packet)
            }
            let staged = try HojaUSBReadWorkflow.readBlock(block, from: transport)
            try transaction.acceptStagedRead(block: block, bytes: staged)
        }
        guard let save = transaction.saveCommand else {
            throw HojaProtocolError.invalidState
        }
        try transport.sendSettingsRequest(save)
        try transaction.acceptSaveReply(try saveReply(from: transport))
        let verified = try HojaUSBReadWorkflow.capture(from: transport)
        let final = try HojaBoundConfigurationBackup.decode(verified.privateBackup).blocks
        try transaction.acceptFinalReads(first: final, second: final)
        return verified
    }

    private static func saveReply(from transport: HojaUSBReadTransport) throws -> Data {
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            guard let packet = try transport.receivePacket(timeoutMs: 250) else { continue }
            if packet.first == 254 || packet.first == 255 { continue }
            guard packet.first == 4 else { continue }
            if packet.count == 64, packet.dropFirst(4).allSatisfy({ $0 == 0 }) {
                return Data(packet.prefix(4))
            }
            return packet
        }
        throw HojaProtocolError.invalidState
    }
}
