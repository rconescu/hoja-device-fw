// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HojaConfig",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "HojaConfigCore", targets: ["HojaConfigCore"])],
    targets: [
        .target(name: "HojaConfigCore"),
        .testTarget(name: "HojaConfigCoreTests", dependencies: ["HojaConfigCore"]),
    ]
)
