import HojaConfigCore
import SwiftUI
import UniformTypeIdentifiers

// Saved HHL profiles can contain personal mappings and names. The owner
// chooses the private file location; the app does not log its contents.
struct HojaProfileBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }

    var contents: Data

    init(contents: Data) throws {
        _ = try HojaPrivateProfilesBackup.decode(contents)
        self.contents = contents
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        _ = try HojaPrivateProfilesBackup.decode(data)
        contents = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}
