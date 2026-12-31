import Foundation

/// Validates a private V5 archive before presenting a whole-record restore.
/// The write workflow still re-reads the live record and settings before BEGIN.
public enum HojaFaceSequenceV5Restore {
    public static func target(importedArchive: Data, currentArchive: Data,
                              allowedModes: Set<HojaV5Mode>) throws -> HojaV5MacroRecord {
        let imported = try HojaFaceSequenceV5Backup.decode(importedArchive)
        let current = try HojaFaceSequenceV5Backup.decode(currentArchive)
        guard imported.firmware == current.firmware,
              imported.deviceMAC == current.deviceMAC,
              imported.record != current.record else {
            throw HojaProtocolError.invalidState
        }
        let record = try HojaV5MacroRecord.decode(imported.record)
        guard record.assignments.allSatisfy({ allowedModes.contains($0.mode) }) else {
            throw HojaProtocolError.invalidState
        }
        return record
    }
}
