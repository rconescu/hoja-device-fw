// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HojaConfig",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HojaConfigCore", targets: ["HojaConfigCore"]),
        .library(name: "HojaConfigApple", targets: ["HojaConfigApple"]),
    ],
    targets: [
        .target(name: "HojaConfigCore"),
        .target(name: "HojaConfigApple", dependencies: ["HojaConfigCore"],
                swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "HojaConfigCoreTests", dependencies: ["HojaConfigCore"]),
    ]
)
