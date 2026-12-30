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
        .systemLibrary(name: "CLibUSB", pkgConfig: "libusb-1.0",
                       providers: [.brew(["libusb"])]),
        .target(name: "GCUUSBBridge", dependencies: ["CLibUSB"],
                path: "Sources/GCUUSBBridge", publicHeadersPath: "include"),
        .target(name: "HojaConfigCore"),
        .target(name: "HojaConfigApple", dependencies: ["HojaConfigCore"],
                resources: [.copy("Resources/ControllerFront"), .copy("Resources/Leviathan")],
                swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "HojaConfigMac", dependencies: ["HojaConfigApple", "HojaConfigCore", "GCUUSBBridge"],
                          swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "HojaConfigIOS", dependencies: ["HojaConfigApple"],
                          swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "HojaConfigCoreTests", dependencies: ["HojaConfigCore"]),
        .testTarget(name: "HojaConfigAppleTests", dependencies: ["HojaConfigApple"]),
        .testTarget(name: "HojaConfigMacTests", dependencies: ["HojaConfigMac", "GCUUSBBridge", "HojaConfigCore"]),
    ]
)
