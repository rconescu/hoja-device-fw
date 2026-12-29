import HojaConfigCore
import SwiftUI
import UniformTypeIdentifiers

struct HojaStartupProfilesBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    var contents: Data

    init(contents: Data) throws {
        guard contents.count == 51 else { throw CocoaError(.fileReadCorruptFile) }
        self.contents = contents
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents, data.count == 51 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        contents = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}
