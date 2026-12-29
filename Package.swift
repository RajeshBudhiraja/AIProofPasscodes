// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AIProofPasscodes",
    // The lock UI is iOS only. macOS is listed so the core can be tested with `swift test`.
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "AIProofPasscodes", targets: ["AIProofPasscodes"]),
    ],
    targets: [
        .target(name: "AIProofPasscodes"),
        .testTarget(name: "AIProofPasscodesTests", dependencies: ["AIProofPasscodes"]),
    ]
)
