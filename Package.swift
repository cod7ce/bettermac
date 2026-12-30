// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BetterMac",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "BetterMac", targets: ["BetterMac"])
    ],
    targets: [
        .target(
            name: "SmoothMacCore",
            path: "Sources/SmoothMacCore"
        ),
        .executableTarget(
            name: "BetterMac",
            dependencies: ["SmoothMacCore"],
            path: "Sources/SmoothMac",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("CoreWLAN"),
                .linkedFramework("IOBluetooth"),
                .linkedFramework("IOKit"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("WebKit")
            ]
        ),
        .testTarget(
            name: "SmoothMacTests",
            dependencies: ["SmoothMacCore"],
            path: "Tests/SmoothMacTests"
        )
    ]
)
