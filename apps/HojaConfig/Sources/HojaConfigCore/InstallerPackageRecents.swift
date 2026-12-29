import Foundation

/// App-local pointers to packages that completed the read-only trusted plan.
/// Paths are hints only: selecting one must revalidate its manifest and rerun
/// the entire package integrity check before any guided update can open.
public struct HojaInstallerPackageRecents {
    private let defaults: UserDefaults
    private let key = "gcu.verifiedInstallerPackages.v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var paths: [String] {
        (defaults.stringArray(forKey: key) ?? []).filter {
            $0.hasPrefix("/") && $0.utf8.count <= 4096 && !$0.contains("\n")
        }.prefix(5).map { $0 }
    }

    public func rememberVerified(_ package: URL) throws {
        guard package.isFileURL, package.path.hasPrefix("/"),
              package.path.utf8.count <= 4096,
              !package.path.contains("\n") else { throw HojaProtocolError.invalidState }
        let path = package.standardizedFileURL.path
        defaults.set(Array(([path] + paths.filter { $0 != path }).prefix(5)),
                     forKey: key)
    }
}
