// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HojaConfig",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HojaConfigCore", targets: ["HojaConfigCore"]),
        .library(name: "HojaConfigApple", targets: ["HojaConfigApple"]),
        .executable(name: "HojaConfigMac", targets: ["HojaConfigMac"]),
        .executable(name: "HojaConfigIOS", targets: ["HojaConfigIOS"]),
    ],
    targets: [
        .target(name: "HojaConfigCore"),
        .target(name: "HojaConfigApple", dependencies: ["HojaConfigCore"],
                swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "HojaConfigMac", dependencies: ["HojaConfigApple", "HojaConfigCore"],
                          swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "HojaConfigIOS", dependencies: ["HojaConfigApple"],
                          swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "HojaConfigCoreTests", dependencies: ["HojaConfigCore"]),
        .testTarget(name: "HojaConfigAppleTests", dependencies: ["HojaConfigApple"]),
    ]
)
