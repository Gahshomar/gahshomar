// swift-tools-version: 5.10
// GahshomarKit: the Rust core's Swift bindings (GahshomarCore) and the app's logic that has no UI
// (GahshomarKit: state, settings, strings, formatting), shared by the app and its widgets and
// testable with `swift test` without a simulator. Run ../scripts/build-core.sh first.
import Foundation
import PackageDescription

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

#if os(Linux)
// Local checks on Linux: link the host library from target/debug.
let ffi: Target = .systemLibrary(name: "gahshomar_ffiFFI", path: "Sources/gahshomar_ffiFFI")
let coreLink: [LinkerSetting] = [
    .unsafeFlags(["-L", root.appendingPathComponent("../../target/debug").standardized.path]),
    .linkedLibrary("gahshomar_ffi"),
]
let ffiName = "gahshomar_ffiFFI"
#else
let ffi: Target = .binaryTarget(name: "GahshomarFFI", path: "Frameworks/GahshomarFFI.xcframework")
let coreLink: [LinkerSetting] = []
let ffiName = "GahshomarFFI"
#endif

let package = Package(
    name: "GahshomarKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .watchOS(.v10), .macOS(.v14)],
    products: [
        .library(name: "GahshomarKit", targets: ["GahshomarKit"]),
    ],
    targets: [
        ffi,
        .target(
            name: "GahshomarCore",
            dependencies: [.byName(name: ffiName)],
            linkerSettings: coreLink
        ),
        .target(name: "GahshomarKit", dependencies: ["GahshomarCore"]),
        .testTarget(name: "GahshomarKitTests", dependencies: ["GahshomarKit"]),
    ]
)
