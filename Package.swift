// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PowerMateVolume",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .executable(name: "PowerMateVolume", targets: ["PowerMateVolume"]),
    ],
    targets: [
        .target(
            name: "CPowerMateLED",
            path: "Sources/CPowerMateLED",
            publicHeadersPath: ".",
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("CoreFoundation")]
        ),
        .target(
            name: "CAudioVolume",
            path: "Sources/CAudioVolume",
            publicHeadersPath: "include",
            linkerSettings: [.linkedFramework("AudioToolbox")]
        ),
        .target(
            name: "PowerMateDriver",
            dependencies: ["CPowerMateLED"],
            path: "Sources/PowerMateDriver"
        ),
        .executableTarget(
            name: "PowerMateVolume",
            dependencies: ["PowerMateDriver", "CAudioVolume"],
            path: "Sources/PowerMateVolume",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
    ]
)
