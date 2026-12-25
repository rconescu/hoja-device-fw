import HojaConfigCore
import SwiftUI
import UniformTypeIdentifiers

// Optional RGB record backup uses the same checked .gcrb format as the Mac
// recovery helper. The owner chooses where to keep the private file.
struct HojaRGBBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }

    var contents: Data

    init(contents: Data) throws {
        _ = try HojaRGBBackup.decode(contents)
        self.contents = contents
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        _ = try HojaRGBBackup.decode(data)
        contents = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}
