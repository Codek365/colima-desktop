// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ColimaDesktop",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "ColimaDesktopCore", targets: ["ColimaDesktopCore"]),
        .executable(name: "ColimaDesktop", targets: ["ColimaDesktop"]),
        .executable(name: "ColimaDesktopCheck", targets: ["ColimaDesktopCheck"])
    ],
    targets: [
        .target(
            name: "CPTY",
            path: "Sources/CPTY",
            publicHeadersPath: "include"
        ),
        .target(
            name: "ColimaDesktopCore",
            dependencies: ["CPTY"],
            path: "Sources/ColimaDesktopCore",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .executableTarget(
            name: "ColimaDesktop",
            dependencies: ["ColimaDesktopCore"],
            path: "Sources/ColimaDesktop",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .executableTarget(
            name: "ColimaDesktopCheck",
            dependencies: ["ColimaDesktopCore"],
            path: "Sources/ColimaDesktopCheck",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
