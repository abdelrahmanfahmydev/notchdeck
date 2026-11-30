// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NotchDeck",
    platforms: [.macOS(.v12)],
    products: [
        .executable(name: "NotchDeck", targets: ["NotchDeck"]),
        .library(name: "NotchDeckCore", targets: ["NotchDeckCore"]),
    ],
    targets: [
        // The Rust sampler is built by scripts/build-rust.sh before swift build.
        .systemLibrary(name: "CMetrics", path: "Sources/CMetrics"),
        .target(name: "NotchDeckCore"),
        .target(
            name: "MediaBridge",
            path: "Sources/MediaBridge",
            publicHeadersPath: "include",
            linkerSettings: [.linkedFramework("Foundation")]
        ),
        .executableTarget(
            name: "NotchDeck",
            dependencies: ["NotchDeckCore", "MediaBridge", "CMetrics"],
            linkerSettings: [.unsafeFlags(["-Lrust/target/release"])]
        ),
        .testTarget(name: "NotchDeckCoreTests", dependencies: ["NotchDeckCore"]),
    ]
)
