// swift-tools-version:5.9
import Foundation
import PackageDescription

// SwiftPM evaluates this manifest from the package root; the linker runs from the
// build directory, so the Rust static library needs an absolute search path.
let rustLibPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("rust/target/release").path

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
            linkerSettings: [.unsafeFlags(["-L" + rustLibPath])]
        ),
        .testTarget(name: "NotchDeckCoreTests", dependencies: ["NotchDeckCore"]),
    ]
)
