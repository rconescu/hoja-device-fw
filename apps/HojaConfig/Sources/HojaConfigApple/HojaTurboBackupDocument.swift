import HojaConfigCore
import SwiftUI
import UniformTypeIdentifiers

// Optional turbo record backup uses the independent Mac helper's .gctb format.
struct HojaTurboBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }

    var contents: Data

    init(contents: Data) throws {
        _ = try HojaTurboBackup.decode(contents)
        self.contents = contents
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        _ = try HojaTurboBackup.decode(data)
        contents = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}
