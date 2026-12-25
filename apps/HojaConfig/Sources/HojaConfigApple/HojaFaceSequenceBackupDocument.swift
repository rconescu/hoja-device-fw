import HojaConfigCore
import SwiftUI
import UniformTypeIdentifiers

// Owner-private .gcsq backup, also accepted by the independent Mac helper.
struct HojaFaceSequenceBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }

    var contents: Data

    init(contents: Data) throws {
        _ = try HojaFaceSequenceBackup.decode(contents)
        self.contents = contents
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        _ = try HojaFaceSequenceBackup.decode(data)
        contents = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}
