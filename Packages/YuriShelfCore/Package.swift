// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "YuriShelfCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "YuriShelfCore",
            targets: ["YuriShelfCore"]
        )
    ],
    targets: [
        .target(
            name: "YuriShelfCore",
            path: "Sources/YuriShelfCore",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .testTarget(
            name: "YuriShelfCoreTests",
            dependencies: ["YuriShelfCore"],
            path: "Tests/YuriShelfCoreTests"
        )
    ]
)
