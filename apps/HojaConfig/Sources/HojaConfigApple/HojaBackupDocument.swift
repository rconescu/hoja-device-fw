import HojaConfigCore
import SwiftUI
import UniformTypeIdentifiers

// The export sheet lets the owner choose a private location. Backups can
// contain calibration and pairing data; the app never logs their contents.
struct HojaBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }

    var contents: Data

    init(contents: Data) throws {
        _ = try HojaBoundConfigurationBackup.decode(contents)
        self.contents = contents
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        _ = try HojaBoundConfigurationBackup.decode(data)
        contents = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: contents)
    }
}
